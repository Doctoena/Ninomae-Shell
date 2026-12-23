#!/usr/bin/env python3
"""Saves part of a clip as a new clip, for the launcher's Clips page and the screen recorder (the original is
never changed).

Usage: export_clip.py trim <clip> <start s> <end s>
       export_clip.py edit <clip> <spec json>
trim writes "<name> (trim).mp4" next to the clip (then "(trim 2)"…), at the clip's own bitrate: looks the
same and isn't bigger. edit (the recorder's editor) writes "<name> (edit).mp4" from a spec:
  {"parts": [[start s, end s], …] (the parts kept, in order), "crop": [x, y, w, h] in the video's pixels or null,
   "speed": 0.5–4, "sound": "keep" | "quieter" | "mute"}
Prints "progress <0-1>" as it goes, then "done <bytes> <path>" or "error <message>".

Keeps the clip's format: HEVC clips (what the recorder makes) stay HEVC, older H.264 ones stay H.264.
Encodes on the GPU: VA-API (Intel/AMD) first, then NVENC, then in software (libx265, libopenh264).
"""
import json
import os
import re
import subprocess
import sys


def say(*parts):
    print(*parts, flush=True)


def probe(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=codec_type,codec_name,bit_rate,width,height:format=duration",
                          "-of", "json", path], capture_output=True, text=True).stdout
    j = json.loads(out or "{}")
    streams = j.get("streams", [])
    video = next((s for s in streams if s.get("codec_type") == "video"), {})
    return {
        "duration": float(j.get("format", {}).get("duration") or 0),
        "bitrate": int(video.get("bit_rate") or 0),
        "codec": "hevc" if video.get("codec_name") == "hevc" else "h264",
        "width": int(video.get("width") or 0),
        "height": int(video.get("height") or 0),
        "audio": any(s.get("codec_type") == "audio" for s in streams),
    }


def vaapi_device():
    """The render node of an Intel or AMD GPU, if there is one"""
    for name in sorted(os.listdir("/sys/class/drm")):
        if name.startswith("renderD"):
            try:
                driver = os.path.basename(os.readlink(f"/sys/class/drm/{name}/device/driver"))
            except OSError:
                continue
            if driver in ("i915", "xe", "amdgpu", "radeon"):
                return f"/dev/dri/{name}"
    return None


def video_encoders():
    out = subprocess.run(["ffmpeg", "-hide_banner", "-encoders"], capture_output=True, text=True).stdout
    return set(re.findall(r"^\s*V\S*\s+(\S+)", out, re.M))


def unique(path):
    """path, or "… (trim 2).mp4" and on when it's taken"""
    stem, ext = os.path.splitext(path)
    n, candidate = 1, path
    while os.path.exists(candidate):
        n += 1
        candidate = f"{stem[:-1]} {n}){ext}"
    return candidate


def trim(src, dst, start, end, video_kbps, audio, codec):
    encode(src, dst, ["-ss", f"{start:.3f}", "-to", f"{end:.3f}", "-i", src],  # Before -i: frame-accurate when re-encoding
           None, end - start, video_kbps, audio, codec)


def atempo(speed):
    """atempo steps for a speed: one takes 0.5–2, so 4× is two of 2×"""
    steps = []
    while speed > 2:
        steps.append("atempo=2")
        speed /= 2
    while speed < 0.5:
        steps.append("atempo=0.5")
        speed /= 0.5
    return steps + [f"atempo={speed:.4f}"]


