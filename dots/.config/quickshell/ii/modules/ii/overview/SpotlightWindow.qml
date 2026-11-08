import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root

    property bool showSpotlight: GlobalStates.spotlightOpen
    property bool closing: false

    function cancelClosing() {
        retractTimer.stop();
        root.closing = false;
    }

    onShowSpotlightChanged: {
        if (!showSpotlight) {
            if (!closing) {
                cancelClosing();
            }
        } else {
            cancelClosing();
        }
    }

    function closeWindow() {
        if (GlobalStates.spotlightOpen) {
            if ((LauncherSearch.query ?? "").trim() === "") {
                // Retract the liquid buttons first (600ms)
                closing = true;
                GlobalStates.spotlightOpen = false;
                retractTimer.restart();
            } else {
                // Results are visible: close immediately so Hyprland fades it out
                closing = false;
                GlobalStates.spotlightOpen = false;
            }
        }
    }

    function toggleWindow() {
        GlobalStates.superReleaseMightTrigger = false;
        if (GlobalStates.spotlightOpen) {
            closeWindow();
        } else {
            cancelClosing();
            GlobalStates.overviewOpen = false;
            GlobalStates.spotlightOpen = true;
        }
    }

    Timer {
        id: retractTimer
        interval: 600
        repeat: false
        onTriggered: {
            root.closing = false;
        }
    }

    property string initialSearchText: ""

    function openWithPrefix(prefix) {
        GlobalStates.superReleaseMightTrigger = false;
        if (GlobalStates.spotlightOpen && LauncherSearch.query.startsWith(prefix)) {
            closeWindow();
            return;
        }
        cancelClosing();
        initialSearchText = prefix;
        if (!GlobalStates.spotlightOpen) {
            GlobalStates.overviewOpen = false;
            GlobalStates.spotlightOpen = true;
        } else {
            // Already open, direct update
            LauncherSearch.query = prefix;
        }
    }

    IpcHandler {
        target: "spotlight"
        function toggle() { root.toggleWindow(); }
        function open() {
            GlobalStates.superReleaseMightTrigger = false;
            GlobalStates.overviewOpen = false;
            GlobalStates.spotlightOpen = true;
        }
        function close() { root.closeWindow(); }
        function clipboardToggle() { root.openWithPrefix(Config.options.search.prefix.clipboard); }
        function emojiToggle() { root.openWithPrefix(Config.options.search.prefix.emojis); }
    }

    GlobalShortcut {
        name: "spotlightToggle"
        description: "Toggle Spotlight search layer"
        onPressed: {
            GlobalStates.superReleaseMightTrigger = false;
            root.toggleWindow();
        }
    }

    GlobalShortcut {
        name: "overviewClipboardToggle"
        description: "Toggle clipboard query on spotlight"
        onPressed: {
            GlobalStates.superReleaseMightTrigger = false;
            root.openWithPrefix(Config.options.search.prefix.clipboard);
        }
    }

    GlobalShortcut {
        name: "overviewEmojiToggle"
        description: "Toggle emoji query on spotlight"
        onPressed: {
            GlobalStates.superReleaseMightTrigger = false;
            root.openWithPrefix(Config.options.search.prefix.emojis);
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: window
            required property var modelData
            screen: modelData

            readonly property HyprlandMonitor monitor: Hyprland.monitorFor(window.screen)
            readonly property bool isFocusedScreen: (Quickshell.screens.length <= 1) || (Hyprland.focusedMonitor?.id == monitor?.id) || (Hyprland.focusedMonitor?.name === modelData.name)

            visible: root.showSpotlight || root.closing
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell:spotlight"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (root.showSpotlight && !root.closing && isFocusedScreen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            color: "transparent"

            anchors {
                top: true
            }
            margins {
                top: Math.round((window.screen?.height ?? 1080) * 0.25)
            }

            implicitWidth: searchWidget.implicitWidth
            implicitHeight: Math.min(640, Math.round((window.screen?.height ?? 1080) * 0.65))

            mask: Region {
                item: (root.showSpotlight || root.closing) ? searchWidget.inputTarget : null
            }

            property bool grabActive: root.showSpotlight && !root.closing

            Timer {
                id: delayedGrabTimer
                interval: Appearance.animation.elementMoveFast.duration + 50
                repeat: false
                onTriggered: {
                    if (root.showSpotlight) {
                        GlobalFocusGrab.addDismissable(window);
                    }
                }
            }

            onGrabActiveChanged: {
                if (grabActive) {
                    delayedGrabTimer.restart();
                    Qt.callLater(() => {
                        if (isFocusedScreen) {
                            if (root.initialSearchText !== "") {
                                searchWidget.setSearchingText(root.initialSearchText);
                                root.initialSearchText = "";
                            }
                            searchWidget.focusSearchInput();
                        }
                    });
                } else {
                    delayedGrabTimer.stop();
                    GlobalFocusGrab.removeDismissable(window);
                }
            }

            onVisibleChanged: {
                if (!visible) {
                    searchWidget.cancelSearch();
                } else if (isFocusedScreen) {
                    Qt.callLater(() => {
                        searchWidget.focusSearchInput();
                    });
                }
            }

            Component.onDestruction: {
                GlobalFocusGrab.removeDismissable(window);
            }

            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    if (root.showSpotlight) {
                        root.closeWindow();
                    }
                }
            }

            Shortcut {
                enabled: root.showSpotlight
                sequence: "Escape"
                onActivated: root.closeWindow()
            }

            Item {
                id: spotlightContainer
                anchors.fill: parent

                SearchWidget {
                    id: searchWidget
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                }
            }
        }
    }
}
