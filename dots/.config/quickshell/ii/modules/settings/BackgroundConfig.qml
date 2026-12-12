import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import Quickshell.Hyprland
import Quickshell.Io


ContentPage {
    id: page
    forceWidth: true

    function goTo(term) {
        const t = term.toLowerCase().trim()

        function findTarget(rootItem) {
            for (let i = 0; i < rootItem.children.length; i++) {
                let child = rootItem.children[i]
                if (child.title && child.title.toLowerCase().includes(t)) {
                    return child
                }
            }

            for (let i = 0; i < rootItem.children.length; i++) {
                let found = findTarget(rootItem.children[i])
                if (found) return found
            }
            return null
        }

        let target = findTarget(mainLayout)
        if (target) {
            let pos = target.mapToItem(mainLayout, 0, 0)
            page.contentY = Math.max(0, pos.y - 0)
        }
    }

    function displayPathFor(path) {
        if (!path) return "";
        return /\.(mp4|webm|mkv|avi|mov)$/i.test(path)
            ? Wallpapers.videoThumbnailPath(path)
            : path
    }

    function pickWallpaper(target) {
        GlobalStates.wallpaperSelectorTarget = target;
        GlobalStates.wallpaperSelectorOpen = true;

        if (Config.options.wallpaperSelector.useSystemFileDialog) {
            if (target === "lockWall") {
                Quickshell.execDetached([
                    "bash", "-c",
                    `IMG="$(kdialog --getopenfilename "${Directories.pictures}/Wallpapers" --title 'Choose Lockscreen Wallpaper' 2>/dev/null || zenity --file-selection --title='Choose Lockscreen Wallpaper' 2>/dev/null)"; if [ -n "$IMG" ]; then jq --arg path "$IMG" '.background.lockWall = $path' "$HOME/.config/illogical-impulse/config.json" > "$HOME/.config/illogical-impulse/config.json.tmp" && mv "$HOME/.config/illogical-impulse/config.json.tmp" "$HOME/.config/illogical-impulse/config.json"; fi`
                ]);
            } else {
                Quickshell.execDetached([Directories.wallpaperSwitchScriptPath]);
            }
        } else {
            // Trigger the built-in Quickshell wallpaper selector overlay
            Quickshell.execDetached(["qs", "-c", "ii", "ipc", "call", "wallpaperSelector", "openWithTarget", target]);
        }
    }

    ColumnLayout {
        id: mainLayout 
        Layout.fillWidth: true   
        Layout.fillHeight: true
        spacing: 20
            
        ContentSection {
            icon: "panorama"
            title: Translation.tr("Wallpaper")
            shape: MaterialShape.Shape.Clover4Leaf

            Rectangle {
                Layout.fillWidth: true
                visible: WM.compositor !== "niri"
                implicitHeight: wrapperCol.implicitHeight + 16
                topLeftRadius: Appearance.rounding.verylarge
                topRightRadius: Appearance.rounding.verylarge
                bottomLeftRadius: Appearance.rounding.normal
                bottomRightRadius: Appearance.rounding.normal
                color: Appearance.colors.colLayer1

                ColumnLayout {
                    id: wrapperCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 8

                    Carousel {
                        Layout.fillWidth: true
                        implicitHeight: 280
                        largeItemWidthRatio: 0.5
                        mediumItemWidthRatio: 0.485
                        itemSpacing: 8
                        model: [
                            page.displayPathFor(Config.options.background.wallpaperPath),
                            page.displayPathFor(
                                Config.options.background.lockWall !== ""
                                    ? Config.options.background.lockWall
                                    : Config.options.background.wallpaperPath
                            )
                        ]
                        wheelEnabled: false
                        dragEnabled: false
                        clickAction: (index, modelData) => {
                            page.pickWallpaper(index === 1 ? "lockWall" : "wallpaper");
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 24
                            radius: Appearance.rounding.normal
                            color: "transparent"

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 8
                                MaterialSymbol {
                                    text: "desktop_windows"
                                    iconSize: Appearance.font.pixelSize.larger
                                    color: Appearance.colors.colPrimary
                                    fill: 1
                                }
                                StyledText {
                                    text: Translation.tr("Desktop")
                                    font.pixelSize: Appearance.font.pixelSize.normal
                                    font.weight: Font.Medium
                                    color: Appearance.colors.colOnLayer1
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 24
                            radius: Appearance.rounding.normal
                            color: "transparent"

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 8
                                MaterialSymbol {
                                    text: "lock"
                                    iconSize: Appearance.font.pixelSize.larger
                                    color: Appearance.colors.colPrimary
                                    fill: 1
                                }
                                StyledText {
                                    text: Translation.tr("Lockscreen")
                                    font.pixelSize: Appearance.font.pixelSize.normal
                                    font.weight: Font.Medium
                                    color: Appearance.colors.colOnLayer1
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                visible: WM.compositor === "niri"
                implicitHeight: niriWrapperCol.implicitHeight + 16
                topLeftRadius: Appearance.rounding.verylarge
                topRightRadius: Appearance.rounding.verylarge
                bottomLeftRadius: Appearance.rounding.normal
                bottomRightRadius: Appearance.rounding.normal
                color: Appearance.colors.colLayer1

                ColumnLayout {
                    id: niriWrapperCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 8

                    Carousel {
                        Layout.fillWidth: true
                        implicitHeight: 280
                        largeItemWidthRatio: 1
                        mediumItemWidthRatio: 0
                        itemSpacing: 8
                        model: [page.displayPathFor(Config.options.background.wallpaperPath)]
                        wheelEnabled: false
                        dragEnabled: false
                        clickAction: (index, modelData) => {
                            page.pickWallpaper("wallpaper");
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 24
                        radius: Appearance.rounding.normal
                        color: "transparent"

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 8
                            MaterialSymbol {
                                text: "image"
                                iconSize: Appearance.font.pixelSize.larger
                                color: Appearance.colors.colPrimary
                                fill: 1
                            }
                            StyledText {
                                text: Config.options.background.wallpaperPath.split("/").pop()
                                font.pixelSize: Appearance.font.pixelSize.normal
                                font.weight: Font.Medium
                                color: Appearance.colors.colOnLayer1
                                elide: Text.ElideMiddle
                            }
                        }
                    }
                }
            }

            GroupedList {
                Layout.topMargin: -2

                ConfigSwitch {
                    id: syncWallpaperSwitch
                    buttonIcon: "sync"
                    text: Translation.tr("Use same wallpaper for both")
                    checked: Config.options.background.lockWall === ""
                    onCheckedChanged: {
                        if (checked) {
                            Config.options.background.lockWall = "";
                        } else if (Config.options.background.lockWall === "") {
                            Config.options.background.lockWall = Config.options.background.wallpaperPath;
                        }
                    }
                    StyledToolTip {
                        text: Translation.tr("Synchronize lockscreen with desktop wallpaper, or uncheck to use separate wallpapers")
                    }
                }

                ConfigSwitch {
                    buttonIcon: "folder_open"
                    text: Translation.tr("Use system file picker")
                    checked: Config.options.wallpaperSelector.useSystemFileDialog
                    onCheckedChanged: {
                        Config.options.wallpaperSelector.useSystemFileDialog = checked;
                    }
                    StyledToolTip {
                        text: Translation.tr("Open the native system file dialog instead of the Quickshell wallpaper grid")
                    }
                }

                ConfigSwitch {
                    buttonIcon: "preview"
                    text: Translation.tr("Preview wallpaper")
                    checked: Config.options.background.enableWallpaperPreview
                    onCheckedChanged: {
                        Config.options.background.enableWallpaperPreview = checked;
                    }
                    StyledToolTip {
                        text: Translation.tr("Temporarily show wallpaper preview on desktop when hovering in the wallpaper picker")
                    }
                }

                ConfigSwitch {
                    buttonIcon: "blur_on"
                    text: Translation.tr("Blur wall")
                    checked: Config.options.background.showBlur
                    onCheckedChanged: {
                        Config.options.background.showBlur = checked;
                    }
                    StyledToolTip {
                        text: Translation.tr("Apply a frosted blur effect over the wallpaper")
                    }
                }

                ConfigSelectionArray {
                    text: Translation.tr("Split blur amount")
                    icon: "split_scene"
                    currentValue: Config.options.background.splitRatio
                    options: [
                        { "displayName": "25%",  "icon": "thumbnail_bar",              "value": "25" },
                        { "displayName": "50%",  "icon": "side_navigation",              "value": "50" },
                        { "displayName": "100%", "icon": "fullscreen",    "value": "100" },
                    ]
                    onSelected: newValue => {
                        Config.options.background.splitRatio = newValue
                    }
                }

                ConfigSelectionArray {
                    text: Translation.tr("Split blur side")
                    icon: "align_horizontal_left"
                    currentValue: Config.options.background.splitSide
                    options: [
                        { "displayName": Translation.tr("Left"),  "icon": "align_horizontal_left",  "value": "left" },
                        { "displayName": Translation.tr("Right"), "icon": "align_horizontal_right", "value": "right" },
                    ]
                    onSelected: newValue => {
                        Config.options.background.splitSide = newValue
                    }
                }

                ConfigSpinBox {
                    icon: "timer"
                    text: Translation.tr("Wallpaper change interval (min)")
                    value: Config.options.wallpaperSelector.changeInterval / 60000
                    from: 0
                    to: 1440
                    stepSize: 5
                    onValueChanged: {
                        Config.options.wallpaperSelector.changeInterval = value * 60000;
                    }
                }

                ConfigComboBox {
                    Layout.fillWidth: true
                    buttonIcon: "texture"
                    text: Translation.tr("Transitions")
                    fieldWidth: 50
                    model: [
                        { displayName: Translation.tr("None"), icon: "block", value: "" },
                        { displayName: Translation.tr("Circle"), icon: "circle", value: "circleSelect" },
                        { displayName: Translation.tr("Circle Pit"), icon: "blur_circular", value: "circlePit" },
                        { displayName: Translation.tr("Magic"), icon: "auto_awesome", value: "magic" },
                        { displayName: Translation.tr("Doom"), icon: "whatshot", value: "Doom" },
                        { displayName: Translation.tr("Peel"), icon: "layers", value: "Peel" },
                        { displayName: Translation.tr("Fade"), icon: "gradient", value: "transition" },
                        { displayName: Translation.tr("Pixelate"), icon: "grain", value: "pixelate" },
                        { displayName: Translation.tr("Stripes"), icon: "texture_minus", value: "stripes" },
                        { displayName: Translation.tr("CRT"), icon: "tv", value: "crt" },
                        { displayName: Translation.tr("Dissolve"), icon: "blur_on", value: "dissolve" },
                        { displayName: Translation.tr("Glitch"), icon: "bug_report", value: "glitch" },
                        { displayName: Translation.tr("Ripple"), icon: "water", value: "ripple" },
                        { displayName: Translation.tr("Shatter"), icon: "broken_image", value: "shatter" },
                        { displayName: Translation.tr("Iris Bloom"), icon: "lens", value: "wp_iris_bloom" },
                        { displayName: Translation.tr("Portal"), icon: "cyclone", value: "wp_portal" },
                        { displayName: Translation.tr("Disc"), icon: "radio_button_checked", value: "wp_disc" },
                        { displayName: Translation.tr("Wipe"), icon: "swipe", value: "wp_wipe" },
                        { displayName: Translation.tr("Modern Pixelate"), icon: "grain", value: "wp_pixelate" },
                        { displayName: Translation.tr("Venetian Stripes"), icon: "view_week", value: "wp_stripes" },
                        { displayName: Translation.tr("Cinematic Fade"), icon: "gradient", value: "wp_fade" },
                        { displayName: Translation.tr("Random"), icon: "shuffle", value: "random" },
                    ]
                    currentValue: Config.options.background.wallpaperAnimation
                    onSelected: newValue => {
                        Config.options.background.wallpaperAnimation = newValue;
                    }
                }
            }

            Connections {
                target: Config.options.background
                function onLockWallChanged() {
                    syncWallpaperSwitch.checked = Qt.binding(() => Config.options.background.lockWall === "")
                }
            }

            ContentSubsection {
                title: Translation.tr("Transition animation tweaker")
                Layout.fillWidth: true

                GroupedList {
                    ConfigSlider {
                        Layout.fillWidth: true
                        buttonIcon: "speed"
                        text: Translation.tr("Transition duration")
                        textWidth: 170
                        usePercentTooltip: false
                        tooltipContent: `${Math.round(value)} ms`
                        from: 200
                        to: 5000
                        stepSize: 50
                        value: Config.options.background.transitionDurationMs ?? 1200
                        onValueChanged: {
                            Config.options.background.transitionDurationMs = Math.round(value);
                        }
                    }

                    ConfigComboBox {
                        Layout.fillWidth: true
                        buttonIcon: "timeline"
                        text: Translation.tr("Easing curve")
                        fieldWidth: 150
                        model: [
                            { displayName: Translation.tr("Custom Bézier"), icon: "gesture", value: "customBezier" },
                            { displayName: Translation.tr("Linear"), icon: "linear_scale", value: "linear" },
                            { displayName: Translation.tr("Quadratic"), icon: "timeline", value: "quad" },
                            { displayName: Translation.tr("Cubic"), icon: "timeline", value: "cubic" },
                            { displayName: Translation.tr("Quartic"), icon: "timeline", value: "quart" },
                            { displayName: Translation.tr("Quintic"), icon: "timeline", value: "quint" },
                            { displayName: Translation.tr("Sine"), icon: "waves", value: "sine" },
                            { displayName: Translation.tr("Exponential"), icon: "bolt", value: "expo" },
                            { displayName: Translation.tr("Circular"), icon: "change_history", value: "circ" },
                        ]
                        currentValue: Config.options.background.transitionEasingMode ?? "customBezier"
                        onSelected: newValue => {
                            Config.options.background.transitionEasingMode = newValue;
                        }
                    }
                }

                BezierCurveEditor {
                    id: bezierEditor
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    Layout.bottomMargin: 6
                    chartSize: 280
                    curve: Config.options.background.transitionBezierCurve ?? [0.43, 1.19, 1.0, 0.4, 1.0, 1.0]
                    easingMode: Config.options.background.transitionEasingMode ?? "customBezier"
                    playDurationMs: Config.options.background.transitionDurationMs ?? 1200
                    onControlsEdited: nextCurve => {
                        Config.options.background.transitionBezierCurve = nextCurve;
                    }
                    onEditRequested: {
                        bezierWorkbench.openWithCurve(Config.options.background.transitionBezierCurve ?? [0.43, 1.19, 1.0, 0.4, 1.0, 1.0], Config.options.background.transitionDurationMs ?? 1200);
                    }
                }
            }
        
            ContentSubsection {
                title: Translation.tr("Centered wallpaper")
                Layout.fillWidth: true

                GroupedList {
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "check"
                        text: Translation.tr("Enable")
                        checked: Config.options.background.centeredWallpaper
                        onClicked: {
                            Config.options.background.centeredWallpaper = !Config.options.background.centeredWallpaper;
                            if (Config.options.background.centeredWallpaper) {
                                Config.options.background.widgets.clock.digital.vertical = false;
                                Config.options.background.widgets.clock.pixel.orientation = "horizontal";
                            }
                        }
                    }
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "lock"
                        text: Translation.tr("Show only when locked")
                        checked: Config.options.background.centeredWallpaperOnlyWhenLocked
                        onCheckedChanged: {
                            Config.options.background.centeredWallpaperOnlyWhenLocked = checked;
                        }
                        enabled: Config.options.background.centeredWallpaper && WM.compositor !== "niri"
                    }
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "center_focus_strong"
                        text: Translation.tr("Subject & face tracking")
                        checked: Config.options.background.centeredWallpaperFaceTracking ?? true
                        onCheckedChanged: {
                            Config.options.background.centeredWallpaperFaceTracking = checked;
                        }
                        enabled: Config.options.background.centeredWallpaper
                    }
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "fit_screen"
                        text: Translation.tr("Auto-resize frame to subject")
                        checked: Config.options.background.centeredWallpaperAutoResize ?? true
                        onCheckedChanged: {
                            Config.options.background.centeredWallpaperAutoResize = checked;
                        }
                        enabled: Config.options.background.centeredWallpaper && (Config.options.background.centeredWallpaperFaceTracking ?? true)
                    }
                }

                GroupedList {
                    Layout.topMargin: 0
                    visible: Config.options.background.centeredWallpaper
                    ConfigSelectionShapeArray {
                        currentValue: Config.options.background.centeredWallpaperShape
                        shapeColor: Appearance.colors.colPrimary
                        backgroundColor: Appearance.colors.colPrimaryContainer
                        options: [
                            "Circle", "Square", "Slanted", "Arch", "Arrow", "SemiCircle", "Oval", "Pill",
                            "Triangle", "Diamond", "ClamShell", "Pentagon", "Gem", "Sunny", "VerySunny",
                            "Cookie4Sided", "Cookie6Sided", "Cookie7Sided", "Cookie9Sided", "Cookie12Sided",
                            "Ghostish", "Clover4Leaf", "Clover8Leaf", "Burst", "SoftBurst", "Flower",
                            "Puffy", "PuffyDiamond", "PixelCircle", "Bun", "Heart"
                        ]
                        onSelected: newValue => {
                            Config.options.background.centeredWallpaperShape = newValue
                        }
                    }
                    ColorSelectionArray {
                        visible: Config.options.background.centeredWallpaper
                        icon: "palette"
                        text: Translation.tr("Background Color")
                        currentValue: Config.options.background.centeredWallpaperColor
                        onSelected: newValue => {
                            Config.options.background.centeredWallpaperColor = newValue
                        }
                    }
                    ConfigSlider {
                        visible: Config.options.background.centeredWallpaper
                        text: Translation.tr("Size")
                        value: Config.options.background.centeredWallpaperSize
                        usePercentTooltip: false
                        buttonIcon: "aspect_ratio"
                        from: 400
                        to: 800
                        stopIndicatorValues: [400]
                        onValueChanged: {
                            Config.options.background.centeredWallpaperSize = value;
                        }
                    }
                }
            }
        }

        ContentSection {
            icon: "gallery_thumbnail"
            title: Translation.tr("Slideshow")

            ConfigSwitch {
                buttonIcon: "slideshow"
                text: Translation.tr("Change the wallpaper automatically")
                checked: Config.options.background.slideshow.enable
                onCheckedChanged: {
                    Config.options.background.slideshow.enable = checked;
                }
                StyledToolTip {
                    text: Translation.tr("Rotate through the wallpapers in the slideshow folder automatically")
                }
            }

            ConfigRow {
                uniform: true
                ConfigSwitch {
                    buttonIcon: "shuffle"
                    text: Translation.tr("Shuffle")
                    checked: Config.options.background.slideshow.shuffle
                    onCheckedChanged: {
                        Config.options.background.slideshow.shuffle = checked;
                    }
                    StyledToolTip {
                        text: Translation.tr("Off, wallpapers follow the folder in name order.")
                    }
                }
                ConfigSwitch {
                    buttonIcon: "palette"
                    text: Translation.tr("Recolor the desktop each time")
                    checked: Config.options.background.slideshow.recolor
                    onCheckedChanged: {
                        Config.options.background.slideshow.recolor = checked;
                    }
                    StyledToolTip {
                        text: Translation.tr("Change the UI color for each new wallpaper.")
                    }
                }
            }

            ConfigRow {
                uniform: true
                ConfigSpinBox {
                    icon: "timer"
                    text: Translation.tr("Change every (min)")
                    value: Math.max(WallpaperSlideshow.minimumInterval, Config.options.background.slideshow.intervalMinutes)
                    from: WallpaperSlideshow.minimumInterval
                    to: 720
                    stepSize: 1
                    onValueChanged: {
                        Config.options.background.slideshow.intervalMinutes = value;
                    }
                }
                Item {
                    Layout.fillWidth: true
                    implicitHeight: showNextButton.implicitHeight

                    Process { id: slideshowNextProc }

                    RippleButtonWithIcon {
                        id: showNextButton
                        anchors.right: parent.right
                        anchors.rightMargin: 0
                        anchors.verticalCenter: parent.verticalCenter
                        materialIcon: "skip_next"
                        mainText: Translation.tr("Show next")
                        enabled: Config.options.background.slideshow.enable
                        onClicked: {
                            slideshowNextProc.command = ["qs", "-c", "ii", "ipc", "call", "slideshow", "next"]
                            slideshowNextProc.running = false
                            slideshowNextProc.running = true
                        }
                    }
                }
            }
        }

        ContentSection {
            icon: "video_library"
            shape: MaterialShape.Shape.Cookie9Sided
            title: Translation.tr("Live wallpaper")

            ConfigSwitch {
                buttonIcon: "videocam"
                text: Translation.tr("Enable live wallpaper")
                checked: Config.options.background.liveWallpaper.enable
                onCheckedChanged: {
                    Config.options.background.liveWallpaper.enable = checked;
                }
                StyledToolTip {
                    text: Translation.tr("Play video wallpapers. When off, the video's still frame is shown instead.")
                }
            }

            ConfigSwitch {
                buttonIcon: "battery_charging_full"
                text: Translation.tr("Only when charging")
                enabled: Config.options.background.liveWallpaper.enable
                checked: Config.options.background.liveWallpaper.onlyWhenCharging
                onCheckedChanged: {
                    Config.options.background.liveWallpaper.onlyWhenCharging = checked;
                }
                StyledToolTip {
                    text: Translation.tr("Play the live wallpaper only while the laptop is plugged in. On battery, the still frame is shown instead.")
                }
            }
        }

        ContentSection {
            icon: "sync_alt"
            shape: MaterialShape.Shape.SemiCircle
            title: Translation.tr("Parallax")

            GroupedList {
                ConfigSwitch {
                    buttonIcon: "unfold_more_double"
                    text: Translation.tr("Vertical")
                    checked: Config.options.background.parallax.vertical
                    onCheckedChanged: {
                        Config.options.background.parallax.vertical = checked;
                    }
                }

                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        buttonIcon: "counter_1"
                        text: Translation.tr("Depends on workspace")
                        checked: Config.options.background.parallax.enableWorkspace
                        onCheckedChanged: {
                            Config.options.background.parallax.enableWorkspace = checked;
                        }
                    }
                    ConfigSwitch {
                        buttonIcon: "side_navigation"
                        text: Translation.tr("Depends on sidebars")
                        checked: Config.options.background.parallax.enableSidebar
                        onCheckedChanged: {
                            Config.options.background.parallax.enableSidebar = checked;
                        }
                    }
                }
                ConfigSpinBox {
                    icon: "loupe"
                    text: Translation.tr("Preferred wallpaper zoom (%)")
                    value: Config.options.background.parallax.workspaceZoom * 100
                    from: 10
                    to: 200
                    stepSize: 1
                    onValueChanged: {
                        Config.options.background.parallax.workspaceZoom = value / 100;
                    }
                }
                ConfigSwitch {
                    buttonIcon: "lock"
                    text: Translation.tr("Lock widget positions")
                    checked: Config.options.background.parallax.lockWidgets
                    onCheckedChanged: {
                        Config.options.background.parallax.lockWidgets = checked;
                    }
                    StyledToolTip {
                        text: Translation.tr("Keep desktop widgets fixed in place instead of moving with wallpaper parallax when switching workspaces.")
                    }
                }
            }
        }

        ContentSection {
            id: settingsClock
            icon: "clock_loader_40"
            shape: MaterialShape.Shape.Bun
            title: Translation.tr("Clock")

            function stylePresent(styleName) {
                if (!Config.options.background.widgets.clock.showOnlyWhenLocked && Config.options.background.widgets.clock.style === styleName) {
                    return true;
                }
                if (Config.options.background.widgets.clock.styleLocked === styleName) {
                    return true;
                }
                return false;
            }

            readonly property bool digitalPresent: stylePresent("digital")
            readonly property bool cookiePresent: stylePresent("cookie")

            GroupedList {
                ConfigSwitch {
                    Layout.fillWidth: false
                    buttonIcon: "check"
                    text: Translation.tr("Enable")
                    checked: Config.options.background.widgets.clock.enable
                    onCheckedChanged: {
                        Config.options.background.widgets.clock.enable = checked;
                    }
                }

                ConfigSwitch {
                    buttonIcon: "lock_clock"
                    text: Translation.tr("Show only when locked")
                    enabled: WM.compositor !== "niri"
                    checked: Config.options.background.widgets.clock.showOnlyWhenLocked
                    onCheckedChanged: {
                        Config.options.background.widgets.clock.showOnlyWhenLocked = checked;
                    }
                }
                ConfigSelectionArray {
                    text: Translation.tr("Placement strategy")
                    icon: "move"
                    Layout.fillWidth: false
                    currentValue: Config.options.background.widgets.clock.placementStrategy
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.placementStrategy = newValue;
                    }
                    options: [
                        {
                            displayName: Translation.tr("Draggable"),
                            icon: "drag_pan",
                            value: "free"
                        },
                        {
                            displayName: Translation.tr("Least busy"),
                            icon: "category",
                            value: "leastBusy"
                        },
                        {
                            displayName: Translation.tr("Most busy"),
                            icon: "shapes",
                            value: "mostBusy"
                        },
                    ]
                }
                ConfigSelectionArray {
                    text: Translation.tr("Clock style")
                    icon: "nest_clock_farsight_analog"
                    currentValue: Config.options.background.widgets.clock.style
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.style = newValue;
                    }
                    options: [
                        {
                            displayName: Translation.tr("Digital"),
                            icon: "timer_10",
                            value: "digital"
                        },
                        {
                            displayName: Translation.tr("Cookie"),
                            icon: "cookie",
                            value: "cookie"
                        },
                        {
                            displayName: Translation.tr("Pixel"),
                            icon: "grid_view",
                            value: "pixel"
                        }
                    ]
                }
                ConfigSelectionArray {
                    text: Translation.tr("Clock style (locked)")
                    icon: "shield_watch"
                    currentValue: Config.options.background.widgets.clock.styleLocked
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.styleLocked = newValue;
                    }
                    options: [
                        {
                            displayName: Translation.tr("Digital"),
                            icon: "timer_10",
                            value: "digital"
                        },
                        {
                            displayName: Translation.tr("Cookie"),
                            icon: "cookie",
                            value: "cookie"
                        },
                        {
                            displayName: Translation.tr("Pixel"),
                            icon: "grid_view",
                            value: "pixel"
                        }
                    ]
                }
            }

            ContentSubsection {
                visible: settingsClock.digitalPresent
                title: Translation.tr("Digital clock settings")

                ConfigRow {
                    uniform: true

                    GroupedList {
                        ConfigSwitch {
                            buttonIcon: "vertical_distribute"
                            text: Translation.tr("Vertical")
                            enabled: !Config.options.background.centeredWallpaper
                            checked: !Config.options.background.centeredWallpaper && Config.options.background.widgets.clock.digital.vertical
                            onCheckedChanged: {
                                if (enabled) {
                                    Config.options.background.widgets.clock.digital.vertical = checked;
                                }
                            }
                        }
                        ConfigSwitch {
                            buttonIcon: "date_range"
                            text: Translation.tr("Show date")
                            checked: Config.options.background.widgets.clock.digital.showDate
                            onCheckedChanged: { Config.options.background.widgets.clock.digital.showDate = checked }
                        }
                    }

                    GroupedList {
                        ConfigSwitch {
                            buttonIcon: "animation"
                            text: Translation.tr("Animate time change")
                            checked: Config.options.background.widgets.clock.digital.animateChange
                            onCheckedChanged: { Config.options.background.widgets.clock.digital.animateChange = checked }
                        }
                        ConfigSwitch {
                            buttonIcon: "activity_zone"
                            text: Translation.tr("Use adaptive alignment")
                            checked: Config.options.background.widgets.clock.digital.adaptiveAlignment
                            onCheckedChanged: { Config.options.background.widgets.clock.digital.adaptiveAlignment = checked }
                        }
                    }
                }

                GroupedList {
                    ConfigSwitch {
                        id: autoColorSwitch
                        buttonIcon: "auto_awesome"
                        text: Translation.tr("Automatic colors")
                        checked: Config.options.background.widgets.clock.color === ""
                        onCheckedChanged: {
                            if (checked) {
                                Config.options.background.widgets.clock.color = ""
                            }
                        }
                    }

                    ColorSelectionArray {
                        icon: "palette"
                        text: Translation.tr("Color")
                        currentValue: Config.options.background.widgets.clock.color
                        onSelected: newValue => {
                            Config.options.background.widgets.clock.color = newValue
                            autoColorSwitch.checked = false
                        }
                    }
                }

                MaterialTextArea {
                    Layout.fillWidth: true
                    placeholderText: Translation.tr("Font family")
                    text: Config.options.background.widgets.clock.digital.font.family
                    wrapMode: TextEdit.Wrap

                    Timer {
                        id: debounceTimer
                        interval: 500
                        repeat: false
                        onTriggered: {
                            Config.options.background.widgets.clock.digital.font.family = parent.text
                        }
                    }

                    onTextChanged: {
                        debounceTimer.restart()
                    }
                }
                GroupedList {
                    Layout.topMargin: 10
                    ConfigSlider {
                        text: Translation.tr("Font weight")
                        value: Config.options.background.widgets.clock.digital.font.weight
                        usePercentTooltip: false
                        buttonIcon: "format_bold"
                        from: 1
                        to: 1000
                        stopIndicatorValues: [350]
                        onValueChanged: {
                            Config.options.background.widgets.clock.digital.font.weight = value;
                        }
                    }

                    ConfigSlider {
                        text: Translation.tr("Font size")
                        value: Config.options.background.widgets.clock.digital.font.size
                        usePercentTooltip: false
                        buttonIcon: "format_size"
                        from: 50
                        to: 700
                        stopIndicatorValues: [90]
                        onValueChanged: {
                            Config.options.background.widgets.clock.digital.font.size = value;
                        }
                    }

                    ConfigSlider {
                        text: Translation.tr("Font width")
                        value: Config.options.background.widgets.clock.digital.font.width
                        usePercentTooltip: false
                        buttonIcon: "fit_width"
                        from: 25
                        to: 125
                        stopIndicatorValues: [100]
                        onValueChanged: {
                            Config.options.background.widgets.clock.digital.font.width = value;
                        }
                    }
                    ConfigSlider {
                        text: Translation.tr("Font roundness")
                        value: Config.options.background.widgets.clock.digital.font.roundness
                        usePercentTooltip: false
                        buttonIcon: "line_curve"
                        from: 0
                        to: 100
                        onValueChanged: {
                            Config.options.background.widgets.clock.digital.font.roundness = value;
                        }
                    }
                }
            }

            ContentSubsection {
                visible: settingsClock.cookiePresent
                title: Translation.tr("Cookie clock settings")
                GroupedList {   
                    ConfigSwitch {  
                        buttonIcon: "wand_stars"
                        text: Translation.tr("Auto styling with Gemini")
                        checked: Config.options.background.widgets.clock.cookie.aiStyling
                        onCheckedChanged: {
                            Config.options.background.widgets.clock.cookie.aiStyling = checked;
                        }
                    }

                    ConfigSwitch {
                        buttonIcon: "airwave"
                        text: Translation.tr("Use old sine wave cookie implementation")
                        checked: Config.options.background.widgets.clock.cookie.useSineCookie
                        onCheckedChanged: {
                            Config.options.background.widgets.clock.cookie.useSineCookie = checked;
                        }
                    }

                    ConfigSpinBox {
                        icon: "add_triangle"
                        text: Translation.tr("Sides")
                        value: Config.options.background.widgets.clock.cookie.sides
                        from: 0
                        to: 40
                        stepSize: 1
                        onValueChanged: {
                            Config.options.background.widgets.clock.cookie.sides = value;
                        }
                    }

                    ConfigSwitch {
                        buttonIcon: "autoplay"
                        text: Translation.tr("Constantly rotate")
                        checked: Config.options.background.widgets.clock.cookie.constantlyRotate
                        onCheckedChanged: {
                            Config.options.background.widgets.clock.cookie.constantlyRotate = checked;
                        }
                    }

                    ConfigRow {

                        ConfigSwitch {
                            enabled: Config.options.background.widgets.clock.cookie.dialNumberStyle === "dots" || Config.options.background.widgets.clock.cookie.dialNumberStyle === "full"
                            buttonIcon: "brightness_7"
                            text: Translation.tr("Hour marks")
                            checked: Config.options.background.widgets.clock.cookie.hourMarks
                            onEnabledChanged: {
                                checked = Config.options.background.widgets.clock.cookie.hourMarks;
                            }
                            onCheckedChanged: {
                                Config.options.background.widgets.clock.cookie.hourMarks = checked;
                            }
                        }

                        ConfigSwitch {
                            enabled: Config.options.background.widgets.clock.cookie.dialNumberStyle !== "numbers"
                            buttonIcon: "timer_10"
                            text: Translation.tr("Digits in the middle")
                            checked: Config.options.background.widgets.clock.cookie.timeIndicators
                            onEnabledChanged: {
                                checked = Config.options.background.widgets.clock.cookie.timeIndicators;
                            }
                            onCheckedChanged: {
                                Config.options.background.widgets.clock.cookie.timeIndicators = checked;
                            }
                        }
                    }
                }
            }

            GroupedList {
                Layout.topMargin: 10
                visible: settingsClock.cookiePresent
                ConfigSelectionArray {
                    text: "Dial Style"
                    icon: "graph_6"
                    currentValue: Config.options.background.widgets.clock.cookie.dialNumberStyle
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.cookie.dialNumberStyle = newValue;
                        if (newValue !== "dots" && newValue !== "full") {
                            Config.options.background.widgets.clock.cookie.hourMarks = false;
                        }
                        if (newValue === "numbers") {
                            Config.options.background.widgets.clock.cookie.timeIndicators = false;
                        }
                    }
                    options: [
                        {
                            displayName: "",
                            icon: "block",
                            value: "none"
                        },
                        {
                            displayName: Translation.tr("Dots"),
                            icon: "graph_6",
                            value: "dots"
                        },
                        {
                            displayName: Translation.tr("Full"),
                            icon: "history_toggle_off",
                            value: "full"
                        },
                        {
                            displayName: Translation.tr("Numbers"),
                            icon: "counter_1",
                            value: "numbers"
                        }
                    ]
                }
                ConfigSelectionArray {
                    icon: "highlighter_size_2"
                    text: Translation.tr("Hour hand")
                    currentValue: Config.options.background.widgets.clock.cookie.hourHandStyle
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.cookie.hourHandStyle = newValue;
                    }
                    options: [
                        {
                            displayName: "",
                            icon: "block",
                            value: "hide"
                        },
                        {
                            displayName: Translation.tr("Classic"),
                            icon: "radio",
                            value: "classic"
                        },
                        {
                            displayName: Translation.tr("Hollow"),
                            icon: "circle",
                            value: "hollow"
                        },
                        {
                            displayName: Translation.tr("Fill"),
                            icon: "eraser_size_5",
                            value: "fill"
                        },
                    ]
                }
                ConfigSelectionArray {
                    text: Translation.tr("Minute hand")
                    icon: "eraser_size_1" 
                    currentValue: Config.options.background.widgets.clock.cookie.minuteHandStyle
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.cookie.minuteHandStyle = newValue;
                    }
                    options: [
                        {
                            displayName: "",
                            icon: "block",
                            value: "hide"
                        },
                        {
                            displayName: Translation.tr("Classic"),
                            icon: "radio",
                            value: "classic"
                        },
                        {
                            displayName: Translation.tr("Thin"),
                            icon: "line_end",
                            value: "thin"
                        },
                        {
                            displayName: Translation.tr("Medium"),
                            icon: "eraser_size_2",
                            value: "medium"
                        },
                        {
                            displayName: Translation.tr("Bold"),
                            icon: "eraser_size_4",
                            value: "bold"
                        },
                    ]
                }
                ConfigSelectionArray {
                    text: Translation.tr("Second hand")
                    icon: "pen_size_1"
                    currentValue: Config.options.background.widgets.clock.cookie.secondHandStyle
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.cookie.secondHandStyle = newValue;
                    }
                    options: [
                        {
                            displayName: "",
                            icon: "block",
                            value: "hide"
                        },
                        {
                            displayName: Translation.tr("Classic"),
                            icon: "radio",
                            value: "classic"
                        },
                        {
                            displayName: Translation.tr("Line"),
                            icon: "line_end",
                            value: "line"
                        },
                        {
                            displayName: Translation.tr("Dot"),
                            icon: "adjust",
                            value: "dot"
                        },
                    ]
                }
                ConfigSelectionArray {
                    text: Translation.tr("Date style")
                    icon: "date_range"
                    currentValue: Config.options.background.widgets.clock.cookie.dateStyle
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.cookie.dateStyle = newValue;
                    }
                    options: [
                        {
                            displayName: "",
                            icon: "block",
                            value: "hide"
                        },
                        {
                            displayName: Translation.tr("Bubble"),
                            icon: "bubble_chart",
                            value: "bubble"
                        },
                        {
                            displayName: Translation.tr("Border"),
                            icon: "rotate_right",
                            value: "border"
                        },
                        {
                            displayName: Translation.tr("Rect"),
                            icon: "rectangle",
                            value: "rect"
                        }
                    ]
                }
            }
            
            ContentSubsection {
                visible: Config.options.background.widgets.clock.style === "pixel"
                title: Translation.tr("Pixel Clock Settings")
                GroupedList {
                    visible: Config.options.background.widgets.clock.style === "pixel"
                    ConfigSelectionArray {
                        text: Translation.tr("Pixel clock orientation")
                        visible: Config.options.background.widgets.clock.style === "pixel"
                        enabled: !Config.options.background.centeredWallpaper
                        icon: "screen_rotation"
                        currentValue: Config.options.background.centeredWallpaper ? "horizontal" : Config.options.background.widgets.clock.pixel.orientation
                        onSelected: newValue => {
                            if (enabled) {
                                Config.options.background.widgets.clock.pixel.orientation = newValue;
                            }
                        }
                        options: [
                            {
                                displayName: Translation.tr("Horizontal"),
                                icon: "swap_horiz",
                                value: "horizontal"
                            },
                            {
                                displayName: Translation.tr("Vertical"),
                                icon: "swap_vert",
                                value: "vertical"
                            }
                        ]
                    }
                }
            }

            ContentSubsection {
                title: Translation.tr("Quote")
                GroupedList {
                    ConfigSwitch {
                        buttonIcon: "check"
                        text: Translation.tr("Enable")
                        checked: Config.options.background.widgets.clock.quote.enable
                        onCheckedChanged: {
                            Config.options.background.widgets.clock.quote.enable = checked;
                        }
                    }
                    ConfigSwitch {
                        buttonIcon: "font_download"
                        text: Translation.tr("Follow Clock Font")
                        enabled: Config.options.background.widgets.clock.style !== "pixel"
                        checked: Config.options.background.widgets.clock.quote.followClock
                        onCheckedChanged: {
                            Config.options.background.widgets.clock.quote.followClock = checked;
                        }
                    }
                    ConfigSwitch {
                        buttonIcon: "auto_awesome"
                        text: Translation.tr("AI generated")
                        checked: Config.options.background.widgets.clock.quote.aiGenerated
                        onCheckedChanged: {
                            Config.options.background.widgets.clock.quote.aiGenerated = checked;
                            if (checked)
                                QuoteService.regenerate();
                        }
                    }
                    ConfigTextArea {
                        id: quoteField
                        Layout.fillWidth: true
                        fieldWidth: 300
                        buttonIcon: "format_quote"
                        text: Translation.tr("Quote")
                        placeholderText: Translation.tr("Quote")
                        value: Config.options.background.widgets.clock.quote.text
                        onValueChanged: {
                            quoteDebounceTimer.restart();
                        }

                        Timer {
                            id: quoteDebounceTimer
                            interval: 600
                            repeat: false
                            onTriggered: {
                                Config.options.background.widgets.clock.quote.text = quoteField.value;
                            }
                        }
                    }
                    ConfigTextArea {
                        id: quoteAiTopicField
                        Layout.fillWidth: true
                        fieldWidth: 300
                        buttonIcon: "topic"
                        text: Translation.tr("AI topic")
                        placeholderText: Translation.tr("Optional theme, e.g. rain, stars, focus")
                        visible: Config.options.background.widgets.clock.quote.aiGenerated
                        value: Config.options.background.widgets.clock.quote.aiPrompt
                        onValueChanged: {
                            quoteAiTopicDebounceTimer.restart();
                        }

                        Timer {
                            id: quoteAiTopicDebounceTimer
                            interval: 600
                            repeat: false
                            onTriggered: {
                                Config.options.background.widgets.clock.quote.aiPrompt = quoteAiTopicField.value;
                            }
                        }
                    }
                }
            }
        }

        ContentSection {
            icon: "panorama"
            shape: MaterialShape.Shape.SoftBoom 
            title: Translation.tr("Custom Image")
            GroupedList {
                ConfigSwitch {
                    Layout.fillWidth: true
                    buttonIcon: "check"
                    text: Translation.tr("Enable")
                    checked: Config.options.background.widgets.customImage.enable
                    onCheckedChanged: {
                        Config.options.background.widgets.customImage.enable = checked;
                    }
                }
                ConfigSelectionShapeArray {
                    currentValue: Config.options.background.widgets.customImage.shape
                    shapeColor: Appearance.colors.colPrimary
                    backgroundColor: Appearance.colors.colPrimaryContainer
                    options: [
                        "Circle", "Square", "Slanted", "Arch", "Arrow", "SemiCircle", "Oval", "Pill",
                        "Triangle", "Diamond", "ClamShell", "Pentagon", "Gem", "Sunny", "VerySunny",
                        "Cookie4Sided", "Cookie6Sided", "Cookie7Sided", "Cookie9Sided", "Cookie12Sided",
                        "Ghostish", "Clover4Leaf", "Clover8Leaf", "Burst", "SoftBurst", "Flower",
                        "Puffy", "PuffyDiamond", "PixelCircle", "Bun", "Heart"
                    ]
                    onSelected: newValue => {
                        Config.options.background.widgets.customImage.shape = newValue
                    }
                }
            }
        }

        ContentSection {
            icon: "widgets"
            shape: MaterialShape.Shape.Pill
            title: Translation.tr("Widgets")

            ContentSubsection {
                title: Translation.tr("Show widgets on")
                visible: Hyprland.monitors.values.length > 1
                Layout.bottomMargin: 10

                WidgetsMonitorSelector {
                    configEntry: Config.options.background
                }
            }
            
            GridLayout {
                Layout.fillWidth: true
                columns: 3
                rowSpacing: 8
                columnSpacing: 8
                Repeater {
                    model: [
                        {
                            icon: "weather_mix",
                            name: Translation.tr("Weather"),
                            enabled: Config.options.background.widgets.weather.enable
                        },
                        {
                            icon: "image",
                            name: Translation.tr("Image converter"),
                            enabled: Config.options.background.widgets.images.enable
                        },
                        {
                            icon: "music_note",
                            name: Translation.tr("Media Player"),
                            enabled: Config.options.background.widgets.media.enable
                        },
                        {
                            icon: "memory",
                            name: Translation.tr("Resources"),
                            enabled: Config.options.background.widgets.resources.enable
                        },
                        {
                            icon: "graphic_eq",
                            name: Translation.tr("Visualizer"),
                            enabled: Config.options.background.widgets.visualizer.enable
                        },
                        {
                            icon: "calendar_month",
                            name: Translation.tr("Calendar"),
                            enabled: Config.options.background.widgets.calendar.enable
                        },
                        {
                            icon: "public",
                            name: Translation.tr("World Clock"),
                            enabled: Config.options.background.widgets.worldClock.enable
                        },
                        {
                            icon: "person",
                            name: Translation.tr("User Card"),
                            enabled: Config.options.background.widgets.userCard.enable
                        },
                        {
                            icon: "note_stack_add",
                            name: Translation.tr("Notes"),
                            enabled: Config.options.background.widgets.notes.enable
                        },
                        {
                            icon: "add_task",
                            name: Translation.tr("To-Do"),
                            enabled: Config.options.background.widgets.todo.enable
                        },
                        {
                            icon: "timer",
                            name: Translation.tr("Timers"),
                            enabled: Config.options.background.widgets.timers.enable
                        }
                        
                    ]
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 105
                        radius: Appearance.rounding.normal
                        color: Appearance.colors.colLayer1
                        border.width: 1
                        border.color: Appearance.colors.colLayer0Border
                        ColumnLayout {
                            anchors {
                                top: parent.top
                                left: parent.left
                                right: parent.right
                                margins: 12
                            }
                            spacing: 0
                            RowLayout {
                                Layout.fillWidth: true
                                MaterialSymbol {
                                    text: modelData.icon
                                    iconSize: Appearance.font.pixelSize.normal + 5
                                    color: Appearance.colors.colPrimary
                                    fill: 1
                                }
                                Item { Layout.fillWidth: true }
                                ConfigSwitch {
                                    Layout.fillWidth: false
                                    checked: modelData.enabled
                                    onCheckedChanged: {
                                        if (modelData.icon === "weather_mix")
                                            Config.options.background.widgets.weather.enable = checked
                                        else if (modelData.icon === "image")
                                            Config.options.background.widgets.images.enable = checked
                                        else if (modelData.icon === "music_note")
                                            Config.options.background.widgets.media.enable = checked
                                        else if (modelData.icon === "memory")
                                            Config.options.background.widgets.resources.enable = checked
                                        else if (modelData.icon === "graphic_eq")
                                            Config.options.background.widgets.visualizer.enable = checked
                                        else if (modelData.icon === "calendar_month")
                                            Config.options.background.widgets.calendar.enable = checked
                                        else if (modelData.icon === "public")
                                            Config.options.background.widgets.worldClock.enable = checked
                                        else if (modelData.icon === "person")
                                            Config.options.background.widgets.userCard.enable = checked
                                        else if (modelData.icon === "note_stack_add")
                                            Config.options.background.widgets.notes.enable = checked
                                        else if (modelData.icon === "add_task")
                                            Config.options.background.widgets.todo.enable = checked
                                        else if (modelData.icon === "timer")
                                            Config.options.background.widgets.timers.enable = checked
                                    }
                                }
                            }
                            StyledText {
                                text: modelData.name
                                font.pixelSize: Appearance.font.pixelSize.normal
                                color: Appearance.colors.colOnLayer1
                            }
                            StyledText {
                                text: modelData.enabled ? Translation.tr("Enabled") : Translation.tr("Disabled")
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }
                }
            }
            ContentSubsection {
                visible: Config.options.background.widgets.visualizer.enable
                title: Translation.tr("Desktop visualizer settings")
                tooltip: Translation.tr("Customize the appearance and behavior of the audio visualizer widget")

                GroupedList {
                    ConfigSelectionArray {
                        text: Translation.tr("Visualizer style")
                        icon: "graphic_eq"
                        currentValue: Config.options.background.widgets.visualizer.style ?? "ribbon"
                        options: [
                            {
                                "displayName": Translation.tr("Fluid Ribbon"),
                                "icon": "waves",
                                "value": "ribbon"
                            },
                            {
                                "displayName": Translation.tr("Classic Bars"),
                                "icon": "equalizer",
                                "value": "bars"
                            }
                        ]
                        onSelected: newValue => {
                            Config.options.background.widgets.visualizer.style = newValue;
                        }
                    }

                    ConfigSlider {
                        enabled: (Config.options.background.widgets.visualizer.style ?? "ribbon") === "ribbon"
                        text: Translation.tr("Wave amplitude")
                        buttonIcon: "height"
                        from: 0.5
                        to: 2.0
                        stepSize: 0.1
                        value: Config.options.background.widgets.visualizer.amplitude ?? 1.0
                        onValueChanged: {
                            Config.options.background.widgets.visualizer.amplitude = value;
                        }
                    }

                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "palette"
                        text: Translation.tr("Album art reactive colors")
                        checked: Config.options.background.widgets.visualizer.dynamicAlbumColors ?? true
                        onCheckedChanged: {
                            Config.options.background.widgets.visualizer.dynamicAlbumColors = checked;
                        }
                        StyledToolTip {
                            text: Translation.tr("Glow with colors from the currently playing album artwork")
                        }
                    }
                }
            }

            ContentSubsection {
                title: Translation.tr("Canvas")
                Layout.bottomMargin: 10

                GroupedList {
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "grid_4x4"
                        text: Translation.tr("Show alignment grid while dragging")
                        checked: Config.options.background.showGrid
                        onCheckedChanged: {
                            Config.options.background.showGrid = checked;
                        }
                    }
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "align_horizontal_center"
                        text: Translation.tr("Show snap lines when dropping")
                        checked: Config.options.background.showSnapLines
                        onCheckedChanged: {
                            Config.options.background.showSnapLines = checked;
                        }
                    }
                }
            }
        }
    }

    BezierCurveLayerEditor {
        id: bezierWorkbench
        onCurveEdited: nextCurve => {
            Config.options.background.transitionBezierCurve = nextCurve;
        }
    }
}
