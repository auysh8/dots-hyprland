pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell

Item {
    id: root
    property string text: ""
    property bool show: false
    property var app: null
    property var contextMenu: null

    readonly property color popupColor: ColorUtils.applyAlpha(Appearance.colors.colLayer0, 1)
    readonly property color popupBorderColor: Appearance.colors.colLayer0Border
    readonly property color popupTextColor: ColorUtils.isDark(popupColor) === Appearance.m3colors.darkmode
        ? Appearance.colors.colOnLayer0
        : Appearance.m3colors.m3inverseOnSurface

    readonly property bool hasPreviews: (Config.options.dock.showPreviews ?? true)
        && (root.app?.toplevels?.length ?? 0) > 0

    readonly property bool wanted: (Config.options.dock.showTooltips ?? true)
        && root.show && root.text.length > 0
        && !(root.contextMenu?.isOpen ?? false)
        && !(root.app && root.hasPreviews)

    property real fade: root.wanted ? 1 : 0
    Behavior on fade {
        id: fadeBehavior
        NumberAnimation {
            duration: fadeBehavior.targetValue > 0 ? 100 : 150
            easing.type: Easing.OutCubic
        }
    }

    Loader {
        active: root.fade > 0 && root.QsWindow.window !== null
        sourceComponent: PopupWindow {
            id: popup
            visible: true
            color: "transparent"
            mask: Region { item: null }

            function reposition() {
                const t = root.parent;
                const win = root.QsWindow.window;
                if (!t || !win || !win.contentItem)
                    return;
                const c = win.contentItem.mapFromItem(t, t.width / 2, 0);
                popup.anchor.rect.x = Math.round(c.x);
                popup.anchor.rect.y = Appearance.sizes.elevationMargin - 6;
                popup.anchor.rect.width = 1;
                popup.anchor.rect.height = 1;
            }

            Component.onCompleted: {
                reposition();
                anchor.updateAnchor();
            }

            Connections {
                target: root
                function onWantedChanged() {
                    if (root.wanted) {
                        popup.reposition();
                        popup.anchor.updateAnchor();
                    }
                }
            }

            anchor {
                window: root.QsWindow.window
                adjustment: PopupAdjustment.Slide
                rect.x: 0
                rect.y: Appearance.sizes.elevationMargin - 6
                rect.width: 1
                rect.height: 1
                edges: Edges.Top
                gravity: Edges.Top
                onAnchoring: popup.reposition()
            }

            implicitWidth: content.implicitWidth
            implicitHeight: content.implicitHeight

            Rectangle {
                id: content
                anchors.centerIn: parent
                implicitWidth: label.implicitWidth + 24
                implicitHeight: label.implicitHeight + 12
                radius: Appearance.rounding.small
                color: root.popupColor
                border.width: 1
                border.color: root.popupBorderColor

                opacity: root.fade

                StyledText {
                    id: label
                    anchors.centerIn: parent
                    text: root.text
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.Medium
                    font.hintingPreference: Font.PreferNoHinting
                    color: root.popupTextColor
                }
            }
        }
    }
}
