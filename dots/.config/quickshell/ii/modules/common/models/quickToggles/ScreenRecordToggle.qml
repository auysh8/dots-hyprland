import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.models.quickToggles
import qs.services

QuickToggleModel {
    id: root
    name: Translation.tr("Screen recorder")
    statusText: recording ? Translation.tr("Recording") : Translation.tr("Region")
    icon: recording ? "stop_circle" : "screen_record"
    toggled: recording
    tooltipText: recording ? Translation.tr("Stop screen recording") : Translation.tr("Record a screen region")

    mainAction: () => {
        GlobalStates.sidebarRightOpen = false;
        actionDelay.start();
    }

    Process {
        id: recorderCheck
        command: ["pidof", "wf-recorder"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.recording = text.trim().length > 0
        }
    }

    property bool recording: false

    Timer {
        interval: 1500
        repeat: true
        running: true
        onTriggered: recorderCheck.running = true
    }

    Timer {
        id: actionDelay
        interval: 300
        repeat: false
        onTriggered: Quickshell.execDetached([Directories.recordScriptPath])
    }
}
