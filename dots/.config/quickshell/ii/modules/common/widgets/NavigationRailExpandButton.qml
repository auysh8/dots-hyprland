import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

RippleButton {
    id: root
    Layout.alignment: Qt.AlignLeft
    implicitWidth: 40
    implicitHeight: 40
    Layout.leftMargin: 8
    downAction: () => {
        parent.expanded = !parent.expanded;
    }
    buttonRadius: Appearance.rounding.full

    contentItem: MaterialSymbol {
        id: icon
        anchors.centerIn: parent
        horizontalAlignment: Text.AlignHCenter
        iconSize: 24
        fill: 1
        color: Appearance.colors.colOnLayer1
        text: (root.parent && root.parent.expanded) ? "menu_open" : "menu"
        rotation: (root.parent && root.parent.expanded) ? 0 : -180
        Behavior on rotation {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
    }

    StyledToolTip {
        x: root.width + 12
        y: (root.height - height) / 2
        text: (typeof Translation !== "undefined" && Translation.tr)
            ? ((root.parent && root.parent.expanded) ? Translation.tr("Collapse navigation rail") : Translation.tr("Expand navigation rail"))
            : ((root.parent && root.parent.expanded) ? "Collapse navigation rail" : "Expand navigation rail")
    }
}
