import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls

/**
 * Material 3 Expressive single-line TextField.
 * Supports optional leading MaterialSymbol icon and trailing clear button.
 */
TextField {
    id: root

    property string leadingIcon: ""
    property bool clearable: false
    property real cornerRadius: Appearance.rounding.normal
    property color colBackground: Appearance.colors.colLayer2
    property color colBackgroundHover: Appearance.colors.colLayer2Hover
    property color colBackgroundFocused: Appearance.m3colors.m3surfaceContainerHighest
    property color colBorder: Appearance.colors.colOutlineVariant
    property color colBorderFocused: Appearance.colors.colPrimary

    readonly property bool _showClear: root.clearable && root.text.length > 0 && root.enabled && !root.readOnly

    implicitHeight: 42
    verticalAlignment: TextInput.AlignVCenter
    leftPadding: root.leadingIcon.length > 0 ? 40 : 14
    rightPadding: root._showClear ? 38 : 14
    topPadding: 8
    bottomPadding: 8

    color: Appearance.colors.colOnLayer1
    selectedTextColor: Appearance.colors.colOnSecondaryContainer
    selectionColor: Appearance.colors.colSecondaryContainer
    placeholderTextColor: Appearance.colors.colSubtext
    renderType: Text.NativeRendering
    selectByMouse: true
    clip: true

    font {
        family: Appearance.font.family.main
        pixelSize: Appearance?.font.pixelSize.small ?? 14
        hintingPreference: Font.PreferFullHinting
        variableAxes: Appearance.font.variableAxes.main
    }

    background: Rectangle {
        radius: root.cornerRadius
        color: root.activeFocus
            ? root.colBackgroundFocused
            : (root.hovered ? root.colBackgroundHover : root.colBackground)
        border.width: root.activeFocus ? 2 : (root.hovered ? 1 : 0)
        border.color: root.activeFocus ? root.colBorderFocused : root.colBorder
        opacity: root.enabled ? 1 : 0.45

        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
        Behavior on border.color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
        Behavior on border.width {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
    }

    MaterialSymbol {
        visible: root.leadingIcon.length > 0
        anchors.left: parent.left
        anchors.leftMargin: 13
        anchors.verticalCenter: parent.verticalCenter
        text: root.leadingIcon
        iconSize: 18
        color: root.activeFocus ? Appearance.colors.colPrimary : Appearance.colors.colSubtext

        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
    }

    RippleButton {
        visible: root._showClear
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: 24
        implicitHeight: 24
        buttonRadius: Appearance.rounding.full
        colBackground: "transparent"
        colBackgroundHover: Appearance.colors.colLayer3Hover
        onClicked: {
            root.text = "";
            root.forceActiveFocus();
        }
        contentItem: MaterialSymbol {
            anchors.centerIn: parent
            text: "close"
            iconSize: 16
            color: Appearance.colors.colSubtext
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: true
        cursorShape: Qt.IBeamCursor
    }
}
