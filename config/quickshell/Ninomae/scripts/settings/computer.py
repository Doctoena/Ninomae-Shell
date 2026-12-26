#!/usr/bin/env python3
"""What this computer is, and the shell's version, as JSON for Settings → About. All of it is read from the system's
own files, on any card: no lspci or dmidecode, which a fresh install may not have."""
import glob
import json
import os
import re
import subprocess
import sys


def read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read().strip()
    except OSError:
        return ""


def run(*command):
    try:
        return subprocess.run(command, capture_output=True, text=True, timeout=4).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""


def processor():
    text = read("/proc/cpuinfo")
    found = re.search(r"^model name\s*:\s*(.+)$", text, re.M)
    name = re.sub(r"\((R|TM)\)", "", found[1] if found else "")
    name = re.sub(r"\s+(CPU\b.*|@.*|\d+-Core Processor.*|Processor\b.*|with Radeon.*|w/ Radeon.*)$", "", name)
    cores = {read(path) for path in glob.glob("/sys/devices/system/cpu/cpu[0-9]*/topology/core_cpus_list")} - {""}
    return {"name": re.sub(r"\s+", " ", name).strip(), "cores": len(cores)}


def amd_name(device, revision):
    """The card's name by its exact revision: one chip is sold as several cards."""
    for line in read("/usr/share/libdrm/amdgpu.ids").splitlines():
        parts = [part.strip() for part in line.split(",", 2)]
        if len(parts) == 3 and parts[0].lower() == device and parts[1].lower() == revision:
            return parts[2]
    return ""


def pci_name(vendor, device):
    inside = False
    for line in read("/usr/share/hwdata/pci.ids").splitlines():
        if line[:1] not in ("\t", "#", ""):
            inside = line.lower().startswith(vendor)
        elif inside and re.match(rf"\t{device}\s", line, re.I):
            name = line.split(None, 1)[1]
            marketing = re.search(r"\[(.+)\]", name)
            return marketing[1] if marketing else name if vendor != "1002" else "" # AMD's others are chip names (Raphael)
    return ""


def graphics():
    """Every card, the strongest first."""
    cards = []
    for card in glob.glob("/sys/class/drm/card[0-9]*"):
        if "-" in os.path.basename(card): # A plug on one
            continue
        at = os.path.realpath(card + "/device")
        vendor, device, revision = (read(f"{at}/{key}").removeprefix("0x").lower() for key in ("vendor", "device", "revision"))
        maker = {"1002": "AMD", "10de": "NVIDIA", "8086": "Intel"}.get(vendor)
        if not maker:
            continue
        slot, memory, name = os.path.basename(at), 0, ""
        if maker == "AMD":
            name = amd_name(device, revision)
            memory = int(read(f"{at}/mem_info_vram_total") or 0)
        elif maker == "NVIDIA":
            model = re.search(r"^Model:\s*(.+)$", read(f"/proc/driver/nvidia/gpus/{slot}/information"), re.M)
            name = model[1] if model else ""
            if read(f"{at}/power/runtime_status") == "active": # Asking would wake a laptop's sleeping one
                size = run("nvidia-smi", f"--id={slot}", "--query-gpu=memory.total", "--format=csv,noheader,nounits")
                memory = int(size) * 1024 * 1024 if size.isdigit() else 0
        name = name or pci_name(vendor, device) or "Graphics"
        if not name.startswith(maker):
            name = f"{maker} {name}"
        # Bus 0 is inside the processor. AMD's built-in ones sit elsewhere, with little memory of their own
        rank = (maker == "NVIDIA", not slot.startswith("0000:00:"), memory)
        cards.append((rank, {"name": name, "memory": round(memory / 2**30) if memory >= 2**31 else 0}))
    return [card for _, card in sorted(cards, key=lambda c: c[0], reverse=True)]


