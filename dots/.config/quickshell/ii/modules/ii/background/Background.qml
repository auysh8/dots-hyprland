pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import qs.modules.common.functions as CF
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.clock
import qs.modules.ii.background.widgets.weather
import qs.modules.ii.background.widgets.media
import qs.modules.ii.background.widgets.images
import qs.modules.ii.background.widgets.resources
import qs.modules.ii.background.widgets.visualizer
import qs.modules.ii.background.widgets.calendar
import qs.modules.ii.background.widgets.worldclock
import qs.modules.ii.background.widgets.usercard
import qs.modules.ii.background.widgets.notes
import qs.modules.ii.background.widgets.todo
import qs.modules.ii.background.widgets.timers

Variants {
    id: root
    model: Quickshell.screens

    function getShapeFromName(name) {
        switch (name) {
            case "Circle":        return MaterialShape.Shape.Circle
            case "Square":        return MaterialShape.Shape.Square
            case "Slanted":       return MaterialShape.Shape.Slanted
            case "Arch":          return MaterialShape.Shape.Arch
            case "Fan":           return MaterialShape.Shape.Fan
            case "Arrow":         return MaterialShape.Shape.Arrow
            case "SemiCircle":    return MaterialShape.Shape.SemiCircle
            case "Oval":          return MaterialShape.Shape.Oval
            case "Pill":          return MaterialShape.Shape.Pill
            case "Triangle":      return MaterialShape.Shape.Triangle
            case "Diamond":       return MaterialShape.Shape.Diamond
            case "ClamShell":     return MaterialShape.Shape.ClamShell
            case "Pentagon":      return MaterialShape.Shape.Pentagon
            case "Gem":           return MaterialShape.Shape.Gem
            case "Sunny":         return MaterialShape.Shape.Sunny
            case "VerySunny":     return MaterialShape.Shape.VerySunny
            case "Cookie4Sided":  return MaterialShape.Shape.Cookie4Sided
            case "Cookie6Sided":  return MaterialShape.Shape.Cookie6Sided
            case "Cookie7Sided":  return MaterialShape.Shape.Cookie7Sided
            case "Cookie9Sided":  return MaterialShape.Shape.Cookie9Sided
            case "Cookie12Sided": return MaterialShape.Shape.Cookie12Sided
            case "Ghostish":      return MaterialShape.Shape.Ghostish
            case "Clover4Leaf":   return MaterialShape.Shape.Clover4Leaf
            case "Clover8Leaf":   return MaterialShape.Shape.Clover8Leaf
            case "Burst":         return MaterialShape.Shape.Burst
            case "SoftBurst":     return MaterialShape.Shape.SoftBurst
            case "Boom":          return MaterialShape.Shape.Boom
            case "SoftBoom":      return MaterialShape.Shape.SoftBoom
            case "Flower":        return MaterialShape.Shape.Flower
            case "Puffy":         return MaterialShape.Shape.Puffy
            case "PuffyDiamond":  return MaterialShape.Shape.PuffyDiamond
            case "PixelCircle":   return MaterialShape.Shape.PixelCircle
            case "PixelTriangle": return MaterialShape.Shape.PixelTriangle
            case "Bun":           return MaterialShape.Shape.Bun
            case "Heart":         return MaterialShape.Shape.Heart
            default:              return MaterialShape.Shape.Cookie7Sided
        }
    }

    function getColorFromName(name) {
        switch (name) {
            case "primary":            return Appearance.colors.colPrimary
            case "secondary":          return Appearance.colors.colSecondary
            case "tertiary":           return Appearance.colors.colTertiary
            case "primaryContainer":   return Appearance.colors.colPrimaryContainer
            case "secondaryContainer": return Appearance.colors.colSecondaryContainer
            case "tertiaryContainer":  return Appearance.colors.colTertiaryContainer
            case "layer0":             return Appearance.colors.colLayer0
            case "layer1":             return Appearance.colors.colLayer1
            default:                  return Appearance.colors.colPrimaryContainer
        }
    }

    PanelWindow {
        id: bgRoot

        required property var modelData

        // Centered wallpaper
        property bool unlockArmed: false
        // A live wallpaper is drawn by mpvpaper in a separate surface, so it
        // cannot be clipped into the centered-wallpaper shape. Fall back to the
        // plain (transparent) background on both the desktop and the lock screen.
        property bool centeredWallpaperEnabled: (Config.options.background.centeredWallpaper ?? false) && !bgRoot.wallpaperIsVideo && (!(Config.options.background.centeredWallpaperOnlyWhenLocked ?? false) || GlobalStates.screenLocked || bgRoot.unlockArmed || bgRoot.unlockGlideActive || bgRoot.unlockMagicActive)
        property int centeredWallpaperShape: root.getShapeFromName(Config.options.background.centeredWallpaperShape ?? "Cookie7Sided")
        property int centeredWallpaperSize: Config.options.background.centeredWallpaperSize ?? 400
        property color centeredWallpaperColor: root.getColorFromName(Config.options.background.centeredWallpaperColor ?? "primaryContainer")
        readonly property bool centeredWallpaperFaceTracking: Config.options.background.centeredWallpaperFaceTracking ?? true
        readonly property bool centeredWallpaperAutoResize: Config.options.background.centeredWallpaperAutoResize ?? true
        property real focalX: 0.5
        property real focalY: 0.5
        property real subjectWidthRel: 0.3
        property real subjectHeightRel: 0.3
        property bool hasSubject: false
        property string focalType: "center"

        // Sequential unlock reveal animation state
        property bool unlockGlideActive: false
        property bool unlockMagicActive: false
        property real unlockMagicProgress: 0.0

        readonly property real splitFraction: {
            switch (Config.options.background.splitRatio ?? "100") {
                case "25": return 0.28
                case "50": return 0.54
                default:   return 1.0
            }
        }
        readonly property bool overviewBlurActive: (Config.options.overview?.style === "niri" && GlobalStates.overviewOpen && Config.options.overview?.enable) ?? false
        readonly property bool userBlurActive: (Config.options.background.showBlur ?? false) && !bgRoot.wallpaperIsVideo
        readonly property bool blurFullScreen: bgRoot.overviewBlurActive || bgRoot.splitFraction >= 1.0

        // Hide when fullscreen
        property list<HyprlandWorkspace> workspacesForMonitor: Hyprland.workspaces.values.filter(workspace => workspace.monitor && workspace.monitor.name == monitor.name)
        property var activeWorkspaceWithFullscreen: workspacesForMonitor.filter(workspace => ((workspace.toplevels.values.filter(window => window.wayland?.fullscreen)[0] != undefined) && workspace.active))[0]
        visible: GlobalStates.screenLocked || (!(activeWorkspaceWithFullscreen != undefined)) || !Config?.options.background.hideWhenFullscreen

        // Workspaces
        property HyprlandMonitor monitor: Hyprland.monitorFor(modelData)
        property list<var> relevantWindows: HyprlandData.windowList.filter(win => win.monitor == monitor?.id && win.workspace.id >= 1 && win.workspace.id <= 100).sort((a, b) => a.workspace.id - b.workspace.id)
        property int firstWorkspaceId: relevantWindows[0]?.workspace.id || 1
        property int lastWorkspaceId: relevantWindows[relevantWindows.length - 1]?.workspace.id || 10
        property int workspaceChunkSize: Config?.options.bar.workspaces.shown ?? 10
        property int totalWorkspaces: Math.ceil(lastWorkspaceId / workspaceChunkSize) * workspaceChunkSize

        // Track last valid workspace so lockscreen temp workspace (2147483647 - N) doesn't force wallpaper to workspace 10
        property int lastValidWorkspaceId: 1
        readonly property int currentActiveWorkspaceId: monitor?.activeWorkspace?.id ?? 1
        onCurrentActiveWorkspaceIdChanged: {
            if (currentActiveWorkspaceId >= 1 && currentActiveWorkspaceId <= 100) {
                lastValidWorkspaceId = currentActiveWorkspaceId
            }
        }
        // Wallpaper
        property string effectiveWallpaperPath: {
            if (GlobalStates.screenLocked && Config.options.background.lockWall !== "")
                return Config.options.background.lockWall;
            return Wallpapers.confirmedPath || Config.options.background.wallpaperPath;
        }
        property bool wallpaperIsVideo: bgRoot.effectiveWallpaperPath.endsWith(".mp4") || bgRoot.effectiveWallpaperPath.endsWith(".webm") || bgRoot.effectiveWallpaperPath.endsWith(".mkv") || bgRoot.effectiveWallpaperPath.endsWith(".avi") || bgRoot.effectiveWallpaperPath.endsWith(".mov")
        // Live wallpapers can be turned off entirely, or limited to AC power.
        readonly property bool liveWallpaperAllowed: (Config.options.background.liveWallpaper?.enable ?? true)
            && (!(Config.options.background.liveWallpaper?.onlyWhenCharging ?? false) || !Battery.available || Battery.isPluggedIn)
        // Compute live-active state synchronously so handlers triggered during
        // wallpaperIsVideo changes never see a stale liveWallpaperActive binding.
        function isLiveWallpaperActiveNow() {
            return bgRoot.wallpaperIsVideo && bgRoot.liveWallpaperAllowed
                && (GlobalStates.screenLocked || LiveWallpaper.playing || Wallpapers.videoRevealFrom.length > 0);
        }
        // True only when mpvpaper is actually drawing the video. Until then
        // (and whenever live playback is disabled) the still thumbnail stays
        // visible instead of a black surface.
        readonly property bool liveWallpaperActive: bgRoot.wallpaperIsVideo && bgRoot.liveWallpaperAllowed
            && (GlobalStates.screenLocked || LiveWallpaper.playing || Wallpapers.videoRevealFrom.length > 0)
        onLiveWallpaperActiveChanged: {
            if (!bgRoot.liveWallpaperActive && bgRoot.videoRevealActive) {
                transitionAnim.stop()
                bgRoot.videoRevealActive = false
                bgRoot.transitionProgress = 1.0
            }
        }
        property string wallpaperPath: wallpaperIsVideo ? Config.options.background.thumbnailPath : bgRoot.effectiveWallpaperPath
        property bool wallpaperSafetyTriggered: {
            const enabled = Config.options.workSafety.enable.wallpaper;
            const sensitiveWallpaper = (CF.StringUtils.stringListContainsSubstring(wallpaperPath.toLowerCase(), Config.options.workSafety.triggerCondition.fileKeywords));
            const sensitiveNetwork = (CF.StringUtils.stringListContainsSubstring(Network.networkName.toLowerCase(), Config.options.workSafety.triggerCondition.networkNameKeywords));
            return enabled && sensitiveWallpaper && sensitiveNetwork;
        }
        readonly property real parallaxRation: Config.options.background.parallax.workspaceZoom
        readonly property bool workspaceParallaxEnabled: Config.options.background.parallax.enableWorkspace
        readonly property bool sidebarParallaxEnabled: Config.options.background.parallax.enableSidebar
        readonly property bool backgroundParallaxEnabled: workspaceParallaxEnabled || sidebarParallaxEnabled
        readonly property real minimumParallaxRatio: 1.07
        readonly property real effectiveParallaxRatio: backgroundParallaxEnabled ? Math.max(parallaxRation, minimumParallaxRatio) : parallaxRation
        // Wallpaper item is always sized as screen × parallax ratio, regardless of image pixel dimensions.
        // fillMode: PreserveAspectCrop handles covering any aspect ratio — no magick identify needed.
        property real scaledWallpaperWidth: screen.width * effectiveParallaxRatio
        property real scaledWallpaperHeight: screen.height * effectiveParallaxRatio
        property real parallaxTotalPixelsX: Math.max(0, scaledWallpaperWidth - screen.width)
        property real parallaxTotalPixelsY: Math.max(0, scaledWallpaperHeight - screen.height)
        // verticalParallax derived from the loaded image's intrinsic size (set in wallpaper.onStatusChanged)
        property bool wallpaperIsPortrait: false
        readonly property bool verticalParallax: (Config.options.background.parallax.autoVertical && wallpaperIsPortrait) || Config.options.background.parallax.vertical
        // Colors
        property bool shouldBlur: (GlobalStates.screenLocked && Config.options.lock.blur.enable)
        property color dominantColor: Appearance.colors.colPrimary // Default, to be changed
        property bool dominantColorIsDark: dominantColor.hslLightness < 0.5
        property color colText: {
            if (wallpaperSafetyTriggered)
                return CF.ColorUtils.mix(Appearance.colors.colOnLayer0, Appearance.colors.colPrimary, 0.75);
            return (GlobalStates.screenLocked && shouldBlur) ? Appearance.colors.colOnLayer0 : CF.ColorUtils.colorWithLightness(Appearance.colors.colPrimary, (dominantColorIsDark ? 0.8 : 0.12));
        }
        Behavior on colText {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        // Layer props
        screen: modelData
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: (GlobalStates.screenLocked || bgRoot.unlockArmed || bgRoot.unlockGlideActive || bgRoot.unlockMagicActive) ? WlrLayer.Overlay : WlrLayer.Bottom
        WlrLayershell.namespace: "quickshell:background"
        WlrLayershell.keyboardFocus: GlobalStates.desktopWidgetKeyboardFocus
            ? WlrKeyboardFocus.OnDemand
            : WlrKeyboardFocus.None
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: {
            if (!bgRoot.wallpaperSafetyTriggered || bgRoot.wallpaperIsVideo)
                return "transparent";
            return CF.ColorUtils.mix(Appearance.colors.colLayer0, Appearance.colors.colPrimary, 0.75);
        }
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        property string currentWallpaperSource: Config.options.background.wallpaperPath
        property string previousWallpaperSource: Config.options.background.wallpaperPath
        property real transitionProgress: 1.0
        property var shaderList: ["circlePit", "circleSelect", "magic", "Doom", "Peel", "transition", "pixelate", "stripes", "crt", "dissolve", "glitch", "ripple", "shatter", "wp_iris_bloom", "wp_portal", "wp_disc", "wp_wipe", "wp_pixelate", "wp_stripes", "wp_fade"]
        // Shaders that preserve the source alpha, so fading to a transparent
        // target reveals the mpvpaper video underneath instead of black.
        readonly property var videoRevealShaders: ["wp_disc", "wp_fade", "wp_wipe", "wp_portal", "wp_iris_bloom", "wp_pixelate", "wp_stripes"]
        property bool videoRevealActive: false
        property bool videoRevealHolding: false
        property string lastVideoPath: ""
        property string outgoingVideoPath: ""
        readonly property bool outgoingIsLive: bgRoot.outgoingVideoPath.length > 0
        property int outgoingVideoStartMs: 0
        property string currentShader: "magic"
        property string wallpaperAnimation: Config.options.background.wallpaperAnimation ?? "random"
        property real transitionCenterX: 0.5
        property real transitionCenterY: 0.5
        property real transitionDirection: 0.0

        FileView {
            id: mpvLastPosFile
            path: "/tmp/mpvpaper-last-pos"
            blockLoading: true
        }

        function readLastVideoPositionMs() {
            mpvLastPosFile.reload();
            const raw = (mpvLastPosFile.text() || "").trim();
            const parsed = parseInt(raw, 10);
            return (isNaN(parsed) || parsed < 0) ? 0 : parsed;
        }

        Timer {
            id: outgoingVideoPosTimer
            interval: 60
            repeat: false
            onTriggered: {
                if (bgRoot.outgoingVideoPath.length === 0) return;
                const pos = bgRoot.readLastVideoPositionMs();
                bgRoot.outgoingVideoStartMs = pos;
                if (outgoingVideoLoader.item) {
                    outgoingVideoLoader.item.startPositionMs = pos;
                }
            }
        }

        Timer {
            id: videoRevealHoldTimeout
            interval: 4000
            repeat: false
            onTriggered: {
                if (bgRoot.videoRevealHolding) {
                    bgRoot.videoRevealHolding = false;
                    bgRoot.outgoingVideoPath = "";
                    previousWallpaper.source = "";
                    bgRoot.previousWallpaperSource = "";
                    Wallpapers.videoRevealFrom = "";
                }
            }
        }

        // Cover the transparent window immediately when switching away from a
        // live wallpaper so killing the old mpvpaper and starting the new one
        // happens behind the outgoing video instead of flashing/jumping first.
        function beginVideoRevealHold(from) {
            if (!from || from.length === 0) return;
            bgRoot.previousWallpaperSource = from;
            previousWallpaper.source = from;
            bgRoot.outgoingVideoPath = bgRoot.effectiveWallpaperPath;
            bgRoot.outgoingVideoStartMs = 0;
            bgRoot.videoRevealHolding = true;
            outgoingVideoPosTimer.restart();
            videoRevealHoldTimeout.restart();
        }

        Connections {
            target: Wallpapers
            function onVideoRevealFromChanged() {
                if (Wallpapers.videoRevealFrom.length > 0
                    && bgRoot.wallpaperIsVideo
                    && bgRoot.liveWallpaperActive
                    && bgRoot.wallpaperAnimation !== ""
                    && !bgRoot.videoRevealActive) {
                    bgRoot.beginVideoRevealHold(Wallpapers.videoRevealFrom);
                }
            }
        }

        Component.onCompleted: {
            // Publish screen dimensions to Wallpapers service for crop cache generation
            Wallpapers.screenWidth = bgRoot.screen.width
            Wallpapers.screenHeight = bgRoot.screen.height
            previousWallpaper.source = ""
            // wallpaper.source is driven by _originalPath binding (bgRoot.wallpaperPath)
            bgRoot.currentWallpaperSource = bgRoot.wallpaperPath
            bgRoot.previousWallpaperSource = ""
            bgRoot.lastVideoPath = bgRoot.wallpaperIsVideo ? bgRoot.effectiveWallpaperPath : ""
            bgRoot.outgoingVideoPath = ""
            bgRoot.transitionProgress = 1.0
            if (bgRoot.wallpaperAnimation !== "") {
                bgRoot.currentShader = bgRoot.wallpaperAnimation === "random"
                    ? bgRoot.shaderList[Math.floor(Math.random() * bgRoot.shaderList.length)]
                    : bgRoot.wallpaperAnimation
            }
            if (bgRoot.currentActiveWorkspaceId >= 1 && bgRoot.currentActiveWorkspaceId <= 100) {
                bgRoot.lastValidWorkspaceId = bgRoot.currentActiveWorkspaceId
            }
            bgRoot.updateFocalPoint()
        }

        function updateFocalPoint() {
            if (!bgRoot.centeredWallpaperFaceTracking || bgRoot.wallpaperPath.length === 0 || bgRoot.wallpaperSafetyTriggered || bgRoot.wallpaperIsVideo) {
                bgRoot.focalX = 0.5
                bgRoot.focalY = 0.5
                bgRoot.hasSubject = false
                bgRoot.focalType = "center"
                return
            }
            detectFocalPointProc.imagePath = bgRoot.wallpaperPath
            detectFocalPointProc.running = false
            detectFocalPointProc.running = true
        }

        function pickTransitionOrigin() {
            // Clavis-style transition origin:
            // If right-clicked on desktop, expand outwards from that click point.
            // Otherwise, pick a random position anywhere across the wallpaper!
            if (GlobalStates.desktopMenuOpen && GlobalStates.desktopMenuScreen === bgRoot.screen) {
                bgRoot.transitionCenterX = Math.max(0.05, Math.min(0.95, GlobalStates.desktopMenuX / Math.max(1, bgRoot.width)));
                bgRoot.transitionCenterY = Math.max(0.05, Math.min(0.95, GlobalStates.desktopMenuY / Math.max(1, bgRoot.height)));
            } else {
                bgRoot.transitionCenterX = Math.random();
                bgRoot.transitionCenterY = Math.random();
            }
            bgRoot.transitionDirection = Math.floor(Math.random() * 4.0);
        }

        function startVideoReveal() {
            const wasHolding = bgRoot.videoRevealHolding;
            bgRoot.videoRevealHolding = false;
            videoRevealHoldTimeout.stop();
            outgoingVideoPosTimer.stop();
            if (bgRoot.wallpaperAnimation === "") {
                bgRoot.outgoingVideoPath = "";
                return;
            }
            // Without live playback there is no mpvpaper surface to reveal;
            // treat the video like a normal still (its thumbnail).
            if (!bgRoot.isLiveWallpaperActiveNow()) {
                bgRoot.outgoingVideoPath = "";
                return;
            }
            const from = Wallpapers.videoRevealFrom;
            if (!from || from.length === 0) {
                bgRoot.outgoingVideoPath = "";
                return;
            }
            bgRoot.previousWallpaperSource = from;
            previousWallpaper.source = from;
            bgRoot.currentWallpaperSource = from;
            bgRoot.videoRevealActive = true;
            if (!wasHolding) {
                const prevVideo = (bgRoot.lastVideoPath.length > 0 && bgRoot.lastVideoPath !== bgRoot.effectiveWallpaperPath)
                    ? bgRoot.lastVideoPath
                    : "";
                bgRoot.outgoingVideoPath = prevVideo;
                bgRoot.outgoingVideoStartMs = prevVideo.length > 0 ? bgRoot.readLastVideoPositionMs() : 0;
            }
            bgRoot.lastVideoPath = bgRoot.effectiveWallpaperPath;
            // Only alpha-preserving shaders can reveal the layer below.
            const safeShaders = bgRoot.videoRevealShaders;
            const chosen = bgRoot.wallpaperAnimation === "random"
                ? safeShaders[Math.floor(Math.random() * safeShaders.length)]
                : bgRoot.wallpaperAnimation;
            bgRoot.currentShader = safeShaders.includes(chosen) ? chosen : "wp_fade";
            bgRoot.pickTransitionOrigin();
            transitionAnim.stop();
            bgRoot.transitionProgress = 0.0;
            if (bgRoot.outgoingVideoPath.length > 0) {
                if (outgoingVideoLoader.item && outgoingVideoLoader.item.videoReady) {
                    transitionAnim.restart();
                } else {
                    transitionSafetyTimer.restart();
                }
            } else if (previousWallpaper.status === Image.Ready) {
                transitionAnim.restart();
            } else {
                transitionSafetyTimer.restart();
            }
        }

        onWallpaperPathChanged: {
            bgRoot.updateFocalPoint()
            // The live-wallpaper reveal is driven by the config path change
            // that switchwall.sh writes after mpvpaper starts rendering, so
            // later thumbnailPath writes must not restart it.
            if (bgRoot.videoRevealActive) {
                if (bgRoot.wallpaperIsVideo && bgRoot.isLiveWallpaperActiveNow()) return;
                // A static wallpaper (or a video with live playback now off)
                // was chosen mid-reveal; cancel the reveal so the still shows.
                transitionAnim.stop();
                bgRoot.videoRevealActive = false;
                bgRoot.videoRevealHolding = false;
                videoRevealHoldTimeout.stop();
                outgoingVideoPosTimer.stop();
                bgRoot.outgoingVideoPath = "";
                Wallpapers.videoRevealFrom = "";
            }
            if (bgRoot.wallpaperIsVideo && bgRoot.isLiveWallpaperActiveNow()) {
                if (Wallpapers.videoRevealFrom.length > 0 && bgRoot.wallpaperAnimation !== "") {
                    bgRoot.startVideoReveal();
                    return;
                }
                bgRoot.videoRevealHolding = false;
                videoRevealHoldTimeout.stop();
                outgoingVideoPosTimer.stop();
                Wallpapers.videoRevealFrom = "";
                // Video applied without a captured still (e.g. from the CLI):
                // there is nothing to blend from, just show it.
                previousWallpaper.source = "";
                bgRoot.previousWallpaperSource = "";
                bgRoot.outgoingVideoPath = "";
                bgRoot.lastVideoPath = bgRoot.effectiveWallpaperPath;
                bgRoot.currentWallpaperSource = wallpaperPath;
                bgRoot.transitionProgress = 1.0;
                return;
            }
            if (bgRoot.videoRevealHolding) {
                bgRoot.videoRevealHolding = false;
                videoRevealHoldTimeout.stop();
                outgoingVideoPosTimer.stop();
            }
            if (bgRoot.wallpaperIsVideo) {
                // Live playback is off (disabled or on battery): show the
                // still thumbnail through the normal static transition instead
                // of leaving a transparent/black surface.
                Wallpapers.videoRevealFrom = "";
            }
            if (wallpaperSafetyTriggered) {
                previousWallpaper.source = ""
                bgRoot.outgoingVideoPath = ""
                bgRoot.lastVideoPath = ""
                // wallpaper.source is driven by _originalPath binding — safety path handled by _originalPath returning ""
                bgRoot.transitionProgress = 1.0
                return
            }
            if (bgRoot.wallpaperAnimation === "") {
                // wallpaper.source auto-updates via _originalPath → bgRoot.wallpaperPath binding
                bgRoot.outgoingVideoPath = ""
                bgRoot.lastVideoPath = bgRoot.wallpaperIsVideo ? bgRoot.effectiveWallpaperPath : ""
                bgRoot.currentWallpaperSource = wallpaperPath
                return
            }

            // When leaving a live wallpaper there is no Quickshell image to
            // blend from, so use the extracted video frame as fallback and
            // animate the outgoing video via OutgoingVideoLayer.
            const prevVideo = (!bgRoot.wallpaperIsVideo && bgRoot.lastVideoPath.length > 0)
                ? bgRoot.lastVideoPath
                : "";
            bgRoot.outgoingVideoPath = prevVideo;
            bgRoot.outgoingVideoStartMs = 0;
            if (prevVideo.length > 0) {
                outgoingVideoPosTimer.restart();
            }
            bgRoot.lastVideoPath = bgRoot.wallpaperIsVideo ? bgRoot.effectiveWallpaperPath : "";

            let fromSource = bgRoot.currentWallpaperSource;
            if (Wallpapers.isVideoPath(fromSource)) {
                const videoThumb = Config.options?.background?.thumbnailPath ?? "";
                if (videoThumb.length > 0) fromSource = videoThumb;
            }
            previousWallpaper.source = fromSource
            bgRoot.previousWallpaperSource = fromSource
            // wallpaper.source auto-updates via _originalPath → bgRoot.wallpaperPath binding
            bgRoot.currentWallpaperSource = wallpaperPath
            if (bgRoot.wallpaperAnimation === "random") {
                bgRoot.currentShader = bgRoot.shaderList[Math.floor(Math.random() * bgRoot.shaderList.length)]
            } else {
                bgRoot.currentShader = bgRoot.wallpaperAnimation
            }

            bgRoot.pickTransitionOrigin();

            bgRoot.transitionProgress = 0.0
            if (prevVideo.length > 0) {
                transitionSafetyTimer.restart()
            } else if (wallpaper.status === Image.Ready) {
                transitionAnim.restart()
            } else {
                transitionSafetyTimer.restart()
            }
        }

        Process {
            id: detectFocalPointProc
            property string imagePath: ""
            command: [Quickshell.shellPath("scripts/images/detect-focal-point-venv.sh"), imagePath]
            stdout: StdioCollector {
                id: focalPointCollector
                onStreamFinished: {
                    const output = focalPointCollector.text ? focalPointCollector.text.trim() : ""
                    if (!output || output.length === 0) return
                    try {
                        const res = JSON.parse(output)
                        if (res.has_subject) {
                            bgRoot.focalX = res.focal_x ?? 0.5
                            bgRoot.focalY = res.focal_y ?? 0.5
                            bgRoot.subjectWidthRel = res.width_rel ?? 0.3
                            bgRoot.subjectHeightRel = res.height_rel ?? 0.3
                            bgRoot.hasSubject = true
                            bgRoot.focalType = res.focal_type ?? "subject"
                        } else {
                            bgRoot.focalX = 0.5
                            bgRoot.focalY = 0.5
                            bgRoot.subjectWidthRel = 0.3
                            bgRoot.subjectHeightRel = 0.3
                            bgRoot.hasSubject = false
                            bgRoot.focalType = "center"
                        }
                    } catch (e) {
                        bgRoot.focalX = 0.5
                        bgRoot.focalY = 0.5
                        bgRoot.subjectWidthRel = 0.3
                        bgRoot.subjectHeightRel = 0.3
                        bgRoot.hasSubject = false
                        bgRoot.focalType = "center"
                    }
                }
            }
        }

        function getEasingType(mode) {
            switch (mode) {
            case "linear": return Easing.Linear;
            case "quad": return Easing.InOutQuad;
            case "cubic": return Easing.InOutCubic;
            case "quart": return Easing.InOutQuart;
            case "quint": return Easing.InOutQuint;
            case "sine": return Easing.InOutSine;
            case "expo": return Easing.InOutExpo;
            case "circ": return Easing.InOutCirc;
            case "customBezier":
            default:
                return Easing.BezierSpline;
            }
        }

        NumberAnimation {
            id: transitionAnim
            target: bgRoot
            property: "transitionProgress"
            from: 0.0
            to: 1.0
            duration: Config.options.background.transitionDurationMs ?? 1200
            easing.type: bgRoot.getEasingType(Config.options.background.transitionEasingMode ?? "customBezier")
            easing.bezierCurve: (Config.options.background.transitionEasingMode ?? "customBezier") === "customBezier"
                ? (Config.options.background.transitionBezierCurve ?? [0.43, 1.19, 1.0, 0.4, 1.0, 1.0])
                : [0, 0, 1, 1, 1, 1]
            onFinished: {
                previousWallpaper.source = ""
                bgRoot.previousWallpaperSource = ""
                bgRoot.outgoingVideoPath = ""
                bgRoot.videoRevealHolding = false
                videoRevealHoldTimeout.stop()
                outgoingVideoPosTimer.stop()
                bgRoot.transitionProgress = 1.0
                // Remember the video path so a later switch back to a static
                // wallpaper can transition from the extracted frame.
                if (bgRoot.wallpaperIsVideo) bgRoot.currentWallpaperSource = bgRoot.wallpaperPath
                bgRoot.videoRevealActive = false
                Wallpapers.videoRevealFrom = ""
            }
        }

        Timer {
            id: transitionSafetyTimer
            interval: 300
            repeat: false
            onTriggered: {
                if (bgRoot.transitionProgress === 0.0) {
                    transitionAnim.restart()
                }
            }
        }

        Timer {
            id: wallpaperChangeTimer
            interval: (Config.options && Config.options.wallpaperSelector && Config.options.wallpaperSelector.changeInterval) ? Config.options.wallpaperSelector.changeInterval : 0
            running: interval > 0
            repeat: true
            onTriggered: {
                if (Wallpapers.folderModel.count > 0) {
                    Wallpapers.randomFromCurrentFolder()
                }
            }
        }

        // Sequential unlock reveal animation timers & controllers
        NumberAnimation {
            id: unlockMagicAnim
            target: bgRoot
            property: "unlockMagicProgress"
            from: 0.0
            to: 1.0
            duration: 1000
            easing.type: Easing.InOutCubic
            onFinished: {
                bgRoot.unlockMagicActive = false
                bgRoot.unlockMagicProgress = 0.0
            }
        }

        Timer {
            id: unlockGlideTimer
            interval: 800 // Duration of the glide back to original coordinates
            repeat: false
            onTriggered: {
                bgRoot.unlockGlideActive = false
                bgRoot.unlockMagicProgress = 0.0
                bgRoot.unlockMagicActive = true
                unlockMagicAnim.restart()
            }
        }

        Connections {
            target: GlobalStates
            function onScreenLockedChanged() {
                const onlyWhenLocked = Config.options.background.centeredWallpaperOnlyWhenLocked ?? false
                const sameWall = (Config.options.background.lockWall === "" || Config.options.background.lockWall === bgRoot.wallpaperPath)
                // The centered shape and its unlock reveal do not apply while a
                // live wallpaper is on screen.
                const canCenter = !bgRoot.wallpaperIsVideo

                if (GlobalStates.screenLocked) {
                    // Arm unlock transition for when the device unlocks
                    bgRoot.unlockArmed = onlyWhenLocked && sameWall && canCenter
                    unlockGlideTimer.stop()
                    unlockMagicAnim.stop()
                    bgRoot.unlockGlideActive = false
                    bgRoot.unlockMagicActive = false
                    bgRoot.unlockMagicProgress = 0.0
                } else if (onlyWhenLocked && sameWall && canCenter) {
                    if (bgRoot.centeredWallpaperFaceTracking && bgRoot.hasSubject) {
                        // Phase 1: Start glide back home from center
                        bgRoot.unlockMagicActive = false
                        bgRoot.unlockGlideActive = true
                        bgRoot.unlockArmed = false
                        unlockGlideTimer.restart()
                    } else {
                        // Already in center: start Phase 2 magic reveal directly
                        bgRoot.unlockGlideActive = false
                        bgRoot.unlockArmed = false
                        bgRoot.unlockMagicProgress = 0.0
                        bgRoot.unlockMagicActive = true
                        unlockMagicAnim.restart()
                    }
                } else {
                    bgRoot.unlockArmed = false
                    unlockGlideTimer.stop()
                    unlockMagicAnim.stop()
                    bgRoot.unlockGlideActive = false
                    bgRoot.unlockMagicActive = false
                    bgRoot.unlockMagicProgress = 0.0
                }
            }
        }

        Item {
            anchors.fill: parent

            Image {
                id: previousWallpaper
                x: bgRoot.outgoingIsLive ? 0 : wallpaper.x
                y: bgRoot.outgoingIsLive ? 0 : wallpaper.y
                width: bgRoot.outgoingIsLive ? parent.width : wallpaper.width
                height: bgRoot.outgoingIsLive ? parent.height : wallpaper.height
                fillMode: Image.PreserveAspectCrop
                cache: false
                smooth: true
                mipmap: true
                asynchronous: false
                layer.enabled: true
                visible: !blurLoader.active && !bgRoot.centeredWallpaperEnabled && previousWallpaper.source != ""
                    && (bgRoot.videoRevealHolding
                        || (bgRoot.videoRevealActive
                            ? bgRoot.transitionProgress >= 1.0
                            : (bgRoot.wallpaperAnimation !== "" && bgRoot.transitionProgress < 1.0)))
                opacity: (status === Image.Ready) ? 1 : 0
            }

            // Wallpaper
            StyledImage {
                id: wallpaper
                visible: opacity > 0 && !blurLoader.active && !bgRoot.centeredWallpaperEnabled
                    && (bgRoot.wallpaperAnimation === "" || bgRoot.transitionProgress >= 1.0)
                opacity: (status === Image.Ready && (!bgRoot.wallpaperIsVideo || !bgRoot.liveWallpaperActive)) ? 1 : 0
                cache: false
                smooth: true
                mipmap: true
                asynchronous: true
                onStatusChanged: {
                    if (status === Image.Ready) {
                        // Update portrait detection for vertical parallax using QML's intrinsic image size
                        bgRoot.wallpaperIsPortrait = (implicitHeight > implicitWidth)
                        const waitingForOutgoingVideo = bgRoot.outgoingVideoPath.length > 0
                            && !(outgoingVideoLoader.item && outgoingVideoLoader.item.videoReady)
                        if (!waitingForOutgoingVideo) {
                            transitionSafetyTimer.stop()
                            if (bgRoot.transitionProgress === 0.0) {
                                transitionAnim.restart()
                            }
                        }
                    } else if (status === Image.Error && !_cropFailed && _cropPath.length > 0 && _originalPath.length > 0) {
                        // Crop not generated yet (e.g. the zoom slider changed
                        // the requested resolution) — fall back to the original
                        // instead of leaving the wallpaper invisible (black).
                        _cropFailed = true
                    }
                }

                property int effectiveWorkspaceId: (GlobalStates.screenLocked || bgRoot.unlockArmed || bgRoot.unlockGlideActive || bgRoot.unlockMagicActive)
                    ? bgRoot.lastValidWorkspaceId
                    : ((bgRoot.currentActiveWorkspaceId >= 1 && bgRoot.currentActiveWorkspaceId <= 100)
                        ? bgRoot.currentActiveWorkspaceId
                        : bgRoot.lastValidWorkspaceId)
                property int workspaceIndex: effectiveWorkspaceId - 1
                property real middleFraction: 0.5
                property real fraction: {
                    // 0 - start of the picture
                    // 1 - end of the picture
                    if (bgRoot.totalWorkspaces <= 1) {
                        return middleFraction;
                    }
                    return Math.max(0, Math.min(1, workspaceIndex / (bgRoot.totalWorkspaces - 1)));
                }

                property real usedFractionX: {
                    let usedFraction = middleFraction;
                    if (bgRoot.workspaceParallaxEnabled && !bgRoot.verticalParallax) {
                        usedFraction = fraction;
                    }
                    if (bgRoot.sidebarParallaxEnabled) {
                        let sidebarFraction = bgRoot.parallaxRation / bgRoot.workspaceChunkSize / 2;
                        usedFraction += (sidebarFraction * GlobalStates.sidebarRightOpen - sidebarFraction * GlobalStates.sidebarLeftOpen);
                    }
                    return Math.max(0, Math.min(1, usedFraction));
                }
                property real usedFractionY: {
                    let usedFraction = middleFraction;
                    if (bgRoot.workspaceParallaxEnabled && bgRoot.verticalParallax) {
                        usedFraction = fraction;
                    }
                    return Math.max(0, Math.min(1, usedFraction));
                }

                x: {
                    if (bgRoot.screen.width > width) {
                        // Center the picture
                        return (bgRoot.screen.width - width) / 2;
                    }
                    return - bgRoot.parallaxTotalPixelsX * usedFractionX;
                }
                y: {
                    if (bgRoot.screen.height > height) {
                        // Center the picture
                        return (bgRoot.screen.height - height) / 2;
                    }
                    return - bgRoot.parallaxTotalPixelsY * usedFractionY;
                }

                // Use pre-cropped cache matching full scaled parallax resolution if available, fall back to original
                property string _originalPath: bgRoot.wallpaperSafetyTriggered ? "" : bgRoot.wallpaperPath
                property bool _cropFailed: false
                on_OriginalPathChanged: _cropFailed = false
                property string _cropPath: _originalPath.length > 0
                    ? Wallpapers.getCachedCropPath(_originalPath, Math.ceil(bgRoot.scaledWallpaperWidth), Math.ceil(bgRoot.scaledWallpaperHeight))
                    : ""
                // Retry the cached crop when the required resolution changes.
                on_CropPathChanged: _cropFailed = false
                source: (!_cropFailed && _cropPath.length > 0) ? _cropPath : _originalPath
                fillMode: Image.PreserveAspectCrop
                Behavior on x {
                    NumberAnimation {
                        duration: 600
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on y {
                    NumberAnimation {
                        duration: 600
                        easing.type: Easing.OutCubic
                    }
                }
                width: bgRoot.scaledWallpaperWidth
                height: bgRoot.scaledWallpaperHeight
            }


            // Temporary QtMultimedia video layer used as the "old" side of a
            // transition when leaving a live wallpaper so both videos animate
            // smoothly during the shader wipe, then unloads immediately after.
            Loader {
                id: outgoingVideoLoader
                anchors.fill: parent
                active: bgRoot.outgoingVideoPath.length > 0 && (bgRoot.videoRevealHolding || bgRoot.transitionProgress < 1.0)
                visible: !blurLoader.active && !bgRoot.centeredWallpaperEnabled
                opacity: bgRoot.videoRevealHolding ? 1 : 0
                source: active ? Qt.resolvedUrl("OutgoingVideoLayer.qml") : ""
                onLoaded: {
                    if (item) {
                        item.videoPath = bgRoot.outgoingVideoPath;
                        item.startPositionMs = bgRoot.outgoingVideoStartMs;
                        item.fallbackImage = bgRoot.previousWallpaperSource;
                    }
                }
            }

            Connections {
                target: outgoingVideoLoader.item
                function onVideoReadyChanged() {
                    if (outgoingVideoLoader.item && outgoingVideoLoader.item.videoReady
                        && bgRoot.transitionProgress === 0.0
                        && (bgRoot.videoRevealActive || wallpaper.status === Image.Ready)) {
                        transitionSafetyTimer.stop();
                        transitionAnim.restart();
                    }
                }
            }

            // Fully transparent texture used as the "new" side of a live
            // wallpaper reveal. Blending the old wallpaper into this reveals
            // the mpvpaper surface below the (transparent) Quickshell window.
            Rectangle {
                id: videoRevealTransparentSource
                anchors.fill: parent
                visible: false
                layer.enabled: bgRoot.videoRevealActive
                color: "transparent"
            }

            // Screen-aligned crop of the parallaxed static wallpaper used as the
            // "new" side when transitioning away from a 1:1 mpvpaper live wallpaper.
            ShaderEffectSource {
                id: wallpaperViewportSource
                visible: false
                sourceItem: (bgRoot.outgoingIsLive && !bgRoot.videoRevealActive && bgRoot.transitionProgress < 1.0)
                    ? wallpaper
                    : null
                sourceRect: Qt.rect(-wallpaper.x, -wallpaper.y, parent.width, parent.height)
                live: true
            }

            ShaderEffect {
                id: transitionEffect
                x: bgRoot.outgoingIsLive ? 0 : wallpaper.x
                y: bgRoot.outgoingIsLive ? 0 : wallpaper.y
                width: bgRoot.outgoingIsLive ? parent.width : wallpaper.width
                height: bgRoot.outgoingIsLive ? parent.height : wallpaper.height
                layer.enabled: blurLoader.active
                visible: !blurLoader.active && !bgRoot.centeredWallpaperEnabled
                    && bgRoot.wallpaperAnimation !== "" && bgRoot.transitionProgress < 1.0
                    && (bgRoot.videoRevealActive
                        ? previousWallpaper.status === Image.Ready
                        : wallpaper.status === Image.Ready)

                property var fromImage: (outgoingVideoLoader.status === Loader.Ready && outgoingVideoLoader.item)
                    ? outgoingVideoLoader.item
                    : previousWallpaper
                property var toImage: bgRoot.videoRevealActive
                    ? videoRevealTransparentSource
                    : (bgRoot.outgoingIsLive ? wallpaperViewportSource : wallpaper)
                property var source1: fromImage
                property var source2: toImage
                property real time: 0.0
                property real progress: bgRoot.transitionProgress
                property real aspectX: width / height
                property real aspectY: 1.0
                property vector2d aspectRatio: Qt.vector2d(aspectX, aspectY)
                property vector2d origin: (bgRoot.centeredWallpaperFaceTracking && bgRoot.hasSubject && bgRoot.currentShader === "magic")
                    ? Qt.vector2d(bgRoot.focalX, bgRoot.focalY)
                    : Qt.vector2d(bgRoot.transitionCenterX, bgRoot.transitionCenterY)
                property real smoothness: 0.08
                property real centerX: origin.x
                property real centerY: origin.y
                property real direction: bgRoot.transitionDirection
                property real fillMode: 0.0
                property real screenWidth: width
                property real screenHeight: height
                property real imageWidth1: width
                property real imageHeight1: height
                property real imageWidth2: width
                property real imageHeight2: height
                property vector4d fillColor: Qt.vector4d(0, 0, 0, 1)
                property real stripeCount: 16.0
                property real angle: 35.0

                fragmentShader: bgRoot.wallpaperAnimation !== ""
                    ? Qt.resolvedUrl(`shaders/${bgRoot.currentShader}.frag.qsb`)
                    : ""

                Timer {
                    interval: 16
                    repeat: true
                    running: transitionEffect.visible
                    onTriggered: transitionEffect.time += interval / 1000.0
                }
                onVisibleChanged: if (!visible) transitionEffect.time = 0.0
            }

            Loader {
                id: blurLoader
                // Blurring a live wallpaper would only dim the mpvpaper surface
                // below, so leave it untouched while a video is showing.
                active: Config.options.lock.blur.enable && !bgRoot.wallpaperIsVideo && (GlobalStates.screenLocked || scaleAnim.running)
                anchors.fill: wallpaper
                scale: GlobalStates.screenLocked ? Config.options.lock.blur.extraZoom : 1
                Behavior on scale {
                    NumberAnimation {
                        id: scaleAnim
                        duration: 400
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
                    }
                }
                sourceComponent: GaussianBlur {
                    source: bgRoot.wallpaperAnimation === "" || bgRoot.transitionProgress >= 1.0 ? wallpaper : transitionEffect
                    radius: GlobalStates.screenLocked ? Config.options.lock.blur.radius : 0
                    samples: radius * 2 + 1

                    Rectangle {
                        opacity: GlobalStates.screenLocked ? 1 : 0
                        anchors.fill: parent
                        color: CF.ColorUtils.transparentize(Appearance.colors.colLayer0, 0.7)
                    }
                }
            }

            Loader {
                id: fastBlurLoader
                active: (bgRoot.userBlurActive || bgRoot.overviewBlurActive)
                    && (!bgRoot.centeredWallpaperEnabled || bgRoot.blurFullScreen)
                anchors.fill: parent
                sourceComponent: Item {
                    id: blurRoot
                    anchors.fill: parent

                    readonly property real fadeWidth: 140
                    readonly property real blurRadius: 48
                    readonly property bool alignRight: (Config.options.background.splitSide ?? "left") === "right"
                    property real coreWidth: bgRoot.blurFullScreen ? blurRoot.width : blurRoot.width * bgRoot.splitFraction

                    Behavior on coreWidth {
                        NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                    }

                    FastBlur {
                        id: blurLayer
                        anchors.fill: parent
                        source: bgRoot.wallpaperAnimation === "" || bgRoot.transitionProgress >= 1.0 ? wallpaper : transitionEffect
                        radius: blurRoot.blurRadius

                        layer.enabled: !bgRoot.blurFullScreen
                        layer.effect: OpacityMask {
                            maskSource: Rectangle {
                                width: blurLayer.width
                                height: blurLayer.height
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: blurRoot.alignRight ? 1 - (blurRoot.coreWidth / blurRoot.width) : Math.max(0, (blurRoot.coreWidth - blurRoot.fadeWidth) / blurRoot.width); color: blurRoot.alignRight ? "transparent" : "white" }
                                    GradientStop { position: blurRoot.alignRight ? Math.min(1, 1 - (blurRoot.coreWidth - blurRoot.fadeWidth) / blurRoot.width) : Math.min(1, blurRoot.coreWidth / blurRoot.width); color: blurRoot.alignRight ? "white" : "transparent" }
                                }
                            }
                        }
                    }
                }
            }

            Item {
                id: lockedFrameContainer
                anchors.fill: wallpaper
                layer.enabled: true
                layer.smooth: true
                visible: bgRoot.centeredWallpaperEnabled

                Rectangle {
                    id: centeredWallpaperBg
                    anchors.fill: parent
                    color: bgRoot.centeredWallpaperColor
                    opacity: bgRoot.centeredWallpaperEnabled ? 1 : 0
                    visible: opacity > 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 350
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
                        }
                    }
                }

                MaterialShape {
                    id: centeredWallpaperShapeItem
                    property real targetCenterX: (!GlobalStates.screenLocked && bgRoot.centeredWallpaperFaceTracking && bgRoot.hasSubject)
                        ? Math.max(-wallpaper.x + width / 2 + 40, Math.min(-wallpaper.x + bgRoot.screen.width - width / 2 - 40, wallpaper.width * bgRoot.focalX))
                        : (bgRoot.screen.width / 2) - wallpaper.x
                    property real targetCenterY: (!GlobalStates.screenLocked && bgRoot.centeredWallpaperFaceTracking && bgRoot.hasSubject)
                        ? Math.max(-wallpaper.y + height / 2 + 40, Math.min(-wallpaper.y + bgRoot.screen.height - height / 2 - 40, wallpaper.height * bgRoot.focalY))
                        : (bgRoot.screen.height / 2) - wallpaper.y

                    x: targetCenterX - width / 2
                    y: targetCenterY - height / 2

                    Behavior on x {
                        NumberAnimation {
                            duration: 800
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
                        }
                    }
                    Behavior on y {
                        NumberAnimation {
                            duration: 800
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
                        }
                    }

                    width: bgRoot.centeredWallpaperSize
                    height: bgRoot.centeredWallpaperSize

                    Behavior on width {
                        NumberAnimation {
                            duration: 800
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
                        }
                    }
                    Behavior on height {
                        NumberAnimation {
                            duration: 800
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
                        }
                    }

                    color: bgRoot.centeredWallpaperColor
                    shape: bgRoot.centeredWallpaperShape
                    transformOrigin: Item.Center
                    visible: opacity > 0

                    state: bgRoot.centeredWallpaperEnabled ? "shown" : "hidden"

                    states: [
                        State {
                            name: "shown"
                            PropertyChanges { target: centeredWallpaperShapeItem; scale: 1; opacity: 1 }
                        },
                        State {
                            name: "hidden"
                            PropertyChanges { target: centeredWallpaperShapeItem; scale: 1.4; opacity: 0 }
                        }
                    ]

                    transitions: [
                        Transition {
                            to: "shown"
                            ParallelAnimation {
                                NumberAnimation { target: centeredWallpaperShapeItem; property: "scale"; duration: Appearance.animation.elementMove.duration; easing.type: Easing.InOutCubic }
                                NumberAnimation { target: centeredWallpaperShapeItem; property: "opacity"; duration: Appearance.animation.elementMove.duration; easing.type: Easing.InOutCubic }
                            }
                        },
                        Transition {
                            to: "hidden"
                            ParallelAnimation {
                                NumberAnimation { target: centeredWallpaperShapeItem; property: "scale"; duration: Appearance.animation.elementMove.duration; easing.type: Easing.InOutCubic }
                                NumberAnimation { target: centeredWallpaperShapeItem; property: "opacity"; duration: Appearance.animation.elementMove.duration; easing.type: Easing.InOutCubic }
                            }
                        }
                    ]

                    layer.enabled: true
                    layer.effect: OpacityMask {
                        maskSource: MaterialShape {
                            width: centeredWallpaperShapeItem.width
                            height: centeredWallpaperShapeItem.height
                            shape: bgRoot.centeredWallpaperShape
                        }
                    }

                    Item {
                        id: framedImageContainer
                        anchors.fill: parent
                        clip: true

                        StyledImage {
                            id: framedImage

                            readonly property real frameW: centeredWallpaperShapeItem.width
                            readonly property real frameH: centeredWallpaperShapeItem.height

                            // Minimum scale so the image always covers the entire frame
                            readonly property real minCoverScale: (wallpaper.width > 0 && wallpaper.height > 0)
                                ? Math.max(frameW / wallpaper.width, frameH / wallpaper.height)
                                : 1.0

                            // Scaling factor so the subject occupies ~65% of the frame
                            readonly property real subjectScale: {
                                if (!bgRoot.centeredWallpaperFaceTracking || !bgRoot.hasSubject) {
                                    return Math.max(minCoverScale, 0.5);
                                }
                                const subjW = wallpaper.width * bgRoot.subjectWidthRel;
                                const subjH = wallpaper.height * bgRoot.subjectHeightRel;
                                const maxSubjDim = Math.max(subjW, subjH);
                                if (maxSubjDim <= 0) return Math.max(minCoverScale, 0.5);

                                const targetSubjSize = Math.min(frameW, frameH) * 0.65;
                                const desiredScale = targetSubjSize / maxSubjDim;
                                // Can scale down to minCoverScale for large subjects, but never zoom in past 0.5x
                                return Math.max(minCoverScale, Math.min(0.5, desiredScale));
                            }

                            readonly property real effectiveScale: (bgRoot.centeredWallpaperFaceTracking && bgRoot.hasSubject)
                                ? subjectScale
                                : Math.max(minCoverScale, 0.5)

                            width: wallpaper.width * effectiveScale
                            height: wallpaper.height * effectiveScale

                            // Translation bounds: ensure image always fully covers the frame
                            readonly property real minX: Math.min(0, frameW - width)
                            readonly property real maxX: 0
                            readonly property real minY: Math.min(0, frameH - height)
                            readonly property real maxY: 0

                            property real rawSubjectCenteredX: (frameW / 2) - (width * bgRoot.focalX)
                            property real rawSubjectCenteredY: (frameH / 2) - (height * bgRoot.focalY)
                            property real subjectCenteredX: Math.max(minX, Math.min(maxX, rawSubjectCenteredX))
                            property real subjectCenteredY: Math.max(minY, Math.min(maxY, rawSubjectCenteredY))
                            property real peepholeX: Math.max(minX, Math.min(maxX, -centeredWallpaperShapeItem.x * effectiveScale))
                            property real peepholeY: Math.max(minY, Math.min(maxY, -centeredWallpaperShapeItem.y * effectiveScale))

                            x: (bgRoot.centeredWallpaperFaceTracking && bgRoot.hasSubject) ? subjectCenteredX : peepholeX
                            y: (bgRoot.centeredWallpaperFaceTracking && bgRoot.hasSubject) ? subjectCenteredY : peepholeY

                            Behavior on x {
                                NumberAnimation {
                                    duration: 800
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
                                }
                            }
                            Behavior on y {
                                NumberAnimation {
                                    duration: 800
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
                                }
                            }
                            Behavior on width {
                                NumberAnimation {
                                    duration: 800
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
                                }
                            }
                            Behavior on height {
                                NumberAnimation {
                                    duration: 800
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
                                }
                            }

                            source: wallpaper.source
                            fillMode: Image.PreserveAspectCrop
                            cache: false
                            antialiasing: true
                            mipmap: true
                        }
                    }
                }
            }

            ShaderEffect {
                id: unlockMagicEffect
                anchors.fill: wallpaper
                visible: bgRoot.unlockMagicActive

                property var fromImage: lockedFrameContainer
                property var toImage: wallpaper
                property var source1: lockedFrameContainer
                property var source2: wallpaper
                property real time: 0.0
                property real progress: bgRoot.unlockMagicProgress
                property real aspectX: width / height
                property real aspectY: 1.0
                property vector2d aspectRatio: Qt.vector2d(aspectX, aspectY)
                property vector2d origin: (bgRoot.centeredWallpaperFaceTracking && bgRoot.hasSubject)
                    ? Qt.vector2d(bgRoot.focalX, bgRoot.focalY)
                    : Qt.vector2d(0.5, 0.5)

                fragmentShader: Qt.resolvedUrl("shaders/magic.frag.qsb")

                Timer {
                    interval: 16
                    repeat: true
                    running: unlockMagicEffect.visible
                    onTriggered: unlockMagicEffect.time += interval / 1000.0
                }
                onVisibleChanged: if (!visible) unlockMagicEffect.time = 0.0
            }

            FadeLoader {
                id: visualizerLoader
                shown: Config.options.background.widgets.visualizer ? Config.options.background.widgets.visualizer.enable : false
                sourceComponent: VisualizerWidget {
                    screenWidth: bgRoot.screen.width
                    screenHeight: bgRoot.screen.height
                    scaledScreenWidth: bgRoot.screen.width
                    scaledScreenHeight: bgRoot.screen.height
                    wallpaperScale: 1
                }
            }

            WidgetCanvas {
                id: widgetCanvas
                width: parent.width
                height: parent.height
                readonly property real parallaxFactor: {
                    var f = Config.options.background.parallax.widgetsFactor;
                    return f / bgRoot.effectiveParallaxRatio;
                }
                readonly property bool locked: GlobalStates.screenLocked
                readonly property bool widgetsLocked: locked || Config.options.background.parallax.lockWidgets
                // mpvpaper draws a fixed surface with no parallax, so moving the
                // widgets across it only looks like drift. Keep them pinned to
                // their configured places while a live wallpaper is active or when locked.
                x: (bgRoot.backgroundParallaxEnabled && !bgRoot.verticalParallax && !bgRoot.wallpaperIsVideo && !widgetsLocked) ? (wallpaper.x * parallaxFactor) : 0
                y: (bgRoot.backgroundParallaxEnabled && bgRoot.verticalParallax && !bgRoot.wallpaperIsVideo && !widgetsLocked) ? (wallpaper.y * parallaxFactor) : 0

                transitions: Transition {
                    PropertyAnimation {
                        properties: "width,height"
                        duration: Appearance.animation.elementMove.duration
                        easing.type: Appearance.animation.elementMove.type
                        easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                    }
                    AnchorAnimation {
                        duration: Appearance.animation.elementMove.duration
                        easing.type: Appearance.animation.elementMove.type
                        easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.customImage ? Config.options.background.widgets.customImage.enable : false
                    sourceComponent: CustomImage {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.calendar ? Config.options.background.widgets.calendar.enable : false
                    sourceComponent: CalendarWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.weather ? Config.options.background.widgets.weather.enable : false
                    sourceComponent: WeatherWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.clock ? Config.options.background.widgets.clock.enable : false
                    sourceComponent: ClockWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                        wallpaperSafetyTriggered: bgRoot.wallpaperSafetyTriggered
                        frameActive: bgRoot.centeredWallpaperEnabled
                        lockAtTop: bgRoot.wallpaperIsVideo
                        frameHeight: (typeof centeredWallpaperShapeItem !== "undefined" && centeredWallpaperShapeItem) ? centeredWallpaperShapeItem.height : (Config.options?.background?.centeredWallpaperSize ?? 400)
                        frameColor: bgRoot.centeredWallpaperColor
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.notes ? Config.options.background.widgets.notes.enable : false
                    sourceComponent: NotesWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                    }
                }
                FadeLoader {
                    id: mediaLoader
                    property bool enableLoading: true
                    shown: (Config.options.background.widgets.media ? Config.options.background.widgets.media.enable : false) && enableLoading
                    sourceComponent: MediaWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.images ? Config.options.background.widgets.images.enable : false
                    sourceComponent: ImageConverterWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.resources ? Config.options.background.widgets.resources.enable : false
                    sourceComponent: ResourcesWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.worldClock ? Config.options.background.widgets.worldClock.enable : false
                    sourceComponent: WorldClockWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.userCard ? Config.options.background.widgets.userCard.enable : false
                    sourceComponent: UserCardWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.todo ? Config.options.background.widgets.todo.enable : false
                    sourceComponent: TodoWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.timers ? Config.options.background.widgets.timers.enable : false
                    sourceComponent: TimerWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                    }
                }
            }

            DropArea {
                id: wallpaperDropArea
                anchors.fill: parent
                z: -3
                keys: ["application/x-widget-key", "text/uri-list"]

                onDropped: (drop) => {
                    if (drop.hasFormat("application/x-widget-key")) {
                        const key = drop.getDataAsString("application/x-widget-key")
                        if (key && Config.options && Config.options.background && Config.options.background.widgets && Config.options.background.widgets[key]) {
                            Config.options.background.widgets[key].enable = true
                            Config.options.background.widgets[key].placementStrategy = "free"
                            Config.options.background.widgets[key].x = Math.max(20, Math.min(drop.x - 100, bgRoot.screen.width - 250))
                            Config.options.background.widgets[key].y = Math.max(20, Math.min(drop.y - 50, bgRoot.screen.height - 200))
                            GlobalStates.widgetPickerOpen = false
                        }
                        drop.acceptProposedAction()
                        return
                    }

                    if (drop.hasUrls) {
                        const url = drop.urls[0]
                        if (url) {
                            const path = FileUtils.trimFileProtocol(url.toString())
                            if (/\.(jpg|jpeg|png|webp|mp4|webm|mkv|avi|mov)$/i.test(path)) {
                                Wallpapers.select(path, Appearance.m3colors.darkmode)
                            }
                        }
                        drop.acceptProposedAction()
                    }
                }
            }

            MouseArea {
                id: desktopRightClickArea
                anchors.fill: parent
                z: -2
                acceptedButtons: Qt.RightButton
                onClicked: (mouse) => {
                    GlobalStates.desktopMenuScreen = bgRoot.screen
                    GlobalStates.desktopMenuX = mouse.x
                    GlobalStates.desktopMenuY = mouse.y
                    GlobalStates.desktopMenuOpen = true
                }
            }
        }
    }
}
