import qs
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
Scope {
    id: root
    enum ActionEnum { Unlock, Poweroff, Reboot }
    signal shouldReFocus()
    signal unlocked(targetAction: var)
    // These properties are in the context and not individual lock surfaces
    // so all surfaces can share the same state.
    property string currentText: ""
    property bool unlockInProgress: false
    property bool showFailure: false
    property bool fingerprintsConfigured: false
    property var targetAction: LockContext.ActionEnum.Unlock
    // Unlocked, and still covering the screen while the frame slides away (Lock.qml)
    property bool leaving: false
    readonly property int leaveTime: 260
    function resetTargetAction() {
        root.targetAction = LockContext.ActionEnum.Unlock;
    }
    function clearText() {
        root.currentText = "";
    }
    function resetClearTimer() {
        passwordClearTimer.restart();
    }
    function reset() {
        root.resetTargetAction();
        root.clearText();
        root.unlockInProgress = false;
        root.leaving = false;
    }
    Timer {
        id: passwordClearTimer
        interval: 10000
        onTriggered: {
            if (!root.leaving) root.reset();
        }
    }
    onCurrentTextChanged: {
        if (currentText.length > 0) {
            showFailure = false;
            GlobalStates.screenUnlockFailed = false;
        }
        GlobalStates.screenLockContainsCharacters = currentText.length > 0;
        passwordClearTimer.restart();
    }
    function tryUnlock() {
        if (root.leaving) return;
        root.unlockInProgress = true;
        pam.start();
    }
    function tryFingerUnlock() {
        if (root.fingerprintsConfigured) {
            fingerPam.start();
        }
    }
    function stopFingerPam() {
        fingerPam.abort();
    }
    Process {
        running: true
        command: ["sh", "-c", 'command -v fprintd-list >/dev/null || exit 127; exec fprintd-list "$1"', "fprint-check", Quickshell.env("USER")]
        stdout: StdioCollector {
            id: fingerprintOutputCollector
            onStreamFinished: {
                root.fingerprintsConfigured = fingerprintOutputCollector.text.includes("Fingerprints for user");
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 && exitCode !== 127) {
                console.warn("fprintd-list command exited with error:", exitCode, exitStatus);
                root.fingerprintsConfigured = false;
            } else if (exitCode === 127) {
                root.fingerprintsConfigured = false;
            }
        }
    }
    PamContext {
        id: pam
        // pam_unix will ask for a response for the password prompt
        onPamMessage: {
            if (this.responseRequired) {
                this.respond(root.currentText);
            }
        }
        // pam_unix won't send any important messages so all we need is the completion status.
        onCompleted: result => {
            if (result == PamResult.Success) {
                root.unlocked(root.targetAction);
                stopFingerPam();
            } else {
                root.clearText();
                root.unlockInProgress = false;
                GlobalStates.screenUnlockFailed = true;
                root.showFailure = true;
            }
        }
    }
    PamContext {
        id: fingerPam
        configDirectory: "pam"
        config: "fprintd.conf"
        onCompleted: result => {
            if (result == PamResult.Success) {
                root.unlocked(root.targetAction);
                stopFingerPam();
            } else if (result == PamResult.Error) { // if timeout or etc..
                tryFingerUnlock()
            }
        }
    }
}
