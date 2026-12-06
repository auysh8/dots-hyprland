pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

Toolbar {
    id: root

    property string activeTool: "pen"
    property color activeColor: Appearance.colors.colPrimary
    property real activeWidth: 4
    property bool canUndo: false
    property bool canRedo: false

    signal selectTool(string tool)
    signal selectColor(color col)
    signal cycleWidth()
    signal undoClicked()
    signal redoClicked()
    signal clearClicked()

    padding: 6
    spacing: 4

    readonly property var toolsList: [
        { id: "pen", icon: "edit", label: Translation.tr("Pen (1)") },
        { id: "highlighter", icon: "ink_highlighter", label: Translation.tr("Highlighter (2)") },
        { id: "arrow", icon: "north_east", label: Translation.tr("Arrow (3)") },
        { id: "circle", icon: "circle", label: Translation.tr("Circle (4)") },
        { id: "rect", icon: "crop_square", label: Translation.tr("Rectangle (5)") }
    ]

    readonly property var swatchColors: [
        Appearance.colors.colPrimary,
        Appearance.colors.colError,
        Appearance.colors.colTertiary,
        "#FFD54F",
        "#69F0AE",
        "#FFFFFF"
    ]

    readonly property string strokeSizeLabel: {
        if (root.activeWidth <= 3) return Translation.tr("Stroke size: Small")
        if (root.activeWidth <= 6) return Translation.tr("Stroke size: Medium")
        return Translation.tr("Stroke size: Large")
    }

    // Drawing tools
    Repeater {
        model: root.toolsList
        delegate: IconToolbarButton {
            id: toolBtn
            required property var modelData
            text: modelData.icon
            toggled: root.activeTool === modelData.id
            colBackgroundHover: Appearance.colors.colLayer2Hover
            onClicked: root.selectTool(modelData.id)

            StyledToolTip {
                text: toolBtn.modelData.label
            }
        }
    }

    // Borderless tonal pill grouping color swatches
    Rectangle {
        Layout.fillHeight: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        implicitWidth: swatchRow.implicitWidth + 14
        radius: height / 2
        color: Appearance.colors.colLayer1

        RowLayout {
            id: swatchRow
            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: root.swatchColors
                delegate: RippleButton {
                    id: swatchBtn
                    required property color modelData
                    readonly property bool selected: Qt.colorEqual(root.activeColor, modelData)

                    implicitWidth: 28
                    implicitHeight: 28
                    buttonRadius: Appearance.rounding.full
                    colBackground: "transparent"
                    colBackgroundHover: Appearance.colors.colLayer2Hover
                    onClicked: root.selectColor(modelData)

                    contentItem: Item {
                        Rectangle {
                            anchors.centerIn: parent
                            width: swatchBtn.selected ? 22 : 16
                            height: width
                            radius: width / 2
                            color: swatchBtn.modelData

                            Behavior on width {
                                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                            }

                            MaterialSymbol {
                                anchors.centerIn: parent
                                visible: swatchBtn.selected
                                text: "check"
                                iconSize: 13
                                fill: 1
                                color: ColorUtils.isDark(swatchBtn.modelData) ? "#FFFFFF" : "#121212"
                            }
                        }
                    }
                }
            }
        }
    }

    // Stroke width toggle (distinct from color swatches)
    ToolbarButton {
        id: widthBtn
        implicitWidth: height
        colBackgroundHover: Appearance.colors.colLayer2Hover
        onClicked: root.cycleWidth()

        contentItem: Item {
            Rectangle {
                anchors.centerIn: parent
                width: 18
                height: Math.max(3, Math.min(10, root.activeWidth))
                radius: height / 2
                color: Appearance.colors.colOnSurfaceVariant

                Behavior on height {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
            }
        }

        StyledToolTip {
            text: root.strokeSizeLabel
        }
    }

    // Undo / Redo / Clear
    IconToolbarButton {
        text: "undo"
        enabled: root.canUndo
        colBackgroundHover: Appearance.colors.colLayer2Hover
        onClicked: root.undoClicked()

        StyledToolTip {
            text: Translation.tr("Undo (Ctrl+Z)")
        }
    }

    IconToolbarButton {
        text: "redo"
        enabled: root.canRedo
        colBackgroundHover: Appearance.colors.colLayer2Hover
        onClicked: root.redoClicked()

        StyledToolTip {
            text: Translation.tr("Redo (Ctrl+Y)")
        }
    }

    IconToolbarButton {
        text: "delete_sweep"
        enabled: root.canUndo
        colBackgroundHover: Appearance.colors.colLayer2Hover
        onClicked: root.clearClicked()

        StyledToolTip {
            text: Translation.tr("Clear all (C)")
        }
    }
}
