import QtQuick
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects
import qs.modules.common
import qs.modules.common.functions

Item {
    id: root

    required property real level
    property real radius: Appearance.rounding.large
    property color liquidColor: ColorUtils.applyAlpha(Appearance.colors.colPrimary, 0.35)
    property bool active: true
    property bool valueAvailable: true

    readonly property real targetLevel: root.valueAvailable ? Math.max(0, Math.min(1, root.level)) : 0
    property real animatedLevel: targetLevel
    // Taper at the endpoints so empty/full values have no residual crest or gap.
    readonly property real waveAmplitude: Math.min(10, height * 0.065)
        * Math.max(0, Math.min(1, animatedLevel / 0.08, (1 - animatedLevel) / 0.08))

    Behavior on animatedLevel {
        NumberAnimation {
            duration: 600
            easing.type: Easing.OutCubic
        }
    }

    Rectangle {
        id: vesselMask
        anchors.fill: parent
        radius: root.radius
        color: "white"
        visible: false
        layer.enabled: true
    }

    Item {
        anchors.fill: parent
        layer.enabled: true
        layer.effect: OpacityMask {
            maskSource: vesselMask
        }

        // Back wave (slower, opposite direction, softer)
        Shape {
            id: backWave
            property real wavelength: Math.max(1, root.width * 1.65)
            property real amplitude: root.waveAmplitude
            property real fillDepth: root.height + amplitude * 2
            property real phase: 0

            x: -(phase + 0.35) * wavelength
            y: root.height * (1 - root.animatedLevel) - amplitude
            width: wavelength * 3
            height: fillDepth
            opacity: 0.45
            visible: root.animatedLevel > 0
            preferredRendererType: Shape.CurveRenderer

            NumberAnimation on phase {
                from: 1
                to: 0
                duration: 10000
                loops: Animation.Infinite
                running: true
                paused: !root.active || !root.visible || !root.valueAvailable || backWave.amplitude <= 0
                easing.type: Easing.Linear
            }

            ShapePath {
                strokeWidth: 0
                fillColor: root.liquidColor

                PathSvg {
                    path: {
                        const length = backWave.wavelength;
                        const amp = backWave.amplitude;
                        let result = "M 0," + amp + " ";
                        for (let i = 0; i < 3; i += 1) {
                            const x = i * length;
                            result += "Q " + (x + length * 0.25) + "," + (-amp) + " " + (x + length * 0.5) + "," + amp + " ";
                            result += "Q " + (x + length * 0.75) + "," + (amp * 3) + " " + (x + length) + "," + amp + " ";
                        }
                        return result + "L " + backWave.width + "," + backWave.fillDepth + " L 0," + backWave.fillDepth + " Z";
                    }
                }
            }
        }

        // Front wave (faster, forward direction)
        Shape {
            id: frontWave
            property real wavelength: Math.max(1, root.width * 1.35)
            property real amplitude: root.waveAmplitude * 0.75
            property real fillDepth: root.height + amplitude * 2
            property real phase: 0

            x: -phase * wavelength
            y: root.height * (1 - root.animatedLevel) - amplitude
            width: wavelength * 3
            height: fillDepth
            visible: root.animatedLevel > 0
            preferredRendererType: Shape.CurveRenderer

            NumberAnimation on phase {
                from: 0
                to: 1
                duration: 6000
                loops: Animation.Infinite
                running: true
                paused: !root.active || !root.visible || !root.valueAvailable || frontWave.amplitude <= 0
                easing.type: Easing.Linear
            }

            ShapePath {
                strokeWidth: 0
                fillColor: root.liquidColor

                PathSvg {
                    path: {
                        const length = frontWave.wavelength;
                        const amp = frontWave.amplitude;
                        let result = "M 0," + amp + " ";
                        for (let i = 0; i < 3; i += 1) {
                            const x = i * length;
                            result += "Q " + (x + length * 0.25) + "," + (-amp) + " " + (x + length * 0.5) + "," + amp + " ";
                            result += "Q " + (x + length * 0.75) + "," + (amp * 3) + " " + (x + length) + "," + amp + " ";
                        }
                        return result + "L " + frontWave.width + "," + frontWave.fillDepth + " L 0," + frontWave.fillDepth + " Z";
                    }
                }
            }
        }
    }
}
