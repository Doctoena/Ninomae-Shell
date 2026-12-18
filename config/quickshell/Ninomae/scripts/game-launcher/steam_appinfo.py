"""Reader for Steam's app info cache (binary KeyValues), shared by the launcher scripts.

Two layouts: the old single file appcache/appinfo.vdf (versions 0x28 and 0x29), and since late 2026 (0x2A) 256
shards in appcache/appinfo/appinfo_00.vdf … appinfo_ff.vdf, each with its own key table (layout from
https://github.com/xPaw/SteamAppInfo). Steam converts the old file to shards and deletes it, so callers may pass
the old file's path either way: when it's gone, the shards next to it are read.
"""
import os
import struct

APPINFO = os.path.expanduser("~/.local/share/Steam/appcache/appinfo.vdf")
SHARD_HEADER = struct.Struct("<11I")  # magic, universe, shard, shards, apps, index size, keys, key table size, data size, 2 CRCs
KNOWN_VERSIONS = (0x28, 0x29, 0x2A)  # The magic's low byte: the single file's two (keys inline, keys in a table), the shards


def shard_dir(path=APPINFO):
    """The shards' folder when the old single file isn't there (or a folder was given), else None."""
    if os.path.isdir(path):
        return path
    if os.path.isfile(path):
        return None
    d = os.path.join(os.path.dirname(path), "appinfo")
    return d if os.path.isfile(os.path.join(d, "appinfo_00.vdf")) else None


def exists(path=APPINFO):
    return os.path.isfile(path) or shard_dir(path) is not None


def problem(path=APPINFO):
    """Why the app info can't be read (missing, or a format this reader doesn't know), or "" when it can."""
    folder = shard_dir(path)
    file = os.path.join(folder, "appinfo_00.vdf") if folder else path
    try:
        with open(file, "rb") as f:
            magic = struct.unpack("<I", f.read(4))[0]
    except (OSError, struct.error):
        return "Steam's app info is missing"
    if magic >> 8 != 0x075644 or magic & 0xFF not in KNOWN_VERSIONS:
        return f"Steam's app info is in a format the launcher doesn't know ({magic:#010x})"
    return ""


def shard_of(appid):
    """Which shard an app is in (Steam's: murmur3's finaliser, low byte)."""
    h = appid & 0xFFFFFFFF
    h ^= h >> 16
    h = (h * 0x85EBCA6B) & 0xFFFFFFFF
    h ^= h >> 13
    h = (h * 0xC2B2AE35) & 0xFFFFFFFF
    h ^= h >> 16
    return h & 0xFF


def read_shard(file):
    """One shard → (its bytes, its key table, [(appid, start, end) of each app's binary KeyValues])."""
    with open(file, "rb") as f:
        buf = f.read()
    magic, _, _, _, count, index_size, keys, key_size, _, _, _ = SHARD_HEADER.unpack_from(buf, 0)
    if magic != 0x0756442A:
        raise ValueError(f"unknown appinfo shard format {magic:#x}")
    table = SHARD_HEADER.size + index_size
    strings = buf[table:table + key_size].split(b"\0")[:keys]
    strings = [k.decode("utf-8", "replace") for k in strings]
    data = table + key_size
    entries, pos = [], SHARD_HEADER.size
    for _ in range(count):
        aid, offset, size, summary = struct.unpack_from("<4I", buf, pos)
        pos += 16 + summary
        # Each app's data: the KeyValues' SHA-1 (20 bytes), then the KeyValues
        entries.append((aid, data + offset + 20, data + offset + size))
    return buf, strings, entries


def shard_files(folder, only=None):
    """The shard files there, all of them or only those numbered in `only`."""
    names = sorted(f"appinfo_{i:02x}.vdf" for i in (only if only is not None else range(256)))
    return [os.path.join(folder, n) for n in names if os.path.isfile(os.path.join(folder, n))]

def read_kv(buf, pos, strings):
    """Binary KeyValues → dict. Keys are inline strings (0x28) or key-table indices (0x29, the shards)."""
    out = {}
    while True:
        t = buf[pos]; pos += 1
        if t == 0x08:
            return out, pos
        if strings is None:
            end = buf.index(b"\0", pos); key = buf[pos:end].decode("utf-8", "replace"); pos = end + 1
        else:
            key = strings[struct.unpack_from("<I", buf, pos)[0]]; pos += 4
        if t == 0x00:
            out[key], pos = read_kv(buf, pos, strings)
        elif t == 0x01:
            end = buf.index(b"\0", pos); out[key] = buf[pos:end].decode("utf-8", "replace"); pos = end + 1
        elif t in (0x02, 0x03, 0x04, 0x06):
            out[key] = struct.unpack_from("<i", buf, pos)[0]; pos += 4
        elif t in (0x07, 0x0A):
            out[key] = struct.unpack_from("<Q" if t == 0x07 else "<q", buf, pos)[0]; pos += 8
        else:
            raise ValueError(f"unknown KV type {t:#x}")

def apps(appids, path=APPINFO):
    """{appid: its "appinfo" dict} for the wanted appids; only those entries are parsed."""
    wanted, found = set(appids), {}
    if problem(path):  # Missing, or a format this doesn't know: nothing, not a guess
        return found
    folder = shard_dir(path)
    if folder is not None:
        for file in shard_files(folder, {shard_of(a) for a in wanted}):
            buf, strings, entries = read_shard(file)
            for aid, start, _ in entries:
                if aid in wanted:
                    try:
                        found[aid] = read_kv(buf, start, strings)[0].get("appinfo") or {}
                    except (ValueError, IndexError, struct.error):
                        pass
        return found
    with open(path, "rb") as f:
        buf = f.read()
    pos, strings = 8, None
    if struct.unpack_from("<I", buf, 0)[0] & 0xFF >= 0x29:
        table = struct.unpack_from("<Q", buf, 8)[0]; pos = 16
        strings, p = [], table + 4
        for _ in range(struct.unpack_from("<I", buf, table)[0]):
            end = buf.index(b"\0", p); strings.append(buf[p:end].decode("utf-8", "replace")); p = end + 1
    while pos + 8 <= len(buf) and wanted:
        aid, size = struct.unpack_from("<II", buf, pos)
        if aid == 0:
            break
        if aid in wanted:
            wanted.discard(aid)
            try:
                # infostate, last_updated, pics token, sha1, change number, binary sha1 → 60 bytes
                found[aid] = read_kv(buf, pos + 8 + 60, strings)[0].get("appinfo") or {}
            except (ValueError, IndexError, struct.error):
                pass
        pos += 8 + size
    return found


if __name__ == "__main__":
    # steam_appinfo.py --check [path]: prints why it can't be read, nothing when it can (detect_games.sh)
    import sys
    if sys.argv[1:2] == ["--check"]:
        print(problem(sys.argv[2] if len(sys.argv) > 2 else APPINFO))
