pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Qt5Compat.GraphicalEffects
import qs.modules.common
import qs.modules.common.functions

Item {
    id: root

    property color firstColor: Appearance.colors.colPrimary
    property color secondColor: Appearance.colors.colSecondary
    property color thirdColor: Appearance.colors.colSecondaryContainer
    property color baseColor: Appearance.colors.colLayer0
    property real baseOpacity: 0.82
    property real grain: 0.22
    property real cornerRadius: 0
    property bool isPlaying: false
    property bool breathing: true

    // Gentle ambient breathing pulse when media is playing
    property real pulseProgress: 0.0

    SequentialAnimation on pulseProgress {
        running: root.isPlaying && root.breathing
        loops: Animation.Infinite
        NumberAnimation { to: 1.0; duration: 3200; easing.type: Easing.InOutSine }
        NumberAnimation { to: 0.0; duration: 3200; easing.type: Easing.InOutSine }
    }

    readonly property real effectiveOpacity: (root.isPlaying && root.breathing)
        ? Math.min(1.0, root.baseOpacity + root.pulseProgress * 0.15)
        : root.baseOpacity

    layer.enabled: root.cornerRadius > 0
    layer.effect: OpacityMask {
        maskSource: Rectangle {
            width: root.width
            height: root.height
            radius: root.cornerRadius
        }
    }

    ShaderEffect {
        id: shader
        anchors.fill: parent

        property vector2d resolution: Qt.vector2d(Math.max(1, width), Math.max(1, height))
        property color firstColor: root.firstColor
        property color secondColor: root.secondColor
        property color thirdColor: root.thirdColor
        property color baseColor: root.baseColor
        property real colorCount: 3.0
        property real paletteOpacity: root.effectiveOpacity
        property real grain: root.grain

        fragmentShader: Qt.resolvedUrl("../shaders/zen-palette.frag.qsb")
    }
}
