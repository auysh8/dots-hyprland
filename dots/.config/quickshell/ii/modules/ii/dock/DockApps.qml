pragma ComponentBehavior: Bound
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Item {
    id: root
    property real maxWindowPreviewHeight: 200
    property real maxWindowPreviewWidth: 300
    property real windowControlsHeight: 30
    property real buttonPadding: 5

    property Item lastHoveredButton: null
    property bool buttonHovered: false
    property bool requestDockShow: previewPopup.show || contextMenu.isOpen
    property alias contextMenu: contextMenu

    Layout.fillHeight: true
    Layout.topMargin: Appearance.sizes.hyprlandGapsOut
    implicitWidth: listView.implicitWidth

    function popupCenterXForButton(button) {
        if (!button || !root.QsWindow)
            return 0;
        return root.QsWindow.mapFromItem(button, button.width / 2, 0).x;
    }

    function openContextMenu(button, appToplevelData) {
        previewPopup.show = false;
        contextMenu.open(button, appToplevelData);
    }

    StyledListView {
        id: listView
        spacing: 2
        orientation: ListView.Horizontal
        anchors {
            top: parent.top
            bottom: parent.bottom
        }
        implicitWidth: contentWidth

        Behavior on implicitWidth {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }

        model: ScriptModel {
            objectProp: "appId"
            values: TaskbarApps.apps
        }
        delegate: DockAppButton {
            required property var modelData
            appToplevel: modelData
            appListRoot: root

            topInset: Appearance.sizes.hyprlandGapsOut + root.buttonPadding
            bottomInset: Appearance.sizes.hyprlandGapsOut + root.buttonPadding
        }
    }

    PopupWindow {
        id: previewPopup
        property var shownButton: root.lastHoveredButton
        property var appTopLevel: shownButton?.appToplevel
        readonly property bool mergedHeader: (appTopLevel?.toplevels?.length ?? 0) === 1

        readonly property color popupColor: ColorUtils.applyAlpha(Appearance.colors.colLayer0, 1)
        readonly property color popupBorderColor: Appearance.colors.colLayer0Border
        readonly property color popupTextColor: ColorUtils.isDark(popupColor) === Appearance.m3colors.darkmode
            ? Appearance.colors.colOnLayer0
            : Appearance.m3colors.m3inverseOnSurface
        readonly property color popupSubtextColor: ColorUtils.transparentize(popupTextColor, 0.35)
        readonly property real popupGap: 6

        property bool shouldShow: (Config.options.dock.showPreviews ?? true)
            && !contextMenu.isOpen
            && (popupMouseArea.containsMouse || root.buttonHovered)
            && appTopLevel && appTopLevel.toplevels && appTopLevel.toplevels.length > 0

        property bool show: false
        property real cachedCenterX: 0

        Connections {
            target: root
            function onLastHoveredButtonChanged() {
                if (root.lastHoveredButton && root.QsWindow)
                    previewPopup.cachedCenterX = root.popupCenterXForButton(root.lastHoveredButton);
            }
            function onButtonHoveredChanged() {
                if (root.buttonHovered && root.lastHoveredButton && root.QsWindow)
                    previewPopup.cachedCenterX = root.popupCenterXForButton(root.lastHoveredButton);
                updateTimer.restart();
            }
        }

        onShouldShowChanged: {
            updateTimer.restart();
        }

        Timer {
            id: updateTimer
            interval: 100
            onTriggered: {
                previewPopup.show = previewPopup.shouldShow;
            }
        }

        anchor {
            window: root.QsWindow.window
            adjustment: PopupAdjustment.Slide
            rect.x: 0
            rect.y: Appearance.sizes.elevationMargin - previewPopup.popupGap
            rect.width: root.QsWindow.window?.width ?? 1
            rect.height: 1
            gravity: Edges.Top
            edges: Edges.Top
        }

        visible: popupBackground.opacity > 0
        color: "transparent"
        mask: Region {
            item: popupBackground
            Region { item: gapBridge }
        }
        implicitWidth: root.QsWindow.window?.width ?? 1
        implicitHeight: popupMouseArea.implicitHeight

        MouseArea {
            id: popupMouseArea
            anchors.bottom: parent.bottom
            implicitWidth: popupBackground.implicitWidth + Appearance.sizes.elevationMargin * 2
            implicitHeight: root.maxWindowPreviewHeight + root.windowControlsHeight + Appearance.sizes.elevationMargin * 2 + previewPopup.popupGap + 24
            hoverEnabled: true
            x: Math.max(0, Math.min(previewPopup.implicitWidth - width, previewPopup.cachedCenterX - width / 2))

            // Covers the gap between the dock and preview card so moving the pointer keeps it open.
            Item {
                id: gapBridge
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                width: popupBackground.width
                height: previewPopup.popupGap + 2
            }

            StyledRectangularShadow {
                target: popupBackground
                opacity: popupBackground.opacity
                visible: opacity > 0
            }

            Rectangle {
                id: popupBackground
                property real padding: 6
                opacity: previewPopup.show ? 1 : 0
                visible: opacity > 0
                Behavior on opacity {
                    NumberAnimation {
                        duration: 120
                        easing.type: Easing.OutCubic
                    }
                }
                clip: true
                color: previewPopup.popupColor
                border.width: 1
                border.color: previewPopup.popupBorderColor
                radius: Appearance.rounding.normal
                anchors.bottom: parent.bottom
                anchors.bottomMargin: previewPopup.popupGap + 2
                anchors.horizontalCenter: parent.horizontalCenter
                implicitHeight: previewColumnLayout.implicitHeight + padding * 2
                implicitWidth: previewColumnLayout.implicitWidth + padding * 2

                ColumnLayout {
                    id: previewColumnLayout
                    anchors.centerIn: parent
                    spacing: 4

                    RowLayout {
                        visible: previewPopup.mergedHeader
                        Layout.fillWidth: true
                        Layout.leftMargin: 4
                        spacing: 6

                        StyledText {
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.DemiBold
                            text: previewPopup.shownButton?.desktopEntry?.name || (previewPopup.appTopLevel?.appId ?? "")
                            color: previewPopup.popupTextColor
                        }

                        StyledText {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 0
                            font.pixelSize: Appearance.font.pixelSize.small
                            text: "— " + (previewPopup.appTopLevel?.toplevels[0]?.title ?? "")
                            elide: Text.ElideRight
                            color: previewPopup.popupSubtextColor
                        }

                        DockPreviewCloseButton {
                            size: root.windowControlsHeight
                            textColor: previewPopup.popupTextColor
                            onClicked: previewPopup.appTopLevel?.toplevels[0]?.close()
                        }
                    }

                    RowLayout {
                        id: previewRowLayout
                        spacing: 6
                        Repeater {
                            model: ScriptModel {
                                values: previewPopup.appTopLevel?.toplevels ?? []
                            }
                            RippleButton {
                                id: windowButton
                                Layout.fillHeight: true
                                required property var modelData
                                padding: 0
                                middleClickAction: () => {
                                    windowButton.modelData?.close();
                                }
                                onClicked: {
                                    windowButton.modelData?.activate();
                                }
                                contentItem: ColumnLayout {
                                    implicitWidth: screencopyView.implicitWidth
                                    implicitHeight: screencopyView.implicitHeight + (previewPopup.mergedHeader ? 0 : root.windowControlsHeight)

                                    ButtonGroup {
                                        visible: !previewPopup.mergedHeader
                                        contentWidth: parent.width - anchors.margins * 2
                                        StyledText {
                                            Layout.margins: 5
                                            Layout.fillWidth: true
                                            font.pixelSize: Appearance.font.pixelSize.small
                                            text: windowButton.modelData?.title
                                            elide: Text.ElideRight
                                            color: previewPopup.popupTextColor
                                        }
                                        DockPreviewCloseButton {
                                            size: root.windowControlsHeight
                                            textColor: previewPopup.popupTextColor
                                            onClicked: {
                                                windowButton.modelData?.close();
                                            }
                                        }
                                    }
                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        implicitHeight: screencopyView.height
                                        implicitWidth: screencopyView.width
                                        SmoothScreencopyView {
                                            id: screencopyView
                                            anchors.centerIn: parent
                                            captureSource: windowButton.modelData
                                            live: previewPopup.visible
                                            paintCursor: true
                                            constraintSize: Qt.size(root.maxWindowPreviewWidth, root.maxWindowPreviewHeight)
                                            layer.enabled: true
                                            layer.effect: OpacityMask {
                                                maskSource: Rectangle {
                                                    width: screencopyView.width
                                                    height: screencopyView.height
                                                    radius: Appearance.rounding.small
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    DockContextMenu {
        id: contextMenu
    }
}
