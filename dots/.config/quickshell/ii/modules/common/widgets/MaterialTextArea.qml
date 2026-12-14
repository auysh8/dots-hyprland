import qs.modules.common
import QtQuick
import QtQuick.Controls

/**
 * Material 3 Expressive filled TextArea.
 * Rounded tonal surface with animated primary focus ring.
 */
TextArea {
    id: root

    property real cornerRadius: Appearance.rounding.small
    property color colBackground: Appearance.colors.colLayer2
    property color colBackgroundHover: Appearance.colors.colLayer2Hover
    property color colBackgroundFocused: Appearance.m3colors.m3surfaceContainerHighest
    property color colBorder: Appearance.colors.colOutlineVariant
    property color colBorderFocused: Appearance.colors.colPrimary

    leftPadding: 14
    rightPadding: 14
    topPadding: 10
    bottomPadding: 10

    color: Appearance.colors.colOnLayer1
    selectedTextColor: Appearance.colors.colOnSecondaryContainer
    selectionColor: Appearance.colors.colSecondaryContainer
    placeholderTextColor: Appearance.colors.colSubtext
    renderType: Text.NativeRendering
    selectByMouse: true
    verticalAlignment: TextEdit.AlignVCenter
    wrapMode: TextEdit.Wrap

    background: Rectangle {
        implicitHeight: 44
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

    font {
        family: Appearance.font.family.main
        pixelSize: Appearance?.font.pixelSize.small ?? 14
        hintingPreference: Font.PreferFullHinting
        variableAxes: Appearance.font.variableAxes.main
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: true
        cursorShape: Qt.IBeamCursor
    }
}
