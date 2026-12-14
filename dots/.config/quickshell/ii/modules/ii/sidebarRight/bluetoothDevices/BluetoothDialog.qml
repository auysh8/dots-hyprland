import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Bluetooth
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

WindowDialog {
    id: root
    backgroundHeight: 600

    readonly property var adapter: Bluetooth.defaultAdapter
    // Same source as the quick toggle and the settings page, so the switch and
    // the empty state never disagree about whether Bluetooth is on.
    readonly property bool bluetoothOn: BluetoothStatus.enabled
    readonly property bool discovering: root.adapter?.discovering ?? false
    readonly property int deviceCount: BluetoothStatus.friendlyDeviceList.length

    ColumnLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        spacing: 4

        StyledText {
            text: Translation.tr("Bluetooth devices")
            color: Appearance.colors.colOnSurface
            font {
                family: Appearance.font.family.title
                pixelSize: 22
                weight: Font.Bold
            }
        }

        StyledText {
            text: Translation.tr("Tap to connect or disconnect a device")
            font.pixelSize: 13
            color: Appearance.colors.colOnSurfaceVariant
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        implicitHeight: 48
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 10

            StyledText {
                Layout.fillWidth: true
                text: Translation.tr("Bluetooth")
                color: Appearance.colors.colOnSurface
                font.pixelSize: Appearance.font.pixelSize.normal
                font.weight: Font.Medium
            }

            StyledSwitch {
                id: bluetoothToggle
                checked: root.bluetoothOn
                scale: 0.9

                onClicked: {
                    BluetoothStatus.toggleBluetooth(checked);
                }
            }
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 4
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        Layout.topMargin: -8
        Layout.bottomMargin: -8

        StyledIndeterminateProgressBar {
            anchors.fill: parent
            visible: root.show && root.contentReady && root.discovering
        }
    }

    StyledListView {
        visible: root.bluetoothOn && root.deviceCount > 0
        Layout.fillHeight: true
        Layout.fillWidth: true
        Layout.margins: 8
        clip: true
        spacing: 4
        animateAppearance: false

        model: ScriptModel {
            values: BluetoothStatus.friendlyDeviceList
        }
        delegate: BluetoothDeviceItem {
            required property BluetoothDevice modelData
            device: modelData
            width: ListView.view.width
        }
    }

    Item {
        visible: !root.bluetoothOn || root.deviceCount === 0
        Layout.fillHeight: true
        Layout.fillWidth: true
        Layout.margins: 8

        ColumnLayout {
            anchors.centerIn: parent
            width: parent.width - 32
            spacing: 10

            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                iconSize: 40
                color: Appearance.colors.colSubtext
                text: !BluetoothStatus.available
                    ? "bluetooth_disabled"
                    : !root.bluetoothOn
                        ? "bluetooth_disabled"
                        : root.discovering
                            ? "bluetooth_searching"
                            : "bluetooth"
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.normal
                color: Appearance.colors.colOnSurface
                text: !BluetoothStatus.available
                    ? Translation.tr("Bluetooth isn't available")
                    : !root.bluetoothOn
                        ? Translation.tr("Bluetooth is off")
                        : root.discovering
                            ? Translation.tr("Looking for devices…")
                            : Translation.tr("No devices found")
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                visible: BluetoothStatus.available && root.bluetoothOn && !root.discovering
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
                text: Translation.tr("Make sure your device is in pairing mode, then discover again")
            }

            DialogButton {
                Layout.alignment: Qt.AlignHCenter
                visible: BluetoothStatus.available && root.bluetoothOn && !root.discovering
                buttonText: Translation.tr("Discover")
                onClicked: {
                    if (root.adapter)
                        root.adapter.discovering = true;
                }
            }
        }
    }

    WindowDialogSeparator {}

    WindowDialogButtonRow {
        Layout.margins: 4
        DialogButton {
            buttonText: Translation.tr("Details")
            onClicked: {
                GlobalStates.openSettingsPage("BluetoothConfig.qml");
                GlobalStates.sidebarRightOpen = false;
            }
        }

        Item {
            Layout.fillWidth: true
        }

        DialogButton {
            buttonText: Translation.tr("Done")
            onClicked: root.dismiss()
            colBackground: Appearance.colors.colPrimary
            colText: Appearance.colors.colOnPrimary
            colBackgroundHover: Appearance.colors.colPrimaryHover
        }
    }
}
