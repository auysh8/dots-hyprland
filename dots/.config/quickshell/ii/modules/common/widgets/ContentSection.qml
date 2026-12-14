import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

ColumnLayout {
    id: root
    property var shape: MaterialShape.Shape.Clover4Leaf
    property string title
    property string icon: ""
    property var bgColor: Appearance.colors.colSecondaryContainer
    // Extra controls pinned to the far end of the title row (e.g. a Scan button).
    property alias headerExtra: headerExtraContainer.data
    default property alias data: sectionContent.data

    Layout.fillWidth: true
    spacing: 6

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        MaterialShapeWrappedMaterialSymbol {
            text: root.icon
            iconSize: Appearance.font.pixelSize.large + 1
            wrappedShape: root.shape
            color: bgColor
        }
        StyledText {
            Layout.fillWidth: true
            text: root.title
            font.pixelSize: Appearance.font.pixelSize.larger
            font.weight: Font.Medium
            color: Appearance.colors.colOnSecondaryContainer
            elide: Text.ElideRight
        }
        RowLayout {
            id: headerExtraContainer
            spacing: 8
        }
    }
    ColumnLayout {
        id: sectionContent
        Layout.fillWidth: true
        spacing: 4
    }
}
