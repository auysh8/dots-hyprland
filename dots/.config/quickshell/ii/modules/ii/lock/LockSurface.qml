import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell.Services.UPower
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.panels.lock
import qs.modules.ii.bar as Bar
import Quickshell
import Quickshell.Services.SystemTray

MouseArea {
    id: root
    required property LockContext context
    property bool active: false
    property bool showInputField: active || context.currentText.length > 0
    readonly property bool requirePasswordToPower: Config.options.lock.security.requirePasswordToPower
    readonly property bool hasUnlockError: GlobalStates.screenUnlockFailed || root.context.fingerScanFailed || root.context.faceScanFailed || root.context.faceScanError
    readonly property string lockedPillText: {
        if (root.context.faceVerified) return Translation.tr("Press Enter to unlock");
        if (GlobalStates.screenUnlockFailed) return Translation.tr("Try again");
        if (root.context.faceScanError) return Translation.tr("Camera unavailable");
        if (root.context.faceScanFailed) {
            if (root.context.faceStatusKind === "timeout") return Translation.tr("Face scan timed out");
            if (root.context.faceStatusKind === "dark") return Translation.tr("Too dark to scan");
            return Translation.tr("Face not recognized");
        }
        if (root.context.fingerScanFailed) return Translation.tr("Try again");
        if (root.context.faceActive && root.context.currentText.length === 0) return Translation.tr("Scanning face...");
        return Translation.tr("Locked");
    }
    readonly property string lockedPillIcon: {
        if (root.context.faceVerified) return "lock_open";
        if (root.context.faceScanError) return "videocam_off";
        if (root.hasUnlockError) return "error";
        if (root.context.faceActive && root.context.currentText.length === 0) return "face";
        return "lock";
    }

    // Force focus on entry
    function forceFieldFocus() {
        passwordBox.forceActiveFocus();
    }
    Connections {
        target: context
        function onShouldReFocus() {
            forceFieldFocus();
        }
    }
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton
    onPressed: mouse => {
        forceFieldFocus();
    }
    onPositionChanged: mouse => {
        forceFieldFocus();
    }

    // Toolbar appearing animation
    property real toolbarScale: 0.9
    property real toolbarOpacity: 0
    Behavior on toolbarScale {
        NumberAnimation {
            duration: Appearance.animation.elementMove.duration
            easing.type: Appearance.animation.elementMove.type
            easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
        }
    }
    Behavior on toolbarOpacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    // Init
    Component.onCompleted: {
        forceFieldFocus();
        toolbarScale = 1;
        toolbarOpacity = 1;
    }

    // Key presses
    property bool ctrlHeld: false
    Keys.onPressed: event => {
        root.context.resetClearTimer();
        if (event.key === Qt.Key_Control) {
            root.ctrlHeld = true;
        }
        if (event.key === Qt.Key_Escape) { // Esc to clear
            root.context.currentText = "";
        } 
        forceFieldFocus();
    }
    Keys.onReleased: event => {
        if (event.key === Qt.Key_Control) {
            root.ctrlHeld = false;
        }
        forceFieldFocus();
    }

    // RippleButton {
    //     anchors {
    //         top: parent.top
    //         left: parent.left
    //         leftMargin: 10
    //         topMargin: 10
    //     }
    //     implicitHeight: 40
    //     colBackground: Appearance.colors.colLayer2
    //     onClicked: {
    //         context.unlocked(LockContext.ActionEnum.Unlock);
    //         GlobalStates.screenLocked = false;
    //     }
    //     contentItem: StyledText {
    //         text: "[[ DEBUG BYPASS ]]"
    //     }
    // }

    // Locked status pill
    Item {
        id: lockedPill
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: mainIsland.top
            bottomMargin: 16
        }
        visible: Config.options.lock.showLockedText
        scale: root.toolbarScale
        opacity: (root.toolbarOpacity && visible) ? 1 : 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        Behavior on scale {
            NumberAnimation {
                duration: Appearance.animation.elementMove.duration
                easing.type: Appearance.animation.elementMove.type
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }

        implicitWidth: pillBg.implicitWidth
        implicitHeight: pillBg.implicitHeight

        // Shake animation when unlock attempt fails (wrong password or fingerprint mismatch)
        SequentialAnimation {
            id: pillShakeAnim
            NumberAnimation { target: lockedPill; property: "anchors.horizontalCenterOffset"; to: -10; duration: 40; easing.type: Easing.Linear }
            NumberAnimation { target: lockedPill; property: "anchors.horizontalCenterOffset"; to: 10; duration: 40; easing.type: Easing.Linear }
            NumberAnimation { target: lockedPill; property: "anchors.horizontalCenterOffset"; to: -6; duration: 40; easing.type: Easing.Linear }
            NumberAnimation { target: lockedPill; property: "anchors.horizontalCenterOffset"; to: 6; duration: 40; easing.type: Easing.Linear }
            NumberAnimation { target: lockedPill; property: "anchors.horizontalCenterOffset"; to: -3; duration: 30; easing.type: Easing.Linear }
            NumberAnimation { target: lockedPill; property: "anchors.horizontalCenterOffset"; to: 0; duration: 30; easing.type: Easing.Linear }
        }

        Connections {
            target: root
            function onHasUnlockErrorChanged() {
                if (root.hasUnlockError) {
                    pillShakeAnim.restart();
                }
            }
        }

        StyledRectangularShadow {
            target: pillBg
            anchors.fill: undefined
        }

        Rectangle {
            id: pillBg
            anchors.centerIn: parent
            implicitHeight: 36
            implicitWidth: pillRow.implicitWidth + 14 * 2
            radius: height / 2
            color: Appearance.m3colors.m3surfaceContainer

            Behavior on implicitWidth {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }

            Row {
                id: pillRow
                anchors.centerIn: parent
                spacing: 6

                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: Appearance.font.pixelSize.larger
                    text: root.lockedPillIcon
                    color: root.hasUnlockError ? Appearance.colors.colError : Appearance.colors.colPrimary

                    Behavior on color {
                        ColorAnimation {
                            duration: Appearance.animationCurves.expressiveEffectsDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.animationCurves.expressiveEffects
                        }
                    }
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.lockedPillText
                    color: root.hasUnlockError ? Appearance.colors.colError : (root.context.faceVerified ? Appearance.colors.colPrimary : Appearance.colors.colOnSurfaceVariant)
                    font {
                        pixelSize: Appearance.font.pixelSize.normal
                        weight: Font.Medium
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: Appearance.animationCurves.expressiveEffectsDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.animationCurves.expressiveEffects
                        }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                enabled: root.context.faceVerified || root.context.faceScanFailed || root.context.faceScanError
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: {
                    if (root.context.faceVerified) {
                        root.context.tryUnlock(root.ctrlHeld);
                    } else {
                        root.context.retryFaceUnlock();
                    }
                }
            }
        }
    }

    // Main toolbar: password box
    Toolbar {
        id: mainIsland
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: 20
        }
        Behavior on anchors.bottomMargin {
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }

        scale: root.toolbarScale
        opacity: root.toolbarOpacity

        // Biometric (fingerprint / face) / keyboard icon — crossfades to indicate state
        Loader {
            id: fingerprintLoader
            Layout.leftMargin: 10
            Layout.rightMargin: 6
            Layout.alignment: Qt.AlignVCenter
            active: root.context.fingerprintsConfigured || root.context.faceConfigured
            visible: active

            sourceComponent: Item {
                id: biometricItem
                implicitWidth: Appearance.font.pixelSize.hugeass
                implicitHeight: Appearance.font.pixelSize.hugeass

                // true = user is typing, biometrics are paused
                readonly property bool isTyping: root.context.currentText.length > 0
                readonly property bool faceOnly: !root.context.fingerprintsConfigured && root.context.faceConfigured

                // Biometric icon — visible when idle
                MaterialSymbol {
                    id: biometricIcon
                    anchors.centerIn: parent
                    fill: 1
                    text: {
                        if (biometricItem.faceOnly) {
                            if (root.context.faceVerified) return "check_circle";
                            if (root.context.faceScanError) return "videocam_off";
                            return "face";
                        }
                        return "fingerprint";
                    }
                    iconSize: Appearance.font.pixelSize.hugeass
                    color: {
                        if (root.context.faceVerified) return Appearance.colors.colPrimary;
                        if (root.context.faceScanError || root.context.faceScanFailed || root.context.fingerScanFailed) return Appearance.colors.colError;
                        return Appearance.colors.colOnSurfaceVariant;
                    }
                    property real pulseFactor: 1.0
                    opacity: (biometricItem.isTyping ? 0 : 1) * pulseFactor
                    Behavior on opacity {
                        NumberAnimation {
                            duration: Appearance.animation.elementMoveFast.duration
                            easing.type: Appearance.animation.elementMoveFast.type
                        }
                    }

                    SequentialAnimation on pulseFactor {
                        running: !biometricItem.isTyping && root.context.faceActive && biometricItem.faceOnly && !root.context.faceVerified
                        loops: Animation.Infinite
                        onRunningChanged: {
                            if (!running) biometricIcon.pulseFactor = 1.0;
                        }
                        NumberAnimation { to: 0.45; duration: 700; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1.0; duration: 700; easing.type: Easing.InOutSine }
                    }
                }

                // Keyboard icon — visible when typing
                MaterialSymbol {
                    anchors.centerIn: parent
                    fill: 1
                    text: "keyboard"
                    iconSize: Appearance.font.pixelSize.hugeass
                    color: Appearance.colors.colOnSurfaceVariant
                    opacity: biometricItem.isTyping ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation {
                            duration: Appearance.animation.elementMoveFast.duration
                            easing.type: Appearance.animation.elementMoveFast.type
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: biometricItem.faceOnly && !biometricItem.isTyping
                    cursorShape: (root.context.faceVerified || root.context.faceScanFailed || root.context.faceScanError || !root.context.faceActive) ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (root.context.faceVerified) {
                            root.context.tryUnlock(root.ctrlHeld);
                        } else if (!root.context.faceActive) {
                            root.context.retryFaceUnlock();
                        }
                    }
                }

                StyledToolTip {
                    extraVisibleCondition: biometricItem.faceOnly && !biometricItem.isTyping
                    text: {
                        if (root.context.faceVerified) return Translation.tr("Face recognized — press Enter to unlock");
                        if (root.context.faceActive) return Translation.tr("Scanning face...");
                        return Translation.tr("Click to retry face scan");
                    }
                }
            }
        }

        ToolbarTextField {
            id: passwordBox
            Layout.rightMargin: -Layout.leftMargin
            placeholderText: root.context.faceVerified ? Translation.tr("Press Enter to unlock") : (GlobalStates.screenUnlockFailed ? Translation.tr("Incorrect password") : Translation.tr("Enter password"))

            // Style
            clip: true
            font.pixelSize: Appearance.font.pixelSize.small
            selectedTextColor: materialShapeChars ? "transparent" : Appearance.colors.colOnSecondaryContainer
            selectionColor: materialShapeChars ? "transparent" : Appearance.colors.colSecondaryContainer

            // Password
            enabled: !root.context.unlockInProgress
            echoMode: TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData

            // Synchronizing (across monitors) and unlocking
            onTextChanged: root.context.currentText = this.text
            onAccepted: {
                root.context.tryUnlock(ctrlHeld);
            }
            Connections {
                target: root.context
                function onCurrentTextChanged() {
                    passwordBox.text = root.context.currentText;
                }
            }

            Keys.onPressed: event => {
                root.context.resetClearTimer();
            }
            
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: passwordBox.width - 8
                    height: passwordBox.height
                    radius: height / 2
                }
            }

            // Shake when wrong password
            ErrorShakeAnimation {
                id: wrongPasswordShakeAnim
                target: passwordBox
            }
            Connections {
                target: GlobalStates
                function onScreenUnlockFailedChanged() {
                    if (GlobalStates.screenUnlockFailed) wrongPasswordShakeAnim.restart();
                }
            }

            // We're drawing dots manually
            property bool materialShapeChars: Config.options.lock.materialShapeChars
            color: ColorUtils.transparentize(Appearance.colors.colOnLayer1, materialShapeChars ? 1 : 0)
            Loader {
                active: passwordBox.materialShapeChars
                anchors {
                    fill: parent
                    leftMargin: passwordBox.padding
                    rightMargin: passwordBox.padding
                }
                sourceComponent: PasswordChars {
                    length: root.context.currentText.length
                    selectionStart: passwordBox.selectionStart
                    selectionEnd: passwordBox.selectionEnd
                    cursorPosition: passwordBox.cursorPosition
                }
            }
        }

        ToolbarButton {
            id: confirmButton
            implicitWidth: height
            toggled: true
            enabled: !root.context.unlockInProgress
            colBackgroundToggled: Appearance.colors.colPrimary

            onClicked: root.context.tryUnlock()

            contentItem: MaterialSymbol {
                anchors.centerIn: parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                iconSize: 24
                text: {
                    if (root.context.targetAction === LockContext.ActionEnum.Unlock) {
                        if (root.context.faceVerified && root.context.currentText.length === 0) return "lock_open";
                        return root.ctrlHeld ? "coffee" : "arrow_right_alt";
                    } else if (root.context.targetAction === LockContext.ActionEnum.Poweroff) {
                        return "power_settings_new";
                    } else if (root.context.targetAction === LockContext.ActionEnum.Reboot) {
                        return "restart_alt";
                    }
                }
                color: confirmButton.enabled ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext
            }
        }
    }

    // Left toolbar
    Toolbar {
        id: leftIsland
        anchors {
            right: mainIsland.left
            top: mainIsland.top
            bottom: mainIsland.bottom
            rightMargin: 10
        }
        scale: root.toolbarScale
        opacity: root.toolbarOpacity

        // Username
        IconAndTextPair {
            Layout.leftMargin: 8
            icon: "account_circle"
            text: SystemInfo.username
        }

        // Keyboard layout (Xkb)
        Loader {
            Layout.rightMargin: 8
            Layout.fillHeight: true

            active: true
            visible: active

            sourceComponent: Row {
                spacing: 8

                MaterialSymbol {
                    id: keyboardIcon
                    anchors.verticalCenter: parent.verticalCenter
                    fill: 1
                    text: "keyboard_alt"
                    iconSize: Appearance.font.pixelSize.huge
                    color: Appearance.colors.colOnSurfaceVariant
                }
                Loader {
                    anchors.verticalCenter: parent.verticalCenter
                    sourceComponent: StyledText {
                        text: HyprlandXkb.currentLayoutCode
                        color: Appearance.colors.colOnSurfaceVariant
                        animateChange: true
                    }
                }
            }
        }

        // Keyboard layout (Fcitx)
        Bar.SysTray {
            Layout.rightMargin: 10
            Layout.alignment: Qt.AlignVCenter
            showSeparator: false
            showOverflowMenu: false
            pinnedItems: SystemTray.items.values.filter(i => i.id == "Fcitx")
            visible: pinnedItems.length > 0
        }
    }

    // Right toolbar
    Toolbar {
        id: rightIsland
        anchors {
            left: mainIsland.right
            top: mainIsland.top
            bottom: mainIsland.bottom
            leftMargin: 10
        }

        scale: root.toolbarScale
        opacity: root.toolbarOpacity

        IconAndTextPair {
            visible: Battery.available
            icon: Battery.isCharging ? "bolt" : "battery_android_full"
            text: Math.round(Battery.percentage * 100)
            color: (Battery.isLow && !Battery.isCharging) ? Appearance.colors.colError : Appearance.colors.colOnSurfaceVariant
        }

        IconToolbarButton {
            id: sleepButton
            onClicked: Session.suspend()
            text: "dark_mode"
        }

        PasswordGuardedIconToolbarButton {
            id: powerButton
            text: "power_settings_new"
            targetAction: LockContext.ActionEnum.Poweroff
        }

        PasswordGuardedIconToolbarButton {
            id: rebootButton
            text: "restart_alt"
            targetAction: LockContext.ActionEnum.Reboot
        }
    }

    component PasswordGuardedIconToolbarButton: IconToolbarButton {
        id: guardedBtn
        required property var targetAction

        toggled: root.context.targetAction === guardedBtn.targetAction

        onClicked: {
            if (!root.requirePasswordToPower) {
                root.context.unlocked(guardedBtn.targetAction);
                return;
            }
            if (root.context.targetAction === guardedBtn.targetAction) {
                root.context.resetTargetAction();
            } else {
                root.context.targetAction = guardedBtn.targetAction;
                root.context.shouldReFocus();
            }
        }
    }

    component IconAndTextPair: Row {
        id: pair
        required property string icon
        required property string text
        property color color: Appearance.colors.colOnSurfaceVariant

        spacing: 4
        Layout.fillHeight: true
        Layout.leftMargin: 10
        Layout.rightMargin: 10
        

        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            fill: 1
            text: pair.icon
            iconSize: Appearance.font.pixelSize.huge
            animateChange: true
            color: pair.color
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: pair.text
            color: pair.color
        }
    }
}
