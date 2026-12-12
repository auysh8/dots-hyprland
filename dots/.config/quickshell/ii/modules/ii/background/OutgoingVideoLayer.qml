import QtQuick
import QtMultimedia

Item {
    id: root
    property string videoPath: ""
    property int startPositionMs: 0
    property string fallbackImage: ""
    property bool videoReady: false
    property bool _seeked: false

    // Render into an offscreen FBO texture so Background's ShaderEffect can
    // sample live video frames during the wallpaper transition.
    layer.enabled: true

    onStartPositionMsChanged: {
        if (startPositionMs > 0 && !_seeked && player.seekable
            && (player.mediaStatus === MediaPlayer.LoadedMedia || player.mediaStatus === MediaPlayer.BufferedMedia)) {
            _seeked = true;
            player.position = startPositionMs;
        }
    }

    Image {
        anchors.fill: parent
        source: root.fallbackImage
        fillMode: Image.PreserveAspectCrop
        cache: false
        smooth: true
        mipmap: true
    }

    VideoOutput {
        id: videoOutput
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
        opacity: root.videoReady ? 1 : 0
    }

    MediaPlayer {
        id: player
        source: root.videoPath.length > 0
            ? (root.videoPath.startsWith("file://") ? root.videoPath : ("file://" + root.videoPath))
            : ""
        videoOutput: videoOutput
        loops: MediaPlayer.Infinite

        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.LoadedMedia || mediaStatus === MediaPlayer.BufferedMedia) {
                if (!root._seeked && root.startPositionMs > 0 && seekable) {
                    root._seeked = true;
                    position = root.startPositionMs;
                }
                if (playbackState !== MediaPlayer.PlayingState) {
                    play();
                }
            }
        }

        onPositionChanged: {
            if (!root.videoReady && hasVideo && playbackState === MediaPlayer.PlayingState) {
                root.videoReady = true;
            }
        }

        onSourceChanged: {
            root.videoReady = false;
            root._seeked = false;
            if (source != "") {
                play();
            }
        }

        Component.onCompleted: {
            if (source != "") {
                play();
            }
        }
    }
}
