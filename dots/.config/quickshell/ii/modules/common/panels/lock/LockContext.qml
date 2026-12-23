import qs
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam

Scope {
    id: root

    enum ActionEnum { Unlock, Poweroff, Reboot }

    signal shouldReFocus()
    signal unlocked(targetAction: var)
    signal failed()

    // These properties are in the context and not individual lock surfaces
    // so all surfaces can share the same state.
    property string currentText: ""
    property bool unlockInProgress: false
    property bool showFailure: false
    property bool fingerprintsConfigured: false
    property bool fingerScanFailed: false
    readonly property bool fingerActive: fingerPam.active
    property bool faceConfigured: false
    property bool faceVerified: false
    property bool faceScanFailed: false
    property bool faceScanError: false
    property string faceStatusKind: "" // "", "timeout", "dark", "unrecognized", "camera_error"
    property string _lastFacePamMessage: ""
    readonly property bool faceActive: facePam.active
    readonly property bool requireFaceConfirm: Config.options?.lock?.security?.confirmFaceUnlock ?? true
    property var targetAction: LockContext.ActionEnum.Unlock
    property bool alsoInhibitIdle: false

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
        root.fingerScanFailed = false;
        root.faceVerified = false;
        root.faceScanFailed = false;
        root.faceScanError = false;
        root.faceStatusKind = "";
        root._lastFacePamMessage = "";
        faceVerifyExpireTimer.stop();
        faceErrorResetTimer.stop();
        stopFingerPam();
        stopFacePam();
    }

    Timer {
        id: passwordClearTimer
        interval: 10000
        onTriggered: {
            if (root.faceVerified && root.currentText.length === 0) {
                return;
            }
            root.reset();
            // Restart biometric scanning after idle reset so it doesn't
            // go dead for the rest of the lock session.
            if (GlobalStates.screenLocked) {
                root.tryFingerUnlock();
                root.tryFaceUnlock();
            }
        }
    }

    Timer {
        id: fingerFailResetTimer
        interval: 2500
        onTriggered: {
            root.fingerScanFailed = false;
            // Retry after cooldown (covers both Failed and Error cases)
            if (GlobalStates.screenLocked) {
                root.tryFingerUnlock();
            }
        }
    }

    Timer {
        id: faceFailResetTimer
        interval: 3500
        onTriggered: {
            root.faceScanFailed = false;
            root.faceStatusKind = "";
            if (GlobalStates.screenLocked && !root.faceVerified && root.currentText.length === 0) {
                root.tryFaceUnlock();
            }
        }
    }

    Timer {
        id: faceErrorResetTimer
        interval: 8000
        onTriggered: {
            root.faceScanError = false;
            root.faceStatusKind = "";
            if (GlobalStates.screenLocked && !root.faceVerified && root.currentText.length === 0) {
                root.tryFaceUnlock();
            }
        }
    }

    Timer {
        id: faceVerifyExpireTimer
        interval: 30000
        onTriggered: {
            if (!root.faceVerified) return;
            root.faceVerified = false;
            root.faceStatusKind = "";
            if (GlobalStates.screenLocked && root.currentText.length === 0) {
                root.tryFaceUnlock();
            }
        }
    }

    onCurrentTextChanged: {
        if (currentText.length > 0) {
            showFailure = false;
            fingerScanFailed = false;
            faceScanFailed = false;
            faceScanError = false;
            faceStatusKind = "";
            GlobalStates.screenUnlockFailed = false;
            // Pause biometrics while typing so they don't race each other
            stopFingerPam();
            stopFacePam();
        } else {
            // Text was cleared — resume biometric scanning (unless already face-verified)
            tryFingerUnlock();
            if (!root.faceVerified) {
                tryFaceUnlock();
            }
        }
        GlobalStates.screenLockContainsCharacters = currentText.length > 0;
        passwordClearTimer.restart();
    }

    function tryUnlock(alsoInhibitIdle = false) {
        root.alsoInhibitIdle = alsoInhibitIdle;
        if (root.faceVerified && root.currentText.length === 0) {
            faceVerifyExpireTimer.stop();
            root.unlocked(root.targetAction);
            return;
        }
        root.unlockInProgress = true;
        pam.start();
    }

    function tryFingerUnlock() {
        if (!root.fingerprintsConfigured && !fingerprintCheckProc.running) {
            fingerprintCheckProc.running = true;
        }
        if (root.fingerprintsConfigured && !fingerPam.active) {
            fingerPam.start();
        }
    }

    function stopFingerPam() {
        if (fingerPam.active) {
            fingerPam.abort();
        }
    }

    function tryFaceUnlock() {
        if (root.faceVerified) return;
        if (!faceCheckProc.running) {
            faceCheckProc.running = true;
        }
        if (root.faceConfigured && !facePam.active && root.currentText.length === 0) {
            root._lastFacePamMessage = "";
            facePam.start();
        }
    }

    function retryFaceUnlock() {
        if (root.faceVerified || root.currentText.length > 0) return;
        faceFailResetTimer.stop();
        faceErrorResetTimer.stop();
        root.faceScanFailed = false;
        root.faceScanError = false;
        root.faceStatusKind = "";
        stopFacePam();
        tryFaceUnlock();
    }

    function stopFacePam() {
        faceFailResetTimer.stop();
        faceErrorResetTimer.stop();
        if (facePam.active) {
            facePam.abort();
        }
    }

    Process {
        id: faceCheckProc
        running: true
        command: ["bash", "-c", "grep -qE '^device_path[[:space:]]*=[[:space:]]*/' /etc/howdy/config.ini && ! grep -qE '^disabled[[:space:]]*=[[:space:]]*true' /etc/howdy/config.ini && [ -s \"/etc/howdy/models/$(whoami).dat\" ]"]
        onExited: (exitCode, exitStatus) => {
            root.faceConfigured = (exitCode === 0);
            if (root.faceConfigured && !root.faceVerified && GlobalStates.screenLocked && !facePam.active && root.currentText.length === 0) {
                root._lastFacePamMessage = "";
                facePam.start();
            }
        }
    }

    Process {
        id: fingerprintCheckProc
        running: true
        command: ["bash", "-c", "fprintd-list $(whoami)"]
        stdout: StdioCollector {
            id: fingerprintOutputCollector
            onStreamFinished: {
                root.fingerprintsConfigured = fingerprintOutputCollector.text.includes("Fingerprints for user");
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                // console.warn("[LockContext] fprintd-list command exited with error:", exitCode, exitStatus);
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
                stopFacePam();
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
                stopFacePam();
            } else if (result == PamResult.Failed) {
                root.fingerScanFailed = true;
                fingerFailResetTimer.restart();
                tryFingerUnlock();
            } else if (result == PamResult.Error) {
                // Wait before retrying on error to avoid an instant crash loop
                fingerFailResetTimer.restart();
            }
        }
    }

    PamContext {
        id: facePam

        configDirectory: "pam"
        config: "howdy.conf"

        onPamMessage: {
            const msg = (this.message ?? "").trim();
            if (msg.length > 0) {
                root._lastFacePamMessage = msg;
            }
        }

        onCompleted: result => {
            if (result == PamResult.Success) {
                stopFingerPam();
                stopFacePam();
                root.faceScanFailed = false;
                root.faceScanError = false;
                if (root.requireFaceConfirm) {
                    root.faceVerified = true;
                    root.faceStatusKind = "verified";
                    faceVerifyExpireTimer.restart();
                    root.shouldReFocus();
                } else {
                    root.unlocked(root.targetAction);
                }
            } else if (result == PamResult.Failed) {
                const lower = root._lastFacePamMessage.toLowerCase();
                if (lower.includes("timeout")) {
                    root.faceStatusKind = "timeout";
                } else if (lower.includes("dark")) {
                    root.faceStatusKind = "dark";
                } else {
                    root.faceStatusKind = "unrecognized";
                }
                root.faceScanError = false;
                root.faceScanFailed = true;
                faceFailResetTimer.restart();
            } else if (result == PamResult.Error) {
                root.faceScanFailed = false;
                root.faceScanError = true;
                root.faceStatusKind = "camera_error";
                // Longer cooldown on camera error to avoid thrashing the webcam
                faceErrorResetTimer.restart();
            }
        }
    }

    onFingerprintsConfiguredChanged: {
        if (fingerprintsConfigured && GlobalStates.screenLocked && !fingerPam.active) {
            fingerPam.start();
        }
    }
}
