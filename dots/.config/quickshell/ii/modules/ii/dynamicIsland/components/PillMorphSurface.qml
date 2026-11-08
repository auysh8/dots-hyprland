import QtQuick
import Qt5Compat.GraphicalEffects
import qs.modules.common

Item {
    id: root

    property vector2d mainCenter: Qt.vector2d(0, 0)
    property vector2d mainSize: Qt.vector2d(0, 0)
    property real mainRadius: 0

    // Backward-compatible single satellite properties (mapped to right satellite)
    property vector2d satelliteCenter: Qt.vector2d(0, 0)
    property vector2d satelliteSize: Qt.vector2d(0, 0)
    property real satelliteRadius: 0
    property real blendRadius: 0

    // Right Satellite (+X)
    property vector2d rightSatelliteCenter: (satelliteCenter.x !== 0 || satelliteCenter.y !== 0) ? satelliteCenter : Qt.vector2d(0, 0)
    property vector2d rightSatelliteSize: (satelliteSize.x !== 0 || satelliteSize.y !== 0) ? satelliteSize : Qt.vector2d(0, 0)
    property real rightSatelliteRadius: satelliteRadius > 0 ? satelliteRadius : 0
    property real rightBlendRadius: blendRadius > 0 ? blendRadius : 0

    // Left Satellite (-X)
    property vector2d leftSatelliteCenter: Qt.vector2d(0, 0)
    property vector2d leftSatelliteSize: Qt.vector2d(0, 0)
    property real leftSatelliteRadius: 0
    property real leftBlendRadius: 0

    property color surfaceColor: Appearance.colors.colLayer0
    property real edgeSoftness: 0.8
    property bool shadowEnabled: true

    ShaderEffect {
        id: morphShader
        anchors.fill: parent

        property vector2d resolution: Qt.vector2d(Math.max(1, width), Math.max(1, height))
        property color fillColor: root.surfaceColor

        property vector2d mainCenter: root.mainCenter
        property vector2d mainSize: root.mainSize
        property real mainRadius: root.mainRadius

        property vector2d rightSatelliteCenter: root.rightSatelliteCenter
        property vector2d rightSatelliteSize: root.rightSatelliteSize
        property real rightSatelliteRadius: root.rightSatelliteRadius
        property real rightBlendRadius: root.rightBlendRadius

        property vector2d leftSatelliteCenter: root.leftSatelliteCenter
        property vector2d leftSatelliteSize: root.leftSatelliteSize
        property real leftSatelliteRadius: root.leftSatelliteRadius
        property real leftBlendRadius: root.leftBlendRadius

        property real edgeSoftness: root.edgeSoftness

        fragmentShader: Qt.resolvedUrl("../shaders/full_split.frag.qsb")
    }
}
