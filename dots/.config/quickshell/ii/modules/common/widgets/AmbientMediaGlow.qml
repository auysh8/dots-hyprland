pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Qt5Compat.GraphicalEffects
import qs
import qs.modules.common
import qs.modules.common.functions

Item {
    id: root

    property color firstColor: Appearance.colors.colPrimary
    property color secondColor: Appearance.colors.colSecondary
    property color thirdColor: Appearance.colors.colSecondaryContainer
    property color baseColor: Appearance.colors.colLayer0
    property real baseOpacity: 0.38
    property real grain: 0.22
    property real cornerRadius: 0
    property bool isPlaying: false
    property bool breathing: true
    property bool audioReactive: Config.options?.media?.audioReactiveGlow ?? true

    // Continuous time advancement for fluid silk drift
    property real time: 0.0

    NumberAnimation on time {
        running: root.isPlaying
        from: 0.0
        to: 628.31853
        duration: 628319
        loops: Animation.Infinite
    }

    // Audio reactivity via CavaService FFT frequencies
    property real rawEnergy: 0.0
    property real smoothedEnergy: 0.0

    Behavior on smoothedEnergy {
        NumberAnimation {
            duration: root.rawEnergy > root.smoothedEnergy ? 45 : 180
            easing.type: Easing.OutQuad
        }
    }

    onRawEnergyChanged: {
        smoothedEnergy = rawEnergy;
    }

    onIsPlayingChanged: {
        if (!isPlaying) {
            rawEnergy = 0.0;
        }
    }

    Connections {
        target: GlobalStates
        function onVisualizerPointsChanged() {
            if (!root.audioReactive || !root.isPlaying || !root.visible) {
                if (root.rawEnergy !== 0.0) root.rawEnergy = 0.0;
                return;
            }
            const pts = GlobalStates.visualizerPoints;
            if (!pts || pts.length === 0) {
                if (root.rawEnergy !== 0.0) root.rawEnergy = 0.0;
                return;
            }

            // Bass (bins 0..7) and low-mids (bins 8..15)
            let bassSum = 0;
            let bassCount = Math.min(8, pts.length);
            for (let i = 0; i < bassCount; i++) {
                bassSum += (pts[i] || 0);
            }
            let bassAvg = (bassSum / bassCount) / 1000.0;

            let midSum = 0;
            let midCount = 0;
            for (let i = 8; i < Math.min(16, pts.length); i++) {
                midSum += (pts[i] || 0);
                midCount++;
            }
            let midAvg = midCount > 0 ? (midSum / midCount) / 1000.0 : 0;

            // 70% bass punch + 30% low-mid resonance
            let energy = bassAvg * 0.70 + midAvg * 0.30;
            root.rawEnergy = Math.min(1.0, Math.pow(Math.max(0.0, energy * 1.6), 1.2));
        }
    }

    // Gentle ambient breathing pulse when media is playing
    property real pulseProgress: 0.0

    SequentialAnimation on pulseProgress {
        running: root.isPlaying && root.breathing
        loops: Animation.Infinite
        NumberAnimation { to: 1.0; duration: 3200; easing.type: Easing.InOutSine }
        NumberAnimation { to: 0.0; duration: 3200; easing.type: Easing.InOutSine }
    }

    readonly property real effectiveOpacity: (root.isPlaying && root.breathing)
        ? Math.min(1.0, root.baseOpacity + root.pulseProgress * 0.06)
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
        property real time: root.time
        property real audioEnergy: (root.audioReactive && root.isPlaying) ? root.smoothedEnergy : 0.0

        fragmentShader: Qt.resolvedUrl("../shaders/zen-palette.frag.qsb")
    }
}
