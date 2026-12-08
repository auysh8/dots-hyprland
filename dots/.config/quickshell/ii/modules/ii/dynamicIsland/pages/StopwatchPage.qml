import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.models
import qs.modules.common.widgets
import qs.services

Item {
    id: stopwatchPageRoot
    anchors.fill: parent

    // Properties & Theming
    readonly property bool isRunning: TimerService.stopwatchRunning
    readonly property bool hasElapsed: TimerService.stopwatchTime > 0
    readonly property color containerColor: Appearance.colors.colTertiaryContainer
    readonly property color contentColor: Appearance.colors.colOnTertiaryContainer
    readonly property color accentColor: Appearance.colors.colTertiary
    readonly property color onAccentColor: Appearance.colors.colOnTertiary

    implicitHeight: Math.max(mainRow.implicitHeight + 16, 100)

    RowLayout {
        id: mainRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 14

        // 1. Left Side: Material Shape Hero Container (76x76px Sunny / Cookie)
        Item {
            id: heroContainer
            Layout.preferredWidth: 76
            Layout.preferredHeight: 76
            implicitWidth: 76
            implicitHeight: 76
            Layout.alignment: Qt.AlignVCenter

            scale: heroMouseArea.pressed ? 0.92 : (heroMouseArea.containsMouse ? 1.05 : 1.0)
            Behavior on scale {
                NumberAnimation { duration: 250; easing.type: Easing.OutBack }
            }

            MaterialShape {
                id: shapeBackground
                anchors.fill: parent
                implicitSize: 76
                color: stopwatchPageRoot.containerColor
                shape: stopwatchPageRoot.isRunning ? MaterialShape.Shape.Sunny : MaterialShape.Shape.Cookie4Sided
                animation: NumberAnimation {
                    duration: Appearance.animation.elementMove.duration
                    easing.type: Appearance.animation.elementMove.type
                    easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                }

                NumberAnimation on rotation {
                    from: 0
                    to: 360
                    duration: 18000
                    loops: Animation.Infinite
                    running: stopwatchPageRoot.visible && stopwatchPageRoot.isRunning
                }

                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
            }

            MaterialSymbol {
                id: heroSymbol
                anchors.centerIn: parent
                text: "timer"
                iconSize: 32
                fill: 1
                color: stopwatchPageRoot.accentColor
            }

            MouseArea {
                id: heroMouseArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: TimerService.toggleStopwatch()
            }
        }

        // 2. Right Side: Time Digits, Lap Chip, and Tactile ButtonGroup
        ColumnLayout {
            id: detailsCol
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 8

            // Header Row: Time digits on left, Lap context pill on right
            RowLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter

                Row {
                    spacing: 2
                    Layout.alignment: Qt.AlignBaseline

                    StyledText {
                        id: mainTime
                        text: {
                            let t = Math.floor(TimerService.stopwatchTime / 100);
                            let m = Math.floor(t / 60).toString().padStart(2, '0');
                            let s = Math.floor(t % 60).toString().padStart(2, '0');
                            return m + ":" + s;
                        }
                        font.pixelSize: 30
                        font.weight: Font.Black
                        font.features: { "tnum": 1 }
                        color: Appearance.colors.colOnSurface
                    }

                    StyledText {
                        anchors.baseline: mainTime.baseline
                        text: "." + Math.floor((TimerService.stopwatchTime % 100)).toString().padStart(2, '0')
                        font.pixelSize: 17
                        font.weight: Font.Bold
                        font.features: { "tnum": 1 }
                        color: stopwatchPageRoot.accentColor
                        opacity: 0.9
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                // Lap Capsule Pill (compact latest lap split, never overflows island width)
                Rectangle {
                    Layout.maximumWidth: 112
                    implicitHeight: 28
                    implicitWidth: Math.min(lapRow.implicitWidth + 16, 112)
                    radius: 14
                    clip: true
                    color: (TimerService.stopwatchLaps && TimerService.stopwatchLaps.length > 0)
                        ? Appearance.colors.colSecondaryContainer
                        : Appearance.colors.colSurfaceContainerHigh

                    Behavior on color {
                        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                    }

                    Row {
                        id: lapRow
                        anchors.centerIn: parent
                        spacing: 5

                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "flag"
                            iconSize: 13
                            fill: 1
                            color: (TimerService.stopwatchLaps && TimerService.stopwatchLaps.length > 0)
                                ? Appearance.colors.colOnSecondaryContainer
                                : stopwatchPageRoot.accentColor
                        }

                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: {
                                const laps = TimerService.stopwatchLaps;
                                if (laps && laps.length > 0) {
                                    const last = laps[laps.length - 1];
                                    const t = Math.floor(last / 100);
                                    const m = Math.floor(t / 60).toString().padStart(2, '0');
                                    const s = Math.floor(t % 60).toString().padStart(2, '0');
                                    return "#" + laps.length + " " + m + ":" + s;
                                }
                                return "Lap 1";
                            }
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                            color: (TimerService.stopwatchLaps && TimerService.stopwatchLaps.length > 0)
                                ? Appearance.colors.colOnSecondaryContainer
                                : Appearance.colors.colOnSurfaceVariant
                        }
                    }
                }
            }

            // Controls Row (M3 ButtonGroup with expressive shape morph & tactile feedback)
            ButtonGroup {
                id: stopwatchButtonGroup
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                spacing: 6
                padding: 0

                // Main Play / Pause / Resume Pill Button (morphs pill <-> expressive squircle)
                GroupButton {
                    id: playActionBtn
                    Layout.fillWidth: true
                    baseWidth: Math.floor((parent.width - 12) * 0.52)
                    baseHeight: 32
                    clickedWidth: baseWidth + 10
                    buttonRadius: stopwatchPageRoot.isRunning ? 10 : 16
                    buttonRadiusPressed: 8
                    bounce: true

                    colBackground: stopwatchPageRoot.isRunning ? stopwatchPageRoot.accentColor : Appearance.colors.colTertiaryContainer
                    colBackgroundHover: ColorUtils.mix(colBackground, stopwatchPageRoot.isRunning ? stopwatchPageRoot.onAccentColor : Appearance.colors.colOnSurface, 0.88)
                    colBackgroundActive: ColorUtils.mix(colBackground, stopwatchPageRoot.isRunning ? stopwatchPageRoot.onAccentColor : Appearance.colors.colOnSurface, 0.72)

                    onClicked: TimerService.toggleStopwatch()

                    contentItem: Row {
                        anchors.centerIn: parent
                        spacing: 6

                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: stopwatchPageRoot.isRunning ? "pause" : "play_arrow"
                            iconSize: 17
                            fill: 1
                            color: stopwatchPageRoot.isRunning ? stopwatchPageRoot.onAccentColor : Appearance.colors.colOnTertiaryContainer
                        }

                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: stopwatchPageRoot.isRunning ? "Pause" : (stopwatchPageRoot.hasElapsed ? "Resume" : "Start")
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            color: stopwatchPageRoot.isRunning ? stopwatchPageRoot.onAccentColor : Appearance.colors.colOnTertiaryContainer
                        }
                    }
                }

                // Lap Button (Always present in layout, disabled/dimmed when paused)
                GroupButton {
                    id: lapBtn
                    Layout.fillWidth: true
                    baseWidth: Math.floor((parent.width - 12) * 0.24)
                    baseHeight: 32
                    clickedWidth: baseWidth + 10
                    buttonRadius: 16
                    buttonRadiusPressed: 11
                    bounce: true
                    enabled: stopwatchPageRoot.isRunning
                    opacity: stopwatchPageRoot.isRunning ? 1.0 : 0.45

                    Behavior on opacity {
                        NumberAnimation { duration: 180 }
                    }

                    colBackground: Appearance.colors.colSecondaryContainer
                    colBackgroundHover: ColorUtils.mix(colBackground, Appearance.colors.colOnSurface, 0.88)
                    colBackgroundActive: ColorUtils.mix(colBackground, Appearance.colors.colOnSurface, 0.72)

                    onClicked: TimerService.stopwatchRecordLap()

                    contentItem: MaterialSymbol {
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: "flag"
                        iconSize: 16
                        fill: 1
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                }

                // Reset Button (Enabled when elapsed)
                GroupButton {
                    id: resetBtn
                    Layout.fillWidth: true
                    baseWidth: Math.floor((parent.width - 12) * 0.24)
                    baseHeight: 32
                    clickedWidth: baseWidth + 10
                    buttonRadius: 16
                    buttonRadiusPressed: 11
                    bounce: true
                    enabled: stopwatchPageRoot.hasElapsed
                    opacity: stopwatchPageRoot.hasElapsed ? 1.0 : 0.45

                    Behavior on opacity {
                        NumberAnimation { duration: 180 }
                    }

                    colBackground: Appearance.colors.colSecondaryContainer
                    colBackgroundHover: ColorUtils.mix(colBackground, Appearance.colors.colOnSurface, 0.88)
                    colBackgroundActive: ColorUtils.mix(colBackground, Appearance.colors.colOnSurface, 0.72)

                    onClicked: TimerService.stopwatchReset()

                    contentItem: MaterialSymbol {
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: "restart_alt"
                        iconSize: 16
                        fill: 1
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                }
            }
        }
    }
}
