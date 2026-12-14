import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

DockButton {
    id: root
    property var appToplevel
    property var appListRoot
    property int delegateIndex: -1
    property real iconSize: 35
    property real countDotWidth: 10
    property real countDotHeight: 4
    property bool appIsActive: appToplevel.toplevels.find(t => (t.activated == true)) !== undefined
    windows: appToplevel.toplevels

    readonly property bool isSeparator: appToplevel.appId === "SEPARATOR"
    property int _desktopEntryRev: 0
    readonly property var desktopEntry: {
        void _desktopEntryRev;
        return (!isSeparator && appToplevel?.appId)
            ? DesktopEntries.heuristicLookup(appToplevel.appId)
            : null;
    }
    enabled: !isSeparator
    implicitWidth: isSeparator ? 1 : implicitHeight - topInset - bottomInset

    // Drag-to-reorder
    readonly property bool isDragged: Boolean(appListRoot?.dragging && delegateIndex === appListRoot?.dragSourceIndex)
    readonly property real dragTranslateX: {
        if (!appListRoot?.dragging) return 0;
        if (isDragged) return appListRoot.dragCursorX - appListRoot.dragStartCursorX;
        if (!appToplevel.pinned || isSeparator) return 0;
        var src = appListRoot.dragSourceIndex;
        var tgt = appListRoot.dragTargetIndex;
        var idx = delegateIndex;
        if (src < tgt && idx > src && idx <= tgt) return -appListRoot.slotWidth;
        if (src > tgt && idx >= tgt && idx < src) return appListRoot.slotWidth;
        return 0;
    }
    z: isDragged ? 100 : 0
    opacity: isDragged ? 0.85 : (enabled ? 1 : 0.4)
    scale: isDragged ? 1.05 : 1
    layer.enabled: isDragged
    layer.smooth: true

    transform: Translate {
        x: root.dragTranslateX
        Behavior on x {
            enabled: !root.isDragged && !appListRoot._suppressTranslateAnim
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
    }

    Loader {
        active: isSeparator
        anchors {
            fill: parent
            topMargin: dockVisualBackground.margin + dockRow.padding + Appearance.rounding.normal
            bottomMargin: dockVisualBackground.margin + dockRow.padding + Appearance.rounding.normal
        }
        sourceComponent: DockSeparator {}
    }

    Loader {
        anchors.fill: parent
        active: appToplevel.toplevels.length > 0
        sourceComponent: MouseArea {
            id: mouseArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            onEntered: {
                appListRoot.lastHoveredButton = root
                appListRoot.buttonHovered = true
                root.cycleIndex = appToplevel.toplevels.length - 1
            }
            onExited: {
                if (appListRoot.lastHoveredButton === root) {
                    appListRoot.buttonHovered = false
                }
            }
        }
    }

    readonly property bool isHovered: (appListRoot?.buttonHovered ?? false)
        ? (appListRoot?.lastHoveredButton === root)
        : root.hovered
    property real hoverScale: root.isHovered ? 1.12 : 1.0
    Behavior on hoverScale {
        NumberAnimation {
            duration: Appearance.animation.elementMoveFast.duration
            easing.type: Easing.OutBack
            easing.overshoot: 1.4
        }
    }

    // Drag overlay for pinned non-separator items
    Loader {
        anchors.fill: parent
        z: 10
        active: appToplevel.pinned && !isSeparator
        sourceComponent: MouseArea {
            id: dragOverlay
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            preventStealing: true
            property real pressX: 0
            property bool dragActive: false

            onEntered: {
                appListRoot.lastHoveredButton = root;
                appListRoot.buttonHovered = true;
                root.cycleIndex = appToplevel.toplevels.length - 1;
            }
            onExited: {
                if (appListRoot.lastHoveredButton === root) {
                    appListRoot.buttonHovered = false;
                }
            }

            onPressed: (event) => {
                if (event.button === Qt.RightButton) {
                    appListRoot.openContextMenu(root, appToplevel);
                    return;
                }
                pressX = event.x;
                root.down = true;
                root.startRipple(event.x, event.y);
            }
            onPositionChanged: (event) => {
                if (!pressed) return;
                var dist = Math.abs(event.x - pressX);
                if (!dragActive && dist > 5) {
                    dragActive = true;
                    root.cancelRipple();
                    root.down = false;
                    appListRoot.buttonHovered = false;
                    // Set all state BEFORE enabling drag to avoid stale computations
                    appListRoot.dragSourceIndex = root.delegateIndex;
                    var mapped = mapToItem(appListRoot, event.x, event.y);
                    appListRoot.dragStartCursorX = mapped.x;
                    appListRoot.dragCursorX = mapped.x;
                    appListRoot.slotWidth = root.width + 2; // width + listView spacing
                    appListRoot.dragging = true;
                }
                if (dragActive) {
                    var mapped = mapToItem(appListRoot, event.x, event.y);
                    appListRoot.dragCursorX = mapped.x;
                }
            }
            onReleased: (event) => {
                if (event.button === Qt.RightButton) return;
                if (dragActive) {
                    dragActive = false;
                    if (typeof appListRoot.finishDrag === "function") appListRoot.finishDrag();
                } else {
                    root.down = false;
                    root.cancelRipple();
                    root.click();
                }
            }
            onCanceled: {
                if (dragActive) {
                    dragActive = false;
                    if (typeof appListRoot.cancelDrag === "function") appListRoot.cancelDrag();
                }
                root.down = false;
                root.cancelRipple();
            }
        }
    }

    onClicked: {
        launchAnims.play(Config.options.dock.launchAnimation);
        if (GlobalStates.appDrawerOpen) {
            GlobalStates.appDrawerOpen = false;
        }
        if (!root.focusNextWindow()) {
            root.desktopEntry?.execute();
        }
    }

    DockTooltip {
        text: root.desktopEntry?.name || root.appToplevel.appId
        show: root.isHovered && !root.isSeparator && !(appListRoot?.dragging ?? false)
        app: root.appToplevel
        contextMenu: appListRoot?.contextMenu ?? null
    }

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            root._desktopEntryRev++;
        }
    }

    Timer {
        // Retry looking up the desktop entry if it failed (e.g. database not loaded yet)
        property int retryCount: 5
        interval: 1000
        running: !root.isSeparator && root.desktopEntry === null && retryCount > 0
        repeat: true
        onTriggered: {
            retryCount--;
            root._desktopEntryRev++;
        }
    }

    middleClickAction: () => {
        if (GlobalStates.appDrawerOpen) {
            GlobalStates.appDrawerOpen = false;
        }
        root.desktopEntry?.execute();
    }

    altAction: () => {
        appListRoot.openContextMenu(root, appToplevel);
    }

    contentItem: Loader {
        active: !isSeparator
        sourceComponent: Item {
            anchors.fill: parent

            Loader {
                id: iconImageLoader
                anchors.centerIn: parent
                anchors.verticalCenterOffset: (appToplevel.toplevels.length > 0) ? -3 : 0
                width: root.iconSize
                height: root.iconSize
                active: !root.isSeparator
                scale: root.hoverScale * launchAnims.scale
                rotation: launchAnims.rot
                transformOrigin: Item.Center
                z: 1
                sourceComponent: IconImage {
                    source: SystemAppearance.iconPath(AppSearch.guessIcon(appToplevel.appId), "image-missing")
                    implicitSize: root.iconSize
                }

                Behavior on anchors.verticalCenterOffset {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
            }

            Loader {
                active: Config.options.dock.monochromeIcons
                anchors.fill: iconImageLoader
                z: 1
                sourceComponent: Item {
                    Desaturate {
                        id: desaturatedIcon
                        visible: false // There's already color overlay
                        anchors.fill: parent
                        source: iconImageLoader
                        desaturation: 0.8
                    }
                    ColorOverlay {
                        anchors.fill: desaturatedIcon
                        source: desaturatedIcon
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.9)
                    }
                }
            }

            RowLayout {
                spacing: 3
                z: 2
                anchors {
                    top: iconImageLoader.bottom
                    topMargin: 4
                    horizontalCenter: parent.horizontalCenter
                }
                Repeater {
                    model: Math.min(appToplevel.toplevels.length, 3)
                    delegate: Rectangle {
                        required property int index
                        radius: Appearance.rounding.full
                        implicitWidth: (root.appIsActive && (index === 0 || appToplevel.toplevels.length === 1)) ?
                            (root.countDotWidth + 4) : ((appToplevel.toplevels.length <= 3) ? root.countDotWidth : root.countDotHeight)
                        implicitHeight: root.countDotHeight
                        color: root.appIsActive ? Appearance.colors.colPrimary : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.4)

                        Behavior on implicitWidth {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }

                        Behavior on color {
                            ColorAnimation {
                                duration: Appearance.animation.elementMoveFast.duration
                            }
                        }
                    }
                }
            }
        }
    }

    DockLaunchAnimations {
        id: launchAnims
    }
}
