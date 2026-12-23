import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.models.quickToggles
import qs.modules.common.functions
import qs.modules.common.widgets

GroupButton {
    id: root
    
    // Info to be passed to by repeater
    required property int buttonIndex
    required property var buttonData
    required property bool expandedSize
    required property real baseCellWidth
    required property real baseCellHeight
    required property real cellSpacing
    required property int cellSize

    // Signals
    signal openMenu()

    // Declared in specific toggles
    property QuickToggleModel toggleModel
    property string name: toggleModel?.name ?? ""
    property string statusText: (toggleModel?.hasStatusText) ? (toggleModel?.statusText || (toggled ? Translation.tr("On") : Translation.tr("Off"))) : ""
    property string tooltipText: toggleModel?.tooltipText ?? ""
    property string buttonIcon: toggleModel?.icon ?? "close"
    property bool available: toggleModel?.available ?? true
    toggled: toggleModel?.toggled ?? false
    property var mainAction: toggleModel?.mainAction ?? null
    altAction: toggleModel?.hasMenu ? (() => root.openMenu()) : (toggleModel?.altAction ?? null)

    // Edit mode state
    property bool editMode: false
    property int  dragIndex: -1
    property string dragType: ""
    property bool hideWhileDragging: false
    property bool disableAppearAnimation: false
    property real dragAreaOffsetX: 0
    property real dragAreaOffsetY: 0
    property real dragCursorX: 0
    property real dragCursorY: 0
    property real dragPressOffsetX: 0
    property real dragPressOffsetY: 0
    readonly property bool isBeingDragged: dragType !== "" && dragType === buttonData.type
    property real appearOpacity: disableAppearAnimation ? 1 : 0
    property bool _layoutReady: false

    // Sizing shenanigans
    bounce: !editMode
    baseWidth: root.baseCellWidth * cellSize + cellSpacing * (cellSize - 1)
    baseHeight: root.baseCellHeight
    enableImplicitWidthAnimation: !editMode && root.mouseArea.containsMouse
    enableImplicitHeightAnimation: !editMode && root.mouseArea.containsMouse
    Behavior on baseWidth {
        animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
    }
    Behavior on baseHeight {
        animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
    }
    opacity: (hideWhileDragging && isBeingDragged) ? 0 : appearOpacity
    Component.onCompleted: {
        if (!disableAppearAnimation)
            appearOpacity = 1
        Qt.callLater(() => { _layoutReady = true })
    }
    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    scale: isBeingDragged ? 1.06 : 1.0
    Behavior on scale {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    z: isBeingDragged ? 100 : 0
    layer.enabled: isBeingDragged
    layer.smooth: true

    Behavior on x {
        enabled: root.editMode && root._layoutReady && !root.isBeingDragged
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    Behavior on y {
        enabled: root.editMode && root._layoutReady && !root.isBeingDragged
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    enabled: available || editMode
    padding: 6
    horizontalPadding: padding
    verticalPadding: padding

    // Visual feedback when dragging
    colBackground: isBeingDragged ? Appearance.colors.colLayer3 : Appearance.colors.colLayer2

    // Check if the model reports a "connected" state (e.g. Wifi connected to AP)
    // If connected, we fill the whole pill (Solid style). If just enabled (Toggled), we keep split style.
    readonly property bool isConnected: {
        if (toggleModel && toggleModel.connected !== undefined) return toggleModel.connected;
        // Fallback: Check status text for common "disconnected" states
        if (!toggled) return false;
        if (!statusText) return false;
        const s = statusText.toLowerCase();
        return s !== "not connected" && s !== "disconnected";
    }

    colBackgroundToggled: (isConnected || !(altAction && expandedSize)) ? Appearance.colors.colPrimary : Appearance.colors.colLayer2
    colBackgroundToggledHover: (isConnected || !(altAction && expandedSize)) ? Appearance.colors.colPrimaryHover : Appearance.colors.colLayer2Hover
    colBackgroundToggledActive: (isConnected || !(altAction && expandedSize)) ? Appearance.colors.colPrimaryActive : Appearance.colors.colLayer2Active

    buttonRadius: toggled ? Appearance.rounding.large : height / 2
    buttonRadiusPressed: Appearance.rounding.normal
    
    readonly property bool isStartSolid: isConnected
    
    property color colText: (isStartSolid || (toggled && !(altAction && expandedSize) && enabled)) ? Appearance.colors.colOnPrimary : ColorUtils.transparentize(Appearance.colors.colOnLayer2, enabled ? 0 : 0.7)
    property color colIcon: {
        if (!root.expandedSize) return colText;
        if (root.toggled) {
            return root.isStartSolid ? Appearance.colors.colPrimary : Appearance.colors.colOnPrimary;
        }
        return Appearance.colors.colOnLayer0;
    }

    onClicked: {
        if (root.expandedSize && root.altAction) root.altAction();
        else root.mainAction();
    }

    contentItem: RowLayout {
        id: contentItem
        spacing: 4
        anchors {
            centerIn: root.expandedSize ? undefined : parent
            fill: root.expandedSize ? parent : undefined
            leftMargin: root.horizontalPadding
            rightMargin: root.horizontalPadding
        }

        // Icon
        MouseArea {
            id: iconMouseArea
            hoverEnabled: true
            acceptedButtons: (root.expandedSize && root.altAction) ? Qt.LeftButton : Qt.NoButton
            Layout.alignment: Qt.AlignHCenter
            Layout.fillHeight: true
            Layout.topMargin: root.verticalPadding
            Layout.bottomMargin: root.verticalPadding
            implicitHeight: iconBackground.implicitHeight
            implicitWidth: iconBackground.implicitWidth
            cursorShape: Qt.PointingHandCursor

            onClicked: root.mainAction()

            Rectangle {
                id: iconBackground
                anchors.fill: parent
                implicitWidth: height
                radius: root.buttonRadius - root.verticalPadding
                color: {
                    if (!root.expandedSize) return "transparent"
                    if (root.toggled) {
                        return root.isStartSolid ? Appearance.colors.colPrimaryContainer : Appearance.colors.colPrimary
                    }
                    return Appearance.colors.colLayer3
                }

                Behavior on radius {
                    animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
                }
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    fill: 1
                    iconSize: root.expandedSize ? 22 : 24
                    color: root.colIcon
                    text: root.buttonIcon
                }

                // State layer
                Loader {
                    anchors.fill: parent
                    active: (root.expandedSize && root.altAction)
                    sourceComponent: Rectangle {
                        radius: iconBackground.radius
                        color: ColorUtils.transparentize(root.colIcon, iconMouseArea.containsPress ? 0.88 : iconMouseArea.containsMouse ? 0.95 : 1)
                        Behavior on color {
                            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                        }
                    }
                }
            }
        }

        // Text column for expanded size
        Loader {
            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: true
            visible: root.expandedSize
            active: visible
            sourceComponent: Column {
                spacing: -2

                StyledText {
                    anchors {
                        left: parent.left
                        right: parent.right
                    }
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    font.weight: Font.Bold
                    font.bold: true
                    font.variableAxes: ({ "wght": 700, "wdth": 100 })
                    color: root.colText
                    elide: Text.ElideRight
                    text: root.name
                }

                StyledText {
                    visible: root.statusText
                    anchors {
                        left: parent.left
                        right: parent.right
                    }
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.DemiBold
                    font.bold: true
                    font.variableAxes: ({ "wght": 600, "wdth": 100 })
                    color: root.colText
                    elide: Text.ElideRight
                    text: root.statusText
                }
            }
        }
    }

    MouseArea { // Blocking MouseArea for edit interactions
        id: editModeInteraction
        visible: root.editMode
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons

        function cloneToggles() {
            const src = Config.options.sidebar.quickToggles.android.toggles;
            const out = [];
            for (let i = 0; i < src.length; i++) {
                if (src[i]) out.push({ type: src[i].type, size: src[i].size });
            }
            return out;
        }

        function toggleEnabled() {
            const arr = cloneToggles();
            const buttonType = root.buttonData.type;
            const existingIdx = arr.findIndex(toggle => toggle.type === buttonType);
            if (existingIdx === -1) {
                arr.push({ type: buttonType, size: 1 });
            } else {
                arr.splice(existingIdx, 1);
            }
            Config.options.sidebar.quickToggles.android.toggles = arr;
        }

        function toggleSize() {
            const arr = cloneToggles();
            const buttonType = root.buttonData.type;
            const existingIdx = arr.findIndex(toggle => toggle.type === buttonType);
            if (existingIdx === -1) return;
            arr[existingIdx].size = 3 - (arr[existingIdx].size ?? 1); // Alternate between 1 and 2
            Config.options.sidebar.quickToggles.android.toggles = arr;
        }

        function movePositionBy(offset) {
            const arr = cloneToggles();
            const buttonType = root.buttonData.type;
            const existingIdx = arr.findIndex(toggle => toggle.type === buttonType);
            const targetIndex = existingIdx + offset;
            if (existingIdx === -1 || targetIndex < 0 || targetIndex >= arr.length) return;
            const moved = arr.splice(existingIdx, 1)[0];
            arr.splice(targetIndex, 0, moved);
            Config.options.sidebar.quickToggles.android.toggles = arr;
        }

        onReleased: (event) => {
            if (event.button === Qt.LeftButton)
                toggleEnabled();
        }
        onPressed: (event) => {
            if (event.button === Qt.RightButton) toggleSize();
        }
        onPressAndHold: (event) => { // Also toggle size
            toggleSize();
        }
        onWheel: (event) => {
            const index = root.buttonIndex;
            const toggleList = Config.options.sidebar.quickToggles.android.toggles;
            const buttonType = root.buttonData.type;
            if (event.angleDelta.y < 0) { // Move to right
                movePositionBy(1);
            } else if (event.angleDelta.y > 0) { // Move to left
                movePositionBy(-1);
            }
            event.accepted = true;
        }
    }

    StyledToolTip {
        extraVisibleCondition: root.tooltipText !== ""
        text: root.tooltipText
    }
}
