import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

GroupButton {
    id: root
    property real size: 30
    property color textColor: Appearance.colors.colOnLayer0
    colBackgroundHover: ColorUtils.transparentize(root.textColor, 0.88)
    colBackgroundActive: ColorUtils.transparentize(root.textColor, 0.8)
    baseWidth: root.size
    baseHeight: root.size
    buttonRadius: Appearance.rounding.full
    contentItem: MaterialSymbol {
        anchors.centerIn: parent
        horizontalAlignment: Text.AlignHCenter
        text: "close"
        iconSize: Appearance.font.pixelSize.normal
        color: root.textColor
    }
}
