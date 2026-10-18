import QtQuick
import QtQuick.Layouts

import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Rectangle {
    id: root
    radius: Appearance.rounding.medium
    color: Appearance.colors.colLayer2
    implicitWidth: columnLayout.implicitWidth + 14 * 2
    implicitHeight: columnLayout.implicitHeight + 12 * 2
    Layout.fillWidth: true

    property alias title: title.text
    property alias value: value.text
    property alias symbol: symbol.text
    property color accentColor: Appearance.colors.colPrimary

    ColumnLayout {
        id: columnLayout
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 6

            // Dynamic Island-style Mini Elevated Icon Badge
            Rectangle {
                implicitWidth: 22
                implicitHeight: 22
                radius: 11
                color: ColorUtils.transparentize(root.accentColor, 0.82)

                MaterialSymbol {
                    id: symbol
                    anchors.centerIn: parent
                    fill: 1
                    iconSize: 13
                    color: root.accentColor
                }
            }

            StyledText {
                id: title
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: Appearance.colors.colSubtext
            }
        }

        StyledText {
            id: value
            Layout.alignment: Qt.AlignHCenter
            font.family: Appearance.font.family.numbers
            font.pixelSize: Appearance.font.pixelSize.normal
            font.weight: Font.Bold
            font.features: { "tnum": 1 }
            color: Appearance.colors.colOnSurface
        }
    }
}
