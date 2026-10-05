import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

Item { // Model indicator
    id: root
    property string icon: "api"
    property string text: ""
    property string tooltipText: ""
    property bool clickable: false

    signal clicked()

    implicitHeight: rowLayout.implicitHeight + 4 * 2
    implicitWidth: rowLayout.implicitWidth + 8 * 2

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: Appearance.rounding.small
        color: {
            if (!root.clickable) return "transparent";
            if (mouseArea.containsPress) return Appearance.colors.colLayer2Active ?? Appearance.m3colors.m3surfaceContainerHighest;
            if (mouseArea.containsMouse) return Appearance.colors.colLayer2Hover ?? Appearance.m3colors.m3surfaceContainerHigh;
            return "transparent";
        }
        Behavior on color {
            ColorAnimation { duration: Appearance.animation.fast.duration; easing.type: Appearance.animation.fast.type }
        }
    }

    RowLayout {
        id: rowLayout
        anchors.centerIn: parent
        spacing: 4

        MaterialSymbol {
            text: root.icon
            iconSize: Appearance.font.pixelSize.normal
        }
        StyledText {
            id: providerName
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.m3colors.m3onSurface
            elide: Text.ElideRight
            text: root.text
            animateChange: true
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (root.clickable) {
                root.clicked();
            }
        }

        Loader {
            active: root.tooltipText && root.tooltipText.length > 0
            anchors.fill: parent
            sourceComponent: StyledToolTip {
                extraVisibleCondition: false
                alternativeVisibleCondition: mouseArea.containsMouse
                text: root.tooltipText
            }
        }
    }
}
