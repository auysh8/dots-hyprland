import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.models
import qs.modules.ii.background.widgets

AbstractBackgroundWidget {
    id: root

    configEntryName: "visualizer"

    readonly property MprisPlayer activePlayer: MprisController.activePlayer
    readonly property bool isPlaying: (activePlayer && activePlayer.isPlaying) ? true : false
    readonly property var points: GlobalStates.visualizerPoints

    // Style & Appearance settings from Config
    readonly property string visualizerStyle: Config.options?.background?.widgets?.visualizer?.style ?? "ribbon"
    readonly property real amplitudeMultiplier: Config.options?.background?.widgets?.visualizer?.amplitude ?? 1.0
    readonly property bool dynamicAlbumColors: Config.options?.background?.widgets?.visualizer?.dynamicAlbumColors ?? true

    // Dynamic album art color extractor
    MediaArtColorContext {
        id: mediaArtContext
    }

    readonly property color waveColor1: (root.dynamicAlbumColors && root.isPlaying)
        ? mediaArtContext.firstGlowColor
        : Appearance.colors.colPrimary

    readonly property color waveColor2: (root.dynamicAlbumColors && root.isPlaying)
        ? mediaArtContext.secondGlowColor
        : Appearance.colors.colSecondary

    readonly property color waveColor3: (root.dynamicAlbumColors && root.isPlaying)
        ? mediaArtContext.thirdGlowColor
        : Appearance.colors.colTertiary

    // Continuous time animation for fluid wave motion
    property real time: 0.0

    NumberAnimation on time {
        running: root.isPlaying && root.visualizerStyle === "ribbon" && root.activityOpacity > 0.01
        from: 0.0
        to: 628.31853
        duration: 628319
        loops: Animation.Infinite
    }

    // 16-band audio spectrum processor for the GPU shader
    property vector4d audioBands0: Qt.vector4d(0, 0, 0, 0)
    property vector4d audioBands1: Qt.vector4d(0, 0, 0, 0)
    property vector4d audioBands2: Qt.vector4d(0, 0, 0, 0)
    property vector4d audioBands3: Qt.vector4d(0, 0, 0, 0)
    property real audioOverall: 0.0

    function updateAudioBands() {
        const raw = root.points;
        if (!raw || raw.length === 0) {
            audioBands0 = Qt.vector4d(0, 0, 0, 0);
            audioBands1 = Qt.vector4d(0, 0, 0, 0);
            audioBands2 = Qt.vector4d(0, 0, 0, 0);
            audioBands3 = Qt.vector4d(0, 0, 0, 0);
            audioOverall = 0.0;
            return;
        }

        function getAvg(start, end) {
            let sum = 0;
            let count = 0;
            let maxIdx = Math.min(raw.length - 1, end);
            for (let i = start; i <= maxIdx; i++) {
                sum += (raw[i] || 0);
                count++;
            }
            return count > 0 ? (sum / count) / 1000.0 : 0.0;
        }

        let b0 = Math.min(1.0, (raw[0] || 0) / 1000.0 * 1.5);
        let b1 = Math.min(1.0, (raw[1] || 0) / 1000.0 * 1.4);
        let b2 = Math.min(1.0, (raw[2] || 0) / 1000.0 * 1.3);
        let b3 = Math.min(1.0, getAvg(3, 4) * 1.25);

        let b4 = Math.min(1.0, getAvg(5, 6) * 1.2);
        let b5 = Math.min(1.0, getAvg(7, 8) * 1.2);
        let b6 = Math.min(1.0, getAvg(9, 11) * 1.25);
        let b7 = Math.min(1.0, getAvg(12, 14) * 1.3);

        let b8 = Math.min(1.0, Math.pow(getAvg(15, 18) * 1.8, 0.9));
        let b9 = Math.min(1.0, Math.pow(getAvg(19, 22) * 2.2, 0.9));
        let b10 = Math.min(1.0, Math.pow(getAvg(23, 27) * 2.8, 0.85));
        let b11 = Math.min(1.0, Math.pow(getAvg(28, 32) * 3.4, 0.85));

        let b12 = Math.min(1.0, Math.pow(getAvg(33, 37) * 4.0, 0.85));
        let b13 = Math.min(1.0, Math.pow(getAvg(38, 41) * 4.6, 0.85));
        let b14 = Math.min(1.0, Math.pow(getAvg(42, 45) * 5.2, 0.85));
        let b15 = Math.min(1.0, Math.pow(getAvg(46, 49) * 5.8, 0.85));

        audioBands0 = Qt.vector4d(b0, b1, b2, b3);
        audioBands1 = Qt.vector4d(b4, b5, b6, b7);
        audioBands2 = Qt.vector4d(b8, b9, b10, b11);
        audioBands3 = Qt.vector4d(b12, b13, b14, b15);
        audioOverall = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + b7) / 8.0;
    }

    // Legacy bars configuration
    property real barWidth: 4
    property real barSpacing: 8
    property real maxBarHeight: 220
    property real maxVisualizerValue: 1000
    property real smoothingDuration: 150

    readonly property int barCount: Math.max(1, Math.floor(screenWidth / (barWidth + barSpacing)))

    readonly property var smoothedPoints: {
        let raw = points
        if (!raw || raw.length === 0) return Array(barCount).fill(0)
        let count = barCount
        let mapped = new Array(count)
        let rawLenM1 = raw.length - 1

        for (let i = 0; i < count; i++) {
            let progress = i / (count - 1 || 1)
            let relPos = progress * rawLenM1
            let low = Math.floor(relPos)
            let high = Math.ceil(relPos)
            let mix = relPos - low
            mapped[i] = (raw[low] * (1 - mix)) + (raw[high] * (high < raw.length ? mix : 0))
        }

        let smoothed = new Array(count)
        let sW = 0.2
        for (let j = 0; j < count; j++) {
            let p = mapped[Math.max(0, j - 1)]
            let n = mapped[Math.min(count - 1, j + 1)]
            smoothed[j] = (p * sW) + (mapped[j] * (1.0 - 2 * sW)) + (n * sW)
        }
        return smoothed
    }

    property real activityOpacity: 0
    Behavior on activityOpacity {
        NumberAnimation { duration: 500; easing.type: Easing.OutCubic }
    }

    Timer {
        id: silenceTimer
        interval: 1000
        onTriggered: root.activityOpacity = 0
    }

    onPointsChanged: {
        if (points.some(p => p > 0)) {
            root.activityOpacity = 1.0;
            silenceTimer.restart();
            if (root.visualizerStyle === "ribbon") {
                root.updateAudioBands();
            }
        }
    }

    implicitWidth: screenWidth
    implicitHeight: root.visualizerStyle === "ribbon" ? 320 : (maxBarHeight + 20)

    x: 0
    y: screenHeight - implicitHeight
    draggable: false

    // 1. Modern GPU Fluid Sound Ribbon Shader Mode
    ShaderEffect {
        id: ribbonShader
        anchors.fill: parent
        visible: root.visualizerStyle === "ribbon" && root.activityOpacity > 0.001
        opacity: root.activityOpacity

        Behavior on opacity {
            NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
        }

        property vector2d resolution: Qt.vector2d(Math.max(1, width), Math.max(1, height))
        property real time: root.time
        property color color1: root.waveColor1
        property color color2: root.waveColor2
        property color color3: root.waveColor3
        property vector4d audioBands0: root.audioBands0
        property vector4d audioBands1: root.audioBands1
        property vector4d audioBands2: root.audioBands2
        property vector4d audioBands3: root.audioBands3
        property real audioOverall: root.audioOverall
        property real amplitude: root.amplitudeMultiplier
        property real glowSpread: 0.03
        property real baseLineY: 1.0

        fragmentShader: Qt.resolvedUrl("../../shaders/audio_ribbon.frag.qsb")
    }

    // 2. Legacy Classic Bars Mode
    readonly property var colorPalette: {
        let p = []
        const c1 = Appearance.colors.colPrimary
        const c0 = Appearance.colors.colPrimaryContainer
        for (let i = 0; i <= 20; i++) {
            let t = i / 20.0
            p.push(Qt.rgba(
                c1.r * t + c0.r * (1.0 - t),
                c1.g * t + c0.g * (1.0 - t),
                c1.b * t + c0.b * (1.0 - t),
                1
            ))
        }
        return p
    }

    Row {
        id: classicBarsRow
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        spacing: root.barSpacing
        visible: root.visualizerStyle === "bars" && root.activityOpacity > 0.001
        opacity: root.activityOpacity

        Behavior on opacity {
            NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
        }

        Repeater {
            model: root.visualizerStyle === "bars" ? root.barCount : 0
            Rectangle {
                required property int index
                width: root.barWidth
                property real pointValue: {
                    const v = root.smoothedPoints[index] ?? 0
                    return Math.max(root.barWidth, (v / root.maxVisualizerValue) * root.maxBarHeight)
                }
                height: pointValue
                topLeftRadius: root.barWidth / 2
                topRightRadius: root.barWidth / 2
                anchors.bottom: parent.bottom

                // Instant table lookup for the gradient
                color: root.colorPalette[Math.min(20, Math.floor((pointValue / root.maxBarHeight) * 20))]
            }
        }
    }
}
