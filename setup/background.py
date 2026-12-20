#!/usr/bin/env python3
"""Updates without a terminal window, for Settings → About: runs install.sh --update with its progress in a file
(setup/progress.sh). It gets a terminal of its own that nobody sees, as sudo remembers the password per terminal:
with none, every step would ask again."""
import os
import pty
import sys

env = {k: v for k, v in os.environ.items() if k not in ("NINOMAE_SETTINGS_APP", "NINOMAE_PULLED", "NINOMAE_LOG")}
env.update(NINOMAE_PROGRESS="1", NO_COLOR="1", TERM="dumb")
installer = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "install.sh")
pid, terminal = pty.fork()
if pid == 0:
    os.execvpe("bash", ["bash", installer, "--update", "-y"], env)
try:
    while os.read(terminal, 4096):  # Read and dropped: it's all in the log
        pass
except OSError:  # The end of it, on Linux
    pass
sys.exit(os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1]))
