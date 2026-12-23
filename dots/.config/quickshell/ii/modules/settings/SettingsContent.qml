import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions as CF

Item {
    id: root
    signal closeRequested()

    property real contentPadding: 16
    property var sections: [
        {
            title: Translation.tr("Core system"),
            subpages: [
                { name: Translation.tr("Quick settings"), icon: "instant_mix", component: "QuickConfig.qml" },
                { name: Translation.tr("General configuration"), icon: "browse", component: "GeneralConfig.qml" },
                { name: Translation.tr("Face ID"), icon: "face", component: "FaceIdConfig.qml" },
                { name: Translation.tr("Advanced settings"), icon: "construction", component: "AdvancedConfig.qml" }
            ]
        },
        {
            title: Translation.tr("Connectivity"),
            subpages: [
                { name: Translation.tr("Wi-Fi"), icon: "wifi", component: "WifiConfig.qml" },
                { name: Translation.tr("Bluetooth"), icon: "bluetooth", component: "BluetoothConfig.qml" }
            ]
        },
        {
            title: Translation.tr("Interface & style"),
            subpages: [
                { name: Translation.tr("Desktop bar"), icon: "toast", iconRotation: 180, component: "BarConfig.qml" },
                { name: Translation.tr("Wallpapers"), icon: "texture", component: "BackgroundConfig.qml" },
                { name: Translation.tr("Visual theme"), icon: "bottom_app_bar", component: "InterfaceConfig.qml" },
                { name: Translation.tr("Animations"), icon: "animation", component: "AnimationConfig.qml" }
            ]
        },
        {
            title: Translation.tr("System management"),
            subpages: [
                { name: Translation.tr("Manage apps"), icon: "apps", component: "ManageAppsConfig.qml" },
                { name: Translation.tr("Background services"), icon: "settings", component: "ServicesConfig.qml" },
                { name: Translation.tr("About shell"), icon: "info", component: "About.qml" }
            ]
        }
    ]

    property string currentComponent: "QuickConfig.qml"
    property var pendingScrollTarget: null
    property Item currentHighlight: null

    Component {
        id: searchHighlightComponent
        Rectangle {
            id: hlRect
            z: 999
            radius: Appearance.rounding.small
            color: Appearance.m3colors.m3primary
            opacity: 0
            enabled: false

            SequentialAnimation {
                running: true
                NumberAnimation {
                    target: hlRect
                    property: "opacity"
                    from: 0
                    to: 0.24
                    duration: 180
                    easing.type: Easing.OutCubic
                }
                PauseAnimation { duration: 1200 }
                NumberAnimation {
                    target: hlRect
                    property: "opacity"
                    to: 0
                    duration: 600
                    easing.type: Easing.InOutCubic
                }
                ScriptAction {
                    script: {
                        if (root.currentHighlight === hlRect) root.currentHighlight = null;
                        hlRect.destroy();
                    }
                }
            }
        }
    }

    function findMatchingItem(node, query) {
        if (!node || !query) return null;
        const q = query.toLowerCase();
        if (typeof node.title === "string" && node.title.toLowerCase() === q) return node;
        if (typeof node.text === "string" && node.text.toLowerCase() === q) return node;
        const kids = node.children;
        if (kids) {
            for (let i = 0; i < kids.length; i++) {
                const found = findMatchingItem(kids[i], query);
                if (found) return found;
            }
        }
        return null;
    }

    function scrollToPendingTarget() {
        if (!pendingScrollTarget || !pageLoader.item || !pageLoader.item.contentItem) return;
        const flick = pageLoader.item;
        let hit = null;
        if (pendingScrollTarget.label) {
            hit = findMatchingItem(flick.contentItem, pendingScrollTarget.label);
        }
        if (!hit && pendingScrollTarget.section) {
            hit = findMatchingItem(flick.contentItem, pendingScrollTarget.section);
        }
        pendingScrollTarget = null;
        if (!hit) return;
        const pos = hit.mapToItem(flick.contentItem, 0, 0);
        const maxY = Math.max(0, flick.contentHeight - flick.height);
        const targetY = pos.y - Math.max(60, (flick.height - hit.height) * 0.35);
        flick.contentY = Math.max(0, Math.min(maxY, targetY));

        if (root.currentHighlight) {
            root.currentHighlight.destroy();
            root.currentHighlight = null;
        }
        root.currentHighlight = searchHighlightComponent.createObject(flick.contentItem, {
            x: pos.x - 8,
            y: pos.y - 4,
            width: hit.width + 16,
            height: hit.height + 8
        });
    }

    Timer {
        id: scrollTargetTimer
        interval: 120
        repeat: false
        onTriggered: root.scrollToPendingTarget()
    }

    property var flatPages: {
        let arr = [];
        for (let i = 0; i < sections.length; i++) {
            for (let j = 0; j < sections[i].subpages.length; j++) {
                arr.push(sections[i].subpages[j].component);
            }
        }
        return arr;
    }
    property int flatIndex: flatPages.indexOf(currentComponent)

    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme()
        Config.readWriteDelay = 0
        if (GlobalStates.pendingSettingsPage.length > 0)
            root.currentComponent = GlobalStates.pendingSettingsPage;
    }

    // The right sidebar and other surfaces ask for a page by setting this.
    Connections {
        target: GlobalStates
        function onPendingSettingsPageChanged() {
            if (GlobalStates.pendingSettingsPage.length > 0)
                root.currentComponent = GlobalStates.pendingSettingsPage;
        }
    }

    ColumnLayout {
        anchors {
            fill: parent
            margins: contentPadding
        }
        spacing: 12

        Keys.onPressed: (event) => {
            if (event.modifiers === Qt.ControlModifier) {
                let len = root.flatPages.length;
                if (event.key === Qt.Key_F || event.key === Qt.Key_K) {
                    settingsSearchBar.focusSearch();
                    event.accepted = true;
                }
                else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_Tab) {
                    root.currentComponent = root.flatPages[(root.flatIndex + 1) % len];
                    event.accepted = true;
                }
                else if (event.key === Qt.Key_PageUp || event.key === Qt.Key_Backtab) {
                    root.currentComponent = root.flatPages[(root.flatIndex - 1 + len) % len];
                    event.accepted = true;
                }
            }
        }

        Item {
            visible: (Config.options && Config.options.windows) ? Config.options.windows.showTitlebar : true
            Layout.fillWidth: true
            Layout.fillHeight: false
            implicitHeight: 38

            StyledText {
                id: titleText
                anchors {
                    left: (Config.options && Config.options.windows && Config.options.windows.centerTitle) ? undefined : parent.left
                    horizontalCenter: (Config.options && Config.options.windows && Config.options.windows.centerTitle) ? parent.horizontalCenter : undefined
                    verticalCenter: parent.verticalCenter
                }
                color: Appearance.colors.colOnLayer0
                text: Translation.tr("Settings")
                font {
                    family: Appearance.font.family.title
                    pixelSize: Appearance.font.pixelSize.large
                    weight: Font.Bold
                }
            }
            RowLayout {
                id: windowControlsRow
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                spacing: 10

                SettingsSearchBar {
                    id: settingsSearchBar
                    sections: root.sections
                    implicitWidth: Math.min(380, Math.max(240, root.width * 0.34))
                    onNavigateTo: (component, targetLabel, targetSection) => {
                        root.pendingScrollTarget = (targetLabel || targetSection)
                            ? { label: targetLabel, section: targetSection }
                            : null;
                        if (root.currentComponent === component) {
                            scrollTargetTimer.restart();
                        } else {
                            root.currentComponent = component;
                        }
                    }
                }

                RippleButton {
                    buttonRadius: Appearance.rounding.full
                    implicitWidth: 28
                    implicitHeight: 28
                    colBackgroundHover: Appearance.colors.colLayer1Hover
                    onClicked: root.closeRequested()
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        text: "close"
                        iconSize: 16
                        fill: 1
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledToolTip {
                        text: (typeof Translation !== "undefined" && Translation.tr) ? Translation.tr("Close (Esc)") : "Close (Esc)"
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 16

            Item {
                id: navRailWrapper
                Layout.fillHeight: true
                implicitWidth: navRail.expanded ? 240 : 64

                Behavior on implicitWidth {
                    NumberAnimation {
                        duration: 250
                        easing.type: Easing.OutQuint
                    }
                }

                NavigationRail {
                    id: navRail
                    anchors.fill: parent
                    spacing: 16
                    expanded: root.width > 950

                    NavigationRailExpandButton {
                        focus: root.visible
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                    }

                    FloatingActionButton {
                        id: fab
                        property bool justCopied: false
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        baseSize: navRail.expanded ? 56 : 44
                        iconText: justCopied ? "check" : "edit"
                        buttonText: navRail.expanded ? (justCopied ? Translation.tr("Copied path") : Translation.tr("Source config")) : ""
                        expanded: navRail.expanded
                        downAction: () => {
                            Qt.openUrlExternally(`${Directories.config}/illogical-impulse/config.json`);
                        }
                        altAction: () => {
                            Quickshell.clipboardText = CF.FileUtils.trimFileProtocol(`${Directories.config}/illogical-impulse/config.json`);
                            fab.justCopied = true;
                            revertTextTimer.restart()
                        }

                        Timer {
                            id: revertTextTimer
                            interval: 1500
                            onTriggered: { fab.justCopied = false; }
                        }

                        StyledToolTip {
                            x: fab.width + 12
                            y: (fab.height - height) / 2
                            text: Translation.tr("Open raw JSON config")
                        }
                    }

                    ScrollView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        contentWidth: availableWidth
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                        ScrollBar.vertical.policy: ScrollBar.AsNeeded

                        ColumnLayout {
                            id: sidebarItemsContainer
                            width: parent.width
                            spacing: 20

                            Repeater {
                                model: root.sections
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    StyledText {
                                        text: modelData.title.toUpperCase()
                                        color: Appearance.colors.colOnLayer0
                                        opacity: navRail.expanded ? 0.5 : 0.0
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 14
                                        Layout.bottomMargin: navRail.expanded ? 4 : 0
                                        Layout.preferredHeight: navRail.expanded ? implicitHeight : 0

                                        font {
                                            pixelSize: 10
                                            weight: Font.Black
                                            letterSpacing: 1.2
                                        }

                                        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                        Behavior on Layout.preferredHeight { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                        Behavior on Layout.bottomMargin { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                    }

                                    Repeater {
                                        model: modelData.subpages
                                        Item {
                                            id: sideBtn
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 44

                                            property bool isSelected: root.currentComponent === modelData.component

                                            Rectangle {
                                                id: buttonBg
                                                anchors.left: parent.left
                                                anchors.leftMargin: 10
                                                width: navRail.expanded ? parent.width - 20 : 44
                                                height: parent.height
                                                radius: navRail.expanded ? 12 : 22
                                                color: sideBtn.isSelected ? Appearance.m3colors.m3secondaryContainer : "transparent"

                                                Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutQuint } }
                                                Behavior on radius { NumberAnimation { duration: 250; easing.type: Easing.OutQuint } }
                                                Behavior on color { ColorAnimation { duration: 180 } }

                                                transform: Scale {
                                                    id: squishScale
                                                    origin.x: buttonBg.width / 2
                                                    origin.y: buttonBg.height / 2
                                                    yScale: 1.0
                                                    xScale: 1.0
                                                }

                                                Connections {
                                                    target: sideBtn
                                                    function onIsSelectedChanged() {
                                                        if (sideBtn.isSelected) {
                                                            selectAnim.restart();
                                                        }
                                                    }
                                                }

                                                SequentialAnimation {
                                                    id: selectAnim
                                                    ParallelAnimation {
                                                        NumberAnimation { target: squishScale; property: "yScale"; to: 0.75; duration: 90; easing.type: Easing.OutQuad }
                                                        NumberAnimation { target: squishScale; property: "xScale"; to: 1.08; duration: 90; easing.type: Easing.OutQuad }
                                                    }
                                                    ParallelAnimation {
                                                        NumberAnimation { target: squishScale; property: "yScale"; to: 1.0; duration: 240; easing.type: Easing.OutBack }
                                                        NumberAnimation { target: squishScale; property: "xScale"; to: 1.0; duration: 240; easing.type: Easing.OutBack }
                                                    }
                                                }

                                                RippleButton {
                                                    anchors.fill: parent
                                                    buttonRadius: parent.radius
                                                    onClicked: root.currentComponent = modelData.component

                                                    StyledToolTip {
                                                        visible: !navRail.expanded
                                                        x: parent.width + 12
                                                        y: (parent.height - height) / 2
                                                        text: modelData.name
                                                    }

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        spacing: 0

                                                        Item {
                                                            Layout.preferredWidth: 44
                                                            Layout.fillHeight: true

                                                            MaterialSymbol {
                                                                anchors.centerIn: parent
                                                                text: modelData.icon
                                                                iconSize: 22
                                                                fill: sideBtn.isSelected ? 1 : 0
                                                                scale: sideBtn.isSelected ? 1.0 : 0.94
                                                                rotation: modelData.iconRotation || 0
                                                                color: sideBtn.isSelected ? Appearance.m3colors.m3onSecondaryContainer : Appearance.colors.colOnLayer0

                                                                Behavior on color { ColorAnimation { duration: 180 } }
                                                                Behavior on scale {
                                                                    NumberAnimation {
                                                                        duration: 250
                                                                        easing.type: Easing.OutBack
                                                                    }
                                                                }
                                                            }
                                                        }

                                                        Item {
                                                            Layout.fillWidth: true
                                                            Layout.fillHeight: true
                                                            clip: true
                                                            visible: navRail.expanded

                                                            StyledText {
                                                                text: modelData.name
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                anchors.left: parent.left
                                                                anchors.right: parent.right
                                                                anchors.rightMargin: 16
                                                                color: sideBtn.isSelected ? Appearance.m3colors.m3onSecondaryContainer : Appearance.colors.colOnLayer0
                                                                font.weight: sideBtn.isSelected ? Font.Bold : Font.Normal
                                                                font.pixelSize: 13
                                                                wrapMode: Text.NoWrap
                                                                elide: Text.ElideRight

                                                                opacity: navRail.expanded ? 1.0 : 0.0
                                                                Behavior on opacity { NumberAnimation { duration: 200 } }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: Appearance.colors.colLayer1
                radius: Appearance.rounding.windowRounding

                Item {
                    id: containerWrapper
                    anchors.fill: parent
                    anchors.margins: 16

                    Loader {
                        id: pageLoader
                        anchors.fill: parent
                        opacity: 1.0
                        scale: 1.0
                        active: Config.ready

                        transform: Translate {
                            id: loaderTranslate
                            y: 0
                        }

                        onLoaded: {
                            if (root.pendingScrollTarget) {
                                scrollTargetTimer.restart();
                            }
                        }

                        onStatusChanged: {
                            if (status === Loader.Error) {
                                console.error("[Settings PageLoader Error]:", source, sourceComponent ? sourceComponent.errorString() : "");
                            } else if (status === Loader.Ready) {
                                console.log("[Settings PageLoader Ready]:", source);
                                if (root.pendingScrollTarget) {
                                    scrollTargetTimer.restart();
                                }
                            }
                        }

                        Component.onCompleted: {
                            source = root.currentComponent
                        }

                        Connections {
                            target: root
                            function onCurrentComponentChanged() {
                                switchAnim.complete();
                                switchAnim.start();
                            }
                        }

                        SequentialAnimation {
                            id: switchAnim

                            ParallelAnimation {
                                NumberAnimation {
                                    target: pageLoader
                                    property: "opacity"
                                    to: 0
                                    duration: 100
                                    easing.type: Easing.OutCubic
                                }
                                NumberAnimation {
                                    target: pageLoader
                                    property: "scale"
                                    to: 0.96
                                    duration: 100
                                    easing.type: Easing.OutCubic
                                }
                                NumberAnimation {
                                    target: loaderTranslate
                                    property: "y"
                                    to: 10
                                    duration: 100
                                    easing.type: Easing.OutCubic
                                }
                            }

                            PropertyAction {
                                target: pageLoader
                                property: "source"
                                value: root.currentComponent
                            }

                            ParallelAnimation {
                                NumberAnimation {
                                    target: pageLoader
                                    property: "opacity"
                                    to: 1
                                    duration: 300
                                    easing.type: Easing.OutCubic
                                }
                                NumberAnimation {
                                    target: pageLoader
                                    property: "scale"
                                    to: 1.0
                                    duration: 300
                                    easing.type: Easing.OutBack
                                }
                                NumberAnimation {
                                    target: loaderTranslate
                                    property: "y"
                                    from: -10
                                    to: 0
                                    duration: 300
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
