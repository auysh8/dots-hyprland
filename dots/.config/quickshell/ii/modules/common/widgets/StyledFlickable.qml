import QtQuick
import QtQuick.Controls
import qs.modules.common

Flickable {
    id: root
    maximumFlickVelocity: 3500
    boundsBehavior: Flickable.DragOverBounds

    property real touchpadScrollFactor: Config?.options?.interactions?.scrolling?.touchpadScrollFactor ?? 100
    property real mouseScrollFactor: Config?.options?.interactions?.scrolling?.mouseScrollFactor ?? 50
    property real mouseScrollDeltaThreshold: Config?.options?.interactions?.scrolling?.mouseScrollDeltaThreshold ?? 120
    // Accumulated scroll destination so wheel deltas stack while animating
    property real scrollTargetY: 0
    property real scrollTargetX: 0
    property bool showHorizontalScrollBar: false
    property bool invertWheelToHorizontal: false
    readonly property bool isHorizontal: root.flickableDirection === Flickable.HorizontalFlick || (root.contentWidth > root.width && root.contentHeight <= root.height)

    ScrollBar.vertical: StyledScrollBar {
        visible: !root.isHorizontal
    }
    ScrollBar.horizontal: StyledScrollBar {
        orientation: Qt.Horizontal
        visible: root.isHorizontal && root.showHorizontalScrollBar
    }

    TouchpadScrollArea {
        id: touchpadScroll
        flickable: root
        touchpadScrollFactor: root.touchpadScrollFactor
    }

    MouseArea {
        visible: Config?.options?.interactions?.scrolling?.fasterTouchpadScroll ?? true
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: function(wheelEvent) {
            if (root.isHorizontal) {
                const hasHorizontalDelta = Math.abs(wheelEvent.angleDelta.x) > 0;
                const isShiftWheel = (wheelEvent.modifiers & Qt.ShiftModifier) && Math.abs(wheelEvent.angleDelta.y) > 0;
                const shouldScrollHorizontal = hasHorizontalDelta || isShiftWheel || root.invertWheelToHorizontal;

                if (shouldScrollHorizontal) {
                    const rawDelta = hasHorizontalDelta ? wheelEvent.angleDelta.x : wheelEvent.angleDelta.y;
                    const delta = rawDelta / root.mouseScrollDeltaThreshold;
                    var scrollFactor = Math.abs(rawDelta) >= root.mouseScrollDeltaThreshold ? root.mouseScrollFactor : root.touchpadScrollFactor;

                    const maxX = Math.max(0, root.contentWidth - root.width);
                    const base = scrollAnimX.running ? root.scrollTargetX : root.contentX;
                    var targetX = Math.max(0, Math.min(base - delta * scrollFactor, maxX));

                    root.scrollTargetX = targetX;
                    root.contentX = targetX;
                    wheelEvent.accepted = true;
                } else {
                    wheelEvent.accepted = false;
                }
            } else {
                // Let TouchpadScrollArea handle high-resolution touchpad pixel gestures;
                // only intercept discrete mouse wheel notches here for smooth animated scroll.
                const isMouseWheel = wheelEvent.pixelDelta.x === 0
                    && wheelEvent.pixelDelta.y === 0
                    && wheelEvent.angleDelta.y !== 0
                    && Math.abs(wheelEvent.angleDelta.y) % root.mouseScrollDeltaThreshold === 0;
                if (!isMouseWheel) {
                    wheelEvent.accepted = false;
                    return;
                }

                const delta = wheelEvent.angleDelta.y / root.mouseScrollDeltaThreshold;
                const maxY = Math.max(0, root.contentHeight - root.height);
                const base = scrollAnim.running ? root.scrollTargetY : root.contentY;
                var targetY = Math.max(0, Math.min(base - delta * root.mouseScrollFactor, maxY));

                root.scrollTargetY = targetY;
                root.contentY = targetY;
                wheelEvent.accepted = true;
            }
        }
    }

    Behavior on contentY {
        enabled: !touchpadScroll.scrolling
        NumberAnimation {
            id: scrollAnim
            duration: Appearance.animation.scroll.duration
            easing.type: Appearance.animation.scroll.type
            easing.bezierCurve: Appearance.animation.scroll.bezierCurve
        }
    }

    Behavior on contentX {
        enabled: !touchpadScroll.scrolling
        NumberAnimation {
            id: scrollAnimX
            duration: Appearance.animation.scroll.duration
            easing.type: Appearance.animation.scroll.type
            easing.bezierCurve: Appearance.animation.scroll.bezierCurve
        }
    }

    // Keep target synced when not animating (e.g., drag/flick or programmatic changes)
    onContentYChanged: {
        if (!scrollAnim.running) {
            root.scrollTargetY = root.contentY;
        }
    }

    onContentXChanged: {
        if (!scrollAnimX.running) {
            root.scrollTargetX = root.contentX;
        }
    }
}
