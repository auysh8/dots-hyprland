import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

Item { // Model indicator
    id: root
    property string icon: "api"
    property string trailingIcon: ""
    property string text: ""
    property string tooltipText: ""
    property bool clickable: false
    property bool showBackground: false

    signal clicked()

    implicitHeight: Math.max(rowLayout.implicitHeight + 4 * 2, 30)
    implicitWidth: rowLayout.implicitWidth + (text.length > 0 ? 8 * 2 : 6 * 2)
    clip: true

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: Appearance.rounding.full
        color: {
            if (root.clickable) {
                if (mouseArea.containsPress) return Appearance.colors.colLayer3Active ?? Appearance.colors.colLayer2Active;
                if (mouseArea.containsMouse) return Appearance.colors.colLayer3Hover ?? Appearance.colors.colLayer2Hover;
            }
            return root.showBackground ? Appearance.colors.colLayer3 : "transparent";
        }
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
    }

    RowLayout {
        id: rowLayout
        anchors {
            fill: parent
            leftMargin: root.text.length > 0 ? 8 : 6
            rightMargin: root.text.length > 0 ? 8 : 6
            topMargin: 4
            bottomMargin: 4
        }
        spacing: 4

        MaterialSymbol {
            text: root.icon
            iconSize: Appearance.font.pixelSize.normal
            color: Appearance.colors.colOnLayer2
        }
        StyledText {
            id: providerName
            Layout.fillWidth: true
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.m3colors.m3onSurface
            elide: Text.ElideRight
            text: root.text
            animateChange: true
            visible: text.length > 0
        }
        MaterialSymbol {
            text: root.trailingIcon
            iconSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtext
            visible: text.length > 0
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
