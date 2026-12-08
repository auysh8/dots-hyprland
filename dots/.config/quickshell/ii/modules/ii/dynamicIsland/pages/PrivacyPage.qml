import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.models
import qs.modules.common.widgets
import qs.services

Item {
    id: root
    anchors.fill: parent

    readonly property bool hasCam: Privacy.camActive
    readonly property bool hasMic: Privacy.micActive
    readonly property bool hasScreen: Privacy.screenSharing
    readonly property bool isMuted: Privacy.micMuted

    // Camera Semantic Colors (M3 Success role)
    readonly property color camColor: Appearance.m3colors.m3success
    readonly property color camContainerColor: Appearance.m3colors.m3successContainer
    readonly property color camOnContainerColor: Appearance.m3colors.m3onSuccessContainer

    // Microphone Semantic Colors (M3 Tertiary role when active, Error role when muted)
    readonly property color micColor: isMuted ? Appearance.colors.colError : Appearance.colors.colTertiary
    readonly property color micContainerColor: isMuted ? Appearance.colors.colErrorContainer : Appearance.colors.colTertiaryContainer
    readonly property color micOnContainerColor: isMuted ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnTertiaryContainer

    // Active Hero Colors for Single Hardware
    readonly property color heroColor: {
        if (hasCam) return camColor;
        if (hasMic) return micColor;
        if (hasScreen) return Appearance.colors.colSecondary;
        return Appearance.colors.colPrimary;
    }
    readonly property color heroContainerColor: {
        if (hasCam) return camContainerColor;
        if (hasMic) return micContainerColor;
        if (hasScreen) return Appearance.colors.colSecondaryContainer;
        return Appearance.colors.colPrimaryContainer;
    }
    readonly property color heroOnContainerColor: {
        if (hasCam) return camOnContainerColor;
        if (hasMic) return micOnContainerColor;
        if (hasScreen) return Appearance.colors.colOnSecondaryContainer;
        return Appearance.colors.colOnPrimaryContainer;
    }

    implicitHeight: Math.max((root.hasCam && root.hasMic) ? dualRow.implicitHeight + 16 : contentRow.implicitHeight + 16, 92)

    // =========================================================================
    // CASE A: DUAL HARDWARE ACTIVE (Camera + Mic) -> Symmetrical Bento Cards
    // =========================================================================
    RowLayout {
        id: dualRow
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        anchors.topMargin: 4
        anchors.bottomMargin: 6
        spacing: 8
        visible: root.hasCam && root.hasMic

        // Left Bento Card: Camera
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            implicitHeight: 82
            radius: Appearance.rounding.large
            color: Appearance.colors.colSurfaceContainerHigh
            clip: true

            RowLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 10

                // Camera Mini Shape Badge (46px - Smooth 6-sided Aperture)
                Item {
                    implicitWidth: 46
                    implicitHeight: 46
                    Layout.preferredWidth: 46
                    Layout.preferredHeight: 46
                    Layout.alignment: Qt.AlignVCenter

                    MaterialShape {
                        anchors.fill: parent
                        implicitSize: 46
                        shape: MaterialShape.Shape.Cookie6Sided
                        color: root.camContainerColor
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "videocam"
                        iconSize: 22
                        fill: 1
                        color: root.camColor
                    }
                }

                // Camera Info Column
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 3

                    StyledText {
                        Layout.fillWidth: true
                        text: Privacy.camAppName || "Camera"
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.Bold
                        color: Appearance.colors.colOnLayer0
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        spacing: 5

                        Item {
                            Layout.alignment: Qt.AlignVCenter
                            width: 6
                            height: 6

                            Rectangle {
                                anchors.centerIn: parent
                                width: 4
                                height: 4
                                radius: 2
                                color: root.camColor
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: 8
                                height: 8
                                radius: 4
                                color: ColorUtils.applyAlpha(root.camColor, 0.4)

                                SequentialAnimation on scale {
                                    loops: Animation.Infinite
                                    running: root.hasCam && root.visible
                                    NumberAnimation { from: 0.7; to: 1.4; duration: 1000; easing.type: Easing.InOutSine }
                                    NumberAnimation { from: 1.4; to: 0.7; duration: 1000; easing.type: Easing.InOutSine }
                                }
                            }
                        }

                        StyledText {
                            text: "Streaming"
                            font.pixelSize: 10
                            font.weight: Font.SemiBold
                            color: root.camColor
                        }
                    }
                }
            }
        }

        // Right Bento Card: Microphone (Clickable to Mute/Unmute)
        Rectangle {
            id: micBentoCard
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            implicitHeight: 82
            radius: Appearance.rounding.large
            color: root.isMuted
                ? ColorUtils.applyAlpha(Appearance.colors.colErrorContainer, 0.45)
                : (micBentoMouse.containsMouse
                    ? Appearance.colors.colSurfaceContainerHighest
                    : Appearance.colors.colSurfaceContainerHigh)
            clip: true

            Behavior on color { ColorAnimation { duration: 180 } }

            MouseArea {
                id: micBentoMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Privacy.toggleMicMute()
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 10

                // Mic Mini Shape Badge (46px - Smooth Clover4Leaf or Cookie4Sided)
                Item {
                    implicitWidth: 46
                    implicitHeight: 46
                    Layout.preferredWidth: 46
                    Layout.preferredHeight: 46
                    Layout.alignment: Qt.AlignVCenter

                    scale: micBentoMouse.pressed ? 0.92 : (micBentoMouse.containsMouse ? 1.05 : 1.0)
                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }

                    MaterialShape {
                        anchors.fill: parent
                        implicitSize: 46
                        shape: root.isMuted ? MaterialShape.Shape.Clover4Leaf : MaterialShape.Shape.Cookie4Sided
                        color: root.micContainerColor

                        animation: NumberAnimation {
                            duration: 250
                            easing.type: Easing.OutCubic
                        }

                        Behavior on color {
                            ColorAnimation { duration: 200 }
                        }
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: root.isMuted ? "mic_off" : "mic"
                        iconSize: 22
                        fill: 1
                        color: root.micColor

                        Behavior on color {
                            ColorAnimation { duration: 200 }
                        }
                    }
                }

                // Mic Info Column
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 3

                    StyledText {
                        Layout.fillWidth: true
                        text: Privacy.micAppName || "Microphone"
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.Bold
                        color: Appearance.colors.colOnLayer0
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        spacing: 5

                        // Equalizer bars when unmuted
                        Row {
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 1.5
                            visible: !root.isMuted

                            Repeater {
                                model: 3
                                Rectangle {
                                    width: 2.2
                                    readonly property real minH: index === 1 ? 4 : 2.5
                                    readonly property real maxH: index === 1 ? 10 : 6
                                    readonly property real level: (Privacy.micLevels.length > index ? Privacy.micLevels[index] : 0) / 100.0
                                    height: minH + level * (maxH - minH)
                                    anchors.verticalCenter: parent.verticalCenter
                                    radius: 1.1
                                    color: root.micColor

                                    Behavior on height {
                                        NumberAnimation {
                                            duration: 65
                                            easing.type: Easing.OutCubic
                                        }
                                    }
                                }
                            }
                        }

                        // Pulsing red dot when muted
                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            width: 5
                            height: 5
                            radius: 2.5
                            color: Appearance.colors.colError
                            visible: root.isMuted
                        }

                        StyledText {
                            text: root.isMuted ? "Muted" : "Active"
                            font.pixelSize: 10
                            font.weight: Font.SemiBold
                            color: root.micColor
                        }
                    }
                }

                // Mini Mute Toggle Glyph
                MaterialSymbol {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.rightMargin: 2
                    text: root.isMuted ? "mic" : "mic_off"
                    iconSize: 16
                    color: root.isMuted ? Appearance.colors.colError : Appearance.colors.colSubtext
                    opacity: micBentoMouse.containsMouse ? 1.0 : 0.6
                }
            }
        }
    }

    // =========================================================================
    // CASE B: SINGLE HARDWARE ACTIVE (Camera OR Mic OR Screen) -> Full M3 Hero
    // =========================================================================
    RowLayout {
        id: contentRow
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 4
        anchors.bottomMargin: 6
        spacing: 14
        visible: !(root.hasCam && root.hasMic)

        // 1. 76px M3 Expressive Hero Shape Badge (Matches Idle, Pomodoro, Stopwatch, Download)
        Item {
            id: heroBadge
            implicitWidth: 76
            implicitHeight: 76
            Layout.preferredWidth: 76
            Layout.preferredHeight: 76
            Layout.alignment: Qt.AlignVCenter

            scale: heroMouseArea.pressed ? 0.92 : (heroMouseArea.containsMouse ? 1.05 : 1.0)
            Behavior on scale {
                NumberAnimation { duration: 250; easing.type: Easing.OutBack }
            }

            MaterialShape {
                id: heroShape
                anchors.fill: parent
                implicitSize: 76
                color: root.heroContainerColor
                shape: {
                    if (root.hasCam) return MaterialShape.Shape.Cookie6Sided;
                    if (root.hasMic) return root.isMuted ? MaterialShape.Shape.Clover4Leaf : MaterialShape.Shape.Cookie4Sided;
                    if (root.hasScreen) return MaterialShape.Shape.Cookie6Sided;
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
                    duration: 28000
                    loops: Animation.Infinite
                    running: root.visible && (root.hasCam || (root.hasMic && !root.isMuted) || root.hasScreen)
                }

                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
            }

            MaterialSymbol {
                id: heroIcon
                anchors.centerIn: parent
                text: {
                    if (root.hasCam) return "videocam";
                    if (root.hasMic) return root.isMuted ? "mic_off" : "mic";
                    if (root.hasScreen) return "screen_share";
                    return "security";
                }
                iconSize: 32
                fill: 1
                color: root.heroColor

                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
            }

            // Click hero badge to toggle mic mute (if mic is active)
            MouseArea {
                id: heroMouseArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: root.hasMic ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: {
                    if (root.hasMic) {
                        Privacy.toggleMicMute();
                    }
                }
            }
        }

        // 2. Middle Details Column with Integrated Action Button
        ColumnLayout {
            id: detailsCol
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 3

            // Top Line: App Name + Action Button (Mute/Unmute or Protected Shield)
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                StyledText {
                    Layout.fillWidth: true
                    text: {
                        if (root.hasCam) return Privacy.camAppName || "Camera";
                        if (root.hasMic) return Privacy.micAppName || "Microphone";
                        if (root.hasScreen) return "Display Server";
                        return "Active Session";
                    }
                    font.pixelSize: 14
                    font.weight: Font.Bold
                    color: Appearance.colors.colOnLayer0
                    elide: Text.ElideRight
                }

                // Ripple Button for Mute / Unmute (Expressive pill <-> squircle morph)
                RippleButton {
                    id: muteActionBtn
                    visible: root.hasMic
                    implicitWidth: Math.max(76, muteBtnContent.implicitWidth + 18)
                    implicitHeight: 26
                    buttonRadius: root.isMuted ? 9 : 13
                    buttonRadiusPressed: 8
                    toggled: root.isMuted

                    colBackground: Appearance.colors.colSurfaceContainerHigh
                    colBackgroundHover: Appearance.colors.colSurfaceContainerHighest
                    colBackgroundToggled: Appearance.colors.colError
                    colBackgroundToggledHover: ColorUtils.mix(Appearance.colors.colError, "#ffffff", 0.9)
                    colRipple: ColorUtils.applyAlpha(Appearance.colors.colOnSurface, 0.2)
                    colRippleToggled: ColorUtils.applyAlpha(Appearance.colors.colOnError, 0.25)

                    onClicked: Privacy.toggleMicMute()

                    contentItem: Row {
                        id: muteBtnContent
                        anchors.centerIn: parent
                        spacing: 4

                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.isMuted ? "mic" : "mic_off"
                            iconSize: 13
                            fill: 1
                            color: root.isMuted ? Appearance.colors.colOnError : Appearance.colors.colOnSurface
                        }

                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.isMuted ? "Unmute" : "Mute"
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: root.isMuted ? Appearance.colors.colOnError : Appearance.colors.colOnSurface
                        }
                    }
                }

                // Protected Badge (for Camera only)
                Rectangle {
                    id: shieldProtectionBadge
                    visible: !root.hasMic && root.hasCam
                    implicitWidth: shieldContent.implicitWidth + 14
                    implicitHeight: 24
                    radius: 12
                    color: ColorUtils.applyAlpha(root.camContainerColor, 0.75)

                    Row {
                        id: shieldContent
                        anchors.centerIn: parent
                        spacing: 3

                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "verified_user"
                            iconSize: 12
                            fill: 1
                            color: root.camColor
                        }

                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Protected"
                            font.pixelSize: 10
                            font.weight: Font.SemiBold
                            color: root.camColor
                        }
                    }
                }
            }

            // Status Subtitle
            StyledText {
                Layout.fillWidth: true
                text: {
                    if (root.hasCam) return "Camera Active";
                    if (root.hasMic) return root.isMuted ? "Microphone Muted" : "Microphone Active";
                    if (root.hasScreen) return "Screen Sharing Active";
                    return "Privacy Guard";
                }
                font.pixelSize: 11
                font.weight: Font.SemiBold
                color: root.heroColor
                elide: Text.ElideRight

                Behavior on color {
                    ColorAnimation { duration: 200 }
                }
            }

            // Tonal Borderless Telemetry Pills Row
            RowLayout {
                spacing: 6

                // Pill 1: Live Activity Indicator (Audio Equalizer, Pulsing Red Dot, or Pulsing Green Dot)
                Rectangle {
                    implicitWidth: pill1Content.implicitWidth + 14
                    implicitHeight: 22
                    radius: Appearance.rounding.small
                    color: ColorUtils.applyAlpha(root.heroColor, 0.16)

                    RowLayout {
                        id: pill1Content
                        anchors.centerIn: parent
                        spacing: 5

                        // 3-Bar Equalizer for Active Mic
                        Row {
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 1.5
                            visible: root.hasMic && !root.isMuted

                            Repeater {
                                model: 3
                                Rectangle {
                                    width: 2.2
                                    readonly property real minH: index === 1 ? 5 : 3
                                    readonly property real maxH: index === 1 ? 13 : 8.5
                                    readonly property real level: (Privacy.micLevels.length > index ? Privacy.micLevels[index] : 0) / 100.0
                                    height: minH + level * (maxH - minH)
                                    anchors.verticalCenter: parent.verticalCenter
                                    radius: 1.1
                                    color: root.heroColor

                                    Behavior on height {
                                        NumberAnimation {
                                            duration: 65
                                            easing.type: Easing.OutCubic
                                        }
                                    }
                                }
                            }
                        }

                        // Pulsing Dot for Camera or Muted Mic
                        Item {
                            Layout.alignment: Qt.AlignVCenter
                            width: 8
                            height: 8
                            visible: !root.hasMic || root.isMuted

                            Rectangle {
                                anchors.centerIn: parent
                                width: 4.5
                                height: 4.5
                                radius: 2.25
                                color: root.heroColor
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: 8
                                height: 8
                                radius: 4
                                color: ColorUtils.applyAlpha(root.heroColor, 0.4)

                                SequentialAnimation on scale {
                                    loops: Animation.Infinite
                                    running: root.visible
                                    NumberAnimation { from: 0.7; to: 1.4; duration: 1000; easing.type: Easing.InOutSine }
                                    NumberAnimation { from: 1.4; to: 0.7; duration: 1000; easing.type: Easing.InOutSine }
                                }
                                SequentialAnimation on opacity {
                                    loops: Animation.Infinite
                                    running: root.visible
                                    NumberAnimation { from: 0.7; to: 0.0; duration: 1000; easing.type: Easing.InOutSine }
                                    NumberAnimation { from: 0.0; to: 0.7; duration: 1000; easing.type: Easing.InOutSine }
                                }
                            }
                        }

                        StyledText {
                            Layout.alignment: Qt.AlignVCenter
                            text: {
                                if (root.hasMic && !root.isMuted) return "Capturing";
                                if (root.hasMic && root.isMuted) return "Input Silenced";
                                if (root.hasCam) return "Broadcasting";
                                return "Streaming";
                            }
                            font.pixelSize: 10
                            font.weight: Font.SemiBold
                            color: root.heroColor
                        }
                    }
                }
            }
        }
    }
}
