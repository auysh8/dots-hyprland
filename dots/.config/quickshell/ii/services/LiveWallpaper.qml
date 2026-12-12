pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.services

/**
 * Keeps the mpvpaper live wallpaper in sync with the user's settings:
 * "Enable live wallpaper" and "Only when charging".
 *
 * switchwall.sh / lock-video.sh use the same shell script, so every entry
 * point agrees on whether a video should be playing.
 */
Singleton {
    id: root

    readonly property bool videoWallpaper: Wallpapers.isVideoPath(Config.options?.background?.wallpaperPath ?? "")
    readonly property bool enabled: Config.options?.background?.liveWallpaper?.enable ?? true
    readonly property bool onlyWhenCharging: Config.options?.background?.liveWallpaper?.onlyWhenCharging ?? false
    readonly property bool plugged: !Battery.available || Battery.isPluggedIn
    // Whether the current desktop wallpaper should play right now.
    readonly property bool allowed: root.videoWallpaper && root.enabled
        && (!root.onlyWhenCharging || root.plugged)
    // True once mpvpaper has actually started, so the still thumbnail can stay
    // visible until there is a real video frame (no black flash).
    property bool playing: false

    readonly property string scriptPath: Quickshell.shellPath("scripts/videos/live-wallpaper.sh")

    function _run(shouldPlay) {
        if (!shouldPlay) root.playing = false;
        syncProcess.running = false;
        syncProcess.command = [root.scriptPath, shouldPlay ? "start" : "stop"];
        syncProcess.wantPlaying = shouldPlay;
        syncProcess.running = true;
    }

    function sync() {
        if (!Config.ready) return;
        // While locked, lock-video.sh owns mpvpaper. Only make sure a video
        // that is no longer allowed gets stopped.
        if (GlobalStates.screenLocked) {
            if (!root.allowed) root._run(false);
            return;
        }
        root._run(root.allowed);
    }

    Timer {
        id: syncTimer
        interval: 250
        repeat: false
        onTriggered: root.sync()
    }

    onAllowedChanged: {
        if (!root.allowed) {
            root.playing = false;
        } else if (Wallpapers.videoRevealFrom.length > 0) {
            // switchwall.sh only writes wallpaperPath after mpvpaper is already
            // rendering, so mark playing immediately to avoid a static-frame reveal.
            root.playing = true;
        }
        syncTimer.restart();
    }

    Connections {
        target: Config.options?.background ?? null
        function onWallpaperPathChanged() {
            syncTimer.restart();
        }
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready) syncTimer.restart();
        }
    }

    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            syncTimer.restart();
        }
    }

    Process {
        id: syncProcess
        property bool wantPlaying: false
        onExited: (exitCode, exitStatus) => {
            if (syncProcess.wantPlaying) root.playing = (exitCode === 0);
        }
    }

    Component.onCompleted: syncTimer.restart()
}
