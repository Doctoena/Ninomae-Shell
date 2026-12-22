-- The Ninomae launcher's way into Steam: a mailbox in ~/.cache/ninomae-steam, in your home so only this
-- account can open it. Not in $XDG_RUNTIME_DIR: Steam runs in its runtime container (steamrt64), which has a
-- /run/user of its own the shell can't see. Home is the same folder inside and out.
-- (Flatpak Steam can't see ~/.cache either.)
--   requests/<id>.json   written by the shell (scripts/game-launcher/steam_control.py): {"cmd", "args"}
--   replies/<id>.json    written here once the frontend has run it: {"ok", "value"} or {"ok": false, "error"}
--   alive                "<now> <loaded>": the last check, so the shell knows Steam and this plugin are up,
--                        and when this copy was loaded, so it knows when Steam still runs an older one
--   wanted               touched by the shell while the launcher is open: then checks come quickly
-- The frontend calls poll() (every 0.15 s while wanted, else every 2 s) and runs what it returns (a fixed
-- list of commands, in .millennium/Dist/index.js), then hands each result to reply().
local logger = require("logger")
local millennium = require("millennium")
local fs = require("fs")

local home = os.getenv("HOME")
local dir = home and home ~= "" and (home .. "/.cache/ninomae-steam") or nil
local REQUEST_SECS = 15 -- An older request was left by a shell that gave up on it: never run it late
local WANTED_SECS = 5 -- The shell touches "wanted" every second or two while the launcher is open
local loaded = os.time()
local last_alive, last_sweep = 0, 0

local function write(path, text) -- Whole, or not at all: a temp file, then renamed over the old one
    local tmp = path .. ".tmp"
    local f = io.open(tmp, "w")
    if not f then return false end
    f:write(text)
    f:close()
    return os.rename(tmp, path) ~= nil
end

local function make_dirs() -- True once both folders are there (create_directories says false when they were)
    if not dir then return false end
    fs.create_directories(dir .. "/requests")
    fs.create_directories(dir .. "/replies")
    return fs.is_directory(dir .. "/requests") and fs.is_directory(dir .. "/replies")
end

local function remove_all_in(folder, older_than)
    local now = os.time()
    for _, entry in ipairs(fs.list(folder) or {}) do
        local at = older_than and fs.last_write_time(entry.path)
        if not older_than or (at and now - at > older_than) then os.remove(entry.path) end
    end
end

local function quote(s) -- A Lua string as a JSON string
    return '"' .. s:gsub('[%c"\\]', function(c)
        return c == '"' and '\\"' or c == "\\" and "\\\\" or string.format("\\u%04x", c:byte())
    end) .. '"'
end

-- Steam's notifications (the me.tysmith.steam-native-notifications plugin) go out through notify-send and
-- gdbus, which Steam's runtime container doesn't have. Its helper script is written again each time Steam
-- starts: put this plugin's host-tools (the system's own, run from /run/host) on its PATH, and send friends'
-- avatars to Steam's public avatar server (Steam now shows them from steamloopback.host, which only exists
-- inside Steam, so the helper's download failed and Steam's logo showed instead). Checked every few seconds,
-- as that plugin may write it after this one loads
local function exists(path) local f = io.open(path, "r"); if f then f:close() end; return f ~= nil end
local data_home = os.getenv("XDG_DATA_HOME")
data_home = data_home and data_home ~= "" and data_home or (home and home .. "/.local/share")
local notify_helper = home and home ~= "" and (home .. "/.cache/steam-native-notifications/notify-action") or nil
local host_tools_needed = notify_helper ~= nil and data_home ~= nil
    and not exists("/usr/bin/notify-send") and exists("/run/host/usr/bin/notify-send")
local HOST_TOOLS_MARK = "# Ninomae: the system's notify-send and gdbus"
local HOST_TOOLS = HOST_TOOLS_MARK .. " (Steam's runtime container has neither: themes/steam/ninomae-plugin)\n"
    .. 'command -v notify-send >/dev/null 2>&1 || PATH="' .. (data_home or "")
    .. '/millennium/plugins/ninomae/host-tools:$PATH"\n'
