import QtQuick
import qs.modules.common

Item {
    id: root

    property alias text: label.text
    property alias font: label.font
    property alias color: label.color
    property int horizontalAlignment: Text.AlignLeft
    property bool active: true
    readonly property real overflow: Math.max(0, label.implicitWidth - width)

    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight
    clip: true
    Accessible.role: Accessible.StaticText
    Accessible.name: text

    function restartScroll() {
        scroll.stop();
        if (overflow > 0) {
            label.x = 0;
            if (root.active && visible)
                scroll.start();
        } else {
            if (root.horizontalAlignment === Text.AlignHCenter)
                label.x = Math.max(0, (width - label.implicitWidth) / 2);
            else if (root.horizontalAlignment === Text.AlignRight)
                label.x = Math.max(0, width - label.implicitWidth);
            else
                label.x = 0;
        }
    }

    onOverflowChanged: Qt.callLater(restartScroll)
    onWidthChanged: Qt.callLater(restartScroll)
    onVisibleChanged: restartScroll()
    onActiveChanged: restartScroll()

    Text {
        id: label
        anchors.verticalCenter: parent.verticalCenter
        renderType: Text.NativeRendering
        font.family: Appearance.font.family.main
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colOnLayer1
        onTextChanged: Qt.callLater(root.restartScroll)
    }

    SequentialAnimation {
        id: scroll
        loops: Animation.Infinite
        PauseAnimation {
            duration: 1800
        }
        NumberAnimation {
            target: label
            property: "x"
            to: -root.overflow
            duration: Math.max(1800, root.overflow * 35)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.25, 0.1, 0.25, 1, 1, 1]
        }
        PauseAnimation {
            duration: 1800
        }
        NumberAnimation {
            target: label
            property: "x"
            to: 0
            duration: Math.max(1800, root.overflow * 35)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.25, 0.1, 0.25, 1, 1, 1]
        }
    }
}
