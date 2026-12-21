pragma Singleton

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Your Bitwarden vault for the search's Vault segment (and All, Settings → Search), through rbw
 * (scripts/vault/vault.py). Asked when the search wants it (at most every 30 s while unlocked), never otherwise. Only
 * names, usernames, sites and whether a login has a 2FA code come in: a password is read when it's copied, straight
 * to the clipboard (marked sensitive, so clipboard history leaves it out) and cleared from it after
 * search.vault.clearAfter seconds.
 */
Singleton {
    id: root
    // "" (not asked yet), "missing" (no rbw), "setup" (no account set, or never logged in), "locked", "unlocked"
    property string vaultState: ""
    property var entries: [] // [{ id, name, user, folder, uri, totp, lowName, hay }]: the last two lowercased for the search
    property string email: ""
    property string server: "" // Its host: "bitwarden.com" or yours
    property int lockTimeout: 3600 // Seconds rbw keeps it unlocked
    property bool loading: lister.running
    property bool unlocking: unlocker.running
    property string working: worker.running ? worker.command[3] : "" // "lock", "sync" or "lock-after", while it runs
    property string message: "" // What the last copy said went wrong
    property double askedAt: 0
    readonly property string script: Quickshell.shellPath("scripts/vault/vault.py")

    function refresh(force) {
        if (lister.running || (!force && Date.now() - askedAt < 30000 && vaultState === "unlocked")) return;
        askedAt = Date.now();
        lister.running = true;
    }
    function copy(id, field) {
        message = "";
        copier.command = ["python3", "-I", script, "copy", id, field, String(Config.options.search.vault.clearAfter)];
        copier.running = true;
    }
    function unlock() {
        if (!unlocker.running) unlocker.running = true;
    }
    function run(args) { // Lock, sync or the lock timer, then asked again
        if (worker.running) return;
        worker.command = ["python3", "-I", script, ...args];
        worker.running = true;
    }
    function lock() { run(["lock"]); }
    function sync() { run(["sync"]); }
    function lockAfter(seconds) { lockTimeout = seconds; run(["lock-after", String(seconds)]); }
    function setUp() { // In a terminal: installs rbw, asks for the account, logs in (Change account too)
        Quickshell.execDetached(["bash", "-c", `${Config.options.apps.terminal} bash "$1"`, "vault-setup",
            Quickshell.shellPath("scripts/vault/setup.sh")]);
    }

    Process {
        id: lister
        command: ["python3", "-I", root.script, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const out = JSON.parse(text);
                    root.vaultState = out.state;
                    root.entries = out.entries.map(e => Object.assign(e, { lowName: e.name.toLowerCase(),
                        hay: [e.name, e.user, e.uri, e.folder].join("\n").toLowerCase() }));
                    root.email = out.email ?? "";
                    root.server = out.server ?? "";
                    root.lockTimeout = out.lockTimeout ?? 3600;
                } catch (e) {}
            }
        }
    }
    Process {
        id: copier
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.message = JSON.parse(text).error ?? ""; } catch (e) {}
                if (root.message !== "") Quickshell.execDetached(["notify-send", "-a", "Bitwarden", "-i", "dialog-password", root.message]);
            }
        }
    }
    Process {
        id: unlocker
        command: ["python3", "-I", root.script, "unlock"]
        stdout: StdioCollector { id: unlockOut }
        onExited: (exitCode, exitStatus) => {
            const why = unlockOut.text.trim();
            if (exitCode !== 0 && why && !/cancel/i.test(why))
                Quickshell.execDetached(["notify-send", "-a", "Bitwarden", Translation.tr("Couldn't unlock your vault"), why]);
            root.refresh(true);
        }
    }
    Process {
        id: worker
        onExited: (exitCode, exitStatus) => root.refresh(true)
    }
}
