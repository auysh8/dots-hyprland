import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

Scope {
    id: root
    property bool showSettings: false

    function openWindow() {
        root.showSettings = true;
    }

    function closeWindow() {
        root.showSettings = false;
        GlobalStates.pendingSettingsPage = "";
    }

    function toggleWindow() {
        if (root.showSettings)
            root.closeWindow();
        else
            root.openWindow();
    }

    // Show the window on a specific page, by file name (e.g. "WifiConfig.qml").
    function openPage(page) {
        GlobalStates.pendingSettingsPage = page;
        root.showSettings = true;
    }

    IpcHandler {
        target: "settings"
        function toggle() { root.toggleWindow(); }
        function open() { root.openWindow(); }
        function close() { root.closeWindow(); }
        function openPage(page: string) { root.openPage(page); }
    }

    GlobalShortcut {
        name: "settingsToggle"
        description: "Toggles settings layer"
        onPressed: root.toggleWindow()
    }

    // Any surface can ask for a page; setting it opens the window too.
    Connections {
        target: GlobalStates
        function onPendingSettingsPageChanged() {
            if (GlobalStates.pendingSettingsPage.length > 0)
                root.showSettings = true;
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: window
            required property var modelData
            screen: modelData
            property bool modalOpen: false

            visible: root.showSettings
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:settings"
            WlrLayershell.keyboardFocus: root.showSettings ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            implicitWidth: Math.min((window.screen?.width ?? 1920) * 0.85, 1150)
            implicitHeight: Math.min((window.screen?.height ?? 1080) * 0.85, 800)

            mask: Region {
                item: root.showSettings ? settingsDialog : null
            }

            property bool grabActive: root.showSettings && !PolkitService.active && !FaceIdService.busy

            Timer {
                id: delayedGrabTimer
                interval: Appearance.animation.elementMoveFast.duration + 50
                repeat: false
                onTriggered: {
                    if (root.showSettings) {
                        GlobalFocusGrab.addDismissable(window);
                    }
                }
            }

            onGrabActiveChanged: {
                if (grabActive) {
                    delayedGrabTimer.restart();
                } else {
                    delayedGrabTimer.stop();
                    GlobalFocusGrab.removeDismissable(window);
                }
            }

            Component.onDestruction: {
                GlobalFocusGrab.removeDismissable(window);
            }

            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    if (root.showSettings && !PolkitService.active && !FaceIdService.busy) {
                        root.closeWindow();
                    }
                }
            }

            Shortcut {
                enabled: root.showSettings
                sequence: "Escape"
                onActivated: root.closeWindow()
            }

            Rectangle {
                id: settingsDialog
                anchors.fill: parent
                color: Appearance.colors.colLayer0
                border.width: 1
                border.color: Appearance.colors.colLayer0Border
                radius: Appearance.rounding.verylarge
                clip: true

                Loader {
                    id: settingsLoader
                    anchors.fill: parent
                    active: root.showSettings

                    property real blurRadius: GlobalStates.settingsModalOpen ? 48 : 0
                    Behavior on blurRadius { NumberAnimation { duration: 300; easing.type: Easing.OutQuad } }
                    layer.enabled: blurRadius > 0
                    layer.effect: MultiEffect {
                        blurEnabled: true
                        blurMax: 48
                        blur: settingsLoader.blurRadius / 48
                        saturation: 0.5
                    }

                    sourceComponent: SettingsContent {
                        anchors.fill: parent
                        onCloseRequested: root.closeWindow()
                    }

                    onLoaded: {
                        if (window.visible && item) {
                            item.forceActiveFocus();
                        }
                    }
                }
            }

            onVisibleChanged: {
                if (visible && settingsLoader.item) {
                    settingsLoader.item.forceActiveFocus();
                }
            }
        }
    }
}
