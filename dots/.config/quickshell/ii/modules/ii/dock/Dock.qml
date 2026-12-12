import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Io
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Hyprland

Scope { // Scope
    id: root
    property bool pinned: Config.options?.dock.pinnedOnStartup ?? false

    Variants {
        // For each monitor
        model: Quickshell.screens

        PanelWindow {
            id: dockRoot
            // Window
            required property var modelData
            screen: modelData
            visible: !GlobalStates.screenLocked

            property bool reveal: root.pinned || GlobalStates.appDrawerOpen || (Config.options?.dock.hoverToReveal && dockMouseArea.containsMouse) || dockApps.requestDockShow || (!ToplevelManager.activeToplevel?.activated)

            anchors {
                bottom: true
                left: true
                right: true
            }

            exclusiveZone: root.pinned ? implicitHeight - (Appearance.sizes.hyprlandGapsOut) - (Appearance.sizes.elevationMargin - Appearance.sizes.hyprlandGapsOut) : 0

            implicitWidth: dockBackground.implicitWidth
            WlrLayershell.namespace: "quickshell:dock"
            color: "transparent"

            implicitHeight: (Config.options?.dock.height ?? 70) + Appearance.sizes.elevationMargin + Appearance.sizes.hyprlandGapsOut

            Component.onCompleted: {
                GlobalFocusGrab.addPersistent(dockRoot);
            }
            Component.onDestruction: {
                GlobalFocusGrab.removePersistent(dockRoot);
            }

            mask: Region {
                item: dockMouseArea
            }

            MouseArea {
                id: dockMouseArea
                height: parent.height
                anchors {
                    top: parent.top
                    topMargin: dockRoot.reveal ? 0 : Config.options?.dock.hoverToReveal ? (dockRoot.implicitHeight - Config.options.dock.hoverRegionHeight) : (dockRoot.implicitHeight + 1)
                    horizontalCenter: parent.horizontalCenter
                }
                implicitWidth: dockHoverRegion.implicitWidth + Appearance.sizes.elevationMargin * 2
                hoverEnabled: true

                Behavior on anchors.topMargin {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }

                Item {
                    id: dockHoverRegion
                    anchors.fill: parent
                    implicitWidth: dockBackground.implicitWidth

                    Item { // Wrapper for the dock background
                        id: dockBackground
                        anchors {
                            top: parent.top
                            bottom: parent.bottom
                            horizontalCenter: parent.horizontalCenter
                        }

                        implicitWidth: dockRow.implicitWidth + 8 * 2
                        height: parent.height - Appearance.sizes.elevationMargin - Appearance.sizes.hyprlandGapsOut

                        StyledRectangularShadow {
                            target: dockVisualBackground
                        }
                        Rectangle { // The real rectangle that is visible
                            id: dockVisualBackground
                            property real margin: Appearance.sizes.elevationMargin
                            anchors.fill: parent
                            anchors.topMargin: Appearance.sizes.elevationMargin
                            anchors.bottomMargin: Appearance.sizes.hyprlandGapsOut
                            color: Appearance.colors.colLayer0
                            border.width: (Config.options?.appearance?.borderless ?? true) ? 0 : 1
                            border.color: Appearance.colors.colLayer0Border
                            radius: Appearance.rounding.full
                        }

                        RowLayout {
                            id: dockRow
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 6
                            property real padding: 6

                            RippleButton {
                                id: pinButton
                                Layout.alignment: Qt.AlignVCenter
                                Layout.leftMargin: 2
                                Layout.rightMargin: 4
                                implicitWidth: 38
                                implicitHeight: 38
                                buttonRadius: Appearance.rounding.full
                                toggled: root.pinned
                                colBackground: Appearance.colors.colSecondaryContainer
                                colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                                colBackgroundToggled: Appearance.colors.colPrimary
                                colBackgroundToggledHover: Appearance.colors.colPrimaryHover
                                onClicked: root.pinned = !root.pinned
                                contentItem: MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: "keep"
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    iconSize: Appearance.font.pixelSize.larger
                                    color: root.pinned ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
                                }
                                DockTooltip {
                                    text: root.pinned ? Translation.tr("Unpin dock") : Translation.tr("Pin dock")
                                    show: pinButton.hovered
                                }
                            }
                            DockApps {
                                id: dockApps
                                buttonPadding: dockRow.padding
                            }
                            RippleButton {
                                id: dockAppDrawerButton
                                Layout.alignment: Qt.AlignVCenter
                                Layout.leftMargin: 4
                                Layout.rightMargin: 2
                                implicitWidth: 38
                                implicitHeight: 38
                                buttonRadius: Appearance.rounding.full
                                toggled: GlobalStates.appDrawerOpen
                                colBackground: Appearance.colors.colSecondaryContainer
                                colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                                colBackgroundToggled: Appearance.colors.colPrimary
                                colBackgroundToggledHover: Appearance.colors.colPrimaryHover
                                property real lastCloseTime: 0

                                Connections {
                                    target: GlobalStates
                                    function onAppDrawerOpenChanged() {
                                        if (!GlobalStates.appDrawerOpen) {
                                            dockAppDrawerButton.lastCloseTime = Date.now();
                                        }
                                    }
                                }

                                downAction: () => {
                                    if (GlobalStates.overviewOpen) {
                                        GlobalStates.overviewOpen = false;
                                    }
                                    if (GlobalStates.appDrawerOpen) {
                                        GlobalStates.appDrawerOpen = false;
                                        dockAppDrawerButton.lastCloseTime = Date.now();
                                    }
                                }

                                onClicked: {
                                    if (GlobalStates.overviewOpen) {
                                        GlobalStates.overviewOpen = false;
                                    }
                                    const now = Date.now();
                                    if (now - lastCloseTime < 400) {
                                        return;
                                    }
                                    GlobalStates.appDrawerOpen = !GlobalStates.appDrawerOpen;
                                }

                                contentItem: MaterialSymbol {
                                    anchors.centerIn: parent
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    iconSize: Appearance.font.pixelSize.larger
                                    text: "apps"
                                    color: GlobalStates.appDrawerOpen ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
                                }
                                DockTooltip {
                                    text: Translation.tr("Applications")
                                    show: dockAppDrawerButton.hovered && !GlobalStates.appDrawerOpen
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
