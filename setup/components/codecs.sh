# shellcheck shell=bash
# shellcheck disable=SC1010,SC2034,SC2154 # result done, and names the other setup files use
# Multimedia codecs (RPM Fusion)

# Fedora leaves patented codecs out. RPM Fusion's builds put them back:
#  - ffmpeg: H.264/HEVC decoding on the GPU too, so the Clips page's trim runs well over real time
#    (ffmpeg-free decodes H.264 in software only), and full codec support for video in general
#  - AMD: Mesa's VA-API driver with H.264/HEVC encoding, which gameplay clips record with (Fedora's has none)
#  - Intel: the full iHD driver (intel-media-driver; Fedora's libva-intel-media-driver is a cut-down build)
# NVIDIA's driver (RPM Fusion too) has its own encoder; installing it is left to you.
RPMFUSION_URL="https://mirrors.rpmfusion.org"
codec_swaps_pending() {
    rpm -q ffmpeg-free >/dev/null 2>&1 && return 0
    has_gpu 0x1002 && ! rpm -q mesa-va-drivers-freeworld >/dev/null 2>&1 && return 0
    has_gpu 0x8086 && ! rpm -q intel-media-driver >/dev/null 2>&1 && return 0
    return 1
}
codec_swaps() { # The swaps themselves; RPM Fusion must be enabled
    local failed=0
    if rpm -q ffmpeg-free >/dev/null 2>&1; then
        spin "ffmpeg: Fedora's → RPM Fusion's (full codecs)" sudo dnf swap -y ffmpeg-free ffmpeg --allowerasing || failed=1
    else ok "ffmpeg: full codecs (already)"; fi
    if has_gpu 0x1002; then
        if rpm -q mesa-va-drivers-freeworld >/dev/null 2>&1; then ok "AMD video encoding (already)"
        elif rpm -q mesa-va-drivers >/dev/null 2>&1; then
            spin "AMD video encoding: Mesa's → RPM Fusion's (H.264 for clips)" sudo dnf swap -y mesa-va-drivers mesa-va-drivers-freeworld || failed=1
        else spin "AMD video encoding (H.264 for clips)" sudo dnf install -y mesa-va-drivers-freeworld || failed=1; fi
    fi
    if has_gpu 0x8086; then
        if rpm -q intel-media-driver >/dev/null 2>&1; then ok "Intel video driver: full (already)"
        elif rpm -q libva-intel-media-driver >/dev/null 2>&1; then
            spin "Intel video driver: Fedora's → RPM Fusion's (full)" sudo dnf swap -y libva-intel-media-driver intel-media-driver --allowerasing || failed=1
        else spin "Intel video driver (full)" sudo dnf install -y intel-media-driver || failed=1; fi
    fi
    return $failed
}
comp_codecs() {
    step "Multimedia codecs"
    local failed=0 fedora; fedora=$(rpm -E %fedora)
    if rpmfusion_free && dnf repolist --enabled 2>/dev/null | grep -q '^rpmfusion-nonfree\b'; then
        ok "RPM Fusion (already enabled)"
    else
        spin "RPM Fusion repositories (free and nonfree)" sudo dnf install -y \
            "$RPMFUSION_URL/free/fedora/rpmfusion-free-release-$fedora.noarch.rpm" \
            "$RPMFUSION_URL/nonfree/fedora/rpmfusion-nonfree-release-$fedora.noarch.rpm" || failed=1
    fi
    if (( ! failed )) || rpmfusion_free; then codec_swaps || failed=1; fi
    if (( failed )); then result fail "Some steps failed, see the log"
    else result done "RPM Fusion · full ffmpeg · video drivers"; fi
}
update_codecs() { # --update: the swaps, where RPM Fusion is on (it isn't turned on here: that's ./install.sh --only codecs)
    step "Multimedia codecs"
    if ! rpmfusion_free; then
        has_gpu 0x1002 && warn "Gameplay clips can't record on AMD without RPM Fusion: ./install.sh --only codecs sets it up"
        result done "RPM Fusion not enabled, skipped"
        return 0
    fi
    if codec_swaps; then result done "Full codecs and video drivers"; else result fail "See the log"; fi
}

ready_codecs() { rpmfusion_free && dnf repolist --enabled 2>/dev/null | grep -q '^rpmfusion-nonfree\b' && ! codec_swaps_pending; }
