import qs
import qs.services
import qs.services.network
import qs.modules.common
import qs.modules.common.models
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

WindowDialog {
    id: root
    backgroundHeight: 600

    readonly property bool wifiOn: Network.wifiStatus !== "disabled"
    readonly property int networkCount: shownNetworks.networks.length

    // The rows hold still while one of them asks for a password, so the field
    // being typed in keeps its place as the list is redone underneath.
    ShownWifiNetworks {
        id: shownNetworks
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        spacing: 4

        StyledText {
            text: Translation.tr("Connect to Wi-Fi")
            color: Appearance.colors.colOnSurface
            font {
                family: Appearance.font.family.title
                pixelSize: 22
                weight: Font.Bold
            }
        }

        StyledText {
            text: Translation.tr("Tap a network to connect")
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
                text: Translation.tr("Wi-Fi")
                color: Appearance.colors.colOnSurface
                font.pixelSize: Appearance.font.pixelSize.normal
                font.weight: Font.Medium
            }

            StyledSwitch {
                id: wifiToggle
                checked: root.wifiOn
                scale: 0.9

                onClicked: Network.enableWifi(checked)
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
            visible: root.show && Network.wifiScanning
        }
    }

    StyledListView {
        visible: root.wifiOn && root.networkCount > 0
        Layout.fillHeight: true
        Layout.fillWidth: true
        Layout.margins: 8
        clip: true
        spacing: 4
        animateAppearance: false

        model: ScriptModel {
            values: shownNetworks.networks
        }
        delegate: WifiNetworkItem {
            required property WifiAccessPoint modelData
            wifiNetwork: modelData
            width: ListView.view.width
        }
    }

    Item {
        visible: !root.wifiOn || root.networkCount === 0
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
                text: !root.wifiOn
                    ? "signal_wifi_off"
                    : Network.wifiScanning
                        ? "wifi_find"
                        : "wifi_off"
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.normal
                color: Appearance.colors.colOnSurface
                text: !root.wifiOn
                    ? Translation.tr("Wi-Fi is off")
                    : Network.wifiScanning
                        ? Translation.tr("Scanning for networks…")
                        : Translation.tr("No networks found")
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                visible: root.wifiOn && !Network.wifiScanning
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
                text: Translation.tr("Make sure a network is in range, then scan again")
            }

            DialogButton {
                Layout.alignment: Qt.AlignHCenter
                visible: root.wifiOn && !Network.wifiScanning
                buttonText: Translation.tr("Scan")
                onClicked: Network.rescanWifi()
            }
        }
    }

    WindowDialogSeparator {}

    WindowDialogButtonRow {
        Layout.margins: 4
        DialogButton {
            buttonText: Translation.tr("Details")
            onClicked: {
                GlobalStates.openSettingsPage("WifiConfig.qml");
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
