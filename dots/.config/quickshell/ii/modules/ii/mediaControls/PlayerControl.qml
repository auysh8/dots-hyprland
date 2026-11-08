pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.models
import qs.modules.common.widgets
import qs.services
import qs.modules.common.functions
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

Item { // Player instance
    id: root
    required property MprisPlayer player
    MediaArtColorContext {
        id: mediaContext
        activePlayer: root.player
    }

    property var artUrl: mediaContext.artUrl
    property bool isLocalArt: mediaContext.isLocalArt
    property string artDownloadLocation: mediaContext.artDownloadLocation
    property string artFileName: mediaContext.artFileName
    property string artFilePath: mediaContext.artFilePath
    property bool downloaded: mediaContext.downloaded
    property string displayedArtFilePath: mediaContext.displayedArtFilePath

    Timer {
        id: playerArtReloadTimer
        interval: 200
        repeat: false
        onTriggered: {
            var src = root.displayedArtFilePath
            blurredArt.source = ""
            mediaArt.source = ""
            blurredArt.source = src
            mediaArt.source = src
        }
    }

    property QtObject blendedColors: mediaContext.blendedColors
    
    // Maintain backwards compatibility for this specific property used here
    property color artDominantColor: blendedColors.color

    property list<real> visualizerPoints: []
    property real maxVisualizerValue: 1000 // Max value in the data points
    property int visualizerSmoothing: 2 // Number of points to average for smoothing
    property real radius

    component TrackChangeButton: Rectangle {
        property var iconName
        property var downAction

        implicitWidth: 24
        implicitHeight: 24
        radius: implicitHeight / 2
        color: mouseArea.containsMouse ? blendedColors.colSecondaryContainerHover : ColorUtils.transparentize(blendedColors.colSecondaryContainer, 1)
        Behavior on color { ColorAnimation { duration: 150 } }

        MaterialSymbol {
            anchors.centerIn: parent
            iconSize: Appearance.font.pixelSize.huge
            color: blendedColors.colOnSecondaryContainer
            text: iconName

            Behavior on color {
                animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
            }
        }

        MouseArea {
            id: mouseArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: downAction()
        }
    }

    Timer { // Force update for revision
        running: root.player?.playbackState == MprisPlaybackState.Playing
        interval: Config.options.resources.updateInterval
        repeat: true
        onTriggered: {
            root.player.positionChanged()
        }
    }

    StyledRectangularShadow {
        target: background
    }
    Rectangle { // Background
        id: background
        anchors.fill: parent
        anchors.margins: Appearance.sizes.elevationMargin
        color: ColorUtils.applyAlpha(blendedColors.colLayer0, 1)
        radius: root.radius

        layer.enabled: true
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: background.width
                height: background.height
                radius: background.radius
            }
        }

        AmbientMediaGlow {
            anchors.fill: parent
            firstColor: mediaContext.firstGlowColor
            secondColor: mediaContext.secondGlowColor
            thirdColor: mediaContext.thirdGlowColor
            baseColor: Appearance.colors.colLayer0
            baseOpacity: 0.88
            grain: 0.22
            isPlaying: Boolean(root.player && root.player.isPlaying)
            cornerRadius: background.radius
        }

        StyledImage {
            id: blurredArt
            anchors.fill: parent
            opacity: 0.25
            source: root.displayedArtFilePath
            fillMode: Image.PreserveAspectCrop
            cache: false
            antialiasing: true
            asynchronous: true

            onStatusChanged: {
                if (status === Image.Error && root.displayedArtFilePath !== "") {
                    playerArtReloadTimer.start()
                }
            }

            layer.enabled: true
            layer.effect: StyledBlurEffect {
                source: blurredArt
            }

            Rectangle {
                anchors.fill: parent
                color: ColorUtils.transparentize(blendedColors.colLayer0, 0.3)
                radius: root.radius
            }
        }

        WaveVisualizer {
            id: visualizerCanvas
            anchors.fill: parent
            live: root.player?.isPlaying
            points: root.visualizerPoints
            maxVisualizerValue: root.maxVisualizerValue
            smoothing: root.visualizerSmoothing
            color: blendedColors.colPrimary
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 13
            spacing: 15

            Rectangle { // Art background
                id: artBackground
                Layout.fillHeight: true
                implicitWidth: height
                radius: Appearance.rounding.verysmall
                color: ColorUtils.transparentize(blendedColors.colLayer1, 0.5)

                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: artBackground.width
                        height: artBackground.height
                        radius: artBackground.radius
                    }
                }

                StyledImage { // Art image
                    id: mediaArt
                    property int size: parent.height
                    anchors.fill: parent

                    source: root.displayedArtFilePath
                    fillMode: Image.PreserveAspectCrop
                    cache: false
                    antialiasing: true

                    width: size
                    height: size
                }
            }

            ColumnLayout { // Info & controls
                Layout.fillHeight: true
                spacing: 2

                StyledText {
                    id: trackTitle
                    Layout.fillWidth: true
                    font.pixelSize: Appearance.font.pixelSize.large
                    color: blendedColors.colOnLayer0
                    elide: Text.ElideRight
                    text: StringUtils.cleanMusicTitle(root.player?.trackTitle) || "Untitled"
                    animateChange: true
                    animationDistanceX: 6
                    animationDistanceY: 0
                }
                StyledText {
                    id: trackArtist
                    Layout.fillWidth: true
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: blendedColors.colSubtext
                    elide: Text.ElideRight
                    text: root.player?.trackArtist
                    animateChange: true
                    animationDistanceX: 6
                    animationDistanceY: 0
                }
                Item { Layout.fillHeight: true }
                Item {
                    Layout.fillWidth: true
                    implicitHeight: trackTime.implicitHeight + sliderRow.implicitHeight

                    StyledText {
                        id: trackTime
                        anchors.bottom: sliderRow.top
                        anchors.bottomMargin: 5
                        anchors.left: parent.left
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: blendedColors.colSubtext
                        elide: Text.ElideRight
                        text: `${StringUtils.friendlyTimeForSeconds(root.player?.position)} / ${StringUtils.friendlyTimeForSeconds(root.player?.length)}`
                    }
                    RowLayout {
                        id: sliderRow
                        anchors {
                            bottom: parent.bottom
                            left: parent.left
                            right: parent.right
                        }
                        TrackChangeButton {
                            iconName: "skip_previous"
                            downAction: () => root.player?.previous()
                        }
                        Item {
                            id: progressBarContainer
                            Layout.fillWidth: true
                            implicitHeight: Math.max(fluidProgressLoader.implicitHeight, Math.max(sliderLoader.implicitHeight, progressBarLoader.implicitHeight)) || 28

                            Loader {
                                id: fluidProgressLoader
                                anchors.fill: parent
                                active: ((Config.options?.media?.progressBarStyle ?? "fluid") === "fluid") && (root.player?.canSeek ?? false)
                                sourceComponent: WaveProgressBar {
                                    anchors.fill: parent
                                    progress: (root.player?.length > 0) ? (root.player.position / root.player.length) : 0
                                    waveColor: blendedColors.colPrimary
                                    trackColor: blendedColors.colSecondaryContainer
                                    isPlaying: root.player?.isPlaying ?? false
                                    waveAmplitude: 4.5
                                    waveFrequency: 0.12
                                    trackHeight: 6
                                    progressGap: 8
                                    onSeekRequested: position => {
                                        root.player.position = position * root.player.length;
                                    }
                                }
                            }

                            Loader {
                                id: sliderLoader
                                anchors.fill: parent
                                active: ((Config.options?.media?.progressBarStyle ?? "fluid") !== "fluid") && (root.player?.canSeek ?? false)
                                sourceComponent: StyledSlider { 
                                    configuration: (Config.options?.media?.progressBarStyle ?? "wavy") === "linear" 
                                        ? StyledSlider.Configuration.Sleek 
                                        : StyledSlider.Configuration.Wavy
                                    highlightColor: blendedColors.colPrimary
                                    trackColor: blendedColors.colSecondaryContainer
                                    handleColor: blendedColors.colPrimary
                                    value: root.player?.position / root.player?.length
                                    onMoved: {
                                        root.player.position = value * root.player.length;
                                    }
                                }
                            }

                            Loader {
                                id: progressBarLoader
                                anchors {
                                    verticalCenter: parent.verticalCenter
                                    left: parent.left
                                    right: parent.right
                                }
                                active: !(root.player?.canSeek ?? false)
                                sourceComponent: StyledProgressBar { 
                                    wavy: (Config.options?.media?.progressBarStyle ?? "wavy") !== "linear" && (root.player?.isPlaying ?? false)
                                    highlightColor: blendedColors.colPrimary
                                    trackColor: blendedColors.colSecondaryContainer
                                    value: root.player?.position / root.player?.length
                                }
                            }

                            
                        }
                        TrackChangeButton {
                            iconName: "skip_next"
                            downAction: () => root.player?.next()
                        }
                    }

                    Rectangle {
                        id: playPauseButton
                        anchors.right: parent.right
                        anchors.bottom: sliderRow.top
                        anchors.bottomMargin: 5
                        
                        property real size: 44
                        // Animate width/height/radius
                        width: size
                        height: size
                        radius: root.player?.isPlaying ? Appearance?.rounding.normal : 22

                        color: (playBtnMouse.containsMouse || root.player?.isPlaying) 
                                ? (root.player?.isPlaying ? blendedColors.colPrimaryHover : blendedColors.colSecondaryContainerHover) 
                                : (root.player?.isPlaying ? blendedColors.colPrimary : blendedColors.colSecondaryContainer)
                        Behavior on radius { NumberAnimation { duration: 200 } }
                        Behavior on color { ColorAnimation { duration: 150 } }

                        MaterialSymbol {
                            anchors.centerIn: parent
                            iconSize: Appearance.font.pixelSize.huge
                            color: root.player?.isPlaying ? blendedColors.colOnPrimary : blendedColors.colOnSecondaryContainer
                            text: root.player?.isPlaying ? "pause" : "play_arrow"

                            Behavior on color {
                                animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                            }
                        }

                        MouseArea {
                            id: playBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.player.togglePlaying();
                        }
                    }
                }
            }
        }
    }
}