local AVATARS_MARK = "# Ninomae: friends' avatars"
local AVATARS = "\t" .. AVATARS_MARK .. " from Steam's public server (steamloopback.host is only inside Steam)\n"
    .. "\tcase $raw in *steamloopback.host/clientassets/avatars/*) "
    .. 'raw="https://avatars.steamstatic.com/${raw#*/clientassets/avatars/}" ;; esac\n'
local AVATARS_AFTER = '\t[ -n "$raw" ] || { echo "$FALLBACK_ICON"; return; }\n' -- First line of its resolve_icon
local last_patch_check = 0
-- text with `add` after the first `after`, unless `mark` is in it already: (text, true when added)
local function insert_once(text, mark, after, add)
    if text:find(mark, 1, true) then return text, false end
    local at = text:find(after, 1, true)
    if not at then return text, false end -- Its script changed: leave it alone
    local cut = at + #after - 1
    return text:sub(1, cut) .. add .. text:sub(cut + 1), true
end
local function patch_notifications_helper(now)
    if not notify_helper or now - last_patch_check < 5 then return end
    last_patch_check = now
    local f = io.open(notify_helper, "r")
    if not f then return end
    local text = f:read("*a")
    f:close()
    local tools, avatars = false, false
    if host_tools_needed then
        text, tools = insert_once(text, HOST_TOOLS_MARK, "unset LD_LIBRARY_PATH LD_PRELOAD\n", HOST_TOOLS)
    end
    text, avatars = insert_once(text, AVATARS_MARK, AVATARS_AFTER, AVATARS)
    if not tools and not avatars then return end
    f = io.open(notify_helper, "w") -- In place, so it stays executable
    if not f then return end
    f:write(text)
    f:close()
    if tools then logger:info("Steam notifications: using the system's notify-send and gdbus") end
    if avatars then logger:info("Steam notifications: friends' avatars from Steam's public server") end
end

-- {"fast": whether the shell wants quick checks, "requests": [{"id", "body"}]} (body: the request
-- file's text, parsed by the frontend one at a time). Each file leaves the queue as it's read
function poll()
    local now = os.time()
    patch_notifications_helper(now)
    if not dir then return '{"fast":false,"requests":[]}' end
    if now ~= last_alive then
        last_alive = now
        if not write(dir .. "/alive", now .. " " .. loaded) then make_dirs() end -- The folder went: again
    end
    if now - last_sweep >= 60 then -- Replies the shell stopped waiting for
        last_sweep = now
        remove_all_in(dir .. "/replies", 60)
    end
    local out = {}
    for _, entry in ipairs(fs.list(dir .. "/requests") or {}) do
        local id = entry.is_file and entry.name:match("^([%w_-]+)%.json$")
        if id then
            local at = fs.last_write_time(entry.path)
            local f = io.open(entry.path, "r")
            local body = f and f:read("*a")
            if f then f:close() end
            os.remove(entry.path)
            if body and body ~= "" and at and now - at <= REQUEST_SECS then
                out[#out + 1] = '{"id":"' .. id .. '","body":' .. quote(body) .. "}"
            end
        end
    end
    local wanted = fs.last_write_time(dir .. "/wanted")
    local fast = wanted ~= nil and now - wanted <= WANTED_SECS
    return '{"fast":' .. tostring(fast) .. ',"requests":[' .. table.concat(out, ",") .. "]}"
end

-- A request's result, from the frontend
function reply(a_id, b_result)
    if not dir or type(a_id) ~= "string" or not a_id:match("^[%w_-]+$") then return false end
    return write(dir .. "/replies/" .. a_id .. ".json", tostring(b_result))
end

local function on_load()
    if make_dirs() then
        remove_all_in(dir .. "/requests") -- Left from before Steam started: not run now
        logger:info("Ninomae mailbox: " .. dir)
    else
        logger:error("No mailbox (HOME unset or ~/.cache not writable): the Ninomae launcher can't reach Steam")
    end
    millennium.ready()
end

local function on_unload()
    if dir then os.remove(dir .. "/alive") end
end

return {
    on_load = on_load,
    on_unload = on_unload,
    on_frontend_loaded = function() end,
}
