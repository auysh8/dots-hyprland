import QtQuick
import Quickshell
import qs.modules.common

Item {
    id: root

    property color tintColor: Appearance.colors.colLayer0
    property color borderColor: Appearance.colors.colLayer0Border
    property real cornerRadius: Appearance.rounding.medium
    property real borderWidth: 1.2
    property real chromaticSpread: 1.4
    property real noiseGrain: 0.028
    property real specularIntensity: 0.32
    property real glassOpacity: 0.92
    property real causticIntensity: 0.08
    property real meniscusDepth: 4.0
    property real time: 0.0
    property bool animated: true
    property bool shaderEnabled: true

    // Lightweight 30fps timer running only when surface is visible on screen
    Timer {
        interval: 33
        running: root.visible && (root.opacity > 0) && root.shaderEnabled && root.animated
        repeat: true
        onTriggered: root.time += 0.033
    }

    // Fallback standard rectangle if shaders are disabled
    Rectangle {
        id: fallbackRect
        anchors.fill: parent
        radius: root.cornerRadius
        color: root.tintColor
        border.width: root.borderWidth
        border.color: root.borderColor
        opacity: root.glassOpacity
        visible: !root.shaderEnabled
    }

    ShaderEffect {
        id: glassEffect
        anchors.fill: parent
        visible: root.shaderEnabled

        property real time: root.time
        property real causticIntensity: root.causticIntensity
        property real meniscusDepth: root.meniscusDepth
        property vector4d baseColor: Qt.vector4d(root.tintColor.r, root.tintColor.g, root.tintColor.b, root.tintColor.a > 0 ? root.tintColor.a : 0.88)
        property vector4d borderColor: Qt.vector4d(root.borderColor.r, root.borderColor.g, root.borderColor.b, root.borderColor.a > 0 ? root.borderColor.a : 0.60)
        property vector2d size: Qt.vector2d(Math.max(1.0, root.width), Math.max(1.0, root.height))
        property real radius: root.cornerRadius
        property real borderWidth: root.borderWidth
        property real chromaticSpread: root.chromaticSpread
        property real noiseGrain: root.noiseGrain
        property real specularStrength: root.specularIntensity
        property real glassOpacity: root.glassOpacity

        fragmentShader: Qt.resolvedUrl("../shaders/frosted_glass.frag.qsb")
    }
}
