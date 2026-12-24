import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import Quickshell.Wayland._IdleNotify
import "components"
import "pages"
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.models
import qs.modules.common.widgets
import qs.services

Scope {
    id: dynamicIslandScope

    property string faceIdState: "" // "", "scanning", "center", "left", "right", "verified", "failed"
    property bool faceIdVisible: false
    property int faceIdShakePulse: 0

    function setFaceIdState(state) {
        const s = (state || "").toLowerCase().trim();
        if (s === "clear" || s === "") {
            scopeFaceIdTimer.stop();
            dynamicIslandScope.faceIdState = "";
            scopeFaceIdHideTimer.restart();
            return;
        }
        if (s !== "scanning" && s !== "center" && s !== "left" && s !== "right" && s !== "verified" && s !== "failed")
            return;
        scopeFaceIdHideTimer.stop();
        dynamicIslandScope.faceIdState = s;
        dynamicIslandScope.faceIdVisible = true;
        if (s === "scanning" || s === "center" || s === "left" || s === "right") {
            scopeFaceIdTimer.interval = 12000;
        } else if (s === "verified") {
            scopeFaceIdTimer.interval = 1200;
        } else {
            scopeFaceIdTimer.interval = 1800;
            dynamicIslandScope.faceIdShakePulse += 1;
        }
        scopeFaceIdTimer.restart();
    }

    Timer {
        id: scopeFaceIdTimer
        interval: 12000
        repeat: false
        onTriggered: dynamicIslandScope.setFaceIdState("clear")
    }

    Timer {
        id: scopeFaceIdHideTimer
        interval: 220
        repeat: false
        onTriggered: {
            if (dynamicIslandScope.faceIdState === "") {
                dynamicIslandScope.faceIdVisible = false;
            }
        }
    }

    Variants {
        // For each monitor - only show when vertical bar is enabled
        model: {
            if (!Config.options.bar.vertical)
                return [];

            const screens = Quickshell.screens;
            const list = Config.options.bar.screenList;
            if (!list || list.length === 0)
                return screens;

            return screens.filter((screen) => {
                return list.includes(screen.name);
            });
        }

        PanelWindow {
            id: islandRoot

            required property ShellScreen modelData

            readonly property HyprlandMonitor hyprlandMonitor: Hyprland.monitorFor(modelData)
            readonly property var workspacesForMonitor: Hyprland.workspaces.values.filter(workspace => workspace.monitor && hyprlandMonitor && workspace.monitor.name === hyprlandMonitor.name)
            readonly property bool waylandFullscreen: workspacesForMonitor.some(workspace => workspace.active && workspace.toplevels.values.some(window => window.wayland?.fullscreen))
            readonly property bool effectiveFullscreen: waylandFullscreen || islandContainer.hasFullscreen
            readonly property bool suppressedBySystem: GlobalStates.screenLocked || effectiveFullscreen

            onSuppressedBySystemChanged: {
                if (suppressedBySystem) {
                    islandContainer.manualExpanded = false;
                }
            }

            screen: modelData
            visible: !suppressedBySystem
            implicitHeight: islandContainer.height + Appearance.sizes.hyprlandGapsOut * 2
            color: "transparent"
            WlrLayershell.namespace: "quickshell:dynamicIsland"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.exclusiveZone: -1 // Don't reserve space, float over windows

            anchors {
                top: true
                left: true
                right: true
            }

            // Main Container (Includes Trigger + Island)
            Item {
                // desktop -> show
                // idle -> show (unless fullscreen)

                id: islandContainer

                // Properties Shortcuts
                readonly property var availablePlayers: MprisController.players
                property var activePlayer: MprisController.activePlayer
                property bool hasMedia: activePlayer !== null

                MediaArtColorContext {
                    id: dynamicMediaColorContext
                    activePlayer: islandContainer.activePlayer
                }

                property alias popupType: logic.popupType
                property alias popupTitle: logic.popupTitle
                property alias popupMessage: logic.popupMessage
                property alias hasPopup: logic.hasPopup
                property alias popupCategory: logic.popupCategory
                property alias popupAction: logic.popupAction
                property alias bluetoothDevices: logic.bluetoothDevices
                property alias hasBluetoothDevices: logic.hasBluetoothDevices
                // Hover state for M3 State Layer
                property bool isHovered: false
                // Battery State Shadow (Combines System and Log Events)
                property string batterySource: "system"
                // "system" or "custom"
                property real customBatteryPercent: 0
                property bool customBatteryCharging: false
                property string customBatteryName: "Battery"
                property bool isCharging: batterySource === "system" ? Battery.isPluggedIn : customBatteryCharging
                property real batteryPercent: batterySource === "system" ? Battery.percentage : customBatteryPercent
                // Reactive open-window tracking (polling fallback)
                property bool hasOpenWindow: false
                property bool hasFullscreen: false
                property bool suppressAutomaticModes: islandRoot.effectiveFullscreen || GlobalStates.screenLocked
                property bool effectiveHasPopup: hasPopup && !suppressAutomaticModes
                // Modes: 0=Idle/Media, 1=Volume, 2=Brightness, 3=CustomPopup, 4=Battery
                property int modeOverride: 0
                property int mode: suppressAutomaticModes ? 0 : (modeOverride > 0 ? modeOverride : (effectiveHasPopup ? 3 : 0))
                property string expandedPageKey: islandContainer.hasMedia ? "media" : "idle"
                property real lastVolume: Audio.value
                property real lastBrightness: Brightness.monitors.length > 0 ? Brightness.monitors[0].brightness : 0
                // Prevent startup triggers and hide island for 1s
                property bool initialized: false
                property bool manualExpanded: false
                property string hudShape: "squircle" // "squircle", "circle", "clover", "puffy", "flower"
                property int idleClockShapeIndex: -1
                property bool mediaVinylMode: false
                readonly property bool hasActiveMorph: Boolean((islandSatellite && islandSatellite.morphRunning) || (islandPrivacySatellite && islandPrivacySatellite.morphRunning))
                readonly property bool isAttachingOrDetaching: Boolean(
                    hasActiveMorph
                    || (islandSatellite && islandSatellite.isAttachingOrDetaching)
                    || (islandPrivacySatellite && islandPrivacySatellite.isAttachingOrDetaching)
                    || (islandPill && (islandPill.recoilRunning || islandPill.satelliteExpandRunning))
                )
                readonly property bool islandHovered: triggerArea.containsMouse || islandHoverTracker.hovered || (islandSatellite && islandSatellite.hovered) || (islandPrivacySatellite && islandPrivacySatellite.hovered)
                property bool islandVisible: !GlobalStates.overviewOpen && !islandRoot.suppressedBySystem && (hasActiveMorph || (islandPrivacySatellite && islandPrivacySatellite.pendingAttach) || (islandSatellite && islandSatellite.pendingAttach) || islandHovered || hoverExitTimer.running || taskRevealTimer.running || manualExpanded || (!suppressAutomaticModes && (mode !== 0 || (!hasOpenWindow) || (hasOpenWindow && idleMon.isIdle))))
                property bool expanded: manualExpanded && mode === 0 && !effectiveHasPopup
                property bool storageWarningActive: false
                // Keep the island visually separate from the screen edge.
                property real floatingTopMargin: 12
                // Time State
                // Time State
                property string currentTime: Qt.formatTime(new Date(), "h:mm AP")
                property string currentTimeWithSeconds: Qt.formatTime(new Date(), "h:mm AP")
                property string currentDate: Qt.formatDate(new Date(), "ddd, MMM d")

                property list<real> visualizerPoints: GlobalStates.visualizerPoints
                readonly property bool visualizerActive: islandContainer.hasMedia
                    && islandPill.renderMode === 0
                    && !islandContainer.expanded
                    && islandContainer.islandVisible
                    && islandPill.renderActive
                    && islandPill.scale > 0.5
                    && (!islandContainer.hasOpenWindow || triggerArea.containsMouse)
                onVisualizerActiveChanged: {
                    CavaService.setIslandActive(islandRoot.screen.name, visualizerActive)
                }
                Component.onCompleted: {
                    if (visualizerActive) CavaService.setIslandActive(islandRoot.screen.name, true);
                    islandContainer.updateHasOpenWindow();
                }
                Component.onDestruction: {
                    CavaService.setIslandActive(islandRoot.screen.name, false)
                }

                function updateHasOpenWindow() {
                    // find the monitor for this panel
                    var monitor = HyprlandData.monitors.find((m) => {
                        return m.name === islandRoot.screen.name;
                    });
                    if (!monitor || !monitor.activeWorkspace) {
                        hasOpenWindow = false;
                        hasFullscreen = false;
                        return ;
                    }
                    var wid = monitor.activeWorkspace.id ?? -1;
                    if (wid < 0) {
                        hasOpenWindow = false;
                        hasFullscreen = false;
                        return ;
                    }
                    var clients = HyprlandData.hyprlandClientsForWorkspace(wid);
                    hasOpenWindow = clients && clients.length > 0;
                    // Check for fullscreen clients
                    let fs = false;
                    if (clients) {
                        for (let i = 0; i < clients.length; i++) {
                            if (clients[i].fullscreen || clients[i].fullscreenClient) {
                                fs = true;
                                break;
                            }
                        }
                    }
                    hasFullscreen = fs;
                }

                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                // Height is just island height (since no gap now)
                // Fixed max surface size to prevent Wayland resize jitter
                implicitHeight: 320
                implicitWidth: 600
                opacity: initialized ? 1 : 0

                // Dynamic Input Mask Target
                Item {
                    id: maskTarget

                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    // When hidden, only mask the trigger area (10px height). When visible, cover pill and both satellites.
                    readonly property real rightExtent: (islandPill.width / 2) + ((islandSatellite && islandSatellite.visible) ? (islandSatellite.anchors.leftMargin + islandSatellite.width) : 0)
                    readonly property real leftExtent: (islandPill.width / 2) + ((islandPrivacySatellite && islandPrivacySatellite.visible) ? (islandPrivacySatellite.anchors.rightMargin + islandPrivacySatellite.width) : 0)
                    readonly property real maxExtent: Math.max(rightExtent, leftExtent)
                    width: islandContainer.islandVisible ? Math.max(triggerArea.width, maxExtent * 2 * islandPill.targetScale) : triggerArea.width
                    height: islandContainer.islandVisible ? islandContainer.floatingTopMargin + Math.max(islandPill.height, Math.max((islandSatellite ? islandSatellite.height : 0), (islandPrivacySatellite ? islandPrivacySatellite.height : 0))) * islandPill.targetScale + 10 : triggerArea.height
                }

                // Trigger area at the top (Thin strip)
                MouseArea {
                    id: triggerArea

                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 300
                    height: 10
                    hoverEnabled: true // Always valid for hover
                    onEntered: {
                        taskRevealTimer.stop();
                        hoverExitTimer.stop();
                    }
                    onExited: hoverExitTimer.restart()
                }

                // Logic Properties
                // Logic Controller
                IslandLogic {
                    id: logic
                    busyMorphing: islandContainer.hasActiveMorph

                    onBatteryEvent: (plugged) => {
                        if (islandContainer.suppressAutomaticModes)
                            return;

                        islandContainer.batterySource = "system"; // Reset to system
                        islandContainer.isCharging = plugged;
                        islandContainer.modeOverride = 4;
                        modeTimer.restart();
                    }
                    onRequestCustomBattery: (percent, name) => {
                        if (islandContainer.suppressAutomaticModes)
                            return;

                        islandContainer.batterySource = "custom";
                        islandContainer.customBatteryPercent = percent;
                        islandContainer.customBatteryName = name;
                        islandContainer.customBatteryCharging = false;
                        islandContainer.modeOverride = 4;
                        modeTimer.restart();
                    }
                }

                // Native Quickshell IPC Interface for Dynamic Island
                IpcHandler {
                    target: "dynamicIsland"

                    // Accepts a pipe-delimited payload "type|title|message|category|action" or a single message
                    function show(payload: string): void {
                        if (!payload) return;
                        var parts = payload.split("|");
                        if (parts.length >= 3) {
                            var t = parts[0];
                            var title = parts[1];
                            var msg = parts[2];
                            var cat = parts.length >= 4 ? parts[3] : "generic";
                            var act = parts.length >= 5 ? parts[4] : "";
                            logic.showPopup(t, title, msg, cat, act);
                        } else {
                            logic.showPopup("neutral", "System", payload, "generic", "");
                        }
                    }

                    // Accepts structured JSON: '{"type":"good","title":"Done","message":"Saved","category":"download","action":"complete"}'
                    function showJson(jsonStr: string): void {
                        try {
                            var data = JSON.parse(jsonStr);
                            logic.showPopup(data.type || "neutral", data.title || "", data.message || "", data.category || "generic", data.action || "");
                        } catch (e) {
                            print("DynamicIsland IPC error parsing JSON: " + e);
                        }
                    }

                    function clear(): void {
                        logic.clearQueue();
                    }

                    function expand(pageKey: string): void {
                        if (islandContainer.isAttachingOrDetaching) return;
                        if (pageKey && pageKey.length > 0)
                            islandContainer.expandedPageKey = pageKey;
                        islandContainer.manualExpanded = true;
                    }

                    function collapse(): void {
                        islandContainer.manualExpanded = false;
                    }

                    function setMode(modeNum: int): void {
                        islandContainer.modeOverride = modeNum;
                        modeTimer.restart();
                    }

                    function setBattery(percent: real, charging: bool, label: string): void {
                        islandContainer.batterySource = "custom";
                        islandContainer.customBatteryPercent = percent;
                        islandContainer.customBatteryCharging = charging;
                        islandContainer.customBatteryName = label;
                        islandContainer.modeOverride = 4;
                        modeTimer.restart();
                    }

                    function setHudShape(shapeName: string): void {
                        islandContainer.hudShape = shapeName;
                    }

                    function faceId(state: string): void {
                        dynamicIslandScope.setFaceIdState(state);
                    }

                    function toggleBreak(): void {
                        Persistent.states.timer.pomodoro.isBreak = !Persistent.states.timer.pomodoro.isBreak;
                        Persistent.states.timer.pomodoro.start = TimerService.getCurrentTimeInSeconds();
                        TimerService.refreshPomodoro();
                    }

                    function togglePomodoro(): void {
                        TimerService.togglePomodoro();
                    }
                }

                Timer {
                    id: startupTimer

                    interval: 1000 // 1 second delay
                    running: true
                    onTriggered: islandContainer.initialized = true
                }

                // UI Triggers (Volume/Brightness)
                Connections {
                    target: Audio
                    function onValueChanged() {
                        if (!islandContainer.initialized || islandContainer.suppressAutomaticModes)
                            return;

                        var v = Audio.value;
                        if (isNaN(v) || v === undefined)
                            return;

                        // Suppress volume popup if Bluetooth popup is showing (ghost trigger on connect/disconnect)
                        if (islandContainer.hasPopup) {
                            var t = islandContainer.popupTitle.toLowerCase();
                            var m = islandContainer.popupMessage.toLowerCase();
                            if (t.includes("bluetooth") && (m.includes("connect") || m.includes("disconnect")))
                                return;
                        }
                        var oldV = (islandContainer.lastVolume !== undefined && !isNaN(islandContainer.lastVolume)) ? islandContainer.lastVolume : v;
                        var delta = v - oldV;
                        islandContainer.lastVolume = v;
                        islandContainer.modeOverride = 1;
                        modeTimer.restart();
                        if (Math.abs(delta) > 0.001)
                            islandPill.triggerOsdVelocitySquish(delta);
                    }

                    function onSinkChanged() {
                        islandContainer.lastVolume = Audio.value;
                    }
                }

                Connections {
                    target: Audio.sink ? Audio.sink.audio : null
                    function onVolumeChanged() {
                        if (!islandContainer.initialized || islandContainer.suppressAutomaticModes)
                            return;

                        var v = Audio.value;
                        if (isNaN(v) || v === undefined)
                            return;

                        if (islandContainer.hasPopup) {
                            var t = islandContainer.popupTitle.toLowerCase();
                            var m = islandContainer.popupMessage.toLowerCase();
                            if (t.includes("bluetooth") && (m.includes("connect") || m.includes("disconnect")))
                                return;
                        }
                        var oldV = (islandContainer.lastVolume !== undefined && !isNaN(islandContainer.lastVolume)) ? islandContainer.lastVolume : v;
                        var delta = v - oldV;
                        islandContainer.lastVolume = v;
                        islandContainer.modeOverride = 1;
                        modeTimer.restart();
                        if (Math.abs(delta) > 0.001)
                            islandPill.triggerOsdVelocitySquish(delta);
                    }

                    function onMutedChanged() {
                        if (!islandContainer.initialized || islandContainer.suppressAutomaticModes)
                            return;

                        islandContainer.lastVolume = Audio.value;
                        islandContainer.modeOverride = 1;
                        modeTimer.restart();
                        islandPill.triggerOsdVelocitySquish(-0.06, -1);
                    }
                }

                Connections {
                    function onBrightnessChanged() {
                        if (islandContainer.suppressAutomaticModes)
                            return ;

                        // Snapshot current brightness before expanding
                        var b = (Brightness.monitors.length > 0 && Brightness.monitors[0]) ? Brightness.monitors[0].brightness : islandContainer.lastBrightness;
                        var oldB = (islandContainer.lastBrightness !== undefined && !isNaN(islandContainer.lastBrightness)) ? islandContainer.lastBrightness : b;
                        var deltaB = b - oldB;
                        islandContainer.lastBrightness = b;
                        islandContainer.modeOverride = 2;
                        modeTimer.restart();
                        if (Math.abs(deltaB) > 0.001)
                            islandPill.triggerOsdVelocitySquish(deltaB);
                    }

                    target: Brightness
                }

                Connections {
                    function onIsPluggedInChanged() {
                        if (islandContainer.suppressAutomaticModes)
                            return ;

                        islandContainer.isCharging = Battery.isPluggedIn;
                        logic.popupCategory = "battery";
                        logic.popupAction = Battery.isPluggedIn ? "charging" : "unplugged";
                        islandContainer.modeOverride = 4;
                        modeTimer.restart();
                    }

                    function onPercentageChanged() {
                        if (islandContainer.suppressAutomaticModes)
                            return ;

                        // Trigger if plugged in and reaches 100% (or very close to it)
                        // Use a flag or check checks to avoid spam, but since modeTimer resets status, a re-trigger is acceptable if it fluctuates logic wise.
                        if (Battery.isPluggedIn && Battery.percentage >= 0.99) {
                            islandContainer.batterySource = "system";
                            islandContainer.isCharging = Battery.isPluggedIn;
                            logic.popupCategory = "battery";
                            logic.popupAction = "charging";
                            islandContainer.modeOverride = 4;
                            modeTimer.restart();
                        }
                    }

                    target: Battery
                }

                Connections {
                    function onDiskUsedPercentageChanged() {
                        if (ResourceUsage.diskUsedPercentage >= 0.95) {
                            if (islandContainer.storageWarningActive)
                                return ;

                            islandContainer.storageWarningActive = true;
                            logic.showPopup("bad", "Storage", Math.round(ResourceUsage.diskUsedPercentage * 100) + "% full", "storage", "low");
                            if (!islandContainer.suppressAutomaticModes)
                                modeTimer.restart();
                        } else {
                            islandContainer.storageWarningActive = false;
                        }
                    }

                    target: ResourceUsage
                }
                Connections {
                    target: HyprlandData
                    function onWindowListChanged() {
                        islandContainer.updateHasOpenWindow();
                    }
                    function onActiveWorkspaceChanged() {
                        islandContainer.updateHasOpenWindow();
                    }
                    function onMonitorsChanged() {
                        islandContainer.updateHasOpenWindow();
                    }
                }

                IdleMonitor {
                    id: idleMon

                    timeout: 8 // Stay hidden longer before showing on idle
                    enabled: true
                }

                Timer {
                    id: modeTimer

                    interval: islandContainer.batterySource === "custom" ? 5000 : 2000
                    onTriggered: {
                        islandContainer.modeOverride = 0;
                        // Reset source after timeout
                        if (islandContainer.batterySource === "custom")
                            islandContainer.batterySource = "system";

                    }
                }

                Timer {
                    id: hoverExitTimer

                    interval: 2000
                    repeat: false
                    onTriggered: islandContainer.manualExpanded = false
                }

                Timer {
                    id: taskRevealTimer

                    interval: 4000
                    repeat: false
                }

                // Keystone Unified Liquid Capillary Morph Surface for Dual Satellites
                PillMorphSurface {
                    id: islandMorphSurface
                    anchors.fill: parent
                    readonly property bool rightMorphing: Boolean(islandSatellite && islandSatellite.morphProgress > 0.001 && islandSatellite.morphProgress < 0.999)
                    readonly property bool leftMorphing: Boolean(islandPrivacySatellite && islandPrivacySatellite.morphProgress > 0.001 && islandPrivacySatellite.morphProgress < 0.999)
                    visible: islandContainer.mode === 0 && !islandContainer.expanded && (rightMorphing || leftMorphing)
                    opacity: visible ? 1.0 : 0.0
                    surfaceColor: (typeof islandBackground !== "undefined" && islandBackground) ? islandBackground.bgColor : Appearance.colors.colLayer0

                    mainCenter: Qt.vector2d(islandPill.x + islandPill.width / 2, islandPill.y + islandPill.height / 2)
                    mainSize: Qt.vector2d(islandPill.width, islandPill.height)
                    mainRadius: (typeof islandBackground !== "undefined" && islandBackground) ? islandBackground.cornerRadius : islandPill.height / 2

                    // Right Satellite (+X)
                    rightSatelliteCenter: rightMorphing ? Qt.vector2d(islandSatellite.x + islandSatellite.width / 2, islandSatellite.y + islandSatellite.height / 2) : Qt.vector2d(0, 0)
                    rightSatelliteSize: rightMorphing ? Qt.vector2d(islandSatellite.width, islandSatellite.height) : Qt.vector2d(0, 0)
                    rightSatelliteRadius: rightMorphing ? islandSatellite.height / 2 : 0
                    rightBlendRadius: rightMorphing ? islandSatellite.currentBlendRadius : 0

                    // Left Satellite (-X)
                    leftSatelliteCenter: leftMorphing ? Qt.vector2d(islandPrivacySatellite.x + islandPrivacySatellite.width / 2, islandPrivacySatellite.y + islandPrivacySatellite.height / 2) : Qt.vector2d(0, 0)
                    leftSatelliteSize: leftMorphing ? Qt.vector2d(islandPrivacySatellite.width, islandPrivacySatellite.height) : Qt.vector2d(0, 0)
                    leftSatelliteRadius: leftMorphing ? islandPrivacySatellite.height / 2 : 0
                    leftBlendRadius: leftMorphing ? islandPrivacySatellite.currentBlendRadius : 0
                }

                // The Island Pill
                Item {
                    // Scale Logic
                    // Controlled centrally by islandContainer.islandVisible

                    id: islandPill

                    property int renderMode: islandContainer.mode
                    readonly property bool recoilRunning: Boolean(
                        (detachRecoilAnim && detachRecoilAnim.running)
                        || (attachRecoilAnim && attachRecoilAnim.running)
                        || (leftDetachRecoilAnim && leftDetachRecoilAnim.running)
                        || (leftAttachRecoilAnim && leftAttachRecoilAnim.running)
                    )
                    readonly property bool satelliteExpandRunning: Boolean(
                        (expandFromSatelliteAnim && expandFromSatelliteAnim.running)
                        || (expandFromLeftSatelliteAnim && expandFromLeftSatelliteAnim.running)
                    )
                    readonly property real targetScale: islandContainer.islandVisible ? (islandContainer.islandHovered && !islandContainer.expanded && !islandContainer.isAttachingOrDetaching && renderMode === 0 ? 1.06 : 1) : 0
                    readonly property bool renderActive: islandContainer.islandVisible || pillScaleAnim.running || pillWidthAnim.running || pillHeightAnim.running || scale > 0.01
                    // Track if we need to shake when mode 3 becomes visible
                    property bool pendingBadShake: false
                    // Size Logic
                    TextMetrics {
                        id: titleMetrics
                        font.pixelSize: Appearance.font.pixelSize.small
                        text: MprisController.activeTrack ? MprisController.activeTrack.title || "" : ""
                    }

                    TextMetrics {
                        id: clockMetrics
                        font.family: Appearance.font.family.numbers
                        font.features: { "tnum": 1 }
                        font.pixelSize: Appearance.font.pixelSize.small
                        text: islandContainer.currentTime || ""
                    }
                    
                    // Media (Album Art on left, Visualizer on right): 140
                    property real dynamicMediaWidth: 140
                    
                    // Idle Time only: clockMetrics + padding (64), min 128
                    property real dynamicIdleWidth: Math.max(clockMetrics.advanceWidth + 64, 128)
                    
                    property real collapsedWidth: islandContainer.hasMedia ? dynamicMediaWidth : dynamicIdleWidth
                    property real collapsedHeight: 36
                    property bool pomodoroActive: TimerService.pomodoroRunning || (TimerService.pomodoroSecondsLeft < TimerService.pomodoroLapDuration && TimerService.pomodoroSecondsLeft > 0)
                    property bool stopwatchActive: TimerService.stopwatchRunning || TimerService.stopwatchTime > 0
                    property bool downloadActive: DownloadService.active || DownloadService.status === "completed" || DownloadService.status === "paused"
                    property bool timerActive: pomodoroActive || stopwatchActive
                    // Mode specific sizes
                    property real expandedWidth: {
                        if (islandPill.renderMode === 1 || islandPill.renderMode === 2)
                            return 310; // Volume/Brightness
                        if (islandPill.renderMode === 3)
                            return 315; // Popup (Compact M3 Expressive)
                        if (islandPill.renderMode === 4)
                            return 315; // Battery
                        return 370;
                    }
                    property real expandedHeight: {
                        if (islandPill.renderMode === 1 || islandPill.renderMode === 2)
                            return 52; // M3 Pill height
                        if (islandPill.renderMode === 3)
                            return 48; // Popup (Compact M3 Expressive)
                        if (islandPill.renderMode === 4)
                            return 56; // Battery
                        return 165;
                    }

                    readonly property bool contentExpandedReady: islandContainer.expanded
                        && islandPill.renderMode === 0
                        && (islandPill.height >= 90 || !pillHeightAnim.running)

                    anchors.top: parent.top
                    anchors.topMargin: islandContainer.floatingTopMargin
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.horizontalCenterOffset: 0 // For Shake Animation
                    visible: renderActive
                    enabled: renderActive
                    scale: targetScale
                    transformOrigin: Item.Top
                    property real recoilWidthDelta: 0.0

                    // Fluid Velocity Squish Physics for Volume (Mode 1) & Brightness (Mode 2)
                    property real osdSquishScaleX: 1.0
                    property real osdSquishScaleY: 1.0
                    property real osdSquishShiftX: 0.0
                    property double lastOsdChangeTimestamp: 0

                    Behavior on osdSquishScaleX {
                        NumberAnimation {
                            duration: 280
                            easing.type: Easing.OutBack
                            easing.overshoot: 1.45
                        }
                    }
                    Behavior on osdSquishScaleY {
                        NumberAnimation {
                            duration: 280
                            easing.type: Easing.OutBack
                            easing.overshoot: 1.45
                        }
                    }
                    Behavior on osdSquishShiftX {
                        NumberAnimation {
                            duration: 300
                            easing.type: Easing.OutBack
                            easing.overshoot: 1.3
                        }
                    }

                    Timer {
                        id: osdSquishResetTimer
                        interval: 65
                        repeat: false
                        onTriggered: {
                            islandPill.osdSquishScaleX = 1.0;
                            islandPill.osdSquishScaleY = 1.0;
                            islandPill.osdSquishShiftX = 0.0;
                        }
                    }

                    function triggerOsdVelocitySquish(delta, explicitDir) {
                        if (islandPill.renderMode !== 1 && islandPill.renderMode !== 2 && islandContainer.modeOverride !== 1 && islandContainer.modeOverride !== 2)
                            return;

                        var now = Date.now();
                        var rawDt = now - lastOsdChangeTimestamp;
                        // If it's a first press after idle (> 400ms), synthesize a crisp 50ms tap for punchy tactile feedback
                        var dt = (lastOsdChangeTimestamp === 0 || rawDt > 400) ? 50 : Math.max(16, rawDt);
                        lastOsdChangeTimestamp = now;

                        // Velocity (units per second)
                        var velocity = delta / (dt / 1000.0);
                        var absVel = Math.abs(velocity);

                        // Stretch factor: 0.04 (subtle single step) to 0.14 (rapid scroll / key mash)
                        var stretch = Math.min(0.14, Math.max(0.04, absVel * 0.07));
                        var dir = (explicitDir !== undefined) ? explicitDir : (delta >= 0 ? 1 : -1);

                        islandPill.osdSquishScaleX = 1.0 + stretch;
                        islandPill.osdSquishScaleY = 1.0 - stretch * 0.45;
                        islandPill.osdSquishShiftX = dir * Math.min(7.0, stretch * 35.0);

                        osdSquishResetTimer.restart();
                    }

                    transform: [
                        Scale {
                            origin.x: islandPill.width / 2
                            origin.y: islandPill.height / 2
                            xScale: islandPill.osdSquishScaleX
                            yScale: islandPill.osdSquishScaleY
                        },
                        Translate {
                            x: islandPill.osdSquishShiftX
                        }
                    ]

                    width: {
                        if (snappingToSatellite && satelliteStartWidth > 0)
                            return satelliteStartWidth;
                        if (islandContainer.expanded || islandPill.renderMode !== 0)
                            return expandedWidth;
                        const pRight = (islandSatellite && islandSatellite.visible) ? islandSatellite.morphProgress : 0;
                        const pLeft = (islandPrivacySatellite && islandPrivacySatellite.visible) ? islandPrivacySatellite.morphProgress : 0;
                        let baseW = collapsedWidth;
                        if (pRight > 0.001 && pRight < 0.999)
                            baseW = islandSatellite.morphValue(collapsedWidth, collapsedWidth + 32, collapsedWidth + 16, collapsedWidth + 4, collapsedWidth, pRight);
                        else if (pLeft > 0.001 && pLeft < 0.999)
                            baseW = islandPrivacySatellite.morphValue(collapsedWidth, collapsedWidth + 32, collapsedWidth + 16, collapsedWidth + 4, collapsedWidth, pLeft);
                        return baseW + recoilWidthDelta;
                    }
                    height: {
                        if (islandContainer.expanded || islandPill.renderMode !== 0)
                            return expandedHeight;
                        const pRight = (islandSatellite && islandSatellite.visible) ? islandSatellite.morphProgress : 0;
                        const pLeft = (islandPrivacySatellite && islandPrivacySatellite.visible) ? islandPrivacySatellite.morphProgress : 0;
                        if (pRight > 0.001 && pRight < 0.999)
                            return islandSatellite.morphValue(collapsedHeight, collapsedHeight + 9, collapsedHeight + 4, collapsedHeight + 1, collapsedHeight, pRight);
                        if (pLeft > 0.001 && pLeft < 0.999)
                            return islandPrivacySatellite.morphValue(collapsedHeight, collapsedHeight + 9, collapsedHeight + 4, collapsedHeight + 1, collapsedHeight, pLeft);
                        return collapsedHeight;
                    }

                    property bool openedFromSatellite: false
                    property bool openedFromLeftSatellite: false
                    property real satelliteStartWidth: 0
                    property bool snappingToSatellite: false

                    function triggerDetachRecoil() {
                        if (islandContainer.islandVisible && !islandContainer.expanded && islandContainer.mode === 0) {
                            detachRecoilAnim.stop();
                            attachRecoilAnim.stop();
                            leftDetachRecoilAnim.stop();
                            leftAttachRecoilAnim.stop();
                            detachRecoilAnim.restart();
                        }
                    }

                    function triggerAttachRecoil() {
                        if (islandContainer.islandVisible && !islandContainer.expanded && islandContainer.mode === 0) {
                            detachRecoilAnim.stop();
                            attachRecoilAnim.stop();
                            leftDetachRecoilAnim.stop();
                            leftAttachRecoilAnim.stop();
                            attachRecoilAnim.restart();
                        }
                    }

                    function triggerLeftDetachRecoil() {
                        if (islandContainer.islandVisible && !islandContainer.expanded && islandContainer.mode === 0) {
                            detachRecoilAnim.stop();
                            attachRecoilAnim.stop();
                            leftDetachRecoilAnim.stop();
                            leftAttachRecoilAnim.stop();
                            leftDetachRecoilAnim.restart();
                        }
                    }

                    function triggerLeftAttachRecoil() {
                        if (islandContainer.islandVisible && !islandContainer.expanded && islandContainer.mode === 0) {
                            detachRecoilAnim.stop();
                            attachRecoilAnim.stop();
                            leftDetachRecoilAnim.stop();
                            leftAttachRecoilAnim.stop();
                            leftAttachRecoilAnim.restart();
                        }
                    }

                    Connections {
                        function onModeChanged() {
                            // Keep the currently shown mode while closing, then sync when visible again.
                            if (islandContainer.islandVisible || !islandPill.renderActive)
                                islandPill.renderMode = islandContainer.mode;
                            if (islandContainer.mode !== 1 && islandContainer.mode !== 2) {
                                osdSquishResetTimer.stop();
                                islandPill.osdSquishScaleX = 1.0;
                                islandPill.osdSquishScaleY = 1.0;
                                islandPill.osdSquishShiftX = 0.0;
                                islandPill.lastOsdChangeTimestamp = 0;
                            }
                        }

                        function onIslandVisibleChanged() {
                            if (islandContainer.islandVisible)
                                islandPill.renderMode = islandContainer.mode;
                            else {
                                osdSquishResetTimer.stop();
                                islandPill.osdSquishScaleX = 1.0;
                                islandPill.osdSquishScaleY = 1.0;
                                islandPill.osdSquishShiftX = 0.0;
                                islandPill.lastOsdChangeTimestamp = 0;
                            }
                        }

                        function onExpandedChanged() {
                            if (!islandContainer.expanded) {
                                expandFromSatelliteAnim.stop();
                                expandFromLeftSatelliteAnim.stop();
                                detachRecoilAnim.stop();
                                attachRecoilAnim.stop();
                                leftDetachRecoilAnim.stop();
                                leftAttachRecoilAnim.stop();
                                islandPill.recoilWidthDelta = 0;
                                islandPill.anchors.horizontalCenterOffset = 0;
                                islandPill.openedFromSatellite = false;
                                islandPill.openedFromLeftSatellite = false;
                            }
                        }

                        target: islandContainer
                    }

                    ParallelAnimation {
                        id: detachRecoilAnim

                        SequentialAnimation {
                            NumberAnimation {
                                target: islandPill
                                property: "anchors.horizontalCenterOffset"
                                from: 0
                                to: -4
                                duration: 70
                                easing.type: Easing.OutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "anchors.horizontalCenterOffset"
                                from: -4
                                to: 1.5
                                duration: 110
                                easing.type: Easing.InOutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "anchors.horizontalCenterOffset"
                                from: 1.5
                                to: 0
                                duration: 120
                                easing.type: Easing.OutCubic
                            }
                        }

                        SequentialAnimation {
                            NumberAnimation {
                                target: islandPill
                                property: "recoilWidthDelta"
                                from: 0
                                to: -5
                                duration: 70
                                easing.type: Easing.OutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "recoilWidthDelta"
                                from: -5
                                to: 2
                                duration: 110
                                easing.type: Easing.InOutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "recoilWidthDelta"
                                from: 2
                                to: 0
                                duration: 120
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    ParallelAnimation {
                        id: attachRecoilAnim

                        SequentialAnimation {
                            NumberAnimation {
                                target: islandPill
                                property: "anchors.horizontalCenterOffset"
                                from: 0
                                to: 2
                                duration: 70
                                easing.type: Easing.OutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "anchors.horizontalCenterOffset"
                                from: 2
                                to: -1
                                duration: 100
                                easing.type: Easing.InOutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "anchors.horizontalCenterOffset"
                                from: -1
                                to: 0
                                duration: 110
                                easing.type: Easing.OutCubic
                            }
                        }

                        SequentialAnimation {
                            NumberAnimation {
                                target: islandPill
                                property: "recoilWidthDelta"
                                from: 0
                                to: 4
                                duration: 70
                                easing.type: Easing.OutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "recoilWidthDelta"
                                from: 4
                                to: -1.5
                                duration: 100
                                easing.type: Easing.InOutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "recoilWidthDelta"
                                from: -1.5
                                to: 0
                                duration: 110
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    SpringAnimation {
                        id: expandFromSatelliteAnim
                        target: islandPill
                        property: "anchors.horizontalCenterOffset"
                        spring: 2.5
                        damping: 0.4
                        epsilon: 0.5
                        mass: 1
                    }

                    SpringAnimation {
                        id: expandFromLeftSatelliteAnim
                        target: islandPill
                        property: "anchors.horizontalCenterOffset"
                        spring: 2.5
                        damping: 0.4
                        epsilon: 0.5
                        mass: 1
                    }

                    ParallelAnimation {
                        id: leftDetachRecoilAnim

                        SequentialAnimation {
                            NumberAnimation {
                                target: islandPill
                                property: "anchors.horizontalCenterOffset"
                                from: 0
                                to: 4
                                duration: 70
                                easing.type: Easing.OutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "anchors.horizontalCenterOffset"
                                from: 4
                                to: -1.5
                                duration: 110
                                easing.type: Easing.InOutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "anchors.horizontalCenterOffset"
                                from: -1.5
                                to: 0
                                duration: 120
                                easing.type: Easing.OutCubic
                            }
                        }

                        SequentialAnimation {
                            NumberAnimation {
                                target: islandPill
                                property: "recoilWidthDelta"
                                from: 0
                                to: -5
                                duration: 70
                                easing.type: Easing.OutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "recoilWidthDelta"
                                from: -5
                                to: 2
                                duration: 110
                                easing.type: Easing.InOutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "recoilWidthDelta"
                                from: 2
                                to: 0
                                duration: 120
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    ParallelAnimation {
                        id: leftAttachRecoilAnim

                        SequentialAnimation {
                            NumberAnimation {
                                target: islandPill
                                property: "anchors.horizontalCenterOffset"
                                from: 0
                                to: -2
                                duration: 70
                                easing.type: Easing.OutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "anchors.horizontalCenterOffset"
                                from: -2
                                to: 1
                                duration: 100
                                easing.type: Easing.InOutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "anchors.horizontalCenterOffset"
                                from: 1
                                to: 0
                                duration: 110
                                easing.type: Easing.OutCubic
                            }
                        }

                        SequentialAnimation {
                            NumberAnimation {
                                target: islandPill
                                property: "recoilWidthDelta"
                                from: 0
                                to: 4
                                duration: 70
                                easing.type: Easing.OutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "recoilWidthDelta"
                                from: 4
                                to: -1.5
                                duration: 100
                                easing.type: Easing.InOutQuad
                            }
                            NumberAnimation {
                                target: islandPill
                                property: "recoilWidthDelta"
                                from: -1.5
                                to: 0
                                duration: 110
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    SequentialAnimation {
                        id: shakeAnimation

                        property int amplitude: 6
                        property int speed: 35

                        NumberAnimation {
                            target: islandPill
                            property: "anchors.horizontalCenterOffset"
                            from: 0
                            to: -shakeAnimation.amplitude
                            duration: shakeAnimation.speed
                            easing.type: Easing.InOutQuad
                        }

                        NumberAnimation {
                            target: islandPill
                            property: "anchors.horizontalCenterOffset"
                            from: -shakeAnimation.amplitude
                            to: shakeAnimation.amplitude
                            duration: shakeAnimation.speed
                            easing.type: Easing.InOutQuad
                        }

                        NumberAnimation {
                            target: islandPill
                            property: "anchors.horizontalCenterOffset"
                            from: shakeAnimation.amplitude
                            to: -shakeAnimation.amplitude
                            duration: shakeAnimation.speed
                            easing.type: Easing.InOutQuad
                        }

                        NumberAnimation {
                            target: islandPill
                            property: "anchors.horizontalCenterOffset"
                            from: -shakeAnimation.amplitude
                            to: shakeAnimation.amplitude
                            duration: shakeAnimation.speed
                            easing.type: Easing.InOutQuad
                        }

                        NumberAnimation {
                            target: islandPill
                            property: "anchors.horizontalCenterOffset"
                            from: shakeAnimation.amplitude
                            to: 0
                            duration: shakeAnimation.speed
                            easing.type: Easing.InOutQuad
                        }

                    }

                    // Delay timer to wait for island expansion before shaking
                    Timer {
                        id: shakeDelayTimer

                        interval: 280 // Wait for expansion animation to complete
                        onTriggered: shakeAnimation.restart()
                    }

                    Connections {
                        function onPopupTypeChanged() {
                            if (islandContainer.popupType === "bad" && islandContainer.hasPopup) {
                                if (islandContainer.mode === 3)
                                    // Already in mode 3, shake after delay
                                    shakeDelayTimer.restart();
                                else
                                    // Mark for shake when mode becomes 3
                                    islandPill.pendingBadShake = true;
                            }
                        }

                        function onHasPopupChanged() {
                            if (islandContainer.hasPopup && islandContainer.popupType === "bad") {
                                if (islandContainer.mode === 3)
                                    shakeDelayTimer.restart();
                                else
                                    islandPill.pendingBadShake = true;
                            }
                        }

                        function onModeChanged() {
                            // When mode changes TO 3 and we have a pending bad shake
                            if (islandContainer.mode === 3 && islandPill.pendingBadShake) {
                                islandPill.pendingBadShake = false;
                                shakeDelayTimer.restart();
                            }
                        }

                        target: islandContainer
                    }

                    // Island background
                    Rectangle {
                        id: islandBackground

                        readonly property bool isBadPopup: islandContainer.hasPopup && (islandPill.renderMode === 3 || islandContainer.mode === 3) && (
                            islandContainer.popupType === "bad" ||
                            (islandContainer.popupCategory === "battery" && islandContainer.popupAction === "low") ||
                            (islandContainer.popupCategory === "microphone" && islandContainer.popupAction === "muted") ||
                            (islandContainer.popupCategory === "volume" && islandContainer.popupAction === "muted") ||
                            (islandContainer.popupCategory === "wifi" && islandContainer.popupAction === "disconnected") ||
                            (islandContainer.popupCategory === "bluetooth" && islandContainer.popupAction === "disconnected") ||
                            (islandContainer.popupCategory === "storage" && islandContainer.popupAction === "low")
                        )

                        readonly property bool isGoodPopup: islandContainer.hasPopup && (islandPill.renderMode === 3 || islandContainer.mode === 3) && (
                            islandContainer.popupType === "good" ||
                            (islandContainer.popupCategory === "battery" && islandContainer.popupAction === "charging") ||
                            (islandContainer.popupCategory === "download" && islandContainer.popupAction === "complete") ||
                            (islandContainer.popupCategory === "bluetooth" && islandContainer.popupAction === "connected")
                        )

                        property color bgColor: isBadPopup
                            ? ColorUtils.mix(Appearance.colors.colLayer0, Appearance.colors.colError, 0.85)
                            : (isGoodPopup
                                ? ColorUtils.mix(Appearance.colors.colLayer0, (Appearance.m3colors.m3success || Appearance.colors.colPrimary), 0.85)
                                : Appearance.colors.colLayer0)
                        property real cornerRadius: Math.min(height / 2, islandContainer.expanded ? 24 : 18)

                        Behavior on cornerRadius {
                            animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this)
                        }

                        anchors.fill: parent
                        radius: cornerRadius
                        color: bgColor
                        readonly property bool isMorphing: ((islandSatellite && islandSatellite.morphProgress > 0.001 && islandSatellite.morphProgress < 0.999) || (islandPrivacySatellite && islandPrivacySatellite.morphProgress > 0.001 && islandPrivacySatellite.morphProgress < 0.999)) && islandContainer.mode === 0
                        opacity: isMorphing ? 0.0 : 1.0
                        border.width: 0

                        Behavior on bgColor {
                            ColorAnimation {
                                duration: 200
                            }
                        }


                        // Full-bleed ambient media background across the entire island
                        Item {
                            anchors.fill: parent
                            layer.enabled: true
                            layer.effect: OpacityMask {
                                maskSource: Rectangle {
                                    width: islandBackground.width
                                    height: islandBackground.height
                                    radius: islandBackground.radius
                                }
                            }

                            readonly property string bgStyle: Config.options?.media?.islandBackgroundStyle ?? "glow"
                            readonly property bool isMediaExpanded: islandContainer.hasMedia && islandContainer.expanded && islandContainer.expandedPageKey === "media"

                            // 1. Procedural Ambient Media Glow Shader
                            AmbientMediaGlow {
                                id: islandFullAmbientGlow
                                anchors.fill: parent
                                firstColor: dynamicMediaColorContext.firstGlowColor
                                secondColor: dynamicMediaColorContext.secondGlowColor
                                thirdColor: dynamicMediaColorContext.thirdGlowColor
                                baseColor: Appearance.colors.colLayer0
                                baseOpacity: Config.options.media.islandGlowBrightness ?? 0.38
                                grain: 0.20
                                isPlaying: Boolean(islandContainer.activePlayer && islandContainer.activePlayer.isPlaying)
                                cornerRadius: islandBackground.radius
                                opacity: (parent.isMediaExpanded && parent.bgStyle === "glow") ? 1.0 : 0.0
                                visible: opacity > 0.0

                                Behavior on opacity {
                                    NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
                                }
                            }

                            // 2. Cover Art Image Mode
                            Image {
                                id: islandFullBgArt
                                anchors.fill: parent
                                source: (parent.isMediaExpanded && parent.bgStyle === "coverArt") ? dynamicMediaColorContext.displayedArtFilePath : ""
                                fillMode: Image.PreserveAspectCrop
                                opacity: (source !== "" && status === Image.Ready && parent.isMediaExpanded && parent.bgStyle === "coverArt") ? 0.35 : 0.0
                                visible: opacity > 0.0
                                asynchronous: true

                                Behavior on opacity {
                                    NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
                                }
                            }

                            Rectangle {
                                anchors.fill: parent
                                visible: islandFullBgArt.opacity > 0.0
                                opacity: islandFullBgArt.opacity > 0.0 ? 1.0 : 0.0
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: ColorUtils.applyAlpha(Appearance.colors.colLayer0, 0.40) }
                                    GradientStop { position: 0.55; color: ColorUtils.applyAlpha(Appearance.colors.colLayer0, 0.70) }
                                    GradientStop { position: 1.0; color: ColorUtils.applyAlpha(Appearance.colors.colLayer0, 0.92) }
                                }

                                Behavior on opacity {
                                    NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: islandExpandClickArea

                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !islandContainer.expanded && !islandContainer.isAttachingOrDetaching && islandContainer.mode === 0 && !islandContainer.effectiveHasPopup
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (islandContainer.isAttachingOrDetaching) return;
                            if (islandContainer.mode === 0 && !islandContainer.effectiveHasPopup) {
                                islandPill.openedFromSatellite = false;
                                islandPill.openedFromLeftSatellite = false;
                                expandFromSatelliteAnim.stop();
                                expandFromLeftSatelliteAnim.stop();
                                islandPill.anchors.horizontalCenterOffset = 0;
                                // Open the page matching what the main pill is displaying
                                islandContainer.expandedPageKey = islandContainer.hasMedia ? "media" : "idle";
                                islandContainer.manualExpanded = true;
                            }
                        }
                    }

                    // Collapsed content
                    Item {
                        // anchors.margins: 12

                        id: collapsedContent

                        readonly property bool showCollapsed: (islandContainer.mode === 3)
                            || (islandContainer.mode === 0 && !islandContainer.expanded && (islandPill.height <= 60 || !pillHeightAnim.running))

                        anchors.fill: parent
                        visible: opacity > 0
                        opacity: showCollapsed ? 1 : 0

                        Behavior on opacity {
                            NumberAnimation {
                                duration: 80
                                easing.type: Easing.OutQuad
                            }
                        }

                        // Standard Mode Content
                        Loader {
                            // No second separator needed as we are mutually exclusive now

                            active: islandPill.renderActive && islandPill.renderMode === 0 && (collapsedContent.showCollapsed || collapsedContent.opacity > 0)
                            anchors.fill: parent

                            sourceComponent: Item {
                                anchors.fill: parent

                                // Media Layout (Album Art on LEFT end, Visualizer on RIGHT end)
                                Item {
                                    id: mediaLayout
                                    anchors.fill: parent
                                    visible: islandContainer.hasMedia

                                    // Mini Album Art with OpacityMask rounded corners (anchored left)
                                    Item {
                                        id: miniArtWrapper
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.leftMargin: 8
                                        width: 22
                                        height: 22

                                        Rectangle {
                                            id: miniArtContainer
                                            anchors.fill: parent
                                            radius: 6
                                            color: dynamicMediaColorContext.pillColor || Appearance.colors.colPrimaryContainer

                                            layer.enabled: true
                                            layer.effect: OpacityMask {
                                                maskSource: Rectangle {
                                                    width: miniArtContainer.width
                                                    height: miniArtContainer.height
                                                    radius: miniArtContainer.radius
                                                }
                                            }

                                            Image {
                                                id: miniArtImage
                                                anchors.fill: parent
                                                source: {
                                                    let p = dynamicMediaColorContext.displayedArtFilePath;
                                                    if (!p) return "";
                                                    return (p.startsWith("file://") || p.startsWith("http")) ? p : ("file://" + p);
                                                }
                                                fillMode: Image.PreserveAspectCrop
                                                visible: status === Image.Ready && source != ""
                                                asynchronous: true
                                            }

                                            MaterialSymbol {
                                                anchors.centerIn: parent
                                                visible: !miniArtImage.visible
                                                text: "music_note"
                                                iconSize: 14
                                                fill: 1
                                                color: dynamicMediaColorContext.pillContentColor || Appearance.colors.colOnPrimaryContainer
                                            }
                                        }
                                    }

                                    // Equalizer Visualizer (anchored right)
                                    Item {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.right: parent.right
                                        anchors.rightMargin: 10
                                        width: 20
                                        height: 16

                                        Row {
                                            id: islandPillVisualizer
                                            anchors.centerIn: parent
                                            visible: MprisController.isPlaying
                                            spacing: 2

                                            readonly property var points: islandContainer.visualizerPoints

                                            Repeater {
                                                model: 5
                                                Rectangle {
                                                    required property int index
                                                    width: 2.4
                                                    radius: width / 2
                                                    color: dynamicMediaColorContext.pillColor || Appearance.colors.colPrimary
                                                    anchors.verticalCenter: parent.verticalCenter

                                                    Behavior on color {
                                                        ColorAnimation { duration: 350; easing.type: Easing.OutCubic }
                                                    }

                                                    property real rawVal: {
                                                        const pts = islandPillVisualizer.points;
                                                        return (pts && pts.length > 0) ? (pts[1 + (index * 3)] || 0) : 0;
                                                    }
                                                    property real normVal: Math.max(0.18, Math.min(1.0, rawVal / 1000))
                                                    height: Math.max(width * 1.3, normVal * 16)
                                                }
                                            }
                                        }

                                        MaterialSymbol {
                                            anchors.centerIn: parent
                                            visible: !MprisController.isPlaying
                                            text: "pause"
                                            iconSize: 14
                                            fill: 1
                                            color: dynamicMediaColorContext.pillColor || Appearance.colors.colOnLayer0
                                            opacity: 0.75

                                            Behavior on color {
                                                ColorAnimation { duration: 350; easing.type: Easing.OutCubic }
                                            }
                                        }
                                    }
                                }

                                // Idle Time Display (Time only)
                                StyledText {
                                    id: idleTime
                                    anchors.centerIn: parent
                                    visible: !islandContainer.hasMedia
                                    transform: Translate { y: 1 }
                                    text: islandContainer.currentTime
                                    font.family: Appearance.font.family.numbers
                                    font.features: { "tnum": 1 }
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    font.weight: Font.DemiBold
                                    color: Appearance.colors.colOnLayer0
                                }
                            }

                        }

                        // Popup Mode Content (Material 3 Compact Alert Pill)
                        Loader {
                            active: islandPill.renderActive && islandPill.renderMode === 3
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 12
                            anchors.topMargin: 6
                            anchors.bottomMargin: 6

                            sourceComponent: RowLayout {
                                id: alertRow
                                spacing: 10

                                readonly property bool isBad: islandBackground.isBadPopup
                                readonly property bool isGood: islandBackground.isGoodPopup

                                // Direct high-contrast tonal pairs matching OtherPopup.qml & ReloadPopup.qml
                                readonly property color bgBad: "#ffe99195"
                                readonly property color bgGood: "#ffD1E8D5"
                                readonly property color textBad: "#ff93000A"
                                readonly property color textGood: "#ff0C1F13"

                                readonly property color containerColor: {
                                    if (isBad || islandContainer.popupType === "bad")
                                        return bgBad;
                                    if (isGood)
                                        return bgGood;
                                    if (islandContainer.popupCategory === "bluetooth" || islandContainer.popupCategory === "wifi")
                                        return Appearance.colors.colSecondaryContainer;
                                    if (islandContainer.popupCategory === "clipboard" || islandContainer.popupCategory === "screenshot")
                                        return Appearance.colors.colTertiaryContainer;
                                    return Appearance.colors.colSurfaceContainerHigh;
                                }

                                readonly property color iconColor: {
                                    if (isBad || islandContainer.popupType === "bad")
                                        return textBad;
                                    if (isGood)
                                        return textGood;
                                    if (islandContainer.popupCategory === "bluetooth" || islandContainer.popupCategory === "wifi")
                                        return Appearance.colors.colOnSecondaryContainer;
                                    if (islandContainer.popupCategory === "clipboard" || islandContainer.popupCategory === "screenshot")
                                        return Appearance.colors.colOnTertiaryContainer;
                                    return Appearance.colors.colOnSurface;
                                }

                                readonly property color badgeBgColor: {
                                    if (isBad || islandContainer.popupType === "bad")
                                        return bgBad;
                                    if (isGood)
                                        return bgGood;
                                    if (islandContainer.popupCategory === "bluetooth" || islandContainer.popupCategory === "wifi")
                                        return Appearance.colors.colSecondaryContainer;
                                    if (islandContainer.popupCategory === "clipboard" || islandContainer.popupCategory === "screenshot")
                                        return Appearance.colors.colTertiaryContainer;
                                    return Appearance.colors.colSurfaceContainerHighest;
                                }

                                readonly property color badgeTextColor: {
                                    if (isBad || islandContainer.popupType === "bad")
                                        return textBad;
                                    if (isGood)
                                        return textGood;
                                    if (islandContainer.popupCategory === "bluetooth" || islandContainer.popupCategory === "wifi")
                                        return Appearance.colors.colOnSecondaryContainer;
                                    if (islandContainer.popupCategory === "clipboard" || islandContainer.popupCategory === "screenshot")
                                        return Appearance.colors.colOnTertiaryContainer;
                                    return Appearance.colors.colOnSurface;
                                }

                                // Contextual badge string
                                readonly property string badgeText: {
                                    if (islandContainer.popupCategory === "microphone")
                                        return islandContainer.popupAction === "muted" ? "MUTED" : "ACTIVE";
                                    if (islandContainer.popupCategory === "volume")
                                        return islandContainer.popupAction === "muted" ? "MUTED" : "VOLUME";
                                    if (islandContainer.popupCategory === "battery") {
                                        if (islandContainer.popupAction === "low") return "LOW";
                                        if (islandContainer.popupAction === "charging") return "CHARGING";
                                        return "BATTERY";
                                    }
                                    if (islandContainer.popupCategory === "wifi")
                                        return islandContainer.popupAction === "disconnected" ? "OFF" : "CONNECTED";
                                    if (islandContainer.popupCategory === "bluetooth") {
                                        if (islandContainer.popupAction === "connected") return "CONNECTED";
                                        if (islandContainer.popupAction === "disconnected") return "OFF";
                                        return "BLUETOOTH";
                                    }
                                    if (islandContainer.popupCategory === "download")
                                        return islandContainer.popupAction === "complete" ? "DONE" : "DOWNLOADING";
                                    if (islandContainer.popupCategory === "screenshot") return "SAVED";
                                    if (islandContainer.popupCategory === "clipboard") return "COPIED";
                                    if (islandContainer.popupCategory === "storage" && islandContainer.popupAction === "low") return "STORAGE";
                                    if (islandContainer.popupCategory === "pomodoro")
                                        return islandContainer.popupAction === "complete" ? "COMPLETE" : (islandContainer.popupAction === "break" ? "BREAK" : "FOCUS");
                                    if (isBad || islandContainer.popupType === "bad") return "ALERT";
                                    if (islandContainer.popupType === "good") return "OK";
                                    return islandContainer.popupAction ? islandContainer.popupAction.toUpperCase() : "";
                                }

                                // 1. Compact Tactile Squircle Icon / Album Art Container (32x32, radius: 10, borderless)
                                Item {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    Layout.alignment: Qt.AlignVCenter

                                    scale: popupMouseArea.pressed ? 0.92 : (popupMouseArea.containsMouse ? 1.05 : 1.0)
                                    Behavior on scale {
                                        NumberAnimation { duration: 150; easing.type: Easing.OutBack }
                                    }

                                    Rectangle {
                                        id: popupIconBox
                                        anchors.fill: parent
                                        radius: 10
                                        color: containerColor
                                        clip: true

                                        Behavior on color {
                                            ColorAnimation { duration: 200 }
                                        }

                                        layer.enabled: islandContainer.popupCategory === "media" && popupArtImage.visible
                                        layer.effect: OpacityMask {
                                            maskSource: Rectangle {
                                                width: popupIconBox.width
                                                height: popupIconBox.height
                                                radius: popupIconBox.radius
                                            }
                                        }

                                        Image {
                                            id: popupArtImage
                                            anchors.fill: parent
                                            source: {
                                                if (islandContainer.popupCategory !== "media") return "";
                                                let p = dynamicMediaColorContext.displayedArtFilePath;
                                                if (!p && MprisController.activeTrack && MprisController.activeTrack.artUrl) {
                                                    p = MprisController.activeTrack.artUrl;
                                                }
                                                if (!p) return "";
                                                return (p.startsWith("file://") || p.startsWith("http")) ? p : ("file://" + p);
                                            }
                                            fillMode: Image.PreserveAspectCrop
                                            visible: islandContainer.popupCategory === "media" && status === Image.Ready && source != ""
                                            asynchronous: true
                                        }

                                        MaterialSymbol {
                                            anchors.centerIn: parent
                                            iconSize: 20
                                            fill: 1
                                            color: iconColor
                                            visible: !popupArtImage.visible
                                            text: {
                                                switch (islandContainer.popupCategory) {
                                                case "screenshot":
                                                    return "screenshot";
                                                case "download":
                                                    return islandContainer.popupAction === "complete" ? "download_done" : "download";
                                                case "clipboard":
                                                    return "content_paste";
                                                case "media":
                                                    return "music_note";
                                                case "microphone":
                                                    return islandContainer.popupAction === "muted" ? "mic_off" : "mic";
                                                case "volume":
                                                    return islandContainer.popupAction === "muted" ? "volume_off" : "volume_up";
                                                case "wifi":
                                                    return islandContainer.popupAction === "disconnected" ? "wifi_off" : "wifi";
                                                case "bluetooth":
                                                    if (islandContainer.popupAction === "connected")
                                                        return "bluetooth_connected";
                                                    if (islandContainer.popupAction === "disconnected")
                                                        return "bluetooth_disabled";
                                                    return "bluetooth";
                                                case "battery":
                                                    if (islandContainer.popupAction === "charging")
                                                        return "battery_charging_full";
                                                    if (islandContainer.popupAction === "low")
                                                        return "battery_alert";
                                                    return "battery_std";
                                                case "pomodoro":
                                                    if (islandContainer.popupAction === "break")
                                                        return "coffee";
                                                    if (islandContainer.popupAction === "complete")
                                                        return "check_circle";
                                                    return "timer";
                                                case "brightness":
                                                    return "brightness_6";
                                                case "notification":
                                                    return "notifications";
                                                case "message":
                                                    return "message";
                                                case "mail":
                                                    return "mail";
                                                case "update":
                                                    return "update";
                                                case "storage":
                                                    return "storage";
                                                case "keyboard":
                                                    return "keyboard";
                                                default:
                                                    if (islandContainer.popupType === "bad")
                                                        return "warning";
                                                    if (islandContainer.popupType === "good")
                                                        return "check_circle";
                                                    return "info";
                                                }
                                            }

                                            Behavior on color {
                                                ColorAnimation { duration: 200 }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: popupMouseArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: modeTimer.restart()
                                    }
                                }

                                // 2. Dynamic Text Layout: Two-Line for Media, Single-Line for System Alerts
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 1

                                    readonly property bool isMedia: islandContainer.popupCategory === "media"

                                    readonly property string resolvedTitle: {
                                        if (!isMedia) return islandContainer.popupTitle;
                                        if (islandContainer.popupTitle === "Now Playing" && islandContainer.popupMessage.length > 0) {
                                            if (islandContainer.popupMessage.includes(" • "))
                                                return islandContainer.popupMessage.split(" • ")[0].trim();
                                            return islandContainer.popupMessage.trim();
                                        }
                                        if (islandContainer.popupTitle.length > 0)
                                            return islandContainer.popupTitle;
                                        return (MprisController.activeTrack && MprisController.activeTrack.title) ? MprisController.activeTrack.title : Translation.tr("Now Playing");
                                    }

                                    // Secondary subtitle is strictly reserved for Media (Artist/Channel) to prevent duplicate text on badges
                                    readonly property string resolvedSubtitle: {
                                        if (!isMedia) return "";
                                        if (islandContainer.popupTitle === "Now Playing" && islandContainer.popupMessage.includes(" • ")) {
                                            return islandContainer.popupMessage.split(" • ")[1].trim();
                                        }
                                        if (islandContainer.popupMessage.length > 0)
                                            return islandContainer.popupMessage.trim();
                                        return (MprisController.activeTrack && MprisController.activeTrack.artist) ? MprisController.activeTrack.artist : "";
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: parent.resolvedTitle
                                        color: Appearance.colors.colOnLayer0
                                        font.pixelSize: parent.isMedia ? 13 : Appearance.font.pixelSize.normal
                                        font.weight: Font.Bold
                                        elide: Text.ElideRight
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        visible: parent.resolvedSubtitle !== ""
                                        text: parent.resolvedSubtitle
                                        color: Appearance.colors.colOnSurfaceVariant
                                        opacity: 0.78
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }
                                }

                                // 3. Capsule Action Badge
                                Rectangle {
                                    visible: badgeText !== ""
                                    Layout.alignment: Qt.AlignVCenter
                                    implicitHeight: 22
                                    implicitWidth: badgeLabel.implicitWidth + 14
                                    radius: 11
                                    color: badgeBgColor

                                    StyledText {
                                        id: badgeLabel
                                        anchors.centerIn: parent
                                        text: badgeText
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        font.letterSpacing: 0.5
                                        color: badgeTextColor
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: modeTimer.restart()
                                    }
                                }
                            }
                        }

                    }

                    // Expanded content
                    Loader {
                        // 4. SwipeView for Content (Horizontal & Swipeable)

                        id: expandedContentLoader

                        active: islandPill.renderActive && islandPill.renderMode === 0 && (islandContainer.expanded || opacity > 0)
                        visible: opacity > 0
                        opacity: islandPill.contentExpandedReady ? 1 : 0
                        anchors.fill: parent
                        anchors.margins: 10
                        clip: true

                        Behavior on opacity {
                            NumberAnimation {
                                duration: 160
                                easing.type: Easing.OutCubic
                            }
                        }

                        transform: Translate {
                            x: islandPill.contentExpandedReady
                                ? 0
                                : (islandPill.openedFromSatellite ? 26 : (islandPill.openedFromLeftSatellite ? -26 : 0))
                            Behavior on x {
                                NumberAnimation {
                                    duration: 240
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }

                        sourceComponent: ColumnLayout {
                            id: expandedContent

                            // Dynamic Page List
                            property var activePages: {
                                var pages = [];

                                pages.push({
                                    "key": "idle",
                                    "component": idlePage
                                });

                                if (islandContainer.hasMedia)
                                    pages.push({
                                    "key": "media",
                                    "component": mediaPage
                                });

                                if (islandPill.pomodoroActive)
                                    pages.push({
                                    "key": "pomodoro",
                                    "component": pomodoroPage
                                });

                                if (islandPill.stopwatchActive)
                                    pages.push({
                                    "key": "stopwatch",
                                    "component": stopwatchPage
                                });

                                if (islandPill.downloadActive)
                                    pages.push({
                                    "key": "download",
                                    "component": downloadPage
                                });

                                if (Privacy.privacyActive)
                                    pages.push({
                                    "key": "privacy",
                                    "component": privacyPage
                                });

                                return pages;
                            }

                            function pageIndexForKey(key) {
                                for (var i = 0; i < activePages.length; ++i) {
                                    if (activePages[i].key === key)
                                        return i;

                                }
                                return -1;
                            }

                            function syncSwipeToSavedPage() {
                                if (activePages.length === 0) {
                                    islandContainer.expandedPageKey = "idle";
                                    return ;
                                }
                                var targetIndex = pageIndexForKey(islandContainer.expandedPageKey);
                                if (targetIndex < 0)
                                    targetIndex = 0;

                                if (contentSwipe.currentIndex !== targetIndex)
                                    contentSwipe.currentIndex = targetIndex;

                                var resolvedKey = activePages[targetIndex].key;
                                if (resolvedKey !== islandContainer.expandedPageKey)
                                    islandContainer.expandedPageKey = resolvedKey;

                            }

                            spacing: 6
                            onActivePagesChanged: Qt.callLater(syncSwipeToSavedPage)

                            Connections {
                                target: islandContainer
                                function onExpandedPageKeyChanged() {
                                    expandedContent.syncSwipeToSavedPage();
                                }
                            }

                            // Page Components
                            Component {
                                id: privacyPage

                                PrivacyPage {
                                }

                            }

                            Component {
                                id: mediaPage

                                MediaPage {
                                    vinylMode: islandContainer.mediaVinylMode
                                    onVinylModeChanged: {
                                        islandContainer.mediaVinylMode = vinylMode;
                                    }
                                }

                            }

                            Component {
                                id: pomodoroPage

                                PomodoroPage {
                                }

                            }

                            Component {
                                id: stopwatchPage

                                StopwatchPage {
                                }

                            }

                            Component {
                                id: downloadPage

                                DownloadPage {
                                }

                            }

                            Component {
                                id: idlePage

                                IdlePage {
                                    time: islandContainer.currentTime
                                    date: islandContainer.currentDate
                                    shapeIndex: islandContainer.idleClockShapeIndex
                                    onShapeCycleRequested: (nextIndex) => {
                                        islandContainer.idleClockShapeIndex = nextIndex;
                                    }
                                }

                            }

                            // Page Indicator (Material Design 3 Expressive Pill Tabs)
                            Item {
                                id: islandPageIndicatorContainer
                                Layout.alignment: Qt.AlignTop | Qt.AlignHCenter
                                Layout.preferredHeight: 26
                                implicitHeight: 26
                                Layout.fillWidth: true
                                visible: true

                                function getPageIcon(key) {
                                    if (key === "idle") return "schedule";
                                    if (key === "media") return "music_note";
                                    if (key === "pomodoro") return TimerService.pomodoroBreak ? "coffee" : "local_fire_department";
                                    if (key === "stopwatch") return "timer";
                                    if (key === "download") return "download";
                                    if (key === "privacy") return Privacy.camActive ? "videocam" : "mic";
                                    return "circle";
                                }

                                function getPageLabel(key) {
                                    if (key === "idle") return "Clock";
                                    if (key === "media") return "Media";
                                    if (key === "pomodoro") return TimerService.pomodoroBreak ? "Break" : "Focus";
                                    if (key === "stopwatch") return "Stopwatch";
                                    if (key === "download") return "Downloads";
                                    if (key === "privacy") return "Privacy";
                                    return "";
                                }

                                function getPageContainerColor(key) {
                                    if (key === "idle") return Appearance.colors.colPrimaryContainer;
                                    if (key === "media") return dynamicMediaColorContext.pillColor || Appearance.colors.colPrimaryContainer;
                                    if (key === "pomodoro") return TimerService.pomodoroBreak ? Appearance.colors.colSecondaryContainer : Appearance.colors.colTertiaryContainer;
                                    if (key === "stopwatch") return Appearance.colors.colTertiaryContainer;
                                    if (key === "download") return (DownloadService.status === "completed") ? Appearance.m3colors.m3successContainer : Appearance.colors.colPrimaryContainer;
                                    if (key === "privacy") return Privacy.camActive ? Appearance.m3colors.m3successContainer : Appearance.colors.colTertiaryContainer;
                                    return Appearance.colors.colPrimaryContainer;
                                }

                                function getPageOnContainerColor(key) {
                                    if (key === "idle") return Appearance.colors.colOnPrimaryContainer;
                                    if (key === "media") return dynamicMediaColorContext.pillContentColor || Appearance.colors.colOnPrimaryContainer;
                                    if (key === "pomodoro") return TimerService.pomodoroBreak ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnTertiaryContainer;
                                    if (key === "stopwatch") return Appearance.colors.colOnTertiaryContainer;
                                    if (key === "download") return (DownloadService.status === "completed") ? Appearance.m3colors.m3onSuccessContainer : Appearance.colors.colOnPrimaryContainer;
                                    if (key === "privacy") return Privacy.camActive ? Appearance.m3colors.m3onSuccessContainer : Appearance.colors.colOnTertiaryContainer;
                                    return Appearance.colors.colOnPrimaryContainer;
                                }

                                Row {
                                    id: tabsRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Repeater {
                                        model: expandedContent.activePages

                                        Item {
                                            id: tabItem
                                            readonly property string pageKey: modelData.key || ""
                                            readonly property bool isActive: islandContainer.expandedPageKey === pageKey

                                            implicitHeight: 26
                                            height: 26
                                            implicitWidth: isActive ? (tabContentRow.implicitWidth + 20) : 30
                                            width: implicitWidth

                                            Behavior on implicitWidth {
                                                NumberAnimation {
                                                    duration: 240
                                                    easing.type: Easing.OutBack
                                                    easing.overshoot: 1.1
                                                }
                                            }

                                            Rectangle {
                                                id: tabBg
                                                anchors.fill: parent
                                                radius: 13
                                                color: tabItem.isActive
                                                    ? islandPageIndicatorContainer.getPageContainerColor(tabItem.pageKey)
                                                    : (tabMouseArea.containsMouse ? Appearance.colors.colSurfaceContainerHighest : Appearance.colors.colSurfaceContainerHigh)

                                                Behavior on color {
                                                    ColorAnimation { duration: 180 }
                                                }

                                                Row {
                                                    id: tabContentRow
                                                    anchors.centerIn: parent
                                                    spacing: 5

                                                    MaterialSymbol {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: islandPageIndicatorContainer.getPageIcon(tabItem.pageKey)
                                                        iconSize: 14
                                                        fill: 1
                                                        color: tabItem.isActive
                                                            ? islandPageIndicatorContainer.getPageOnContainerColor(tabItem.pageKey)
                                                            : Appearance.colors.colOnSurfaceVariant

                                                        Behavior on color {
                                                            ColorAnimation { duration: 180 }
                                                        }
                                                    }

                                                    StyledText {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: islandPageIndicatorContainer.getPageLabel(tabItem.pageKey)
                                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                                        font.weight: Font.DemiBold
                                                        color: islandPageIndicatorContainer.getPageOnContainerColor(tabItem.pageKey)
                                                        visible: tabItem.isActive
                                                        opacity: tabItem.isActive ? 1 : 0

                                                        Behavior on opacity {
                                                            NumberAnimation { duration: 150 }
                                                        }
                                                    }
                                                }

                                                MouseArea {
                                                    id: tabMouseArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        if (index >= 0 && index < expandedContent.activePages.length) {
                                                            var targetKey = expandedContent.activePages[index].key;
                                                            islandContainer.expandedPageKey = targetKey;
                                                            contentSwipe.currentIndex = index;
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            SwipeView {
                                id: contentSwipe

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                interactive: expandedContent.activePages.length > 1
                                Component.onCompleted: expandedContent.syncSwipeToSavedPage()
                                onCountChanged: expandedContent.syncSwipeToSavedPage()
                                onCurrentIndexChanged: {
                                    if (currentIndex < 0 || currentIndex >= expandedContent.activePages.length)
                                        return ;

                                    var nextKey = expandedContent.activePages[currentIndex].key;
                                    if (nextKey !== islandContainer.expandedPageKey)
                                        islandContainer.expandedPageKey = nextKey;

                                }

                                Repeater {
                                    model: expandedContent.activePages

                                    Loader {
                                        id: pageLoader

                                        sourceComponent: modelData.component
                                        active: Math.abs(contentSwipe.currentIndex - index) <= 1
                                        visible: active
                                        opacity: active ? 1 : 0
                                        scale: 1
                                    }

                                }

                            }

                        }

                    }

                    // =========================================================================
                    // Volume Content (Tactile Squircle Mute Button + Slider + Percentage Badge)
                    // =========================================================================
                    Loader {
                        active: islandPill.renderActive && islandPill.renderMode === 1
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10

                        sourceComponent: RowLayout {
                            spacing: 8

                            readonly property bool isMuted: Audio.sink && Audio.sink.audio && Audio.sink.audio.muted
                            readonly property color containerColor: isMuted ? Appearance.colors.colErrorContainer : Appearance.colors.colPrimaryContainer
                            readonly property color iconColor: isMuted ? Appearance.colors.colError : Appearance.colors.colPrimary

                            // 1. Tactile Squircle Mute Button with Spring Click Feedback
                            Item {
                                Layout.preferredWidth: 38
                                Layout.preferredHeight: 38
                                Layout.alignment: Qt.AlignVCenter

                                scale: muteMouseArea.pressed ? 0.92 : (muteMouseArea.containsMouse ? 1.05 : 1.0)
                                Behavior on scale {
                                    NumberAnimation { duration: 150; easing.type: Easing.OutBack }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 12
                                    color: containerColor
                                    Behavior on color { ColorAnimation { duration: 200 } }
                                }

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    iconSize: 22
                                    fill: 1
                                    color: iconColor
                                    text: {
                                        if (isMuted) return "volume_off";
                                        const devIcon = Audio.outputDeviceIcon;
                                        if (devIcon && devIcon !== "volume_up") return devIcon;
                                        if (Audio.value > 0.5) return "volume_up";
                                        if (Audio.value > 0) return "volume_down";
                                        return "volume_mute";
                                    }

                                    Behavior on color {
                                        ColorAnimation { duration: 200 }
                                    }
                                }

                                MouseArea {
                                    id: muteMouseArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (Audio.sink && Audio.sink.audio) {
                                            Audio.sink.audio.muted = !Audio.sink.audio.muted;
                                            islandPill.triggerOsdVelocitySquish(-0.06, -1);
                                        }
                                        modeTimer.restart();
                                    }
                                }
                            }

                            // 2. M3 Pill Slider (Configuration.S)
                            StyledSlider {
                                id: volumeSlider
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                configuration: StyledSlider.Configuration.S
                                stopIndicatorValues: []
                                value: Audio.value || 0
                                onMoved: {
                                    if (Audio.sink && Audio.sink.audio) {
                                        var delta = value - (islandContainer.lastVolume || 0);
                                        islandContainer.lastVolume = value;
                                        Audio.sink.audio.volume = value;
                                        islandPill.triggerOsdVelocitySquish(delta);
                                    }
                                    modeTimer.restart();
                                }
                                onPressedChanged: {
                                    if (pressed) modeTimer.restart();
                                }
                                highlightColor: isMuted ? Appearance.colors.colError : Appearance.colors.colPrimary
                                handleColor: isMuted ? Appearance.colors.colError : Appearance.colors.colPrimary

                                Connections {
                                    target: Audio
                                    function onValueChanged() {
                                        if (!volumeSlider.pressed)
                                            volumeSlider.value = Audio.value || 0;
                                    }
                                }
                            }

                            // 3. Numeric Percentage Badge
                            Item {
                                Layout.preferredWidth: isMuted ? 56 : 46
                                Layout.preferredHeight: 26
                                Layout.alignment: Qt.AlignVCenter

                                Behavior on Layout.preferredWidth {
                                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                                }

                                scale: badgeMouseArea.pressed ? 0.92 : (badgeMouseArea.containsMouse ? 1.05 : 1.0)
                                Behavior on scale {
                                    NumberAnimation { duration: 150; easing.type: Easing.OutBack }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 13
                                    color: isMuted
                                        ? Appearance.colors.colErrorContainer
                                        : (badgeMouseArea.containsMouse ? Appearance.colors.colSurfaceContainerHighest : Appearance.colors.colSurfaceContainerHigh)

                                    Behavior on color {
                                        ColorAnimation { duration: 180 }
                                    }

                                    StyledText {
                                        anchors.centerIn: parent
                                        text: isMuted ? "MUTED" : (Math.round((Audio.value || 0) * 100) + "%")
                                        font.family: Appearance.font.family.numbers
                                        font.features: { "tnum": 1 }
                                        font.pixelSize: isMuted ? 10 : Appearance.font.pixelSize.smaller
                                        font.weight: Font.Bold
                                        color: isMuted ? Appearance.colors.colError : Appearance.colors.colPrimary
                                    }
                                }

                                MouseArea {
                                    id: badgeMouseArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (Audio.sink && Audio.sink.audio)
                                            Audio.sink.audio.muted = !Audio.sink.audio.muted;
                                        modeTimer.restart();
                                    }
                                }
                            }
                        }
                    }

                    // =========================================================================
                    // Brightness Content (Tactile Sunburst Squircle + Slider + Percentage Badge)
                    // =========================================================================
                    Loader {
                        active: islandPill.renderActive && islandPill.renderMode === 2
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10

                        sourceComponent: RowLayout {
                            spacing: 8

                            readonly property real bVal: (Brightness.monitors.length > 0 && Brightness.monitors[0]) ? Math.max(0.0, Math.min(1.0, Brightness.monitors[0].brightness)) : 0.5

                            // 1. Tactile Squircle Brightness Button with Rotating Sun & Preset Cycling
                            Item {
                                Layout.preferredWidth: 38
                                Layout.preferredHeight: 38
                                Layout.alignment: Qt.AlignVCenter

                                scale: brightMouseArea.pressed ? 0.92 : (brightMouseArea.containsMouse ? 1.05 : 1.0)
                                Behavior on scale {
                                    NumberAnimation { duration: 150; easing.type: Easing.OutBack }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 12
                                    color: Appearance.colors.colPrimaryContainer
                                    Behavior on color { ColorAnimation { duration: 200 } }
                                }

                                Item {
                                    anchors.centerIn: parent
                                    width: 32
                                    height: 32
                                    rotation: 180 * bVal

                                    Behavior on rotation {
                                        NumberAnimation { duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
                                    }

                                    MaterialSymbol {
                                        anchors.centerIn: parent
                                        renderType: Text.NativeRendering
                                        fill: 1
                                        color: Appearance.colors.colPrimary
                                        text: "light_mode"
                                        iconSize: 26

                                        Behavior on iconSize {
                                            NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.15 }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: brightMouseArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (Brightness.monitors.length > 0) {
                                            var cur = Brightness.monitors[0].brightness;
                                            var presets = [0.25, 0.50, 0.75, 1.0];
                                            var nextVal = 0.25;
                                            for (var i = 0; i < presets.length; ++i) {
                                                if (cur < presets[i] - 0.05) {
                                                    nextVal = presets[i];
                                                    break;
                                                }
                                            }
                                            var delta = nextVal - cur;
                                            islandContainer.lastBrightness = nextVal;
                                            Brightness.monitors[0].setBrightness(nextVal);
                                            islandPill.triggerOsdVelocitySquish(delta);
                                        }
                                        modeTimer.restart();
                                    }
                                }
                            }

                            // 2. M3 Pill Slider (Configuration.S)
                            StyledSlider {
                                id: brightnessSlider
                                property var brightnessMonitor: Brightness.monitors.length > 0 ? Brightness.monitors[0] : null

                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                configuration: StyledSlider.Configuration.S
                                stopIndicatorValues: []
                                value: brightnessMonitor ? brightnessMonitor.brightness : 0
                                onMoved: {
                                    if (brightnessMonitor) {
                                        var delta = value - (islandContainer.lastBrightness || 0);
                                        islandContainer.lastBrightness = value;
                                        brightnessMonitor.setBrightness(value);
                                        islandPill.triggerOsdVelocitySquish(delta);
                                    }
                                    modeTimer.restart();
                                }
                                onPressedChanged: {
                                    if (pressed) modeTimer.restart();
                                }
                                highlightColor: Appearance.colors.colPrimary

                                Connections {
                                    target: Brightness
                                    function onBrightnessChanged() {
                                        if (!brightnessSlider.pressed && brightnessSlider.brightnessMonitor)
                                            brightnessSlider.value = brightnessSlider.brightnessMonitor.brightness || 0;
                                    }
                                }
                            }

                            // 3. Numeric Percentage Badge
                            Item {
                                Layout.preferredWidth: 46
                                Layout.preferredHeight: 26
                                Layout.alignment: Qt.AlignVCenter

                                scale: brightBadgeMouseArea.pressed ? 0.92 : (brightBadgeMouseArea.containsMouse ? 1.05 : 1.0)
                                Behavior on scale {
                                    NumberAnimation { duration: 150; easing.type: Easing.OutBack }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 13
                                    color: brightBadgeMouseArea.containsMouse ? Appearance.colors.colSurfaceContainerHighest : Appearance.colors.colSurfaceContainerHigh

                                    Behavior on color {
                                        ColorAnimation { duration: 180 }
                                    }

                                    StyledText {
                                        anchors.centerIn: parent
                                        text: Math.round(bVal * 100) + "%"
                                        font.family: Appearance.font.family.numbers
                                        font.features: { "tnum": 1 }
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        font.weight: Font.Bold
                                        color: Appearance.colors.colPrimary
                                    }
                                }

                                MouseArea {
                                    id: brightBadgeMouseArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (Brightness.monitors.length > 0) {
                                            var cur = Brightness.monitors[0].brightness;
                                            var presets = [0.25, 0.50, 0.75, 1.0];
                                            var nextVal = 0.25;
                                            for (var i = 0; i < presets.length; ++i) {
                                                if (cur < presets[i] - 0.05) {
                                                    nextVal = presets[i];
                                                    break;
                                                }
                                            }
                                            Brightness.monitors[0].setBrightness(nextVal);
                                        }
                                        modeTimer.restart();
                                    }
                                }
                            }
                        }
                    }

                    // Battery Content (M3 Expressive HUD)
                    Loader {
                        active: islandPill.renderActive && islandPill.renderMode === 4
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 12
                        anchors.topMargin: 7
                        anchors.bottomMargin: 7

                        sourceComponent: RowLayout {
                            id: batteryRow
                            spacing: 10

                            readonly property bool isCharging: islandContainer.isCharging
                            readonly property bool isLow: islandContainer.batteryPercent < 0.2 && !isCharging
                            readonly property bool isFull: islandContainer.batteryPercent >= 0.99

                            readonly property color containerColor: {
                                if (isLow) return Appearance.colors.colErrorContainer;
                                if (isCharging) return Appearance.colors.colPrimaryContainer;
                                return Appearance.colors.colSurfaceContainerHigh;
                            }

                            readonly property color iconColor: {
                                if (isLow) return Appearance.colors.colError;
                                if (isCharging) return Appearance.colors.colPrimary;
                                return Appearance.colors.colOnSurface;
                            }

                            readonly property string badgeText: {
                                if (islandContainer.batterySource === "custom") return "DEVICE";
                                return "BATTERY";
                            }

                            readonly property string subText: {
                                if (islandContainer.batterySource === "custom" && islandContainer.customBatteryName)
                                    return islandContainer.customBatteryName;
                                if (isCharging) return isFull ? "Full" : "Charging";
                                if (isLow) return "Low";
                                return "Discharging";
                            }

                            // 1. Tactile Squircle Battery Button (38x38, radius: 12, borderless)
                            Item {
                                Layout.preferredWidth: 38
                                Layout.preferredHeight: 38
                                Layout.alignment: Qt.AlignVCenter

                                scale: batteryMouseArea.pressed ? 0.92 : (batteryMouseArea.containsMouse ? 1.05 : 1.0)
                                Behavior on scale {
                                    NumberAnimation { duration: 150; easing.type: Easing.OutBack }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 12
                                    color: containerColor

                                    Behavior on color {
                                        ColorAnimation { duration: 200 }
                                    }
                                }

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    iconSize: 22
                                    fill: 1
                                    color: iconColor
                                    text: {
                                        if (isFull && isCharging) return "power";
                                        if (isCharging) {
                                            var cp = islandContainer.batteryPercent;
                                            if (cp >= 0.88) return "battery_charging_90";
                                            if (cp >= 0.72) return "battery_charging_80";
                                            if (cp >= 0.55) return "battery_charging_60";
                                            if (cp >= 0.40) return "battery_charging_50";
                                            if (cp >= 0.25) return "battery_charging_30";
                                            return "battery_charging_20";
                                        }
                                        var p = islandContainer.batteryPercent;
                                        if (p >= 0.95) return "battery_full";
                                        if (p >= 0.85) return "battery_6_bar";
                                        if (p >= 0.7) return "battery_5_bar";
                                        if (p >= 0.55) return "battery_4_bar";
                                        if (p >= 0.4) return "battery_3_bar";
                                        if (p >= 0.25) return "battery_2_bar";
                                        if (p >= 0.1) return "battery_1_bar";
                                        return "battery_alert";
                                    }

                                    Behavior on color {
                                        ColorAnimation { duration: 200 }
                                    }
                                }

                                MouseArea {
                                    id: batteryMouseArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        modeTimer.restart();
                                    }
                                }
                            }

                            // 2. Battery Info Column (Pct + Subtext)
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 1

                                StyledText {
                                    text: Math.round(islandContainer.batteryPercent * 100) + "%"
                                    color: Appearance.colors.colOnLayer0
                                    font.weight: Font.Bold
                                    font.pixelSize: Appearance.font.pixelSize.normal
                                    font.features: { "tnum": 1 }
                                    Layout.fillWidth: true
                                }

                                StyledText {
                                    text: subText
                                    color: isLow ? Appearance.colors.colError : Appearance.colors.colSubtext
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    opacity: isLow ? 0.95 : 0.8
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }

                            // 3. Capsule Status Badge (Vertically Centered across full pill)
                            Rectangle {
                                visible: badgeText !== ""
                                Layout.alignment: Qt.AlignVCenter
                                implicitHeight: 22
                                implicitWidth: bBadgeLabel.implicitWidth + 14
                                radius: 11
                                color: isLow ? Appearance.colors.colErrorContainer : (isCharging ? Appearance.colors.colPrimaryContainer : Appearance.colors.colSurfaceContainerHighest)

                                StyledText {
                                    id: bBadgeLabel
                                    anchors.centerIn: parent
                                    text: badgeText
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    font.letterSpacing: 0.5
                                    color: isLow ? Appearance.colors.colOnErrorContainer : (isCharging ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSurfaceVariant)
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: modeTimer.restart()
                                }
                            }
                        }
                    }

                    // Passive hover tracker keeps the compact pill available while moving from the trigger.
                    HoverHandler {
                        id: islandHoverTracker

                        margin: 0
                        blocking: false
                        onHoveredChanged: {
                            if (hovered) {
                                taskRevealTimer.stop();
                                hoverExitTimer.stop();
                                islandContainer.isHovered = true;
                            } else {
                                hoverExitTimer.restart();
                                islandContainer.isHovered = false;
                            }
                        }
                    }


                    Behavior on scale {
                        NumberAnimation {
                            id: pillScaleAnim

                            duration: 400
                            easing.type: Easing.OutBack
                            easing.overshoot: 0.8
                        }

                    }

                    Behavior on width {
                        enabled: !islandPill.snappingToSatellite && ((islandContainer.mode !== 0 || islandPill.renderMode !== 0 || islandContainer.expanded)
                            || ((!islandSatellite || !islandSatellite.morphRunning)
                                && (!islandPrivacySatellite || !islandPrivacySatellite.morphRunning)
                                && !detachRecoilAnim.running && !attachRecoilAnim.running
                                && !leftDetachRecoilAnim.running && !leftAttachRecoilAnim.running))
                        SpringAnimation {
                            id: pillWidthAnim

                            spring: 2.5
                            damping: 0.4
                            epsilon: 0.5
                            mass: 1
                        }

                    }

                    Behavior on height {
                        enabled: (islandContainer.mode !== 0 || islandPill.renderMode !== 0 || islandContainer.expanded)
                            || ((!islandSatellite || !islandSatellite.morphRunning)
                                && (!islandPrivacySatellite || !islandPrivacySatellite.morphRunning))
                        SpringAnimation {
                            id: pillHeightAnim

                            spring: 2.5
                            damping: 0.4
                            epsilon: 0.5
                            mass: 1
                        }

                    }


                }

                // Island Satellite (Concept 3: Dynamic Glass Split Satellite)
                Item {
                    id: islandSatellite

                    readonly property var activeSatellitePages: {
                        var pages = [];
                        if (islandPill.pomodoroActive) pages.push("pomodoro");
                        if (islandPill.stopwatchActive) pages.push("stopwatch");
                        if (islandPill.downloadActive) pages.push("download");
                        return pages;
                    }

                    property int flipIndex: 0
                    readonly property string currentSatellitePage: activeSatellitePages.length > 0
                        ? activeSatellitePages[flipIndex % activeSatellitePages.length]
                        : "none"

                    property string lastActivePage: "pomodoro"
                    onCurrentSatellitePageChanged: {
                        if (currentSatellitePage !== "none") {
                            lastActivePage = currentSatellitePage;
                        }
                    }

                    readonly property bool hasSatelliteTask: activeSatellitePages.length > 0

                    readonly property bool satelliteActive: hasSatelliteTask
                        && islandContainer.mode === 0
                        && !islandContainer.expanded
                        && islandContainer.islandVisible

                    readonly property string displayedPage: currentSatellitePage !== "none" ? currentSatellitePage : lastActivePage

                    function syncLayoutStates() {
                        var cur = displayedPage;
                        if (typeof pomodoroLayout !== "undefined" && pomodoroLayout) {
                            enterAnimPomo.stop();
                            exitAnimPomo.stop();
                            pomodoroLayout.opacity = (cur === "pomodoro") ? 1.0 : 0.0;
                            transPomo.y = 0;
                        }
                        if (typeof stopwatchLayout !== "undefined" && stopwatchLayout) {
                            enterAnimStopwatch.stop();
                            exitAnimStopwatch.stop();
                            stopwatchLayout.opacity = (cur === "stopwatch") ? 1.0 : 0.0;
                            transStopwatch.y = 0;
                        }
                        if (typeof downloadLayout !== "undefined" && downloadLayout) {
                            enterAnimDl.stop();
                            exitAnimDl.stop();
                            downloadLayout.opacity = (cur === "download") ? 1.0 : 0.0;
                            transDl.y = 0;
                        }
                    }

                    // rawProgress always animates 0→1 regardless of direction.
                    // detaching=true  → spring curve (natural overshoot on the way out)
                    // detaching=false → linear fade from attachStartMorphProgress down to 0
                    property real rawProgress: 0.0
                    property bool detaching: true
                    property real attachStartMorphProgress: 1.0
                    readonly property bool morphRunning: morphAnim.running
                    readonly property bool isAttachingOrDetaching: morphRunning
                        || pendingAttach
                        || (typeof taskAttachDelayTimer !== "undefined" && taskAttachDelayTimer && taskAttachDelayTimer.running)
                    property bool detachRecoilFired: false
                    property bool attachRecoilFired: false

                    // Damped spring: decay=6.4, frequency=7.2 → fast rise, small overshoot, quick settle.
                    function springResponse(p) {
                        if (p <= 0.0) return 0.0;
                        if (p >= 1.0) return 1.0;
                        const decay = 6.4, freq = 7.2;
                        const phase = decay / freq;
                        const value = 1.0 - Math.exp(-decay * p) * (Math.cos(freq * p) + phase * Math.sin(freq * p));
                        const terminal = 1.0 - Math.exp(-decay) * (Math.cos(freq) + phase * Math.sin(freq));
                        return Math.max(0.0, value / terminal);
                    }

                    readonly property real morphProgress: detaching
                        ? springResponse(rawProgress)
                        : attachStartMorphProgress * Math.max(0.0, 1.0 - rawProgress)

                    onMorphProgressChanged: {
                        if (morphAnim.running) {
                            // Detachment pinch-off (bridge separates around p = 0.80)
                            if (detaching && morphProgress >= 0.79 && !detachRecoilFired) {
                                detachRecoilFired = true;
                                islandPill.triggerDetachRecoil();
                            }
                            // Attachment absorption (droplet touches and merges at p <= 0.05)
                            else if (!detaching && morphProgress <= 0.05 && !attachRecoilFired) {
                                attachRecoilFired = true;
                                islandPill.triggerAttachRecoil();
                            }
                        }
                    }

                    function smoothStep(val) {
                        const c = Math.max(0, Math.min(1, val));
                        return c * c * (3 - 2 * c);
                    }

                    function interpolate(from, to, val) {
                        return from + (to - from) * smoothStep(val);
                    }

                    function morphValue(idle, peak, neck, split, settled, p) {
                        if (p <= 0.58)
                            return interpolate(idle, peak, p / 0.58);
                        if (p <= 0.76)
                            return interpolate(peak, neck, (p - 0.58) / 0.18);
                        if (p <= 0.80)
                            return interpolate(neck, split, (p - 0.76) / 0.04);
                        return interpolate(split, settled, (p - 0.80) / 0.20);
                    }

                    function satelliteMorphValue(idle, peak, neck, split, settled, p) {
                        if (p <= 0.32)
                            return idle;
                        if (p <= 0.58)
                            return interpolate(idle, peak, (p - 0.32) / 0.26);
                        if (p <= 0.76)
                            return interpolate(peak, neck, (p - 0.58) / 0.18);
                        if (p <= 0.80)
                            return interpolate(neck, split, (p - 0.76) / 0.04);
                        return interpolate(split, settled, (p - 0.80) / 0.20);
                    }

                    readonly property real currentBlendRadius: satelliteMorphValue(0, 52, 38, 18, 0, morphProgress)
                    readonly property real currentMargin: satelliteMorphValue(-height, 30, 20, 12, 8, morphProgress)

                    readonly property real capsuleOpacity: (morphProgress >= 0.999) ? 1.0 : 0.0

                    readonly property real contentOpacity: {
                        const p = morphProgress;
                        if (p < 0.80) return 0.0;
                        return smoothStep((p - 0.80) / 0.20);
                    }

                    property int detachDuration: 2600
                    property int attachDuration: 1700
                    property bool pendingAttach: false

                    Timer {
                        id: taskAttachDelayTimer
                        interval: 420
                        repeat: false
                        onTriggered: {
                            if (pillWidthAnim.running || pillHeightAnim.running) {
                                taskAttachDelayTimer.interval = 80;
                                taskAttachDelayTimer.restart();
                                return;
                            }
                            taskAttachDelayTimer.interval = 420;
                            if (islandContainer.mode === 0 && islandSatellite.pendingAttach) {
                                islandSatellite.pendingAttach = false;
                                if (!islandSatellite.hasSatelliteTask) {
                                    if (!islandContainer.expanded) {
                                        morphAnim.stop();
                                        islandSatellite.attachStartMorphProgress = 1.0;
                                        islandSatellite.detaching = false;
                                        islandSatellite.rawProgress = 0.0;
                                        morphAnim.from = 0.0;
                                        morphAnim.to = 1.0;
                                        morphAnim.duration = islandSatellite.attachDuration;
                                        morphAnim.easing.type = Easing.Linear;
                                        if (islandContainer.hasOpenWindow) {
                                            taskRevealTimer.restart();
                                        }
                                        morphAnim.restart();
                                    } else {
                                        morphAnim.stop();
                                        islandSatellite.detaching = true;
                                        islandSatellite.rawProgress = 0.0;
                                    }
                                }
                            }
                        }
                    }

                    onHasSatelliteTaskChanged: {
                        detachRecoilFired = false;
                        attachRecoilFired = false;
                        if (islandContainer.hasOpenWindow && islandContainer.mode === 0) {
                            taskRevealTimer.restart();
                        }
                        if (hasSatelliteTask) {
                            taskAttachDelayTimer.stop();
                            pendingAttach = false;
                            syncLayoutStates();
                            if (islandContainer.hasOpenWindow && islandContainer.mode === 0) {
                                taskRevealTimer.restart();
                            }
                            if (!islandContainer.expanded && islandContainer.mode === 0) {
                                morphAnim.stop();
                                detaching = true;
                                rawProgress = 0.0;
                                morphAnim.from = 0.0;
                                morphAnim.to = 1.0;
                                morphAnim.duration = detachDuration;
                                morphAnim.easing.type = Easing.Linear;
                                morphAnim.restart();
                            } else {
                                morphAnim.stop();
                                detaching = true;
                                rawProgress = 1.0;
                            }
                        } else {
                            if (!islandContainer.expanded) {
                                if (islandContainer.mode === 0 && !pillWidthAnim.running && !pillHeightAnim.running) {
                                    taskAttachDelayTimer.stop();
                                    pendingAttach = false;
                                    morphAnim.stop();
                                    // Capture current visual position; attach fades linearly from here.
                                    attachStartMorphProgress = morphProgress;
                                    detaching = false;
                                    rawProgress = 0.0;
                                    morphAnim.from = 0.0;
                                    morphAnim.to = 1.0;
                                    morphAnim.duration = Math.max(280, Math.round(attachDuration * morphProgress));
                                    morphAnim.easing.type = Easing.Linear;
                                    if (islandContainer.hasOpenWindow) {
                                        taskRevealTimer.restart();
                                    }
                                    morphAnim.restart();
                                } else {
                                    pendingAttach = true;
                                    morphAnim.stop();
                                    detaching = true;
                                    rawProgress = 1.0;
                                    if (islandContainer.mode === 0) {
                                        taskAttachDelayTimer.interval = 420;
                                        taskAttachDelayTimer.restart();
                                    }
                                }
                            } else {
                                taskAttachDelayTimer.stop();
                                pendingAttach = false;
                                morphAnim.stop();
                                detaching = true;
                                rawProgress = 0.0;
                            }
                        }
                    }

                    onActiveSatellitePagesChanged: {
                        if (flipIndex >= activeSatellitePages.length) {
                            flipIndex = 0;
                        }
                        syncLayoutStates();
                    }

                    Component.onCompleted: {
                        if (hasSatelliteTask) {
                            detaching = true;
                            rawProgress = 1.0;
                            syncLayoutStates();
                        }
                    }

                    Timer {
                        id: satelliteFlipTimer
                        interval: 3500
                        running: islandSatellite.satelliteActive && islandSatellite.activeSatellitePages.length > 1 && !satelliteArea.containsMouse
                        repeat: true
                        onTriggered: {
                            islandSatellite.flipIndex = (islandSatellite.flipIndex + 1) % islandSatellite.activeSatellitePages.length;
                        }
                    }

                    readonly property real activeWidth: {
                        if (displayedPage === "download") return 78;
                        return 92;
                    }

                    readonly property bool hovered: satelliteArea.containsMouse

                    transformOrigin: Item.Top
                    anchors.top: islandPill.top
                    anchors.left: islandPill.right
                    anchors.leftMargin: currentMargin
                    height: (morphProgress > 0.001 && morphProgress < 0.999) ? islandPill.height : 36
                    width: {
                        const p = morphProgress;
                        const baseDiameter = height;
                        if (p <= 0.78)
                            return baseDiameter;
                        return interpolate(baseDiameter, activeWidth, (p - 0.78) / 0.22);
                    }
                    readonly property real targetScale: (islandContainer.islandVisible && !islandContainer.expanded)
                        ? (hovered && morphProgress > 0.95 ? 1.06 : 1.0)
                        : 0.0
                    scale: (morphProgress > 0.001 && morphProgress < 0.999) ? 1.0 : targetScale
                    opacity: morphProgress > 0.01 ? 1.0 : 0.0
                    visible: !islandContainer.expanded && (hasSatelliteTask || pendingAttach || morphRunning) && (scale > 0.01 || satelliteScaleAnim.running || morphRunning || pendingAttach)

                    Connections {
                        target: islandContainer
                        function onModeChanged() {
                            if (islandContainer.mode !== 0) {
                                taskAttachDelayTimer.stop();
                                if (morphAnim.running) {
                                    if (!islandSatellite.detaching) {
                                        morphAnim.stop();
                                        islandSatellite.pendingAttach = true;
                                        islandSatellite.detaching = true;
                                        islandSatellite.rawProgress = 1.0;
                                    } else {
                                        morphAnim.stop();
                                        islandSatellite.detaching = true;
                                        islandSatellite.rawProgress = 1.0;
                                    }
                                }
                            } else if (islandContainer.mode === 0 && islandSatellite.pendingAttach) {
                                taskAttachDelayTimer.interval = 420;
                                taskAttachDelayTimer.restart();
                            }
                        }
                    }

                    Behavior on scale {
                        enabled: !islandSatellite.morphRunning
                        NumberAnimation {
                            id: satelliteScaleAnim
                            duration: islandContainer.expanded ? 160 : 380
                            easing.type: islandContainer.expanded ? Easing.OutCubic : Easing.OutBack
                            easing.overshoot: 0.8
                        }
                    }

                    NumberAnimation {
                        id: morphAnim
                        target: islandSatellite
                        property: "rawProgress"
                        onFinished: {
                            if (!islandSatellite.detaching) {
                                islandSatellite.detaching = true;
                                islandSatellite.rawProgress = 0.0;
                                islandSatellite.pendingAttach = false;
                            }
                        }
                    }

                    // Background glass capsule
                    Rectangle {
                        id: satelliteBackground
                        anchors.fill: parent
                        radius: height / 2
                        color: (typeof islandBackground !== "undefined" && islandBackground) ? islandBackground.bgColor : Appearance.colors.colLayer0
                        opacity: islandSatellite.capsuleOpacity
                        border.width: 0
                    }

                    // Satellite Contents with smooth flip transition
                    Item {
                        anchors.fill: parent
                        clip: true
                        opacity: islandSatellite.contentOpacity

                        // 1. Pomodoro
                        RowLayout {
                            id: pomodoroLayout
                            anchors.centerIn: parent
                            spacing: 6
                            opacity: 0.0
                            visible: opacity > 0.001

                            readonly property bool isCurrent: islandSatellite.displayedPage === "pomodoro"
                            onIsCurrentChanged: {
                                if (!islandSatellite.satelliteActive) {
                                    opacity = isCurrent ? 1.0 : 0.0;
                                    transPomo.y = 0;
                                    return;
                                }
                                if (isCurrent) {
                                    exitAnimPomo.stop();
                                    enterAnimPomo.restart();
                                } else {
                                    enterAnimPomo.stop();
                                    exitAnimPomo.restart();
                                }
                            }

                            Connections {
                                target: islandSatellite
                                function onSatelliteActiveChanged() {
                                    if (islandSatellite.satelliteActive && pomodoroLayout.isCurrent) {
                                        exitAnimPomo.stop();
                                        enterAnimPomo.stop();
                                        pomodoroLayout.opacity = 1.0;
                                        transPomo.y = 0;
                                    }
                                }
                            }

                            Component.onCompleted: {
                                opacity = isCurrent ? 1.0 : 0.0;
                                transPomo.y = 0;
                            }

                            transform: Translate {
                                id: transPomo
                                y: 0
                            }

                            ParallelAnimation {
                                id: enterAnimPomo
                                NumberAnimation { target: transPomo; property: "y"; from: 14; to: 0; duration: 360; easing.type: Easing.OutCubic }
                                NumberAnimation { target: pomodoroLayout; property: "opacity"; from: 0.0; to: 1.0; duration: 300; easing.type: Easing.OutCubic }
                            }

                            ParallelAnimation {
                                id: exitAnimPomo
                                NumberAnimation { target: transPomo; property: "y"; from: 0; to: -14; duration: 280; easing.type: Easing.InCubic }
                                NumberAnimation { target: pomodoroLayout; property: "opacity"; from: 1.0; to: 0.0; duration: 220; easing.type: Easing.OutQuad }
                            }

                            CircularProgress {
                                Layout.alignment: Qt.AlignVCenter
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                                value: TimerService.pomodoroSecondsLeft / TimerService.pomodoroLapDuration
                                colPrimary: TimerService.pomodoroBreak ? Appearance.colors.colSecondary : Appearance.colors.colTertiary
                                implicitSize: 16
                                lineWidth: 2
                            }

                            StyledText {
                                Layout.alignment: Qt.AlignVCenter
                                text: {
                                    let m = Math.floor(TimerService.pomodoroSecondsLeft / 60).toString().padStart(2, '0');
                                    let s = Math.floor(TimerService.pomodoroSecondsLeft % 60).toString().padStart(2, '0');
                                    return m + ":" + s;
                                }
                                color: TimerService.pomodoroBreak ? Appearance.colors.colSecondary : Appearance.colors.colTertiary
                                font.family: Appearance.font.family.monospace
                                font.features: { "tnum": 1 }
                                font.pixelSize: Appearance.font.pixelSize.small
                                font.weight: Font.DemiBold
                            }
                        }

                        // 2. Stopwatch / Timer
                        RowLayout {
                            id: stopwatchLayout
                            anchors.centerIn: parent
                            spacing: 6
                            opacity: 0.0
                            visible: opacity > 0.001

                            readonly property bool isCurrent: islandSatellite.displayedPage === "stopwatch"
                            onIsCurrentChanged: {
                                if (!islandSatellite.satelliteActive) {
                                    opacity = isCurrent ? 1.0 : 0.0;
                                    transStopwatch.y = 0;
                                    return;
                                }
                                if (isCurrent) {
                                    exitAnimStopwatch.stop();
                                    enterAnimStopwatch.restart();
                                } else {
                                    enterAnimStopwatch.stop();
                                    exitAnimStopwatch.restart();
                                }
                            }

                            Connections {
                                target: islandSatellite
                                function onSatelliteActiveChanged() {
                                    if (islandSatellite.satelliteActive && stopwatchLayout.isCurrent) {
                                        exitAnimStopwatch.stop();
                                        enterAnimStopwatch.stop();
                                        stopwatchLayout.opacity = 1.0;
                                        transStopwatch.y = 0;
                                    }
                                }
                            }

                            Component.onCompleted: {
                                opacity = isCurrent ? 1.0 : 0.0;
                                transStopwatch.y = 0;
                            }

                            transform: Translate {
                                id: transStopwatch
                                y: 0
                            }

                            ParallelAnimation {
                                id: enterAnimStopwatch
                                NumberAnimation { target: transStopwatch; property: "y"; from: 14; to: 0; duration: 360; easing.type: Easing.OutCubic }
                                NumberAnimation { target: stopwatchLayout; property: "opacity"; from: 0.0; to: 1.0; duration: 300; easing.type: Easing.OutCubic }
                            }

                            ParallelAnimation {
                                id: exitAnimStopwatch
                                NumberAnimation { target: transStopwatch; property: "y"; from: 0; to: -14; duration: 280; easing.type: Easing.InCubic }
                                NumberAnimation { target: stopwatchLayout; property: "opacity"; from: 1.0; to: 0.0; duration: 220; easing.type: Easing.OutQuad }
                            }

                            MaterialSymbol {
                                Layout.alignment: Qt.AlignVCenter
                                text: "timer"
                                iconSize: 16
                                fill: 1
                                color: Appearance.colors.colPrimary
                            }

                            StyledText {
                                Layout.alignment: Qt.AlignVCenter
                                text: {
                                    let t = TimerService.stopwatchTime / 100;
                                    let m = Math.floor(t / 60).toString().padStart(2, '0');
                                    let s = Math.floor(t % 60).toString().padStart(2, '0');
                                    return m + ":" + s;
                                }
                                color: Appearance.colors.colPrimary
                                font.family: Appearance.font.family.monospace
                                font.features: { "tnum": 1 }
                                font.pixelSize: Appearance.font.pixelSize.small
                                font.weight: Font.DemiBold
                            }
                        }

                        // 3. Download
                        RowLayout {
                            id: downloadLayout
                            anchors.centerIn: parent
                            spacing: 4
                            opacity: 0.0
                            visible: opacity > 0.001

                            readonly property bool isCurrent: islandSatellite.displayedPage === "download"
                            onIsCurrentChanged: {
                                if (!islandSatellite.satelliteActive) {
                                    opacity = isCurrent ? 1.0 : 0.0;
                                    transDl.y = 0;
                                    return;
                                }
                                if (isCurrent) {
                                    exitAnimDl.stop();
                                    enterAnimDl.restart();
                                } else {
                                    enterAnimDl.stop();
                                    exitAnimDl.restart();
                                }
                            }

                            Connections {
                                target: islandSatellite
                                function onSatelliteActiveChanged() {
                                    if (islandSatellite.satelliteActive && downloadLayout.isCurrent) {
                                        exitAnimDl.stop();
                                        enterAnimDl.stop();
                                        downloadLayout.opacity = 1.0;
                                        transDl.y = 0;
                                    }
                                }
                            }

                            Component.onCompleted: {
                                opacity = isCurrent ? 1.0 : 0.0;
                                transDl.y = 0;
                            }

                            transform: Translate {
                                id: transDl
                                y: 0
                            }

                            ParallelAnimation {
                                id: enterAnimDl
                                NumberAnimation { target: transDl; property: "y"; from: 14; to: 0; duration: 360; easing.type: Easing.OutCubic }
                                NumberAnimation { target: downloadLayout; property: "opacity"; from: 0.0; to: 1.0; duration: 300; easing.type: Easing.OutCubic }
                            }

                            ParallelAnimation {
                                id: exitAnimDl
                                NumberAnimation { target: transDl; property: "y"; from: 0; to: -14; duration: 280; easing.type: Easing.InCubic }
                                NumberAnimation { target: downloadLayout; property: "opacity"; from: 1.0; to: 0.0; duration: 220; easing.type: Easing.OutQuad }
                            }

                            MaterialSymbol {
                                Layout.alignment: Qt.AlignVCenter
                                text: {
                                    if (DownloadService.status === "completed") return "check";
                                    if (DownloadService.status === "paused") return "pause";
                                    return "download";
                                }
                                iconSize: 15
                                fill: 1
                                color: {
                                    if (DownloadService.status === "completed") return Appearance.m3colors.m3success;
                                    if (DownloadService.status === "paused") return Appearance.colors.colOnSurfaceVariant;
                                    return Appearance.colors.colPrimary;
                                }
                            }

                            StyledText {
                                Layout.alignment: Qt.AlignVCenter
                                text: (DownloadService.status === "completed") ? "Done" : Math.round(DownloadService.progress * 100) + "%"
                                font.family: Appearance.font.family.monospace
                                font.features: { "tnum": 1 }
                                font.pixelSize: Appearance.font.pixelSize.small
                                font.weight: Font.DemiBold
                                color: (DownloadService.status === "completed") ? Appearance.m3colors.m3success : Appearance.colors.colOnLayer0
                            }
                        }
                    }

                    // Mouse Area for Satellite interactions
                    MouseArea {
                        id: satelliteArea
                        anchors.fill: parent
                        enabled: islandSatellite.satelliteActive && !islandContainer.isAttachingOrDetaching
                        hoverEnabled: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (islandContainer.isAttachingOrDetaching) return;
                            var satOffset = (islandPill.collapsedWidth / 2) + islandSatellite.currentMargin + (islandSatellite.width / 2);
                            var satW = islandSatellite.width;

                            islandPill.openedFromSatellite = true;
                            islandPill.openedFromLeftSatellite = false;
                            expandFromSatelliteAnim.stop();
                            expandFromLeftSatelliteAnim.stop();

                            // Snap pill box to the clicked satellite's exact bounds (preserves width binding)
                            islandPill.satelliteStartWidth = satW;
                            islandPill.snappingToSatellite = true;
                            islandPill.anchors.horizontalCenterOffset = satOffset;

                            if (islandSatellite.currentSatellitePage === "pomodoro") {
                                islandContainer.expandedPageKey = "pomodoro";
                            } else if (islandSatellite.currentSatellitePage === "stopwatch") {
                                islandContainer.expandedPageKey = "stopwatch";
                            } else if (islandSatellite.currentSatellitePage === "download") {
                                islandContainer.expandedPageKey = "download";
                            }
                            islandContainer.manualExpanded = true;
                            islandPill.snappingToSatellite = false;

                            expandFromSatelliteAnim.from = satOffset;
                            expandFromSatelliteAnim.to = 0;
                            expandFromSatelliteAnim.restart();
                        }
                        onWheel: (wheel) => {
                            if (islandSatellite.activeSatellitePages.length > 1) {
                                if (wheel.angleDelta.y > 0) {
                                    islandSatellite.flipIndex = (islandSatellite.flipIndex + 1) % islandSatellite.activeSatellitePages.length;
                                } else {
                                    islandSatellite.flipIndex = (islandSatellite.flipIndex - 1 + islandSatellite.activeSatellitePages.length) % islandSatellite.activeSatellitePages.length;
                                }
                            }
                        }
                        onEntered: {
                            taskRevealTimer.stop();
                            hoverExitTimer.stop();
                        }
                        onExited: hoverExitTimer.restart()
                    }
                }

                // Island Privacy Satellite (Left Wing: Camera & Microphone Privacy Hub)
                Item {
                    id: islandPrivacySatellite

                    readonly property bool privacyActive: Privacy.privacyActive
                    readonly property bool satelliteActive: privacyActive
                        && !islandContainer.expanded
                        && islandContainer.islandVisible

                    property bool pendingAttach: false
                    property bool wasCamActive: false
                    property bool wasMicActive: false

                    Connections {
                        target: Privacy
                        function onCamActiveChanged() {
                            if (Privacy.camActive) islandPrivacySatellite.wasCamActive = true;
                        }
                        function onMicActiveChanged() {
                            if (Privacy.micActive) islandPrivacySatellite.wasMicActive = true;
                        }
                    }

                    readonly property bool effectiveCamActive: Privacy.camActive || ((pendingAttach || morphRunning) && wasCamActive)
                    readonly property bool effectiveMicActive: Privacy.micActive || ((pendingAttach || morphRunning) && wasMicActive)

                    // rawProgress always animates 0→1 regardless of direction.
                    // detaching=true  → spring curve (natural overshoot on the way out)
                    // detaching=false → linear fade from attachStartMorphProgress down to 0
                    property real rawProgress: 0.0
                    property bool detaching: true
                    property real attachStartMorphProgress: 1.0
                    readonly property bool morphRunning: morphAnimPrivacy.running
                    readonly property bool isAttachingOrDetaching: morphRunning
                        || pendingAttach
                        || (typeof privacyAttachDelayTimer !== "undefined" && privacyAttachDelayTimer && privacyAttachDelayTimer.running)
                    property bool detachRecoilFired: false
                    property bool attachRecoilFired: false

                    // Damped spring: decay=6.4, frequency=7.2 → fast rise, small overshoot, quick settle.
                    function springResponse(p) {
                        if (p <= 0.0) return 0.0;
                        if (p >= 1.0) return 1.0;
                        const decay = 6.4, freq = 7.2;
                        const phase = decay / freq;
                        const value = 1.0 - Math.exp(-decay * p) * (Math.cos(freq * p) + phase * Math.sin(freq * p));
                        const terminal = 1.0 - Math.exp(-decay) * (Math.cos(freq) + phase * Math.sin(freq));
                        return Math.max(0.0, value / terminal);
                    }

                    readonly property real morphProgress: detaching
                        ? springResponse(rawProgress)
                        : attachStartMorphProgress * Math.max(0.0, 1.0 - rawProgress)

                    onMorphProgressChanged: {
                        if (morphAnimPrivacy.running) {
                            // Detachment pinch-off (bridge separates around p = 0.80)
                            if (detaching && morphProgress >= 0.79 && !detachRecoilFired) {
                                detachRecoilFired = true;
                                islandPill.triggerLeftDetachRecoil();
                            }
                            // Attachment absorption (droplet touches and merges at p <= 0.05)
                            else if (!detaching && morphProgress <= 0.05 && !attachRecoilFired) {
                                attachRecoilFired = true;
                                islandPill.triggerLeftAttachRecoil();
                            }
                        }
                    }

                    function smoothStep(val) {
                        const c = Math.max(0, Math.min(1, val));
                        return c * c * (3 - 2 * c);
                    }

                    function interpolate(from, to, val) {
                        return from + (to - from) * smoothStep(val);
                    }

                    function morphValue(idle, peak, neck, split, settled, p) {
                        if (p <= 0.58)
                            return interpolate(idle, peak, p / 0.58);
                        if (p <= 0.76)
                            return interpolate(peak, neck, (p - 0.58) / 0.18);
                        if (p <= 0.80)
                            return interpolate(neck, split, (p - 0.76) / 0.04);
                        return interpolate(split, settled, (p - 0.80) / 0.20);
                    }

                    function satelliteMorphValue(idle, peak, neck, split, settled, p) {
                        if (p <= 0.32)
                            return idle;
                        if (p <= 0.58)
                            return interpolate(idle, peak, (p - 0.32) / 0.26);
                        if (p <= 0.76)
                            return interpolate(peak, neck, (p - 0.58) / 0.18);
                        if (p <= 0.80)
                            return interpolate(neck, split, (p - 0.76) / 0.04);
                        return interpolate(split, settled, (p - 0.80) / 0.20);
                    }

                    readonly property real currentBlendRadius: satelliteMorphValue(0, 52, 38, 18, 0, morphProgress)
                    readonly property real currentMargin: satelliteMorphValue(-height, 30, 20, 12, 8, morphProgress)

                    readonly property real capsuleOpacity: (morphProgress >= 0.999) ? 1.0 : 0.0

                    readonly property real contentOpacity: {
                        const p = morphProgress;
                        if (p < 0.80) return 0.0;
                        return smoothStep((p - 0.80) / 0.20);
                    }

                    property int detachDuration: 2600
                    property int attachDuration: 1700

                    Timer {
                        id: privacyAttachDelayTimer
                        interval: 420
                        repeat: false
                        onTriggered: {
                            if (pillWidthAnim.running || pillHeightAnim.running) {
                                privacyAttachDelayTimer.interval = 80;
                                privacyAttachDelayTimer.restart();
                                return;
                            }
                            privacyAttachDelayTimer.interval = 420;
                            if (islandContainer.mode === 0 && islandPrivacySatellite.pendingAttach) {
                                islandPrivacySatellite.pendingAttach = false;
                                if (!islandPrivacySatellite.privacyActive) {
                                    if (!islandContainer.expanded) {
                                        morphAnimPrivacy.stop();
                                        islandPrivacySatellite.attachStartMorphProgress = 1.0;
                                        islandPrivacySatellite.detaching = false;
                                        islandPrivacySatellite.rawProgress = 0.0;
                                        morphAnimPrivacy.from = 0.0;
                                        morphAnimPrivacy.to = 1.0;
                                        morphAnimPrivacy.duration = islandPrivacySatellite.attachDuration;
                                        morphAnimPrivacy.easing.type = Easing.Linear;
                                        if (islandContainer.hasOpenWindow) {
                                            taskRevealTimer.restart();
                                        }
                                        morphAnimPrivacy.restart();
                                    } else {
                                        morphAnimPrivacy.stop();
                                        islandPrivacySatellite.detaching = true;
                                        islandPrivacySatellite.rawProgress = 0.0;
                                    }
                                }
                            }
                        }
                    }

                    onPrivacyActiveChanged: {
                        detachRecoilFired = false;
                        attachRecoilFired = false;
                        if (privacyActive) {
                            privacyAttachDelayTimer.stop();
                            pendingAttach = false;
                            wasCamActive = Privacy.camActive;
                            wasMicActive = Privacy.micActive;
                            if (islandContainer.hasOpenWindow && islandContainer.mode === 0) {
                                taskRevealTimer.restart();
                            }
                            if (!islandContainer.expanded && islandContainer.mode === 0) {
                                morphAnimPrivacy.stop();
                                detaching = true;
                                rawProgress = 0.0;
                                morphAnimPrivacy.from = 0.0;
                                morphAnimPrivacy.to = 1.0;
                                morphAnimPrivacy.duration = detachDuration;
                                morphAnimPrivacy.easing.type = Easing.Linear;
                                morphAnimPrivacy.restart();
                            } else {
                                morphAnimPrivacy.stop();
                                detaching = true;
                                rawProgress = 1.0;
                            }
                        } else {
                            if (!islandContainer.expanded) {
                                if (islandContainer.mode === 0 && !pillWidthAnim.running && !pillHeightAnim.running) {
                                    privacyAttachDelayTimer.stop();
                                    pendingAttach = false;
                                    morphAnimPrivacy.stop();
                                    // Capture current visual position; attach fades linearly from here.
                                    attachStartMorphProgress = morphProgress;
                                    detaching = false;
                                    rawProgress = 0.0;
                                    morphAnimPrivacy.from = 0.0;
                                    morphAnimPrivacy.to = 1.0;
                                    morphAnimPrivacy.duration = Math.max(280, Math.round(attachDuration * morphProgress));
                                    morphAnimPrivacy.easing.type = Easing.Linear;
                                    if (islandContainer.hasOpenWindow) {
                                        taskRevealTimer.restart();
                                    }
                                    morphAnimPrivacy.restart();
                                } else {
                                    pendingAttach = true;
                                    morphAnimPrivacy.stop();
                                    detaching = true;
                                    rawProgress = 1.0;
                                    if (islandContainer.mode === 0) {
                                        privacyAttachDelayTimer.interval = 420;
                                        privacyAttachDelayTimer.restart();
                                    }
                                }
                            } else {
                                privacyAttachDelayTimer.stop();
                                pendingAttach = false;
                                morphAnimPrivacy.stop();
                                detaching = true;
                                rawProgress = 0.0;
                            }
                        }
                    }

                    Component.onCompleted: {
                        if (privacyActive) {
                            wasCamActive = Privacy.camActive;
                            wasMicActive = Privacy.micActive;
                            detaching = true;
                            rawProgress = 1.0;
                        }
                    }

                    readonly property real activeWidth: {
                        if (effectiveCamActive && effectiveMicActive) return 104;
                        if (effectiveMicActive) return 64;
                        return 54;
                    }

                    readonly property bool hovered: privacySatelliteArea.containsMouse

                    transformOrigin: Item.Top
                    anchors.top: islandPill.top
                    anchors.right: islandPill.left
                    anchors.rightMargin: currentMargin
                    height: (morphProgress > 0.001 && morphProgress < 0.999) ? islandPill.height : 36
                    width: {
                        const p = morphProgress;
                        const baseDiameter = height;
                        if (p <= 0.78)
                            return baseDiameter;
                        return interpolate(baseDiameter, activeWidth, (p - 0.78) / 0.22);
                    }
                    readonly property real targetScale: (islandContainer.islandVisible && !islandContainer.expanded)
                        ? (hovered && morphProgress > 0.95 ? 1.06 : 1.0)
                        : 0.0
                    scale: (morphProgress > 0.001 && morphProgress < 0.999) ? 1.0 : targetScale
                    opacity: morphProgress > 0.01 ? 1.0 : 0.0
                    visible: !islandContainer.expanded && (privacyActive || pendingAttach || islandPrivacySatellite.morphRunning) && (scale > 0.01 || privacyScaleAnim.running || islandPrivacySatellite.morphRunning || pendingAttach)

                    Connections {
                        target: islandContainer
                        function onModeChanged() {
                            if (islandContainer.mode !== 0) {
                                privacyAttachDelayTimer.stop();
                                if (morphAnimPrivacy.running) {
                                    if (!islandPrivacySatellite.detaching) {
                                        morphAnimPrivacy.stop();
                                        islandPrivacySatellite.pendingAttach = true;
                                        islandPrivacySatellite.detaching = true;
                                        islandPrivacySatellite.rawProgress = 1.0;
                                    } else {
                                        morphAnimPrivacy.stop();
                                        islandPrivacySatellite.detaching = true;
                                        islandPrivacySatellite.rawProgress = 1.0;
                                    }
                                }
                            } else if (islandContainer.mode === 0 && islandPrivacySatellite.pendingAttach) {
                                privacyAttachDelayTimer.interval = 420;
                                privacyAttachDelayTimer.restart();
                            }
                        }
                    }

                    Behavior on scale {
                        enabled: !islandPrivacySatellite.morphRunning
                        NumberAnimation {
                            id: privacyScaleAnim
                            duration: islandContainer.expanded ? 160 : 380
                            easing.type: islandContainer.expanded ? Easing.OutCubic : Easing.OutBack
                            easing.overshoot: 0.8
                        }
                    }

                    NumberAnimation {
                        id: morphAnimPrivacy
                        target: islandPrivacySatellite
                        property: "rawProgress"
                        onFinished: {
                            if (!islandPrivacySatellite.detaching) {
                                islandPrivacySatellite.detaching = true;
                                islandPrivacySatellite.rawProgress = 0.0;
                                islandPrivacySatellite.pendingAttach = false;
                            }
                        }
                    }

                    // Background glass capsule
                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: Appearance.colors.colLayer0
                        opacity: islandPrivacySatellite.capsuleOpacity
                    }

                    // Contents container
                    Item {
                        anchors.fill: parent
                        opacity: islandPrivacySatellite.contentOpacity

                        // Case 1: DUAL ACTIVE (Camera + Mic) -> Segmented Expressive Dual Capsule
                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 5
                            visible: islandPrivacySatellite.effectiveCamActive && islandPrivacySatellite.effectiveMicActive

                            // Left Chip (Camera)
                            Rectangle {
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: 42
                                implicitHeight: 26
                                radius: height / 2
                                color: ColorUtils.applyAlpha(Appearance.m3colors.m3successContainer, 0.45)

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 3

                                    MaterialSymbol {
                                        Layout.alignment: Qt.AlignVCenter
                                        text: "videocam"
                                        iconSize: 13
                                        fill: 1
                                        color: Appearance.m3colors.m3success
                                    }

                                    Item {
                                        Layout.alignment: Qt.AlignVCenter
                                        width: 9
                                        height: 9

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 5
                                            height: 5
                                            radius: 2.5
                                            color: Appearance.m3colors.m3success
                                        }

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 9
                                            height: 9
                                            radius: 4.5
                                            color: ColorUtils.applyAlpha(Appearance.m3colors.m3success, 0.4)

                                            SequentialAnimation on scale {
                                                loops: Animation.Infinite
                                                running: Privacy.camActive && islandPrivacySatellite.visible
                                                NumberAnimation { from: 0.7; to: 1.4; duration: 1000; easing.type: Easing.InOutSine }
                                                NumberAnimation { from: 1.4; to: 0.7; duration: 1000; easing.type: Easing.InOutSine }
                                            }

                                            SequentialAnimation on opacity {
                                                loops: Animation.Infinite
                                                running: Privacy.camActive && islandPrivacySatellite.visible
                                                NumberAnimation { from: 0.7; to: 0.0; duration: 1000; easing.type: Easing.InOutSine }
                                                NumberAnimation { from: 0.0; to: 0.7; duration: 1000; easing.type: Easing.InOutSine }
                                            }
                                        }
                                    }
                                }
                            }

                            // Right Chip (Microphone)
                            Rectangle {
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: 48
                                implicitHeight: 26
                                radius: height / 2
                                color: Privacy.micMuted
                                    ? ColorUtils.applyAlpha(Appearance.colors.colOnSurface, 0.12)
                                    : ColorUtils.applyAlpha(Appearance.colors.colTertiaryContainer, 0.50)

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 4

                                    MaterialSymbol {
                                        Layout.alignment: Qt.AlignVCenter
                                        text: Privacy.micMuted ? "mic_off" : "mic"
                                        iconSize: 13
                                        fill: 1
                                        color: Privacy.micMuted ? Appearance.colors.colOnSurfaceVariant : Appearance.colors.colTertiary
                                    }

                                    Item {
                                        Layout.alignment: Qt.AlignVCenter
                                        implicitWidth: 16
                                        implicitHeight: 14

                                        Row {
                                            anchors.centerIn: parent
                                            height: parent.height
                                            spacing: 2

                                            Repeater {
                                                model: 4
                                                Rectangle {
                                                    required property int index
                                                    width: 2.4
                                                    radius: width / 2
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    readonly property var weights: [0.68, 1.0, 0.84, 0.58]
                                                    readonly property real rawLevel: {
                                                        const lvls = Privacy.micLevels;
                                                        if (!lvls || lvls.length === 0 || Privacy.micMuted) return 0;
                                                        const idx = Math.min(lvls.length - 1, index === 3 ? 0 : index);
                                                        const v = lvls[idx] || 0;
                                                        return v > 1.0 ? Math.min(1.0, v / 100.0) : Math.max(0.0, v);
                                                    }
                                                    readonly property real curved: Math.pow(rawLevel, 0.72)
                                                    readonly property real minH: Privacy.micMuted ? 2.6 : (index === 1 || index === 2 ? 4.0 : 2.8)
                                                    readonly property real maxH: 13.0 * weights[index]
                                                    height: minH + curved * (maxH - minH)
                                                    color: Privacy.micMuted
                                                        ? ColorUtils.applyAlpha(Appearance.colors.colOnSurfaceVariant, 0.55)
                                                        : Appearance.colors.colTertiary

                                                    Behavior on height {
                                                        NumberAnimation {
                                                            duration: 85
                                                            easing.type: Easing.OutCubic
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Case 2: SINGLE ACTIVE (Camera Only)
                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 5
                            visible: islandPrivacySatellite.effectiveCamActive && !islandPrivacySatellite.effectiveMicActive

                            MaterialSymbol {
                                Layout.alignment: Qt.AlignVCenter
                                text: "videocam"
                                iconSize: 15
                                fill: 1
                                color: Appearance.m3colors.m3success
                            }

                            Item {
                                Layout.alignment: Qt.AlignVCenter
                                width: 10
                                height: 10

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 5
                                    height: 5
                                    radius: 2.5
                                    color: Appearance.m3colors.m3success
                                }

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 10
                                    height: 10
                                    radius: 5
                                    color: ColorUtils.applyAlpha(Appearance.m3colors.m3success, 0.4)

                                    SequentialAnimation on scale {
                                        loops: Animation.Infinite
                                        running: Privacy.camActive && islandPrivacySatellite.visible
                                        NumberAnimation { from: 0.7; to: 1.4; duration: 1000; easing.type: Easing.InOutSine }
                                        NumberAnimation { from: 1.4; to: 0.7; duration: 1000; easing.type: Easing.InOutSine }
                                    }

                                    SequentialAnimation on opacity {
                                        loops: Animation.Infinite
                                        running: Privacy.camActive && islandPrivacySatellite.visible
                                        NumberAnimation { from: 0.7; to: 0.0; duration: 1000; easing.type: Easing.InOutSine }
                                        NumberAnimation { from: 0.0; to: 0.7; duration: 1000; easing.type: Easing.InOutSine }
                                    }
                                }
                            }
                        }

                        // Case 3: SINGLE ACTIVE (Microphone Only)
                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6
                            visible: islandPrivacySatellite.effectiveMicActive && !islandPrivacySatellite.effectiveCamActive

                            MaterialSymbol {
                                Layout.alignment: Qt.AlignVCenter
                                text: Privacy.micMuted ? "mic_off" : "mic"
                                iconSize: 15
                                fill: 1
                                color: Privacy.micMuted ? Appearance.colors.colOnSurfaceVariant : Appearance.colors.colTertiary
                            }

                            Item {
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: 18
                                implicitHeight: 16

                                Row {
                                    anchors.centerIn: parent
                                    height: parent.height
                                    spacing: 2.2

                                    Repeater {
                                        model: 4
                                        Rectangle {
                                            required property int index
                                            width: 2.6
                                            radius: width / 2
                                            anchors.verticalCenter: parent.verticalCenter
                                            readonly property var weights: [0.68, 1.0, 0.84, 0.58]
                                            readonly property real rawLevel: {
                                                const lvls = Privacy.micLevels;
                                                if (!lvls || lvls.length === 0 || Privacy.micMuted) return 0;
                                                const idx = Math.min(lvls.length - 1, index === 3 ? 0 : index);
                                                const v = lvls[idx] || 0;
                                                return v > 1.0 ? Math.min(1.0, v / 100.0) : Math.max(0.0, v);
                                            }
                                            readonly property real curved: Math.pow(rawLevel, 0.72)
                                            readonly property real minH: Privacy.micMuted ? 2.8 : (index === 1 || index === 2 ? 4.5 : 3.2)
                                            readonly property real maxH: 15.0 * weights[index]
                                            height: minH + curved * (maxH - minH)
                                            color: Privacy.micMuted
                                                ? ColorUtils.applyAlpha(Appearance.colors.colOnSurfaceVariant, 0.55)
                                                : Appearance.colors.colTertiary

                                            Behavior on height {
                                                NumberAnimation {
                                                    duration: 85
                                                    easing.type: Easing.OutCubic
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Mouse Area for Privacy Satellite interactions
                    MouseArea {
                        id: privacySatelliteArea
                        anchors.fill: parent
                        enabled: islandPrivacySatellite.satelliteActive && !islandContainer.isAttachingOrDetaching
                        hoverEnabled: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (islandContainer.isAttachingOrDetaching) return;
                            var satOffset = (islandPill.collapsedWidth / 2) + islandPrivacySatellite.currentMargin + (islandPrivacySatellite.width / 2);
                            var satW = islandPrivacySatellite.width;

                            islandPill.openedFromLeftSatellite = true;
                            islandPill.openedFromSatellite = false;
                            expandFromSatelliteAnim.stop();
                            expandFromLeftSatelliteAnim.stop();

                            // Snap pill box to the clicked satellite's exact bounds (preserves width binding)
                            islandPill.satelliteStartWidth = satW;
                            islandPill.snappingToSatellite = true;
                            islandPill.anchors.horizontalCenterOffset = -satOffset;

                            islandContainer.expandedPageKey = "privacy";
                            islandContainer.manualExpanded = true;
                            islandPill.snappingToSatellite = false;

                            expandFromLeftSatelliteAnim.from = -satOffset;
                            expandFromLeftSatelliteAnim.to = 0;
                            expandFromLeftSatelliteAnim.restart();
                        }
                        onEntered: {
                            taskRevealTimer.stop();
                            hoverExitTimer.stop();
                        }
                        onExited: hoverExitTimer.restart()
                    }
                }

                function updateClockStrings() {
                    var now = new Date();
                    islandContainer.currentTime = Qt.formatTime(now, "h:mm AP");
                    islandContainer.currentTimeWithSeconds = Qt.formatTime(now, "h:mm:ss AP");
                    islandContainer.currentDate = Qt.formatDate(now, "ddd, MMM d");
                }

                Timer {
                    interval: 1000
                    running: islandContainer.islandVisible
                    repeat: true
                    onTriggered: islandContainer.updateClockStrings()
                }

                Connections {
                    target: islandContainer
                    function onIslandVisibleChanged() {
                        if (islandContainer.islandVisible) {
                            islandContainer.updateClockStrings();
                        }
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: 500
                    }

                }

            }

            // Input mask uses a dynamic target to hug the content tightly
            mask: Region {
                item: maskTarget
            }

        }

    }

    // Dedicated on-demand Face ID overlay window.
    // Unmaps when idle and re-maps on each scan so Wayland always stacks it
    // above Settings, Spotlight, Polkit, Overview, and fullscreen windows.
    Variants {
        model: {
            const screens = Quickshell.screens;
            const list = Config.options.bar.screenList;
            if (!list || list.length === 0)
                return screens;
            return screens.filter((screen) => list.includes(screen.name));
        }

        PanelWindow {
            id: faceIdOverlayWindow
            required property ShellScreen modelData
            screen: modelData
            visible: dynamicIslandScope.faceIdVisible && !GlobalStates.screenLocked
            color: "transparent"
            WlrLayershell.namespace: "quickshell:faceId"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.exclusiveZone: -1
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: 180
            implicitHeight: 164
            anchors {
                top: true
            }
            mask: Region {}

            readonly property bool shown: dynamicIslandScope.faceIdState !== ""
            readonly property string state: dynamicIslandScope.faceIdState
            readonly property bool isVerified: state === "verified"
            readonly property bool isFailed: state === "failed"
            readonly property bool isLeft: state === "left"
            readonly property bool isRight: state === "right"
            readonly property bool isCenter: state === "center"
            readonly property bool isScanning: state === "scanning" || isCenter || isLeft || isRight
            readonly property color accentColor: isFailed
                ? Appearance.colors.colError
                : (isVerified ? (Appearance.m3colors.m3success || Appearance.colors.colPrimary) : Appearance.colors.colPrimary)
            readonly property color badgeBg: isFailed
                ? Appearance.colors.colErrorContainer
                : (isVerified ? Appearance.colors.colPrimaryContainer : Appearance.colors.colSurfaceContainerHigh)
            readonly property color cardBg: isFailed
                ? ColorUtils.mix(Appearance.colors.colLayer0, Appearance.colors.colError, 0.85)
                : (isVerified
                    ? ColorUtils.mix(Appearance.colors.colLayer0, (Appearance.m3colors.m3success || Appearance.colors.colPrimary), 0.86)
                    : Appearance.colors.colLayer0)

            Connections {
                target: dynamicIslandScope
                function onFaceIdShakePulseChanged() {
                    if (faceIdOverlayWindow.visible) {
                        faceIdShakeAnim.restart();
                    }
                }
            }

            Rectangle {
                id: faceIdCard
                width: 132
                height: 126
                radius: 30
                color: faceIdOverlayWindow.cardBg
                anchors.top: parent.top
                anchors.topMargin: faceIdOverlayWindow.shown ? 12 : -24
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: 0
                opacity: faceIdOverlayWindow.shown ? 1 : 0
                scale: faceIdOverlayWindow.shown ? 1 : 0.82
                transformOrigin: Item.Top

                Behavior on color {
                    ColorAnimation { duration: 180 }
                }
                Behavior on opacity {
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: 240; easing.type: Easing.OutBack }
                }
                Behavior on anchors.topMargin {
                    NumberAnimation { duration: 240; easing.type: Easing.OutBack }
                }

                SequentialAnimation {
                    id: faceIdShakeAnim
                    NumberAnimation { target: faceIdCard; property: "anchors.horizontalCenterOffset"; to: -8; duration: 45; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: faceIdCard; property: "anchors.horizontalCenterOffset"; to: 8; duration: 45; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: faceIdCard; property: "anchors.horizontalCenterOffset"; to: -5; duration: 45; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: faceIdCard; property: "anchors.horizontalCenterOffset"; to: 5; duration: 45; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: faceIdCard; property: "anchors.horizontalCenterOffset"; to: 0; duration: 45; easing.type: Easing.InOutQuad }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 64
                        Layout.preferredHeight: 64

                        Rectangle {
                            anchors.fill: parent
                            radius: 20
                            color: faceIdOverlayWindow.badgeBg
                            Behavior on color {
                                ColorAnimation { duration: 180 }
                            }
                        }

                        MaterialSymbol {
                            id: overlayFaceIcon
                            anchors.centerIn: parent
                            anchors.horizontalCenterOffset: faceIdOverlayWindow.isLeft ? -5 : (faceIdOverlayWindow.isRight ? 5 : 0)
                            Behavior on anchors.horizontalCenterOffset {
                                NumberAnimation { duration: 240; easing.type: Easing.OutBack }
                            }
                            iconSize: faceIdOverlayWindow.isVerified ? 40 : 38
                            fill: faceIdOverlayWindow.isVerified ? 1 : 0
                            text: faceIdOverlayWindow.isVerified
                                ? "check_circle"
                                : (faceIdOverlayWindow.isLeft
                                    ? "arrow_back"
                                    : (faceIdOverlayWindow.isRight ? "arrow_forward" : "face"))
                            color: faceIdOverlayWindow.accentColor

                            property real pulseFactor: 1.0
                            opacity: pulseFactor
                            scale: faceIdOverlayWindow.isVerified ? 1.08 : (faceIdOverlayWindow.isScanning ? (0.94 + 0.08 * pulseFactor) : 1.0)
                            Behavior on scale {
                                NumberAnimation { duration: 220; easing.type: Easing.OutBack }
                            }
                            Behavior on color {
                                ColorAnimation { duration: 180 }
                            }

                            SequentialAnimation on pulseFactor {
                                running: faceIdOverlayWindow.isScanning
                                loops: Animation.Infinite
                                onRunningChanged: {
                                    if (!running) overlayFaceIcon.pulseFactor = 1.0;
                                }
                                NumberAnimation { to: 0.45; duration: 600; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1.0; duration: 600; easing.type: Easing.InOutSine }
                            }
                        }
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.DemiBold
                        color: faceIdOverlayWindow.isFailed ? Appearance.colors.colError : Appearance.colors.colOnSurface
                        text: faceIdOverlayWindow.isVerified
                            ? Translation.tr("Verified")
                            : (faceIdOverlayWindow.isFailed
                                ? Translation.tr("Use password")
                                : (faceIdOverlayWindow.isLeft
                                    ? Translation.tr("Turn left")
                                    : (faceIdOverlayWindow.isRight
                                        ? Translation.tr("Turn right")
                                        : (faceIdOverlayWindow.isCenter ? Translation.tr("Look straight") : Translation.tr("Face ID")))))
                        Behavior on color {
                            ColorAnimation { duration: 180 }
                        }
                    }
                }
            }
        }
    }

}
