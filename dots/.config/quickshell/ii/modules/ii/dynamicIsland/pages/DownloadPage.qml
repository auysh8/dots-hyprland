import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.models
import qs.modules.common.widgets
import qs.services

Item {
    id: root
    anchors.fill: parent

    // =========================================================================
    // Material 3 Expressive Multi-Layer Semantic Roles (Strategy 1: Semantic Triad)
    // =========================================================================

    // 1. Hero Badge Colors (Primary Anchor)
    readonly property color heroContainerColor: {
        if (root.isCompleted) return Appearance.m3colors.m3successContainer;
        if (root.isInterrupted) return Appearance.colors.colErrorContainer;
        if (root.isPaused) return Appearance.colors.colSurfaceContainerHighest;
        return Appearance.colors.colPrimaryContainer;
    }
    readonly property color heroAccentColor: {
        if (root.isCompleted) return Appearance.m3colors.m3success;
        if (root.isInterrupted) return Appearance.colors.colError;
        if (root.isPaused) return Appearance.colors.colOnSurfaceVariant;
        return Appearance.colors.colPrimary;
    }

    // 2. Speed Pill Colors (Tertiary Role for Network Bandwidth)
    readonly property color speedPillColor: {
        if (root.isCompleted) return ColorUtils.applyAlpha(Appearance.m3colors.m3success, 0.18);
        if (root.isInterrupted) return ColorUtils.applyAlpha(Appearance.colors.colError, 0.18);
        if (root.isPaused) return ColorUtils.applyAlpha(Appearance.colors.colOnSurface, 0.10);
        return Appearance.colors.colTertiaryContainer;
    }
    readonly property color speedContentColor: {
        if (root.isCompleted) return Appearance.m3colors.m3success;
        if (root.isInterrupted) return Appearance.colors.colError;
        if (root.isPaused) return Appearance.colors.colOnSurfaceVariant;
        return Appearance.colors.colTertiary;
    }

    // 3. Storage & Context Pill Colors (Secondary Role for Volume / Disk Footprint)
    readonly property color dataPillColor: {
        if (root.isPaused || root.isCompleted || root.isInterrupted)
            return ColorUtils.applyAlpha(Appearance.colors.colSurfaceContainerHigh, 0.7);
        return Appearance.colors.colSecondaryContainer;
    }
    readonly property color dataContentColor: {
        if (root.isPaused || root.isCompleted || root.isInterrupted)
            return Appearance.colors.colOnSurface;
        return Appearance.colors.colOnSecondaryContainer;
    }
    readonly property color dataIconColor: {
        if (root.isPaused || root.isCompleted || root.isInterrupted)
            return Appearance.colors.colOnSurfaceVariant;
        return Appearance.colors.colSecondary;
    }

    // 4. Progress Scrubber & Percentage Badge Colors
    readonly property color progressHighlightColor: {
        if (root.isCompleted) return Appearance.m3colors.m3success;
        if (root.isInterrupted) return Appearance.colors.colError;
        if (root.isPaused) return Appearance.colors.colOnSurfaceVariant;
        return Appearance.colors.colPrimary;
    }
    readonly property color percentPillColor: {
        return ColorUtils.applyAlpha(progressHighlightColor, 0.16);
    }

    // Download States
    readonly property real progress: DownloadService.progress || 0
    readonly property bool isCompleted: DownloadService.status === "completed"
    readonly property bool isInterrupted: DownloadService.status === "interrupted"
    readonly property bool isPaused: DownloadService.status === "paused" || (!DownloadService.active && !isCompleted && !isInterrupted)

    // Decoded filename
    readonly property string displayFilename: {
        let name = DownloadService.filename || "No active download";
        return decodeURIComponent(name);
    }

    // Telemetry string: e.g. "1.6 / 2.4 GB" or "45s left"
    readonly property string telemetrySizeOrEta: {
        if (DownloadService.downloadedSize && DownloadService.totalSize)
            return DownloadService.downloadedSize + " / " + DownloadService.totalSize;
        if (DownloadService.eta && !root.isPaused && !root.isCompleted)
            return DownloadService.eta + " left";
        if (DownloadService.count > 1)
            return DownloadService.count + " active";
        if (root.isCompleted)
            return "Click to open folder";
        if (root.isPaused)
            return "Click to resume";
        return Math.round(root.progress * 100) + "% completed";
    }

    implicitHeight: Math.max(contentRow.implicitHeight + 16, 92)

    // Process to open downloads folder
    Process {
        id: openFolderProc
        command: ["sh", "-c", "xdg-open " + (DownloadService.targetDir || "$HOME/Downloads")]
    }

    // Process to dismiss/clear finished download
    Process {
        id: dismissProc
        command: ["python3", "-c", "import json; open('/tmp/quickshell_downloads.json','w').write(json.dumps({'active': False, 'status': 'idle'}))"]
    }

    // Global card click area (opens folder, resumes, or dismisses)
    MouseArea {
        id: cardMouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.isPaused) {
                DownloadService.togglePause();
            } else {
                openFolderProc.running = true;
                if (root.isCompleted) {
                    dismissProc.running = true;
                }
            }
        }
    }

    // Main Content: RowLayout with Left Hero Badge and Right Details
    RowLayout {
        id: contentRow
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 4
        anchors.bottomMargin: 6
        spacing: 14

        // ================= 1. Large M3 Hero Shape Badge (Matches Idle, Pomodoro, Stopwatch) =================
        Item {
            id: heroBadge
            implicitWidth: 76
            implicitHeight: 76
            Layout.preferredWidth: 76
            Layout.preferredHeight: 76
            Layout.alignment: Qt.AlignVCenter

            scale: cardMouseArea.pressed ? 0.92 : (cardMouseArea.containsMouse ? 1.05 : 1.0)
            Behavior on scale {
                NumberAnimation { duration: 250; easing.type: Easing.OutBack }
            }

            MaterialShape {
                id: shapeBackground
                anchors.fill: parent
                implicitSize: 76
                color: root.heroContainerColor
                shape: {
                    if (root.isCompleted) return MaterialShape.Shape.VerySunny;
                    if (root.isInterrupted) return MaterialShape.Shape.Boom;
                    if (root.isPaused) return MaterialShape.Shape.Clover4Leaf;
                    return MaterialShape.Shape.Cookie4Sided;
                }

                animation: NumberAnimation {
                    duration: Appearance.animation.elementMove.duration
                    easing.type: Appearance.animation.elementMove.type
                    easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                }

                NumberAnimation on rotation {
                    from: 0
                    to: 360
                    duration: 20000
                    loops: Animation.Infinite
                    running: root.visible && DownloadService.active && !root.isCompleted && !root.isPaused && !root.isInterrupted
                }

                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
            }

            MaterialSymbol {
                id: heroIcon
                anchors.centerIn: parent
                text: {
                    if (root.isCompleted) return "check";
                    if (root.isInterrupted) return "priority_high";
                    if (root.isPaused) return "pause";
                    return "download";
                }
                iconSize: 32
                fill: 1
                color: root.heroAccentColor
            }
        }

        // ================= 2. Right Side: Filename, Telemetry & Full-Width Scrubber =================
        ColumnLayout {
            id: detailsCol
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 5

            // Filename (Clickable to reveal in folder)
            StyledText {
                Layout.fillWidth: true
                text: root.displayFilename
                font.pixelSize: 13
                font.weight: Font.Bold
                color: cardMouseArea.containsMouse ? root.heroAccentColor : Appearance.colors.colOnSurface
                elide: Text.ElideRight
                maximumLineCount: 1

                Behavior on color {
                    ColorAnimation { duration: 150 }
                }
            }

            // Subtitle: Material 3 Expressive Telemetry Pills (Borderless)
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                // Pill 1: State / Speed Pill (Tertiary Network Role)
                Item {
                    implicitHeight: 22
                    implicitWidth: speedRow.implicitWidth + 16
                    Layout.preferredHeight: 22
                    Layout.preferredWidth: speedRow.implicitWidth + 16

                    Rectangle {
                        anchors.fill: parent
                        radius: 11
                        color: root.speedPillColor

                        Behavior on color {
                            ColorAnimation { duration: 250 }
                        }
                    }

                    RowLayout {
                        id: speedRow
                        anchors.centerIn: parent
                        spacing: 4

                        MaterialSymbol {
                            text: {
                                if (root.isCompleted) return "check_circle";
                                if (root.isInterrupted) return "error";
                                if (root.isPaused) return "pause_circle";
                                return "bolt";
                            }
                            iconSize: 13
                            fill: 1
                            color: root.speedContentColor
                        }

                        StyledText {
                            text: {
                                if (root.isCompleted) return "Completed";
                                if (root.isInterrupted) return "Interrupted";
                                if (root.isPaused) return "Paused";
                                if (DownloadService.speed && DownloadService.speed !== "Unknown")
                                    return DownloadService.speed;
                                return "Downloading";
                            }
                            font.pixelSize: 11
                            font.weight: Font.SemiBold
                            font.features: { "tnum": 1 }
                            color: root.speedContentColor
                        }
                    }
                }

                // Pill 2: Size / ETA / Context Pill (Secondary Volume Role)
                Item {
                    implicitHeight: 22
                    implicitWidth: dataRow.implicitWidth + 16
                    Layout.preferredHeight: 22
                    Layout.preferredWidth: dataRow.implicitWidth + 16

                    Rectangle {
                        anchors.fill: parent
                        radius: 11
                        color: root.dataPillColor

                        Behavior on color {
                            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                        }
                    }

                    RowLayout {
                        id: dataRow
                        anchors.centerIn: parent
                        spacing: 4

                        MaterialSymbol {
                            text: {
                                if (root.isCompleted) return "folder_open";
                                if (root.isPaused) return "play_arrow";
                                if (DownloadService.eta && !root.isCompleted && !root.isPaused) return "schedule";
                                return "hard_drive";
                            }
                            iconSize: 12
                            fill: 1
                            color: root.dataIconColor
                        }

                        StyledText {
                            text: root.telemetrySizeOrEta
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            font.features: { "tnum": 1 }
                            color: root.dataContentColor
                        }
                    }
                }

                Item { Layout.fillWidth: true }
            }

            // Progress Bar + Percentage Readout Pill
            RowLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 8

                StyledProgressBar {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 8
                    valueBarHeight: 6
                    value: root.progress
                    highlightColor: root.progressHighlightColor
                    trackColor: ColorUtils.applyAlpha(Appearance.colors.colOnSurface, 0.18)
                    showStopPoint: false
                    wavy: DownloadService.active && !root.isCompleted && !root.isPaused
                    animateWave: wavy
                }

                // Micro-pill for Percentage
                Item {
                    implicitHeight: 20
                    implicitWidth: pctText.implicitWidth + 14
                    Layout.preferredHeight: 20
                    Layout.preferredWidth: pctText.implicitWidth + 14

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: root.percentPillColor

                        Behavior on color {
                            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                        }
                    }

                    StyledText {
                        id: pctText
                        anchors.centerIn: parent
                        text: root.isCompleted ? "100%" : Math.round(root.progress * 100) + "%"
                        font.pixelSize: 11
                        font.weight: Font.Black
                        font.family: Appearance.font.family.main
                        font.features: { "tnum": 1 }
                        color: root.progressHighlightColor
                    }
                }
            }
        }
    }
}
