import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Io
import Qt5Compat.GraphicalEffects
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.models

import "media_color_cache.js" as MediaColorCache

Item {
    id: root
    clip: false
    implicitHeight: mainLayout.implicitHeight + 10

    // Player switching
    readonly property var availablePlayers: MprisController.players
    readonly property MprisPlayer activePlayer: MprisController.activePlayer
    property bool showPlayerPicker: false

    // Vinyl Record Mode & Continuous Rotation Physics
    property bool vinylMode: false
    readonly property bool isPlayingTrack: Boolean((timelinePlayer && timelinePlayer.isPlaying) || (activePlayer && activePlayer.isPlaying))
    property real vinylRotation: 0

    NumberAnimation {
        id: vinylSpinAnimation
        target: root
        property: "vinylRotation"
        from: 0
        to: 360
        duration: 5500
        loops: Animation.Infinite
        running: root.vinylMode
        paused: !root.isPlayingTrack
    }

    function splitTrackMeta(rawTitle, rawArtist) {
        const title = rawTitle || ""
        const artist = rawArtist || ""
        if (artist.length > 0) return { title: title, artist: artist }

        const dotSep = title.indexOf(" • ")
        if (dotSep > 0 && dotSep < title.length - 3)
            return { title: title.slice(0, dotSep), artist: title.slice(dotSep + 3) }

        const dashSep = title.indexOf(" - ")
        if (dashSep > 0 && dashSep < title.length - 3)
            return { title: title.slice(0, dashSep), artist: title.slice(dashSep + 3) }

        return { title: title, artist: "" }
    }

    function formatTime(seconds, fallback = "0:00") {
        if (!seconds || isNaN(seconds) || seconds <= 0) return fallback;
        seconds = Math.floor(seconds);
        const hours = Math.floor(seconds / 3600);
        const mins = Math.floor((seconds % 3600) / 60);
        const secs = seconds % 60;
        if (hours > 0) {
            return hours + ":" + (mins < 10 ? "0" : "") + mins + ":" + (secs < 10 ? "0" : "") + secs;
        }
        return mins + ":" + (secs < 10 ? "0" : "") + secs;
    }

    function getPlayerLength(player) {
        if (!player) return 0;
        if (player.length && !isNaN(player.length) && player.length > 0) {
            return player.length;
        }
        const raw = player.metadata ? player.metadata["mpris:length"] : null;
        if (raw !== undefined && raw !== null) {
            const num = Number(raw);
            if (!isNaN(num) && num > 0) {
                return num / 1000000;
            }
        }
        return 0;
    }

    function cycleLoopStatus() {
        if (!activePlayer || activePlayer.loopStatus === undefined) return;
        if (activePlayer.loopStatus === MprisLoopStatus.None) {
            activePlayer.loopStatus = MprisLoopStatus.Playlist;
        } else if (activePlayer.loopStatus === MprisLoopStatus.Playlist) {
            activePlayer.loopStatus = MprisLoopStatus.Track;
        } else {
            activePlayer.loopStatus = MprisLoopStatus.None;
        }
    }
    
    // Shared Media Color Context
    MediaArtColorContext {
        id: mediaContext
        activePlayer: root.activePlayer
    }

    // Art Handling mapped to mediaContext
    property string displayedArtFilePath: mediaContext.displayedArtFilePath

    // Color extraction from mediaContext
    property color contentColor: mediaContext.contentColor
    property color secondaryContentColor: mediaContext.secondaryContentColor
    property color pillColor: mediaContext.pillColor
    property color pillContentColor: mediaContext.pillContentColor
    property color backgroundColor: mediaContext.backgroundColor

    // Linked Timeline Player (for players like ytkew that delegate audio to mpv)
    readonly property MprisPlayer timelinePlayer: {
        const isYtkew = (activePlayer?.identity || "").toLowerCase().includes("ytkew");
        if (isYtkew) {
            for (let i = 0; i < availablePlayers.length; ++i) {
                const p = availablePlayers[i];
                const id = (p?.identity || "").toLowerCase();
                if (id.includes("mpv") && (p.isPlaying || p.trackTitle === activePlayer?.trackTitle)) {
                    return p;
                }
            }
        }
        return activePlayer;
    }

    // Interpolated Position Logic
    property real currentPosition: 0
    property real lastObservedRawPosition: 0
    property real lastRawPositionChangeTime: 0
    readonly property string activeTrackTitle: activePlayer?.trackTitle ?? ""
    readonly property real totalDuration: root.getPlayerLength(timelinePlayer) || root.getPlayerLength(activePlayer) || 0
    
    onActiveTrackTitleChanged: {
        root.currentPosition = timelinePlayer ? timelinePlayer.position : 0
        root.lastObservedRawPosition = root.currentPosition
        root.lastRawPositionChangeTime = Date.now()
    }

    onTimelinePlayerChanged: {
        if (timelinePlayer) {
            root.currentPosition = timelinePlayer.position
            root.lastObservedRawPosition = root.currentPosition
            root.lastRawPositionChangeTime = Date.now()
        }
    }

    Connections {
        target: timelinePlayer || null
        ignoreUnknownSignals: true
        function onPositionChanged() {
            if (timelinePlayer) {
                root.currentPosition = timelinePlayer.position
                root.lastObservedRawPosition = timelinePlayer.position
                root.lastRawPositionChangeTime = Date.now()
            }
        }
        function onPlaybackStateChanged() {
            if (timelinePlayer) {
                root.currentPosition = timelinePlayer.position
                root.lastObservedRawPosition = timelinePlayer.position
                root.lastRawPositionChangeTime = Date.now()
            }
        }
        function onTrackTitleChanged() {
            if (timelinePlayer) {
                root.currentPosition = timelinePlayer.position
                root.lastObservedRawPosition = timelinePlayer.position
                root.lastRawPositionChangeTime = Date.now()
            }
        }
        function onMetadataChanged() {
            if (timelinePlayer) {
                root.currentPosition = timelinePlayer.position
                root.lastObservedRawPosition = timelinePlayer.position
                root.lastRawPositionChangeTime = Date.now()
            }
        }
    }
    
    Timer {
        running: timelinePlayer && timelinePlayer.isPlaying
        interval: 20
        repeat: true
        property int tickCount: 0
        onTriggered: {
            let now = Date.now();
            let rawPos = timelinePlayer ? timelinePlayer.position : 0;
            if (Math.abs(rawPos - root.lastObservedRawPosition) >= 0.05) {
                root.lastObservedRawPosition = rawPos;
                root.lastRawPositionChangeTime = now;
            }

            // Only advance synthetic position if the timeline was observed moving within the last 3.5s
            // (prevents ghost/stuck player timers from running forever when player is frozen)
            let isAdvancing = (now - root.lastRawPositionChangeTime) < 3500;
            if (isAdvancing) {
                let dur = root.totalDuration;
                if (dur <= 0 || root.currentPosition < dur) {
                    root.currentPosition += 0.02;
                }
            }

            tickCount++;
            if (tickCount >= 50) {
                tickCount = 0;
                if (timelinePlayer) {
                    let diff = Math.abs(root.currentPosition - timelinePlayer.position);
                    if (diff > 0.5) {
                        root.currentPosition = timelinePlayer.position;
                    }
                }
            }
        }
    }

    Component.onCompleted: {
        if (timelinePlayer) {
            root.currentPosition = timelinePlayer.position
        }
    }

    ColumnLayout {
        id: mainLayout
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 2

        // Top Row: Album Art Card + Metadata & Player Chip
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            // Dedicated Album Art Card (Squircle with Vinyl Disc Morph)
            Item {
                id: albumArtWrapper
                Layout.preferredWidth: 54
                Layout.preferredHeight: 54
                Layout.alignment: Qt.AlignVCenter

                scale: artMouseArea.pressed ? 0.90 : (artMouseArea.containsMouse ? 1.06 : 1.0)
                Behavior on scale {
                    NumberAnimation { duration: 250; easing.type: Easing.OutBack }
                }

                // Rotating disc container
                Item {
                    id: rotatingDisc
                    anchors.fill: parent
                    rotation: root.vinylMode ? root.vinylRotation : 0

                    Behavior on rotation {
                        enabled: !root.vinylMode
                        NumberAnimation { duration: 450; easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        id: albumArtContainer
                        anchors.fill: parent
                        radius: root.vinylMode ? (width / 2) : 16
                        color: Appearance.colors.colLayer2

                        Behavior on radius {
                            NumberAnimation { duration: 400; easing.type: Easing.OutBack }
                        }

                        layer.enabled: true
                        layer.effect: OpacityMask {
                            maskSource: Rectangle {
                                width: albumArtContainer.width
                                height: albumArtContainer.height
                                radius: albumArtContainer.radius
                            }
                        }

                        Image {
                            id: coverArtImage
                            anchors.fill: parent
                            source: root.displayedArtFilePath
                            fillMode: Image.PreserveAspectCrop
                            opacity: (root.displayedArtFilePath !== "" && status === Image.Ready) ? 1.0 : 0.0
                            visible: opacity > 0.0
                            asynchronous: true

                            Behavior on opacity {
                                NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
                            }
                        }

                        // Fallback Icon
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "music_note"
                            iconSize: 26
                            fill: 1
                            color: root.secondaryContentColor
                            opacity: coverArtImage.opacity < 0.5 ? 1.0 : 0.0
                            visible: opacity > 0.0

                            Behavior on opacity {
                                NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
                            }
                        }

                        // Vinyl Grooves Sheen (subtle concentric rings)
                        Rectangle {
                            anchors.fill: parent
                            radius: parent.radius
                            color: "transparent"
                            border.width: 3
                            border.color: ColorUtils.applyAlpha("#000000", 0.35)
                            opacity: root.vinylMode ? 1.0 : 0.0
                            visible: opacity > 0.0

                            Behavior on opacity {
                                NumberAnimation { duration: 300 }
                            }

                            // Secondary inner groove ring
                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width * 0.74
                                height: parent.height * 0.74
                                radius: width / 2
                                color: "transparent"
                                border.width: 1
                                border.color: ColorUtils.applyAlpha("#ffffff", 0.22)
                            }
                        }

                        // Vinyl Center Label & Spindle Hole
                        Rectangle {
                            id: vinylCenterLabel
                            anchors.centerIn: parent
                            width: 20
                            height: 20
                            radius: 10
                            color: root.pillColor
                            opacity: root.vinylMode ? 1.0 : 0.0
                            visible: opacity > 0.0

                            Behavior on opacity {
                                NumberAnimation { duration: 300 }
                            }

                            // Center Spindle Cutout Hole
                            Rectangle {
                                anchors.centerIn: parent
                                width: 7
                                height: 7
                                radius: 3.5
                                color: Appearance.colors.colLayer0
                                border.width: 1
                                border.color: ColorUtils.applyAlpha(Appearance.colors.colOnSurface, 0.4)
                            }
                        }
                    }
                }

                // Interactive Tap to toggle Vinyl Mode
                MouseArea {
                    id: artMouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.vinylMode = !root.vinylMode;
                    }
                }
            }

            // Title + Artist + Source Badge
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 3

                // Title Row: Track Title + Player Pill Chip aligned horizontally
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    StyledText {
                        Layout.fillWidth: true
                        text: {
                            const meta = root.splitTrackMeta(activePlayer?.trackTitle || "", activePlayer?.trackArtist || "")
                            return meta.title || "No Media"
                        }
                        font.pixelSize: 16
                        font.weight: Font.Bold
                        color: root.contentColor
                        elide: Text.ElideRight
                    }

                    // Compact Player Badge
                    RippleButton {
                        id: playerBadge
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        implicitHeight: 30
                        implicitWidth: playerRow.implicitWidth + 20
                        buttonRadius: 15
                        pointingHandCursor: root.availablePlayers.length > 1

                        colBackground: ColorUtils.applyAlpha(root.contentColor, 0.10)
                        colBackgroundHover: ColorUtils.applyAlpha(root.contentColor, 0.20)
                        colRipple: root.contentColor
                        visible: root.availablePlayers.length > 0

                        onClicked: {
                            if (root.availablePlayers.length > 1) {
                                if (playerPickerPopup.opened) playerPickerPopup.close()
                                else playerPickerPopup.open()
                            }
                        }

                        contentItem: Row {
                            id: playerRow
                            spacing: 6

                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: {
                                    let name = (activePlayer?.identity || "").toLowerCase();
                                    if (name.includes("spotify")) return "music_note";
                                    if (name.includes("firefox") || name.includes("chrome")) return "language";
                                    if (name.includes("vlc") || name.includes("mpv")) return "movie";
                                    return "headphones";
                                }
                                iconSize: 15
                                fill: 1
                                color: root.secondaryContentColor
                            }

                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: activePlayer?.identity || "No Player"
                                color: root.secondaryContentColor
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }

                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: playerPickerPopup.opened ? "expand_less" : "expand_more"
                                iconSize: 14
                                fill: 1
                                color: root.secondaryContentColor
                                visible: root.availablePlayers.length > 1
                            }
                        }

                        Popup {
                            id: playerPickerPopup
                            y: playerBadge.height + 4
                            x: playerBadge.width - width
                            width: 180
                            padding: 6

                            enter: Transition {
                                NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 150; easing.type: Easing.OutCubic }
                                NumberAnimation { property: "scale"; from: 0.92; to: 1.0; duration: 250; easing.type: Easing.OutBack; easing.overshoot: 1.5 }
                            }
                            exit: Transition {
                                NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 150; easing.type: Easing.InCubic }
                                NumberAnimation { property: "scale"; from: 1.0; to: 0.92; duration: 150; easing.type: Easing.InCubic }
                            }
                            
                            transformOrigin: Item.TopRight

                            background: Item {
                                StyledRectangularShadow {
                                    target: popupBgRect
                                }

                                Rectangle {
                                    id: popupBgRect
                                    anchors.fill: parent
                                    radius: 12
                                    color: {
                                        let surfaceColor = (Appearance && Appearance.m3colors && Appearance.m3colors.m3surfaceContainerHigh) ? Appearance.m3colors.m3surfaceContainerHigh : "#252525";
                                        let base = ColorUtils.mix(root.backgroundColor, surfaceColor, 0.35);
                                        return ColorUtils.applyAlpha(base, 1.0);
                                    }
                                    border.width: 1
                                    border.color: ColorUtils.applyAlpha(root.contentColor, 0.15)
                                }
                            }

                            contentItem: Column {
                                spacing: 2
                                Repeater {
                                    model: root.availablePlayers

                                    RippleButton {
                                        width: parent.width
                                        implicitHeight: 32
                                        buttonRadius: 8
                                        toggled: root.activePlayer === modelData

                                        colBackground: "transparent"
                                        colBackgroundHover: ColorUtils.applyAlpha(root.contentColor, 0.12)
                                        colBackgroundToggled: ColorUtils.applyAlpha(root.contentColor, 0.08)
                                        colRipple: root.contentColor

                                        onClicked: {
                                            MprisController.setActivePlayer(modelData)
                                            playerPickerPopup.close()
                                        }

                                        contentItem: Item {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8

                                            StyledText {
                                                anchors.left: parent.left
                                                anchors.right: pIcon.left
                                                anchors.rightMargin: 6
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: modelData.identity || "Unknown Player"
                                                color: root.contentColor
                                                font.pixelSize: 11
                                                font.weight: root.activePlayer === modelData ? Font.DemiBold : Font.Normal
                                                elide: Text.ElideRight
                                            }

                                            MaterialSymbol {
                                                id: pIcon
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: {
                                                    let id = (modelData.identity || "").toLowerCase();
                                                    if (id.includes("spotify")) return "music_note";
                                                    if (id.includes("firefox") || id.includes("chrome")) return "language";
                                                    if (id.includes("vlc") || id.includes("mpv")) return "movie";
                                                    return "headphones";
                                                }
                                                iconSize: 14
                                                fill: 1
                                                color: root.activePlayer === modelData ? root.contentColor : ColorUtils.applyAlpha(root.contentColor, 0.7)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Artist Text
                StyledText {
                    Layout.fillWidth: true
                    text: {
                        const meta = root.splitTrackMeta(activePlayer?.trackTitle || "", activePlayer?.trackArtist || "")
                        return meta.artist || "Unknown Artist"
                    }
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: root.secondaryContentColor
                    elide: Text.ElideRight
                }
            }
        }

        // Row with Progress Section (Slider + Timestamps) and Tactile ButtonGroup (Play/Pause, Next)
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 12

            // Left Side: Waveform Slider & Timestamps
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Loader {
                    id: progressLoader
                    Layout.fillWidth: true
                    Layout.preferredHeight: ((Config.options?.media?.progressBarStyle ?? "fluid") === "fluid") ? 28 : 14

                    sourceComponent: ((Config.options?.media?.progressBarStyle ?? "fluid") === "fluid") ? fluidWaveComp : sliderComp
                }

                Component {
                    id: fluidWaveComp

                    WaveProgressBar {
                        anchors.fill: parent
                        progress: {
                            const dur = root.totalDuration;
                            if (dur <= 0) return (isPlaying ? 0.30 : 0);
                            return Math.min(1.0, Math.max(0.0, root.currentPosition / dur));
                        }
                        waveColor: root.pillColor
                        trackColor: ColorUtils.applyAlpha(Appearance.colors.colOnSurface, 0.20)
                        isPlaying: (timelinePlayer && timelinePlayer.isPlaying) || (activePlayer && activePlayer.isPlaying)
                        waveAmplitude: 5.0
                        waveFrequency: 0.12
                        trackHeight: 6
                        progressGap: 10

                        onSeekRequested: position => {
                            const target = (timelinePlayer && timelinePlayer.length > 0) ? timelinePlayer : activePlayer;
                            if (target && target.length > 0) {
                                target.position = position * target.length;
                                root.currentPosition = target.position;
                            }
                        }
                    }
                }

                Component {
                    id: sliderComp

                    StyledSlider {
                        anchors.fill: parent
                        configuration: (Config.options?.media?.progressBarStyle === "linear")
                            ? StyledSlider.Configuration.Sleek
                            : ((timelinePlayer && timelinePlayer.isPlaying) ? StyledSlider.Configuration.Wavy : StyledSlider.Configuration.Sleek)
                        highlightColor: root.pillColor
                        trackColor: ColorUtils.applyAlpha(Appearance.colors.colOnSurface, 0.20)
                        handleColor: root.pillColor
                        value: {
                            const dur = root.totalDuration;
                            if (dur <= 0) return 0;
                            return Math.min(1.0, Math.max(0.0, root.currentPosition / dur));
                        }

                        onMoved: {
                            const target = (timelinePlayer && timelinePlayer.length > 0) ? timelinePlayer : activePlayer;
                            if (target && target.length > 0) {
                                target.position = value * target.length;
                                root.currentPosition = target.position;
                            }
                        }
                    }
                }

                // Timestamps (Elapsed & Total)
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    Layout.rightMargin: 4

                    StyledText {
                        Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
                        text: root.formatTime(root.currentPosition)
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: { "tnum": 1 }
                        color: root.secondaryContentColor
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 8
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        text: root.formatTime(root.totalDuration, "--:--")
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: { "tnum": 1 }
                        color: root.secondaryContentColor
                    }
                }
            }

            // Right Side: Tactile ButtonGroup for Previous, Play/Pause, and Next
            ButtonGroup {
                id: mediaInlineControls
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 142
                width: 142
                spacing: 5

                // Previous Track Button
                GroupButton {
                    id: prevBtn
                    Layout.fillWidth: true
                    baseWidth: 36
                    baseHeight: 38
                    clickedWidth: baseWidth + 8
                    buttonRadius: 19
                    buttonRadiusPressed: 11
                    bounce: true

                    colBackground: ColorUtils.applyAlpha(root.contentColor, 0.12)
                    colBackgroundHover: ColorUtils.applyAlpha(root.contentColor, 0.22)
                    colBackgroundActive: ColorUtils.applyAlpha(root.contentColor, 0.32)

                    onClicked: activePlayer?.previous()

                    contentItem: MaterialSymbol {
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: "skip_previous"
                        iconSize: 20
                        fill: 1
                        color: root.contentColor
                    }
                }

                // Play / Pause Button (M3 Expressive pill <-> rounded-squircle morph)
                GroupButton {
                    id: playBtn
                    Layout.fillWidth: true
                    baseWidth: 60
                    baseHeight: 38
                    clickedWidth: baseWidth + 10
                    buttonRadius: (activePlayer && activePlayer.isPlaying) ? 12 : 19
                    buttonRadiusPressed: 9
                    bounce: true

                    colBackground: root.pillColor
                    colBackgroundHover: ColorUtils.mix(root.pillColor, root.pillContentColor, 0.88)
                    colBackgroundActive: ColorUtils.mix(root.pillColor, root.pillContentColor, 0.76)

                    onClicked: activePlayer?.togglePlaying()

                    contentItem: MaterialSymbol {
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: (activePlayer && activePlayer.isPlaying) ? "pause" : "play_arrow"
                        iconSize: 22
                        fill: 1
                        color: root.pillContentColor
                    }
                }

                // Next Track Button
                GroupButton {
                    id: nextBtn
                    Layout.fillWidth: true
                    baseWidth: 36
                    baseHeight: 38
                    clickedWidth: baseWidth + 8
                    buttonRadius: 19
                    buttonRadiusPressed: 11
                    bounce: true

                    colBackground: ColorUtils.applyAlpha(root.contentColor, 0.12)
                    colBackgroundHover: ColorUtils.applyAlpha(root.contentColor, 0.22)
                    colBackgroundActive: ColorUtils.applyAlpha(root.contentColor, 0.32)

                    onClicked: activePlayer?.next()

                    contentItem: MaterialSymbol {
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: "skip_next"
                        iconSize: 20
                        fill: 1
                        color: root.contentColor
                    }
                }
            }
        }
    }
}
