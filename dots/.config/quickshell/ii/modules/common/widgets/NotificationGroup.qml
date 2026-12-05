import qs.services
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications

/**
 * A group of notifications from the same app.
 * Similar to Android's notifications
 */
MouseArea { // Notification group area
    id: root
    property var notificationGroup
    property var notifications: notificationGroup?.notifications ?? []
    property int notificationCount: notifications.length
    property bool multipleNotifications: notificationCount > 1
    property bool expanded: false
    property bool visualItemsExpanded: false
    property bool keepAllDuringCollapse: false
    property bool isAnimatingHeight: false
    property bool pendingExpandStart: false
    property bool pendingCollapseStart: false
    property real pendingStartH: 0
    property real pendingVisibleBottom: 700
    property real animatedHeight: 80
    property int animGeneration: 0
    property bool popup: false
    property real padding: 10
    readonly property real targetHeight: root.expanded ?
        (row.implicitHeight + padding * 2) :
        Math.min(80, row.implicitHeight + padding * 2)
    implicitHeight: background.implicitHeight
    height: implicitHeight

    property real dragConfirmThreshold: 70 // Drag further to discard notification
    property real dismissOvershoot: 20 // Account for gaps and bouncy animations
    property var qmlParent: root?.parent?.parent // There's something between this and the parent ListView
    property var parentDragIndex: qmlParent?.dragIndex ?? -1
    property var parentDragDistance: qmlParent?.dragDistance ?? 0
    property var dragIndexDiff: Math.abs(parentDragIndex - (typeof index !== "undefined" ? index : -1))
    property real xOffset: dragIndexDiff == 0 ? parentDragDistance : 
        Math.abs(parentDragDistance) > dragConfirmThreshold ? 0 :
        dragIndexDiff == 1 ? (parentDragDistance * 0.3) :
        dragIndexDiff == 2 ? (parentDragDistance * 0.1) : 0

    property int dragIndex: -1
    property real dragDistance: 0

    function resetDrag() {
        dragIndex = -1;
        dragDistance = 0;
    }

    function destroyWithAnimation(left = false) {
        if (root.qmlParent && typeof root.qmlParent.resetDrag === "function") {
            root.qmlParent.resetDrag();
        }
        background.anchors.leftMargin = background.anchors.leftMargin; // Break binding
        destroyAnimation.left = left;
        destroyAnimation.running = true;
    }

    hoverEnabled: true
    onContainsMouseChanged: {
        if (!root.popup) return;
        if (root.containsMouse) root.notifications.forEach(notif => {
            Notifications.cancelTimeout(notif.notificationId);
        });
        else root.notifications.forEach(notif => {
            Notifications.timeoutNotification(notif.notificationId);
        });
    }

    SequentialAnimation { // Drag finish animation
        id: destroyAnimation
        property bool left: true
        running: false

        NumberAnimation {
            target: background.anchors
            property: "leftMargin"
            to: (root.width + root.dismissOvershoot) * (destroyAnimation.left ? -1 : 1)
            duration: Appearance.animation.elementMove.duration
            easing.type: Appearance.animation.elementMove.type
            easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
        }
        onFinished: () => {
            // one batched removal instead of N full reactive-graph recomputes
            Notifications.discardByAppName(root.notifications[0]?.appName);
        }
    }

    NumberAnimation {
        id: expandHeightAnim
        target: root
        property: "animatedHeight"
        duration: Appearance.animation.elementMove.duration
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Appearance.animationCurves.standard
        onFinished: {
            root.isAnimatingHeight = false;
            if (!root.expanded) {
                root.visualItemsExpanded = false;
                root.keepAllDuringCollapse = false;
            }
        }
    }

    Timer {
        id: expandSafetyTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (root.pendingExpandStart) {
                const finalTarget = row.implicitHeight + root.padding * 2;
                const animEnd = Math.min(finalTarget, root.pendingVisibleBottom);
                root.pendingExpandStart = false;
                if (animEnd > root.pendingStartH + 1) {
                    expandHeightAnim.duration = Math.min(480, Math.max(300, Math.round(260 + (animEnd - root.pendingStartH) * 0.35)));
                    expandHeightAnim.from = root.pendingStartH;
                    expandHeightAnim.to = animEnd;
                    expandHeightAnim.start();
                } else {
                    root.isAnimatingHeight = false;
                }
            } else if (root.pendingCollapseStart) {
                root.tryStartCollapseAnim(true);
            }
        }
    }

    Connections {
        target: row
        function onImplicitHeightChanged() {
            if (root.pendingExpandStart) {
                root.tryStartExpandAnim();
            } else if (root.pendingCollapseStart) {
                root.tryStartCollapseAnim(false);
            } else if (root.isAnimatingHeight && root.expanded && expandHeightAnim.running) {
                const finalTarget = row.implicitHeight + root.padding * 2;
                const newEnd = Math.min(finalTarget, root.pendingVisibleBottom);
                if (newEnd > expandHeightAnim.to + 2) {
                    expandHeightAnim.stop();
                    expandHeightAnim.from = root.animatedHeight;
                    expandHeightAnim.to = newEnd;
                    expandHeightAnim.start();
                }
            }
        }
    }

    function tryStartExpandAnim() {
        if (!root.pendingExpandStart) return;
        const finalTarget = row.implicitHeight + root.padding * 2;
        const animEnd = Math.min(finalTarget, root.pendingVisibleBottom);
        if (animEnd <= root.pendingStartH + 1) return;

        root.pendingExpandStart = false;
        expandSafetyTimer.stop();
        expandHeightAnim.stop();
        expandHeightAnim.duration = Math.min(480, Math.max(300, Math.round(260 + (animEnd - root.pendingStartH) * 0.35)));
        expandHeightAnim.from = root.pendingStartH;
        expandHeightAnim.to = animEnd;
        expandHeightAnim.start();
    }

    function tryStartCollapseAnim(forceNow) {
        if (!root.pendingCollapseStart) return;
        const collapsedH = Math.min(80, row.implicitHeight + root.padding * 2);
        if (!forceNow && !root.keepAllDuringCollapse && collapsedH >= root.pendingStartH - 1) return;

        root.pendingCollapseStart = false;
        expandSafetyTimer.stop();
        expandHeightAnim.stop();
        if (root.pendingStartH <= collapsedH + 1) {
            root.visualItemsExpanded = false;
            root.keepAllDuringCollapse = false;
            root.isAnimatingHeight = false;
            return;
        }
        expandHeightAnim.duration = Math.min(420, Math.max(260, Math.round(230 + (root.pendingStartH - collapsedH) * 0.3)));
        expandHeightAnim.from = root.pendingStartH;
        expandHeightAnim.to = collapsedH;
        expandHeightAnim.start();
    }

    function toggleExpanded() {
        const gen = ++root.animGeneration;
        expandHeightAnim.stop();
        expandSafetyTimer.stop();
        root.pendingExpandStart = false;
        root.pendingCollapseStart = false;

        const startH = background.height;
        const listH = (root.qmlParent && root.qmlParent.height > 0) ? root.qmlParent.height : 700;
        const contentY = (root.qmlParent && root.qmlParent.contentY !== undefined) ? root.qmlParent.contentY : 0;
        const visibleBottom = Math.max(listH, contentY + listH - root.y + 40);

        root.pendingVisibleBottom = visibleBottom;

        if (!root.expanded) {
            // Lock clip height at startH while Repeater populates and lays out newly added items
            root.pendingStartH = startH;
            root.animatedHeight = startH;
            root.isAnimatingHeight = true;
            root.pendingExpandStart = true;
            root.keepAllDuringCollapse = false;
            root.visualItemsExpanded = true;
            root.expanded = true;

            expandSafetyTimer.restart();
            Qt.callLater(() => {
                if (root.animGeneration === gen) root.tryStartExpandAnim();
            });
        } else {
            // For >2 items keep cards rendered while clipping container slides up;
            // for <=2 items shrink summary layout smoothly together with container.
            const keepExpandedVisuals = root.notificationCount > 2;
            const clampedStart = Math.min(startH, visibleBottom);
            root.pendingStartH = clampedStart;
            root.keepAllDuringCollapse = keepExpandedVisuals;
            root.visualItemsExpanded = keepExpandedVisuals;
            root.animatedHeight = clampedStart;
            root.isAnimatingHeight = true;
            root.pendingCollapseStart = true;
            root.expanded = false;

            expandSafetyTimer.restart();
            Qt.callLater(() => {
                if (root.animGeneration === gen) {
                    root.tryStartCollapseAnim(keepExpandedVisuals);
                }
            });
        }
    }

    DragManager { // Drag manager
        id: dragManager
        anchors.fill: parent
        interactive: !expanded
        automaticallyReset: false
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

        onPressed: (mouse) => {
            if (mouse.button === Qt.RightButton) 
                root.toggleExpanded();
        }

        onClicked: (mouse) => {
            if (mouse.button === Qt.MiddleButton) 
                root.destroyWithAnimation();
        }

        onDraggingChanged: () => {
            if (dragging) {
                root.qmlParent.dragIndex = root.index ?? root.parent.children.indexOf(root);
            }
        }

        onDragDiffXChanged: () => {
            root.qmlParent.dragDistance = dragDiffX;
        }

        onDragReleased: (diffX, diffY) => {
            if (Math.abs(diffX) > root.dragConfirmThreshold)
                root.destroyWithAnimation(diffX < 0);
            else 
                dragManager.resetDrag();
        }
    }

    StyledRectangularShadow {
        target: background
        visible: popup
    }
    Rectangle { // Background of the notification
        id: background
        anchors.left: parent.left
        width: parent.width
        color: popup ? Appearance.colors.colBackgroundSurfaceContainer : Appearance.colors.colLayer2
        radius: Appearance.rounding.normal
        anchors.leftMargin: root.xOffset

        Behavior on anchors.leftMargin {
            enabled: !dragManager.dragging
            NumberAnimation {
                duration: Appearance.animation.elementMove.duration
                easing.type: Appearance.animation.elementMove.type
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }
        
        clip: true
        implicitHeight: root.isAnimatingHeight ? root.animatedHeight : root.targetHeight
        height: implicitHeight

        RowLayout { // Left column for icon, right column for content
            id: row
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: root.padding
            spacing: 10

            NotificationAppIcon { // Icons
                Layout.alignment: Qt.AlignTop
                Layout.fillWidth: false
                image: root?.multipleNotifications ? "" : notificationGroup?.notifications[0]?.image ?? ""
                appIcon: root.notificationGroup?.appIcon
                summary: root.notificationGroup?.notifications[root.notificationCount - 1]?.summary
                urgency: root.notifications.some(n => n.urgency === NotificationUrgency.Critical.toString()) ? 
                    NotificationUrgency.Critical : NotificationUrgency.Normal
            }

            ColumnLayout { // Content
                Layout.fillWidth: true
                spacing: root.visualItemsExpanded ? (root.multipleNotifications ? 
                    (notificationGroup?.notifications[root.notificationCount - 1]?.image ? 35 : 5) : 0) : 0

                Item { // App name (or summary when there's only 1 notif) and time
                    id: topRow
                    // spacing: 0
                    Layout.fillWidth: true
                    property real fontSize: Appearance.font.pixelSize.smaller
                    property bool showAppName: root.multipleNotifications
                    implicitHeight: Math.max(topTextRow.implicitHeight, expandButton.implicitHeight)

                    RowLayout {
                        id: topTextRow
                        anchors.left: parent.left
                        anchors.right: expandButton.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5
                        StyledText {
                            id: appName
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            text: (topRow.showAppName ?
                                notificationGroup?.appName :
                                notificationGroup?.notifications[0]?.summary) || ""
                            font.pixelSize: topRow.showAppName ?
                                topRow.fontSize :
                                Appearance.font.pixelSize.small
                            color: topRow.showAppName ?
                                Appearance.colors.colSubtext :
                                Appearance.colors.colOnLayer2
                        }
                        StyledText {
                            id: timeText
                            // Layout.fillWidth: true
                            Layout.rightMargin: 10
                            horizontalAlignment: Text.AlignLeft
                            text: NotificationUtils.getFriendlyNotifTimeString(notificationGroup?.time)
                            font.pixelSize: topRow.fontSize
                            color: Appearance.colors.colSubtext
                        }
                    }
                    NotificationGroupExpandButton {
                        id: expandButton
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        count: root.notificationCount
                        expanded: root.expanded
                        fontSize: topRow.fontSize
                        onClicked: { root.toggleExpanded() }
                        altAction: () => { root.toggleExpanded() }

                        StyledToolTip {
                            text: Translation.tr("Tip: right-clicking a group\nalso expands it")
                        }
                    }
                }

                ColumnLayout { // Notification items
                    id: notificationsColumn
                    Layout.fillWidth: true
                    spacing: root.visualItemsExpanded ? 5 : 3

                    Repeater {
                        model: (root.expanded || root.keepAllDuringCollapse) ? root.notifications.slice().reverse() : 
                            root.notifications.slice().reverse().slice(0, 2)

                        delegate: NotificationItem {
                            required property int index
                            required property var modelData
                            notificationObject: modelData
                            expanded: root.visualItemsExpanded
                            onlyNotification: (root.notificationCount === 1)
                            opacity: (!root.visualItemsExpanded && index == 1 && root.notificationCount > 2) ? 0.5 : 1
                            visible: (root.expanded || root.keepAllDuringCollapse) || (index < 2)
                            Layout.fillWidth: true
                            qmlParent: root
                        }
                    }
                }
            }
        }
    }
}
