pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root

    readonly property string helperPath: "/usr/local/bin/howdy-manager"
    readonly property string notifyHelperPath: "/usr/local/bin/howdy-island-notify.sh"

    property bool installed: false
    property bool helperInstalled: false
    property bool notifyInstalled: false
    property bool sudoPamEnabled: false
    property bool enabled: false
    property string devicePath: ""
    property real certainty: 3.5
    property int timeoutSec: 4
    property int darkThreshold: 60
    property var models: []
    property var cameras: []

    property bool loading: false
    property bool busy: false
    property bool enrolling: false
    property bool multiAngleEnrolling: false
    property string enrollStep: "" // "", "center", "left", "right"
    property var capturedSteps: []
    property int pendingLabelModelId: -1
    property string pendingLabelCurrent: ""
    property bool _promptLabelAfterRefresh: false
    property string _lastMultiErr: ""
    property int _multiDoneId: -1
    property string _actionOutBuf: ""
    property string lastStatus: ""
    property string lastError: ""

    function notifyIsland(state) {
        Quickshell.execDetached(["qs", "-c", "ii", "ipc", "call", "dynamicIsland", "faceId", state]);
    }

    Connections {
        target: PolkitService
        function onActiveChanged() {
            if (root.enrolling && !PolkitService.active) {
                root.notifyIsland("scanning");
            }
        }
    }

    readonly property string statusScript: `
import configparser, datetime, glob, json, os, shutil, pwd

user = pwd.getpwuid(os.getuid()).pw_name
cfg_path = "/etc/howdy/config.ini"
pam_sudo = "/etc/pam.d/sudo"
model_path = f"/etc/howdy/models/{user}.dat"

installed = bool(shutil.which("howdy")) and os.path.isfile("/usr/lib/security/pam_howdy.so")
helper_installed = os.access("/usr/local/bin/howdy-manager", os.X_OK)
notify_installed = os.access("/usr/local/bin/howdy-island-notify.sh", os.X_OK)

sudo_pam = False
try:
    with open(pam_sudo, "r", encoding="utf-8", errors="ignore") as f:
        sudo_pam = "pam_howdy.so" in f.read()
except OSError:
    pass

device_path = ""
disabled = False
certainty = 3.5
timeout_sec = 4
dark_threshold = 60
if os.path.isfile(cfg_path):
    p = configparser.ConfigParser(interpolation=None, strict=False)
    try:
        p.read(cfg_path, encoding="utf-8")
        if p.has_section("core"):
            disabled = p.get("core", "disabled", fallback="false").strip().lower() == "true"
        if p.has_section("video"):
            dp = p.get("video", "device_path", fallback="none").strip()
            device_path = "" if dp == "none" else dp
            try: certainty = float(p.get("video", "certainty", fallback="3.5").strip())
            except ValueError: pass
            try: timeout_sec = int(float(p.get("video", "timeout", fallback="4").strip()))
            except ValueError: pass
            try: dark_threshold = int(float(p.get("video", "dark_threshold", fallback="60").strip()))
            except ValueError: pass
    except Exception:
        pass

models = []
if os.path.isfile(model_path):
    try:
        with open(model_path, "r", encoding="utf-8") as f:
            raw = json.load(f)
        if isinstance(raw, list):
            for entry in raw:
                ts = int(entry.get("time", 0) or 0)
                dt = datetime.datetime.fromtimestamp(ts).strftime("%Y-%m-%d %H:%M") if ts > 0 else ""
                models.append({
                    "id": int(entry.get("id", 0)),
                    "label": str(entry.get("label", "")),
                    "time": ts,
                    "dateText": dt,
                    "angleCount": len(entry.get("data", [])) if isinstance(entry.get("data"), list) else 1
                })
    except Exception:
        pass

cameras = []
for vdir in sorted(glob.glob("/sys/class/video4linux/video*")):
    base = os.path.basename(vdir)
    dev = f"/dev/{base}"
    idx = ""
    name = base
    try:
        with open(os.path.join(vdir, "index"), "r", encoding="utf-8") as f:
            idx = f.read().strip()
    except OSError:
        pass
    try:
        with open(os.path.join(vdir, "name"), "r", encoding="utf-8") as f:
            name = f.read().strip() or base
    except OSError:
        pass
    if idx == "0" or idx == "":
        cameras.append({"value": dev, "displayName": f"{name} ({dev})"})

if device_path and not any(c["value"] == device_path for c in cameras):
    cameras.insert(0, {"value": device_path, "displayName": device_path})

print(json.dumps({
    "installed": installed,
    "helperInstalled": helper_installed,
    "notifyInstalled": notify_installed,
    "sudoPamEnabled": sudo_pam,
    "enabled": installed and not disabled,
    "devicePath": device_path,
    "certainty": certainty,
    "timeoutSec": timeout_sec,
    "darkThreshold": dark_threshold,
    "models": models,
    "cameras": cameras
}))
`

    function refresh() {
        if (refreshProc.running) return;
        root.loading = true;
        refreshProc.running = true;
    }

    function runAction(args, statusHint, isEnroll, isMulti) {
        if (actionProc.running) return;
        if (!root.helperInstalled) {
            root.lastError = "Helper /usr/local/bin/howdy-manager is not installed yet.";
            return;
        }
        root.busy = true;
        root.enrolling = Boolean(isEnroll);
        root.multiAngleEnrolling = Boolean(isMulti);
        root.enrollStep = "";
        root.capturedSteps = [];
        root._lastMultiErr = "";
        root._multiDoneId = -1;
        root._actionOutBuf = "";
        root.lastError = "";
        root.lastStatus = statusHint || "";
        actionProc.isEnroll = Boolean(isEnroll);
        actionProc.isMulti = Boolean(isMulti);
        actionProc.isRename = (args[0] === "rename");
        actionProc.command = ["pkexec", root.helperPath].concat(args);
        actionProc.running = true;
        if (isEnroll && !PolkitService.active) {
            enrollStartPopupTimer.restart();
        }
    }

    Timer {
        id: enrollStartPopupTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (root.enrolling && !PolkitService.active) {
                root.notifyIsland("scanning");
            }
        }
    }

    function enroll(label) {
        const clean = (label || "").trim();
        const args = clean.length > 0 ? ["add", clean] : ["add"];
        root.pendingLabelModelId = -1;
        root.pendingLabelCurrent = "";
        root._promptLabelAfterRefresh = (clean.length === 0);
        root.runAction(args, "Look straight at the camera...", true, false);
    }

    function enrollMulti() {
        root.pendingLabelModelId = -1;
        root.pendingLabelCurrent = "";
        root._promptLabelAfterRefresh = false;
        root.runAction(["enroll-multi"], "Preparing multi-angle scan...", true, true);
    }

    function startRenameModel(id, currentLabel) {
        root.pendingLabelModelId = Number(id);
        root.pendingLabelCurrent = String(currentLabel || "");
    }

    function dismissPendingLabel() {
        root.pendingLabelModelId = -1;
        root.pendingLabelCurrent = "";
    }

    function renameModel(id, label) {
        const clean = (label || "").trim();
        if (clean.length === 0) return;
        root.runAction(["rename", String(id), clean], "Saving face label...", false, false);
    }

    function removeModel(id) {
        root.runAction(["remove", String(id)], "Removing face model...", false);
    }

    function clearModels() {
        root.runAction(["clear"], "Clearing all face models...", false);
    }

    function setEnabled(flag) {
        root.runAction(["set-enabled", flag ? "1" : "0"], flag ? "Enabling Face ID..." : "Disabling Face ID...", false);
    }

    function setConfig(key, value) {
        root.runAction(["set-config", key, String(value)], "Updating Face ID setting...", false);
    }

    function setSudoPam(enable) {
        root.runAction(["set-sudo-pam", enable ? "enable" : "disable"], enable ? "Enabling Face ID for sudo..." : "Disabling Face ID for sudo...", false);
    }

    function clearMessages() {
        root.lastStatus = "";
        root.lastError = "";
    }

    Process {
        id: refreshProc
        command: ["python3", "-c", root.statusScript]
        stdout: StdioCollector {
            id: refreshOut
            onStreamFinished: {
                try {
                    const data = JSON.parse(refreshOut.text);
                    root.installed = Boolean(data.installed);
                    root.helperInstalled = Boolean(data.helperInstalled);
                    root.notifyInstalled = Boolean(data.notifyInstalled);
                    root.sudoPamEnabled = Boolean(data.sudoPamEnabled);
                    root.enabled = Boolean(data.enabled);
                    root.devicePath = data.devicePath || "";
                    root.certainty = Number(data.certainty ?? 3.5);
                    root.timeoutSec = Number(data.timeoutSec ?? 4);
                    root.darkThreshold = Number(data.darkThreshold ?? 60);
                    root.models = Array.isArray(data.models) ? data.models : [];
                    root.cameras = Array.isArray(data.cameras) ? data.cameras : [];
                    if (root._promptLabelAfterRefresh && root.models.length > 0) {
                        root._promptLabelAfterRefresh = false;
                        const newest = root.models[root.models.length - 1];
                        root.pendingLabelModelId = Number(newest.id);
                        root.pendingLabelCurrent = "";
                    }
                } catch (e) {
                    console.warn("[FaceIdService] failed to parse status:", e);
                }
            }
        }
        onExited: {
            root.loading = false;
        }
    }

    Process {
        id: actionProc
        property bool isEnroll: false
        property bool isMulti: false
        property bool isRename: false
        stdout: SplitParser {
            onRead: line => {
                const msg = (line || "").trim();
                if (!msg) return;
                root._actionOutBuf = msg;
                if (msg.startsWith("STEP:")) {
                    const step = msg.slice(5);
                    root.enrollStep = step;
                    if (step === "center") {
                        root.lastStatus = "Look straight at the camera...";
                        root.notifyIsland("center");
                    } else if (step === "left") {
                        root.lastStatus = "Turn your head slightly left...";
                        root.notifyIsland("left");
                    } else if (step === "right") {
                        root.lastStatus = "Turn your head slightly right...";
                        root.notifyIsland("right");
                    }
                } else if (msg.startsWith("HINT:")) {
                    root.lastStatus = msg.slice(5);
                } else if (msg.startsWith("CAPTURED:")) {
                    const step = msg.slice(9);
                    if (!root.capturedSteps.includes(step)) {
                        root.capturedSteps = root.capturedSteps.concat([step]);
                    }
                } else if (msg.startsWith("DONE:")) {
                    root._multiDoneId = parseInt(msg.slice(5), 10);
                } else if (msg.startsWith("ERR:")) {
                    root._lastMultiErr = msg.slice(4);
                }
            }
        }
        stderr: StdioCollector { id: actionErr }
        onExited: (exitCode, exitStatus) => {
            const wasEnroll = actionProc.isEnroll;
            const wasMulti = actionProc.isMulti;
            const wasRename = actionProc.isRename;
            enrollStartPopupTimer.stop();
            root.busy = false;
            root.enrolling = false;
            root.multiAngleEnrolling = false;
            root.enrollStep = "";
            actionProc.isEnroll = false;
            actionProc.isMulti = false;
            actionProc.isRename = false;

            const outTxt = (root._actionOutBuf || "").trim();
            const errTxt = (actionErr.text || "").trim();
            if (exitCode === 0) {
                root.lastError = "";
                if (wasMulti && root._multiDoneId >= 0) {
                    root.pendingLabelModelId = root._multiDoneId;
                    root.pendingLabelCurrent = "";
                    root.lastStatus = "Scan complete! Name your new face model below.";
                } else if (wasEnroll) {
                    root.lastStatus = "Scan complete! Name your new face model below.";
                } else if (wasRename) {
                    root.pendingLabelModelId = -1;
                    root.pendingLabelCurrent = "";
                    root.lastStatus = outTxt || "Label updated.";
                } else {
                    root.lastStatus = outTxt || "Done.";
                }
                if (wasEnroll) root.notifyIsland("verified");
            } else if (exitCode === 126 || exitCode === 127) {
                root._promptLabelAfterRefresh = false;
                root.lastStatus = "";
                root.lastError = "Authentication canceled or helper denied.";
                if (wasEnroll) root.notifyIsland("clear");
            } else {
                root._promptLabelAfterRefresh = false;
                root.lastStatus = "";
                root.lastError = (root._lastMultiErr || errTxt || outTxt || `Command failed (exit ${exitCode}).`).split("\n").slice(-2).join(" ");
                if (wasEnroll) root.notifyIsland("failed");
            }
            root.refresh();
        }
    }

    Component.onCompleted: root.refresh()
}
