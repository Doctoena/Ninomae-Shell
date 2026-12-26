-- Shared variables used across the config files.
-- (Replaces `$qsConfig = Ninomae` from the old hyprland.conf)

-- The pointer's size, from Settings → Input (24 until it's changed there)
local function pointerSize()
    local file = io.open(os.getenv("HOME") .. "/.config/ninomae-shell/config.json")
    if not file then return "24" end
    local text = file:read("a")
    file:close()
    return text:match('"pointer"%s*:%s*{[^}]-"size"%s*:%s*(%d+)') or "24"
end

return {
    qsConfig = "Ninomae",
    pointerSize = pointerSize(),
}
