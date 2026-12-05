pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * Provides access to some Hyprland data not available in Quickshell.Hyprland.
 */
Singleton {
    id: root
    property var windowList: []
    property var addresses: []
    property var windowByAddress: ({})
    property var workspaces: []
    property var workspaceIds: []
    property var workspaceById: ({})
    property var activeWorkspace: null
    property var monitors: []
    property var layers: ({})

    // Convenient stuff

    function toplevelsForWorkspace(workspace) {
        return ToplevelManager.toplevels.values.filter(toplevel => {
            const address = `0x${toplevel.HyprlandToplevel?.address}`;
            var win = HyprlandData.windowByAddress[address];
            return win?.workspace?.id === workspace;
        })
    }

    function hyprlandClientsForWorkspace(workspace) {
        return root.windowList.filter(win => win.workspace.id === workspace);
    }

    function clientForToplevel(toplevel) {
        if (!toplevel || !toplevel.HyprlandToplevel) {
            return null;
        }
        const address = `0x${toplevel?.HyprlandToplevel?.address}`;
        return root.windowByAddress[address];
    }

    // Internals
    property bool _dirtyClients: false
    property bool _dirtyMonitors: false
    property bool _dirtyLayers: false
    property bool _dirtyWorkspaces: false

    function updateWindowList() {
        getClients.running = true;
    }

    function updateLayers() {
        getLayers.running = true;
    }

    function updateMonitors() {
        getMonitors.running = true;
    }

    function updateWorkspaces() {
        getWorkspaces.running = true;
        getActiveWorkspace.running = true;
    }

    function updateAll() {
        updateWindowList();
        updateMonitors();
        updateLayers();
        updateWorkspaces();
    }

    function _scheduleRefresh(clients, workspaces, monitors, layers) {
        if (clients) _dirtyClients = true;
        if (workspaces) _dirtyWorkspaces = true;
        if (monitors) _dirtyMonitors = true;
        if (layers) _dirtyLayers = true;
        flushTimer.restart();
    }

    Timer {
        id: flushTimer
        interval: 60
        repeat: false
        onTriggered: {
            let needsRetry = false;
            if (root._dirtyClients) {
                if (!getClients.running) {
                    root._dirtyClients = false;
                    getClients.running = true;
                } else {
                    needsRetry = true;
                }
            }
            if (root._dirtyWorkspaces) {
                if (!getWorkspaces.running && !getActiveWorkspace.running) {
                    root._dirtyWorkspaces = false;
                    getWorkspaces.running = true;
                    getActiveWorkspace.running = true;
                } else {
                    needsRetry = true;
                }
            }
            if (root._dirtyMonitors) {
                if (!getMonitors.running) {
                    root._dirtyMonitors = false;
                    getMonitors.running = true;
                } else {
                    needsRetry = true;
                }
            }
            if (root._dirtyLayers) {
                if (!getLayers.running) {
                    root._dirtyLayers = false;
                    getLayers.running = true;
                } else {
                    needsRetry = true;
                }
            }
            if (needsRetry) {
                flushTimer.restart();
            }
        }
    }

    function biggestWindowForWorkspace(workspaceId) {
        const windowsInThisWorkspace = HyprlandData.windowList.filter(w => w.workspace.id == workspaceId);
        return windowsInThisWorkspace.reduce((maxWin, win) => {
            const maxArea = (maxWin?.size?.[0] ?? 0) * (maxWin?.size?.[1] ?? 0);
            const winArea = (win?.size?.[0] ?? 0) * (win?.size?.[1] ?? 0);
            return winArea > maxArea ? win : maxWin;
        }, null);
    }

    Component.onCompleted: {
        updateAll();
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            const name = event.name;
            if (["openlayer", "closelayer", "screencast", "activelayout", "submap", "bell"].includes(name)) return;

            if (["windowtitle", "windowtitlev2", "activewindow", "activewindowv2",
                 "changefloatingmode", "urgent", "pin", "fullscreen",
                 "togglegroup", "moveintogroup", "moveoutofgroup"].includes(name)) {
                root._scheduleRefresh(true, false, false, false);
            } else if (["openwindow", "closewindow", "movewindow", "movewindowv2"].includes(name)) {
                root._scheduleRefresh(true, true, false, false);
            } else if (["workspace", "workspacev2", "createworkspace", "createworkspacev2",
                        "destroyworkspace", "destroyworkspacev2", "renameworkspace",
                        "activespecial", "activespecialv2",
                        "focusedmon", "focusedmonv2", "moveworkspace", "moveworkspacev2"].includes(name)) {
                root._scheduleRefresh(false, true, true, false);
            } else if (["monitoradded", "monitoraddedv2", "monitorremoved", "monitorremovedv2"].includes(name)) {
                root._scheduleRefresh(false, true, true, true);
            } else {
                root._scheduleRefresh(true, true, true, true);
            }
        }
    }

    Process {
        id: getClients
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            id: clientsCollector
            onStreamFinished: {
                root.windowList = JSON.parse(clientsCollector.text)
                let tempWinByAddress = {};
                for (var i = 0; i < root.windowList.length; ++i) {
                    var win = root.windowList[i];
                    tempWinByAddress[win.address] = win;
                }
                root.windowByAddress = tempWinByAddress;
                root.addresses = root.windowList.map(win => win.address);
            }
        }
    }

    Process {
        id: getMonitors
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            id: monitorsCollector
            onStreamFinished: {
                root.monitors = JSON.parse(monitorsCollector.text);
            }
        }
    }

    Process {
        id: getLayers
        command: ["hyprctl", "layers", "-j"]
        stdout: StdioCollector {
            id: layersCollector
            onStreamFinished: {
                root.layers = JSON.parse(layersCollector.text);
            }
        }
    }

    Process {
        id: getWorkspaces
        command: ["hyprctl", "workspaces", "-j"]
        stdout: StdioCollector {
            id: workspacesCollector
            onStreamFinished: {
                var rawWorkspaces = JSON.parse(workspacesCollector.text);
                // Filter out invalid workspace ids (e.g. lock-screen temp workspace 2147483647 - N)
                root.workspaces = rawWorkspaces.filter(ws => ws.id >= 1 && ws.id <= 100);
                let tempWorkspaceById = {};
                for (var i = 0; i < root.workspaces.length; ++i) {
                    var ws = root.workspaces[i];
                    tempWorkspaceById[ws.id] = ws;
                }
                root.workspaceById = tempWorkspaceById;
                root.workspaceIds = root.workspaces.map(ws => ws.id);
            }
        }
    }

    Process {
        id: getActiveWorkspace
        command: ["hyprctl", "activeworkspace", "-j"]
        stdout: StdioCollector {
            id: activeWorkspaceCollector
            onStreamFinished: {
                root.activeWorkspace = JSON.parse(activeWorkspaceCollector.text);
            }
        }
    }
}
