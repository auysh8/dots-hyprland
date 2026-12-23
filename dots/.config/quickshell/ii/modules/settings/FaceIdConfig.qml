import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets

ContentPage {
    id: root
    forceWidth: true

    property bool confirmClearAll: false

    Component.onCompleted: {
        FaceIdService.refresh();
    }

    Timer {
        id: confirmClearTimer
        interval: 4000
        repeat: false
        onTriggered: root.confirmClearAll = false
    }

    // Status / Setup Banner
    ContentSection {
        visible: !FaceIdService.installed || !FaceIdService.helperInstalled
        icon: "info"
        title: Translation.tr("Setup required")

        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Appearance.colors.colOnSurfaceVariant
            text: !FaceIdService.installed
                ? Translation.tr("Howdy is not installed yet. Run ./setup install (or install 'howdy' from the AUR) and configure /etc/howdy/config.ini.")
                : Translation.tr("The privileged helper (/usr/local/bin/howdy-manager) is not installed yet. Re-run ./setup install (or install sdata/polkit/howdy-manager and its polkit policy).")
        }

        RippleButtonWithIcon {
            Layout.alignment: Qt.AlignLeft
            materialIcon: "refresh"
            mainText: Translation.tr("Recheck status")
            onClicked: FaceIdService.refresh()
        }
    }

    // Overview & Security
    ContentSection {
        icon: "face"
        title: Translation.tr("Face ID")

        ConfigSwitch {
            buttonIcon: "face"
            text: Translation.tr("Enable Face ID")
            enabled: FaceIdService.installed && FaceIdService.helperInstalled && !FaceIdService.busy
            checked: FaceIdService.enabled
            onCheckedChanged: {
                if (checked === FaceIdService.enabled) return;
                const desired = checked;
                checked = Qt.binding(() => FaceIdService.enabled);
                FaceIdService.setEnabled(desired);
            }
            StyledToolTip {
                text: Translation.tr("Enables or disables Howdy PAM authentication globally (equivalent to 'howdy disable 0|1').")
            }
        }

        ConfigSwitch {
            buttonIcon: "lock_open"
            text: Translation.tr("Require Enter after face unlock (lock screen)")
            checked: Config.options.lock.security.confirmFaceUnlock
            onCheckedChanged: {
                Config.options.lock.security.confirmFaceUnlock = checked;
            }
            StyledToolTip {
                text: Translation.tr("Hold the lock screen in a verified state until you press Enter or click unlock.")
            }
        }

        ConfigSwitch {
            buttonIcon: "terminal"
            text: Translation.tr("Enable Face ID for sudo")
            enabled: FaceIdService.installed && FaceIdService.helperInstalled && FaceIdService.notifyInstalled && !FaceIdService.busy
            checked: FaceIdService.sudoPamEnabled
            onCheckedChanged: {
                if (checked === FaceIdService.sudoPamEnabled) return;
                const desired = checked;
                checked = Qt.binding(() => FaceIdService.sudoPamEnabled);
                FaceIdService.setSudoPam(desired);
            }
            StyledToolTip {
                text: Translation.tr("Shows an iPhone-style Dynamic Island Face ID popup during sudo.\nNote: RGB webcams are less secure than IR cameras—password remains the fallback.")
            }
        }

        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
            text: Translation.tr("Tip: Standard RGB webcams have no IR sensor. Add separate models with and without glasses for reliable matching instead of raising certainty too high.")
        }
    }

    // Enrolled Faces
    ContentSection {
        icon: "badge"
        title: Translation.tr("Enrolled faces")

        // Enroll buttons row (scan first, label after)
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            RippleButtonWithIcon {
                Layout.fillWidth: true
                materialIcon: FaceIdService.multiAngleEnrolling ? "progress_activity" : "360"
                mainText: FaceIdService.multiAngleEnrolling
                    ? Translation.tr("Scanning angles...")
                    : Translation.tr("Multi-angle scan (Straight • Left • Right)")
                enabled: FaceIdService.installed && FaceIdService.helperInstalled && !FaceIdService.busy
                onClicked: FaceIdService.enrollMulti()
            }

            RippleButtonWithIcon {
                materialIcon: (FaceIdService.enrolling && !FaceIdService.multiAngleEnrolling) ? "progress_activity" : "add_a_photo"
                mainText: (FaceIdService.enrolling && !FaceIdService.multiAngleEnrolling)
                    ? Translation.tr("Scanning...")
                    : Translation.tr("Quick scan")
                enabled: FaceIdService.installed && FaceIdService.helperInstalled && !FaceIdService.busy
                onClicked: FaceIdService.enroll("")
                StyledToolTip {
                    text: Translation.tr("Single straight-ahead scan using stock howdy add")
                }
            }
        }

        // Guided 3-step angle progress pills
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: FaceIdService.multiAngleEnrolling

            Repeater {
                model: [
                    { key: "center", label: Translation.tr("Straight") },
                    { key: "left", label: Translation.tr("Slightly left") },
                    { key: "right", label: Translation.tr("Slightly right") }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isDone: FaceIdService.capturedSteps.includes(modelData.key)
                    readonly property bool isActive: FaceIdService.enrollStep === modelData.key && !isDone
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: Appearance.rounding.small
                    color: isDone
                        ? Appearance.colors.colPrimaryContainer
                        : (isActive ? Appearance.colors.colSecondaryContainer : Appearance.colors.colLayer2)

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 6

                        MaterialSymbol {
                            iconSize: 16
                            fill: isDone ? 1 : 0
                            text: isDone ? "check_circle" : (isActive ? "face" : "radio_button_unchecked")
                            color: isDone
                                ? Appearance.colors.colPrimary
                                : (isActive ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colSubtext)
                        }
                        StyledText {
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: (isDone || isActive) ? Font.DemiBold : Font.Normal
                            color: isDone
                                ? Appearance.colors.colOnPrimaryContainer
                                : (isActive ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colSubtext)
                            text: modelData.label
                        }
                    }
                }
            }
        }

        // Post-scan / Rename inline prompt
        Rectangle {
            id: labelPromptCard
            Layout.fillWidth: true
            visible: FaceIdService.pendingLabelModelId >= 0
            implicitHeight: labelPromptCol.implicitHeight + 20
            radius: Appearance.rounding.small
            color: Appearance.colors.colSecondaryContainer

            Connections {
                target: FaceIdService
                function onPendingLabelModelIdChanged() {
                    if (FaceIdService.pendingLabelModelId >= 0) {
                        renameInput.text = FaceIdService.pendingLabelCurrent || "";
                        renameInput.forceActiveFocus();
                    }
                }
            }

            ColumnLayout {
                id: labelPromptCol
                anchors {
                    fill: parent
                    margins: 10
                }
                spacing: 8

                StyledText {
                    Layout.fillWidth: true
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnSecondaryContainer
                    text: FaceIdService.pendingLabelCurrent
                        ? Translation.tr("Rename face model ID %1").arg(FaceIdService.pendingLabelModelId)
                        : Translation.tr("Name your new face (ID %1)").arg(FaceIdService.pendingLabelModelId)
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    MaterialTextField {
                        id: renameInput
                        Layout.fillWidth: true
                        enabled: !FaceIdService.busy
                        placeholderText: Translation.tr("e.g. glasses, no-glasses, lowlight")
                        onAccepted: {
                            if (renameInput.text.trim().length > 0 && !FaceIdService.busy) {
                                FaceIdService.renameModel(FaceIdService.pendingLabelModelId, renameInput.text);
                            }
                        }
                    }

                    RippleButtonWithIcon {
                        materialIcon: "check"
                        mainText: Translation.tr("Save")
                        enabled: renameInput.text.trim().length > 0 && !FaceIdService.busy
                        onClicked: FaceIdService.renameModel(FaceIdService.pendingLabelModelId, renameInput.text)
                    }

                    RippleButtonWithIcon {
                        materialIcon: "close"
                        mainText: Translation.tr("Skip")
                        enabled: !FaceIdService.busy
                        onClicked: FaceIdService.dismissPendingLabel()
                    }
                }
            }
        }

        // Inline status / error feedback
        Rectangle {
            Layout.fillWidth: true
            visible: FaceIdService.lastStatus.length > 0 || FaceIdService.lastError.length > 0
            implicitHeight: statusRow.implicitHeight + 16
            radius: Appearance.rounding.small
            color: FaceIdService.lastError.length > 0
                ? Appearance.colors.colErrorContainer
                : Appearance.colors.colPrimaryContainer

            RowLayout {
                id: statusRow
                anchors {
                    fill: parent
                    leftMargin: 12
                    rightMargin: 12
                    topMargin: 8
                    bottomMargin: 8
                }
                spacing: 8

                MaterialSymbol {
                    iconSize: 18
                    fill: 1
                    text: FaceIdService.lastError.length > 0 ? "error" : (FaceIdService.enrolling ? "face" : "check_circle")
                    color: FaceIdService.lastError.length > 0
                        ? Appearance.colors.colOnErrorContainer
                        : Appearance.colors.colOnPrimaryContainer
                }

                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: FaceIdService.lastError.length > 0
                        ? Appearance.colors.colOnErrorContainer
                        : Appearance.colors.colOnPrimaryContainer
                    text: FaceIdService.lastError.length > 0 ? FaceIdService.lastError : FaceIdService.lastStatus
                }
            }
        }

        // Enrolled model list
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            StyledText {
                visible: FaceIdService.models.length === 0
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                color: Appearance.colors.colSubtext
                text: Translation.tr("No face models enrolled yet.")
            }

            Repeater {
                model: FaceIdService.models
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: modelRow.implicitHeight + 16
                    radius: Appearance.rounding.small
                    color: Appearance.colors.colLayer2

                    RowLayout {
                        id: modelRow
                        anchors {
                            fill: parent
                            leftMargin: 12
                            rightMargin: 8
                            topMargin: 8
                            bottomMargin: 8
                        }
                        spacing: 12

                        Rectangle {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            radius: 10
                            color: Appearance.colors.colPrimaryContainer

                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "face"
                                fill: 1
                                iconSize: 20
                                color: Appearance.colors.colPrimary
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer2
                                text: modelData.label || (Translation.tr("Model #") + modelData.id)
                            }

                            StyledText {
                                Layout.fillWidth: true
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtext
                                text: `ID ${modelData.id}`
                                    + (modelData.angleCount > 1 ? `  •  ${modelData.angleCount} angles` : "")
                                    + (modelData.dateText ? `  •  ${modelData.dateText}` : "")
                            }
                        }

                        RippleButton {
                            implicitWidth: 36
                            implicitHeight: 36
                            buttonRadius: 10
                            enabled: FaceIdService.helperInstalled && !FaceIdService.busy
                            colBackgroundHover: Appearance.colors.colLayer3
                            onClicked: FaceIdService.startRenameModel(modelData.id, modelData.label)
                            contentItem: MaterialSymbol {
                                anchors.centerIn: parent
                                text: "edit"
                                iconSize: 18
                                color: Appearance.colors.colOnLayer2
                            }
                            StyledToolTip {
                                text: Translation.tr("Rename this face model")
                            }
                        }

                        RippleButton {
                            implicitWidth: 36
                            implicitHeight: 36
                            buttonRadius: 10
                            enabled: FaceIdService.helperInstalled && !FaceIdService.busy
                            colBackgroundHover: Appearance.colors.colErrorContainer
                            onClicked: FaceIdService.removeModel(modelData.id)
                            contentItem: MaterialSymbol {
                                anchors.centerIn: parent
                                text: "delete"
                                iconSize: 18
                                color: Appearance.colors.colError
                            }
                            StyledToolTip {
                                text: Translation.tr("Remove this face model")
                            }
                        }
                    }
                }
            }
        }

        // Actions row
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            RippleButtonWithIcon {
                materialIcon: "refresh"
                mainText: Translation.tr("Refresh")
                enabled: !FaceIdService.loading
                onClicked: {
                    FaceIdService.clearMessages();
                    FaceIdService.refresh();
                }
            }

            Item { Layout.fillWidth: true }

            RippleButtonWithIcon {
                visible: FaceIdService.models.length > 0
                materialIcon: root.confirmClearAll ? "warning" : "delete_sweep"
                mainText: root.confirmClearAll ? Translation.tr("Click again to clear all") : Translation.tr("Clear all faces")
                enabled: FaceIdService.helperInstalled && !FaceIdService.busy
                onClicked: {
                    if (!root.confirmClearAll) {
                        root.confirmClearAll = true;
                        confirmClearTimer.restart();
                        return;
                    }
                    root.confirmClearAll = false;
                    confirmClearTimer.stop();
                    FaceIdService.clearModels();
                }
            }
        }
    }

    // Camera & Tuning
    ContentSection {
        icon: "videocam"
        title: Translation.tr("Camera & recognition")

        ConfigComboBox {
            Layout.fillWidth: true
            buttonIcon: "videocam"
            text: Translation.tr("Camera device")
            enabled: FaceIdService.installed && FaceIdService.helperInstalled && !FaceIdService.busy && FaceIdService.cameras.length > 0
            model: FaceIdService.cameras
            currentValue: FaceIdService.devicePath
            onSelected: newValue => {
                if (newValue && newValue !== FaceIdService.devicePath) {
                    FaceIdService.setConfig("device_path", newValue);
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            spacing: 10
            enabled: FaceIdService.installed && FaceIdService.helperInstalled && !FaceIdService.busy

            OptionalMaterialSymbol {
                icon: "tune"
                iconSize: Appearance.font.pixelSize.larger
            }
            StyledText {
                Layout.preferredWidth: 160
                text: Translation.tr("Certainty") + ` (${FaceIdService.certainty.toFixed(1)})`
                color: Appearance.colors.colOnSecondaryContainer
                StyledToolTip {
                    text: Translation.tr("Lower = stricter matching. Values above 4.5 are not recommended on RGB webcams.")
                }
            }
            StyledSlider {
                id: certaintySlider
                Layout.fillWidth: true
                configuration: StyledSlider.Configuration.XS
                usePercentTooltip: false
                from: 1.0
                to: 6.0
                stepSize: 0.5
                value: FaceIdService.certainty
                onPressedChanged: {
                    if (!pressed && Math.abs(value - FaceIdService.certainty) >= 0.05) {
                        FaceIdService.setConfig("certainty", value.toFixed(1));
                    }
                }
            }
        }

        ConfigRow {
            uniform: true
            enabled: FaceIdService.installed && FaceIdService.helperInstalled && !FaceIdService.busy

            ConfigSpinBox {
                icon: "timer"
                text: Translation.tr("Scan timeout (s)")
                from: 2
                to: 10
                stepSize: 1
                value: FaceIdService.timeoutSec
                onValueChanged: {
                    if (value !== FaceIdService.timeoutSec && !FaceIdService.loading) {
                        timeoutDebounce.pendingValue = value;
                        timeoutDebounce.restart();
                    }
                }
            }

            ConfigSpinBox {
                icon: "brightness_low"
                text: Translation.tr("Dark threshold")
                from: 10
                to: 95
                stepSize: 5
                value: FaceIdService.darkThreshold
                onValueChanged: {
                    if (value !== FaceIdService.darkThreshold && !FaceIdService.loading) {
                        darkDebounce.pendingValue = value;
                        darkDebounce.restart();
                    }
                }
            }
        }

        Timer {
            id: timeoutDebounce
            property int pendingValue: 4
            interval: 600
            onTriggered: FaceIdService.setConfig("timeout", pendingValue)
        }

        Timer {
            id: darkDebounce
            property int pendingValue: 60
            interval: 600
            onTriggered: FaceIdService.setConfig("dark_threshold", pendingValue)
        }
    }
}
