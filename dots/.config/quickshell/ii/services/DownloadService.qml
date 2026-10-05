pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool active: false
    property string filename: ""
    property real progress: 0.0
    property int count: 0
    property string speed: ""
    property string status: "idle"
    property string downloadedSize: ""
    property string totalSize: ""
    property string eta: ""
    property string targetDir: "~/Downloads"

    // Path to the file written by the python native host
    readonly property string statusFile: "/tmp/quickshell_downloads.json"

    Process {
        id: togglePauseProc
        command: ["python3", "-c", "import json\ntry:\n    with open('/tmp/quickshell_downloads.json') as f: d = json.load(f)\n    st = d.get('status', 'active')\n    d['status'] = 'active' if st == 'paused' else 'paused'\n    d['active'] = (d['status'] == 'active')\n    with open('/tmp/quickshell_downloads.json', 'w') as f: json.dump(d, f)\nexcept Exception: pass\n"]
    }

    function togglePause() {
        togglePauseProc.running = true;
    }

    // Called from shell.qml to ensure singleton is instantiated
    function load() {
        ensureStatusFile.running = true;
    }

    function refresh() {
        fileView.reload();
    }

    // Ensure the runtime status file exists before we start polling it.
    // Without this, FileView logs a warning every second when the native host is absent.
    Process {
        id: ensureStatusFile
        command: ["touch", root.statusFile]
        onExited: {
            refreshTimer.start();
            root.refresh();
        }
    }

    // Timer to periodically check for updates.
    Timer {
        id: refreshTimer
        interval: 1000
        repeat: true
        running: false
        onTriggered: root.refresh()
    }

    FileView {
        id: fileView
        path: root.statusFile
        
        onLoaded: {
            const fileContents = fileView.text();
            if (!fileContents || fileContents.length === 0) {
                root.active = false;
                return;
            }
            try {
                const data = JSON.parse(fileContents);
                root.active = data.active || false;
                root.filename = data.filename || "";
                root.progress = data.progress || 0.0;
                root.count = data.count || 0;
                root.speed = data.speed || "";
                root.status = data.status || (root.active ? "active" : "idle");
                root.downloadedSize = data.downloadedSize || data.downloaded_size || "";
                root.totalSize = data.totalSize || data.total_size || "";
                root.eta = data.eta || "";
                root.targetDir = data.targetDir || data.target_dir || "~/Downloads";
            } catch (e) {
                root.active = false;
                root.status = "idle";
            }
        }
        
        onLoadFailed: (error) => {
            if (error == FileViewError.FileNotFound) {
                // Recreate the file and continue polling silently.
                ensureStatusFile.running = true;
                root.active = false;
                root.status = "idle";
            } else {
                root.active = false;
                root.status = "idle";
            }
        }
    }
}
