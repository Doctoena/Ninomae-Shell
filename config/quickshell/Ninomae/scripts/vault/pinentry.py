#!/usr/bin/env python3
"""rbw's pinentry: the running shell asks for the master password (or a 2FA code) in its own password drawer, the
same one sudo and polkit use (PolkitService's "password" IPC), and answers through a pipe only you can open. The
answer goes to rbw and is kept nowhere. With no shell to ask it hands over to the system's pinentry.

Speaks the part of pinentry's protocol rbw uses: SET* lines, GETPIN, BYE (anything else is just acknowledged).
"""
import json
import os
import select
import shutil
import subprocess
import sys
import tempfile
from urllib.parse import unquote

QS = ["qs", "-c", "Ninomae", "ipc"]
CANCELLED = "ERR 83886179 Operation cancelled <Pinentry>"


def shell_running():
    try:
        return subprocess.run([*QS, "show"], capture_output=True, timeout=5, check=False).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def server():
    """The vault's server, for the line under the request"""
    try:
        shown = subprocess.run(["rbw", "config", "show"], capture_output=True, text=True, timeout=5, check=False)
        conf = json.loads(shown.stdout)
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return ""
    return (conf.get("base_url") or "bitwarden.com").split("://")[-1].rstrip("/")


def ask(message, detail, prompt):
    """The answer, or None when cancelled (or nothing answered)"""
    folder = tempfile.mkdtemp(prefix="ninomae-askpass.", dir=os.environ.get("XDG_RUNTIME_DIR"))
    pipe = os.path.join(folder, "answer")
    try:
        os.mkfifo(pipe, 0o600)
        fd = os.open(pipe, os.O_RDWR | os.O_NONBLOCK)  # Read-write: stays open between the shell's writes
        token = folder.rsplit(".", 1)[1]
        unanswered, data = 0, b""
        while unanswered < 5:
            # Said again every few seconds: the shell may have reloaded since, which takes the prompt away
            sent = subprocess.run([*QS, "call", "password", "askFrom", token, "bitwarden", message, detail, prompt],
                                  capture_output=True, check=False).returncode == 0
            unanswered = 0 if sent else unanswered + 1
            if select.select([fd], [], [], 3)[0]:
                data += os.read(fd, 65536)
                if b"\n" in data:
                    answer = data.split(b"\n", 1)[0].decode()
                    return answer[1:] if answer.startswith("=") else None
        return None
    finally:
        shutil.rmtree(folder, ignore_errors=True)


def main():
    if not shell_running():
        os.execvp("pinentry", ["pinentry", *sys.argv[1:]])
    out = sys.stdout
    say = lambda line: (out.write(line + "\n"), out.flush())
    say("OK Pleased to meet you")
    fields = {}
    for line in sys.stdin:
        command, _, arg = line.rstrip("\n").partition(" ")
        command = command.upper()
        if command.startswith("SET"):
            fields[command[3:]] = unquote(arg)
            say("OK")
        elif command == "GETPIN":
            desc = fields.get("DESC", "")
            if fields.get("PROMPT", "") == "Master Password":  # rbw's own words for it are about a database
                message = "Unlock your Bitwarden vault"
            else:
                message = desc or fields.get("PROMPT", "") or "Bitwarden needs your password"
            pin = ask(message, server(), fields.get("PROMPT", ""))
            if pin is None:
                say(CANCELLED)
            else:
                if pin:
                    say("D " + pin.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A"))
                say("OK")
        elif command == "GETINFO" and arg == "pid":
            say(f"D {os.getpid()}")
            say("OK")
        elif command == "BYE":
            say("OK closing connection")
            return
        else:
            say("OK")


if __name__ == "__main__":
    main()