def memory():
    """What's fitted, not what the kernel has left of it: it and built-in graphics keep some back."""
    info = dict(re.findall(r"^(\w+):\s+(\d+)", read("/proc/meminfo"), re.M))
    total, free = int(info.get("MemTotal", 0)) / 2**20, int(info.get("MemAvailable", 0)) / 2**20
    step = 4 if total > 12 else 2 if total > 4 else 1
    return {"size": int(-(-total // step) * step), "used": round(total - free, 1), "part": (total - free) / total if total else 0}


def storage():
    disk = os.statvfs(os.path.expanduser("~"))
    total, free = disk.f_blocks * disk.f_frsize, disk.f_bavail * disk.f_frsize
    # In thousands, as disks are sold and as Files counts
    return {"size": round(total / 1e9), "free": round(free / 1e9), "part": 1 - free / total if total else 0}


def screens():
    try:
        found = json.loads(run("hyprctl", "monitors", "-j") or "[]")
    except ValueError:
        return []
    return [{"name": "" if m["name"].startswith("eDP") else m.get("model", "") or m["name"], "width": m["width"],
             "height": m["height"], "rate": round(m["refreshRate"])} for m in sorted(found, key=lambda m: not m.get("focused"))]


def computer():
    def fact(key):
        value = read(f"/sys/class/dmi/id/{key}")
        return "" if re.search(r"o\.e\.m|default string|system (product|version|manufacturer)|not (applicable|specified)|^(none|x\.x|\d+(\.\d+)*)$", value, re.I) else value
    maker = fact("sys_vendor")
    maker = next((short for long, short in (("Micro-Star", "MSI"), ("ASUSTeK", "ASUS"), ("LENOVO", "Lenovo"), ("Dell", "Dell"),
                 ("Acer", "Acer"), ("Gigabyte", "Gigabyte"), ("Hewlett", "HP")) if maker.lower().startswith(long.lower())), maker)
    # Some laptops call themselves a desktop here (Gigabyte's AORUS): one with a battery of its own is a laptop too
    laptop = read("/sys/class/dmi/id/chassis_type") in ("8", "9", "10", "14", "30", "31", "32") or any(
        read(f"{at}/type") == "Battery" and read(f"{at}/scope") != "Device" for at in glob.glob("/sys/class/power_supply/*"))
    product, board = fact("product_name"), re.sub(r"\s*\((MS-\w+)\)$", "", fact("board_name"))
    if maker == "Lenovo": # The name's in the version, the product is a part number
        product = fact("product_version") or product
    # A PC put together from parts goes by its board
    name = product if product and (laptop or not re.match(r"MS-\w+$", product)) else board or product
    if maker and laptop and maker.lower() not in name.lower():
        name = f"{maker} {name}"
    return {"name": name, "laptop": laptop, "host": read("/etc/hostname")}


def shell(folder):
    commit = run("git", "-C", folder, "log", "-1", "--format=%h|%cs").split("|")
    origin = run("git", "-C", folder, "remote", "get-url", "origin")
    origin = re.sub(r"^(?:ssh://)?git@([^:/]+)[:/]", r"https://\1/", origin).removesuffix(".git")
    return {"hash": commit[0], "date": commit[-1], "page": re.sub(r"//[^/@]*@", "//", origin) if origin.startswith("https://") else ""}


def version(command, pattern):
    found = re.search(pattern, run(*command))
    return found[1] if found else ""


booted = re.search(r"^btime (\d+)", read("/proc/stat"), re.M)
print(json.dumps({
    "processor": processor(), "graphics": graphics(), "memory": memory(), "storage": storage(), "screens": screens(), "computer": computer(),
    "kernel": os.uname().release, "booted": int(booted[1]) if booted else 0, "shell": shell(sys.argv[1]),
    "hyprland": version(["hyprctl", "version"], r"(?:Hyprland|Tag: v?)\s*v?(\d[\d.]*)"),
    "quickshell": version(["qs", "--version"], r"(\d+\.\d+[\d.]*)"), "matugen": version(["matugen", "--version"], r"(\d[\d.]*)"),
}))
