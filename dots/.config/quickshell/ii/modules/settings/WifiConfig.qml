import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.models
import qs.modules.common.widgets
import "connectivity"

ContentPage {
    id: root
    forceWidth: true

    property string hiddenError: ""

    ShownWifiNetworks {
        id: shownNetworks
    }

    component PageNote: StyledText {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        visible: text.length > 0
        wrapMode: Text.Wrap
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }

    // nmcli needs "hidden yes" to look for a network that doesn't broadcast
    // its name. LANG=C keeps the reason shown in English.
    Process {
        id: hiddenConnectProc
        property string ssid: ""
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        stderr: StdioCollector {
            id: hiddenConnectErr
        }
        onExited: code => {
            if (code === 0) {
                if (hiddenSsidField.text === hiddenConnectProc.ssid)
                    hiddenSsidField.text = "";
                return;
            }
            const reason = hiddenConnectErr.text.trim().split("\n").pop() ?? "";
            const message = Translation.tr("Couldn't connect to %1. Check its name and password, then try again.").arg(hiddenConnectProc.ssid);
            root.hiddenError = reason.length > 0
                ? message + " (" + reason.replace(/^Error:\s*/, "") + ")"
                : message;
        }
    }

    ContentSection {
        icon: "wifi"
        title: Translation.tr("Wi-Fi")

        headerExtra: [
            RippleButton {
                enabled: Network.wifiEnabled
                implicitWidth: 90
                implicitHeight: 32
                buttonRadius: Appearance.rounding.full
                colBackground: Appearance.colors.colLayer2
                colBackgroundHover: Appearance.colors.colLayer2Hover
                onClicked: Network.rescanWifi()

                contentItem: RowLayout {
                    anchors.centerIn: parent
                    spacing: 4
                    MaterialSymbol {
                        text: "refresh"
                        iconSize: 16
                        color: Appearance.colors.colOnLayer2
                    }
                    StyledText {
                        text: Translation.tr("Scan")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer2
                    }
                }
            }
        ]

        ConfigRow {
            ConfigSwitch {
                text: Translation.tr("Enable Wi-Fi")
                checked: Network.wifiEnabled
                // Only a change Wi-Fi doesn't match yet, so the first status
                // read, or a change made elsewhere, is never sent back.
                onCheckedChanged: {
                    if (checked !== Network.wifiEnabled)
                        Network.enableWifi(checked);
                }
            }
        }

        StyledIndeterminateProgressBar {
            visible: Network.wifiScanning
            Layout.fillWidth: true
        }
    }

    // Connected network
    ContentSection {
        icon: "wifi"
        title: Translation.tr("Connected")
        visible: Network.wifiEnabled && shownNetworks.active !== null

        ConnectivityWifiItem {
            wifiNetwork: shownNetworks.active
            Layout.fillWidth: true
        }
    }

    // Saved networks (not active)
    ContentSection {
        icon: "bookmark"
        title: Translation.tr("Saved Networks")
        visible: Network.wifiEnabled && shownNetworks.savedNetworks.length > 0

        Repeater {
            model: ScriptModel {
                values: shownNetworks.savedNetworks
            }

            ConnectivityWifiItem {
                required property var modelData
                wifiNetwork: modelData
                Layout.fillWidth: true
            }
        }
    }

    ContentSection {
        icon: "wifi_find"
        title: Translation.tr("Available Networks")
        visible: Network.wifiEnabled

        // Empty state
        ColumnLayout {
            visible: shownNetworks.availableNetworks.length === 0 && !Network.wifiScanning
            Layout.fillWidth: true
            Layout.topMargin: 20
            Layout.bottomMargin: 20
            spacing: 8

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 64
                implicitHeight: 64
                radius: 32
                color: Appearance.colors.colLayer3

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "wifi_find"
                    iconSize: 32
                    color: Appearance.colors.colSubtext
                }
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: Translation.tr("No new networks found")
                font.pixelSize: Appearance.font.pixelSize.normal
                color: Appearance.colors.colOnLayer2
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: Translation.tr("Click Scan to search for networks")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
        }

        // Network list (available = not saved)
        Repeater {
            model: ScriptModel {
                values: shownNetworks.availableNetworks
            }

            ConnectivityWifiItem {
                required property var modelData
                wifiNetwork: modelData
                Layout.fillWidth: true
            }
        }
    }

    ContentSection {
        icon: "wifi_add"
        title: Translation.tr("Hidden Network")

        ColumnLayout {
            Layout.fillWidth: true
            enabled: Network.wifiEnabled
            spacing: 10

            MaterialTextField {
                id: hiddenSsidField
                Layout.fillWidth: true
                placeholderText: Translation.tr("Network name (SSID)")
            }

            MaterialTextField {
                id: hiddenPasswordField
                Layout.fillWidth: true
                placeholderText: Translation.tr("Password (optional)")
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhSensitiveData
            }

            RippleButton {
                Layout.alignment: Qt.AlignRight
                implicitWidth: 140
                implicitHeight: 40
                buttonRadius: Appearance.rounding.full
                enabled: hiddenSsidField.text.length > 0 && !hiddenConnectProc.running
                colBackground: Appearance.colors.colPrimary
                colBackgroundHover: Appearance.colors.colPrimaryHover

                onClicked: {
                    const args = ["nmcli", "dev", "wifi", "connect", hiddenSsidField.text, "hidden", "yes"];
                    if (hiddenPasswordField.text.length > 0)
                        args.push("password", hiddenPasswordField.text);
                    root.hiddenError = "";
                    hiddenConnectProc.ssid = hiddenSsidField.text;
                    hiddenConnectProc.command = args;
                    hiddenConnectProc.running = true;
                    hiddenPasswordField.text = "";
                }

                contentItem: RowLayout {
                    anchors.centerIn: parent
                    spacing: 6
                    MaterialSymbol {
                        text: hiddenConnectProc.running ? "hourglass_top" : "add"
                        iconSize: 18
                        color: Appearance.colors.colOnPrimary
                    }
                    StyledText {
                        text: hiddenConnectProc.running ? Translation.tr("Connecting...") : Translation.tr("Connect")
                        color: Appearance.colors.colOnPrimary
                    }
                }
            }
        }

        PageNote {
            color: Appearance.m3colors.m3error
            text: root.hiddenError
        }
    }
}