def edit(src, dst, spec, info, video_kbps):
    parts = [(max(0.0, float(a)), min(float(b), info["duration"] or float(b))) for a, b in spec.get("parts", [])]
    parts = [(a, b) for a, b in parts if b - a >= 0.1]
    if not parts or sum(b - a for a, b in parts) < 0.5:
        raise RuntimeError("The part to keep is too short")
    speed = min(4.0, max(0.5, float(spec.get("speed") or 1)))
    sound = spec.get("sound", "keep")
    audio = info["audio"] and sound != "mute"
    n = len(parts)
    # The parts kept, end to end, then the crop and the speed on the whole
    graph = [f"[0:v]split={n}" + "".join(f"[s{i}]" for i in range(n)) if n > 1 else "[0:v]null[s0]"]
    if audio:
        graph.append(f"[0:a]asplit={n}" + "".join(f"[t{i}]" for i in range(n)) if n > 1 else "[0:a]anull[t0]")
    for i, (a, b) in enumerate(parts):
        graph.append(f"[s{i}]trim=start={a:.3f}:end={b:.3f},setpts=PTS-STARTPTS[v{i}]")
        if audio:
            graph.append(f"[t{i}]atrim=start={a:.3f}:end={b:.3f},asetpts=PTS-STARTPTS[a{i}]")
    joined = "".join(f"[v{i}]" + (f"[a{i}]" if audio else "") for i in range(n))
    graph.append(f"{joined}concat=n={n}:v=1:a={1 if audio else 0}[vc]" + ("[ac]" if audio else ""))
    video = []
    crop = spec.get("crop")
    area = 1.0
    if crop:
        x, y, w, h = (int(v) // 2 * 2 for v in crop)  # Even: the encoders want it
        if w >= 64 and h >= 64:
            video.append(f"crop={w}:{h}:{x}:{y}")
            if info.get("width") and info.get("height"):
                area = w * h / (info["width"] * info["height"])
    if speed != 1:
        video.append(f"setpts=PTS/{speed:.4f}")
    graph.append(f"[vc]{','.join(video) or 'null'}[vo]")
    if audio:
        sound_chain = atempo(speed) if speed != 1 else []
        if sound == "quieter":
            sound_chain.append("volume=0.4")
        graph.append(f"[ac]{','.join(sound_chain) or 'anull'}[ao]")
    length = sum(b - a for a, b in parts) / speed
    # Fewer pixels, fewer bits; faster, the same bits a second carry more change
    kbps = max(1500, int(video_kbps * max(0.35, area) * min(1.6, max(1.0, speed ** 0.5))))
    encode(src, dst, ["-i", src], (";".join(graph), audio), length, kbps, audio, info["codec"])


def encode(src, dst, inputs, graph, length, video_kbps, audio, codec):
    """ffmpeg from inputs to dst, on the GPU where it can. graph: (filter graph ending in [vo] and, with audio,
    [ao], audio) or None for the plain stream"""
    have = video_encoders()
    dev = vaapi_device() if f"{codec}_vaapi" in have else None
    cmd = ["ffmpeg", "-v", "error", "-y", "-nostats", "-progress", "pipe:1"]
    if dev:
        cmd += ["-vaapi_device", dev]
    cmd += inputs
    if graph:
        text, with_audio = graph
        if dev:
            text = text.replace("[vo]", "[vs];[vs]format=nv12,hwupload[vo]", 1) if text.count("[vo]") == 1 else text
        cmd += ["-filter_complex", text, "-map", "[vo]"] + (["-map", "[ao]"] if with_audio else [])
    if dev:
        if not graph:
            cmd += ["-vf", "format=nv12,hwupload"]
        cmd += ["-c:v", f"{codec}_vaapi", "-rc_mode", "VBR"]
    elif f"{codec}_nvenc" in have:
        cmd += ["-c:v", f"{codec}_nvenc", "-rc", "vbr"]
    else:
        cmd += ["-c:v", "libx265" if codec == "hevc" else "libopenh264"]
    if codec == "hevc":
        cmd += ["-tag:v", "hvc1"]  # The HEVC tag browsers and phones expect in an MP4
    cmd += ["-b:v", f"{video_kbps}k", "-maxrate", f"{int(video_kbps * 1.5)}k", "-bufsize", f"{video_kbps * 2}k"]
    cmd += ["-c:a", "aac", "-b:a", "192k"] if audio else ["-an"]
    # Made under a hidden name and renamed when done: the Clips page (list_clips.py) only lists finished ones
    part = os.path.join(os.path.dirname(dst), f".{os.path.basename(dst)}.part")
    cmd += ["-movflags", "+faststart", "-f", "mp4", part]  # faststart: plays while still downloading (Discord's embed)
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    for line in p.stdout:
        if line.startswith("out_time_us=") and length > 0:
            try:
                say("progress", f"{min(1.0, int(line.split('=')[1]) / 1e6 / length):.3f}")
            except ValueError:
                pass
    err = p.stderr.read().strip()
    if p.wait() != 0:
        try:
            os.remove(part)
        except OSError:
            pass
        raise RuntimeError(err.splitlines()[-1] if err else "ffmpeg failed")
    os.replace(part, dst)


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "edit":
        src = sys.argv[2]
        info = probe(src)
        stem = os.path.splitext(os.path.basename(src))[0]
        dst = unique(os.path.join(os.path.dirname(src), f"{stem} (edit).mp4"))
        edit(src, dst, json.loads(sys.argv[3]), info, max(2000, (info["bitrate"] or 12_000_000) // 1000))
        say("done", os.path.getsize(dst), dst)
        return
    if len(sys.argv) < 5 or sys.argv[1] != "trim":
        raise RuntimeError("usage: export_clip.py trim <clip> <start s> <end s> | edit <clip> <spec json>")
    src = sys.argv[2]
    info = probe(src)
    start = max(0.0, float(sys.argv[3]))
    end = min(float(sys.argv[4]), info["duration"]) if info["duration"] > 0 else float(sys.argv[4])
    if end - start < 0.5:
        raise RuntimeError("The part to keep is too short")
    stem = os.path.splitext(os.path.basename(src))[0]
    dst = unique(os.path.join(os.path.dirname(src), f"{stem} (trim).mp4"))
    kbps = max(2000, (info["bitrate"] or 12_000_000) // 1000)
    trim(src, dst, start, end, kbps, info["audio"], info["codec"])
    say("done", os.path.getsize(dst), dst)


if __name__ == "__main__":
    try:
        main()
    except Exception as e:  # The page shows it
        say("error", str(e).replace("\n", " "))
        sys.exit(1)
