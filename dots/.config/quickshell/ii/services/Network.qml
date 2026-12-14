pragma Singleton
pragma ComponentBehavior: Bound

// Took many bits from https://github.com/caelestia-dots/shell (GPLv3)

import Quickshell
import Quickshell.Io
import QtQuick
import qs.services.network

/**
 * Network service with nmcli.
 */
Singleton {
    id: root

    property bool wifi: true
    property bool ethernet: false

    property bool wifiEnabled: false
    property bool wifiScanning: false
    property bool wifiConnecting: connectProc.running
    property WifiAccessPoint wifiConnectTarget
    readonly property list<WifiAccessPoint> wifiNetworks: []
    property bool pendingWifiRescanAfterEnable: false
    readonly property WifiAccessPoint active: wifiNetworks.find(n => n.active) ?? null
    readonly property list<var> friendlyWifiNetworks: [...wifiNetworks].sort((a, b) => {
        if (a.active && !b.active)
            return -1;
        if (!a.active && b.active)
            return 1;
        return b.strength - a.strength;
    })
    // Wi-Fi connection profiles known to NetworkManager, by name.
    property var savedConnectionNames: new Set()
    // Saved but not connected, and seen but not saved.
    readonly property list<var> savedNetworks: friendlyWifiNetworks.filter(n => n.isSaved && !n.active)
    readonly property list<var> availableNetworks: friendlyWifiNetworks.filter(n => !n.isSaved && !n.active)
    property string wifiStatus: "disconnected"

    property string networkName: ""
    property int networkStrength: 0
    readonly property int effectiveNetworkStrength: {
        if (root.active && Number.isFinite(root.active.strength))
            return root.active.strength;
        return Number.isFinite(root.networkStrength) ? root.networkStrength : 0;
    }
    property string materialSymbol: root.ethernet
    ? "lan"
    : (root.wifi && root.networkName !== "")
    ? (
        root.effectiveNetworkStrength > 80 ? "signal_wifi_4_bar" :
        root.effectiveNetworkStrength > 60 ? "network_wifi_3_bar" :
        root.effectiveNetworkStrength > 40 ? "network_wifi_2_bar" :
        root.effectiveNetworkStrength > 20 ? "network_wifi_1_bar" :
        "signal_wifi_0_bar"
    )
    : (root.wifiStatus === "connecting")
    ? "signal_wifi_statusbar_not_connected"
    : (root.wifiStatus === "disconnected")
    ? "wifi_find"
    : (root.wifiStatus === "disabled")
    ? "signal_wifi_off"
    : "signal_wifi_bad"

    function clearWifiState(): void {
        pendingWifiRescanAfterEnable = false;
        wifiScanning = false;
        wifiConnectTarget = null;
        networkName = "";
        networkStrength = 0;

        while (root.wifiNetworks.length > 0) {
            const network = root.wifiNetworks.pop();
            network.destroy();
        }
    }

    // Reading the list takes a while, and asking for it again while it runs
    // would be lost: setting running while running does nothing. A request made
    // in the meantime is remembered and served once the read is done, so a scan
    // that finishes mid-read is never thrown away.
    property bool networksRefreshQueued: false

    function refreshNetworks(): void {
        if (getNetworks.running) {
            root.networksRefreshQueued = true;
            return;
        }
        root.networksRefreshQueued = false;
        getNetworks.running = true;
    }

    // Control
    function enableWifi(enabled = true): void {
        const cmd = enabled ? "on" : "off";
        pendingWifiRescanAfterEnable = enabled;
        if (!enabled) {
            wifiEnabled = false;
            wifiStatus = "disabled";
            wifi = false;
            clearWifiState();
        }
        enableWifiProc.exec(["nmcli", "radio", "wifi", cmd]);
    }

    function toggleWifi(): void {
        enableWifi(!wifiEnabled);
    }

    function rescanWifi(): void {
        wifiScanning = true;
        rescanProcess.running = true;
    }

    function connectToWifiNetwork(accessPoint: WifiAccessPoint): void {
        accessPoint.askingPassword = false;
        accessPoint.connectionError = "";
        root.wifiConnectTarget = accessPoint;
        // We use this instead of `nmcli connection up SSID` because this also creates a connection profile
        connectProc.exec(["nmcli", "dev", "wifi", "connect", accessPoint.ssid])

    }

    function disconnectWifiNetwork(): void {
        if (active) disconnectProc.exec(["nmcli", "connection", "down", active.ssid]);
    }

    function forgetWifiNetwork(accessPoint: WifiAccessPoint): void {
        // Use a process so the deletion is complete before the list is redone.
        forgetProc.exec(["nmcli", "connection", "delete", accessPoint.ssid]);
    }

    function cancelConnection(): void {
        if (root.wifiConnectTarget) {
            root.wifiConnectTarget.askingPassword = false;
            root.wifiConnectTarget.connectionError = "";
        }
        connectProc.signal(15);
        changePasswordProc.signal(15);
        root.wifiConnectTarget = null;
    }

    function openPublicWifiPortal() {
        Quickshell.execDetached(["xdg-open", "https://nmcheck.gnome.org/"]) // From some StackExchange thread, seems to work
    }

    function changePassword(network: WifiAccessPoint, password: string, username = ""): void {
        // TODO: enterprise wifi with username
        network.askingPassword = false;
        network.connectionError = "";
        root.wifiConnectTarget = network;
        changePasswordProc.exec({
            "environment": {
                "PASSWORD": password,
                "SSID": network.ssid
            },
            // Update the saved profile when there is one, otherwise make a new one.
            "command": ["bash", "-c", `
                if nmcli connection show "$SSID" &>/dev/null; then
                    nmcli connection modify "$SSID" wifi-sec.psk "$PASSWORD" && \
                    nmcli connection up "$SSID"
                else
                    nmcli dev wifi connect "$SSID" password "$PASSWORD"
                fi
            `]
        })
    }

    Process {
        id: enableWifiProc
        onExited: {
            root.update();
            if (root.pendingWifiRescanAfterEnable) {
                wifiEnableRescanTimer.restart();
            } else {
                root.wifiScanning = false;
                root.refreshNetworks();
            }
        }
    }

    Timer {
        id: wifiEnableRescanTimer
        interval: 450
        repeat: false
        onTriggered: root.rescanWifi()
    }

    Process {
        id: connectProc
        property string errorText: ""
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        onStarted: connectProc.errorText = ""
        stdout: SplitParser {
            onRead: line => {
                // print(line)
                root.refreshNetworks()
            }
        }
        stderr: SplitParser {
            onRead: line => {
                // print("err:", line)
                connectProc.errorText += line + "\n"
                if (line.includes("Secrets were required") && root.wifiConnectTarget) {
                    root.wifiConnectTarget.askingPassword = true
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (root.wifiConnectTarget) {
                root.wifiConnectTarget.askingPassword = (exitCode !== 0)
                if (exitCode !== 0) {
                    const lastLine = connectProc.errorText.trim().split("\n").pop() ?? ""
                    root.wifiConnectTarget.connectionError = lastLine.replace(/^Error:\s*/, "")
                }
            }
            root.wifiConnectTarget = null
            savedConnectionsProc.running = true
        }
    }

    Process {
        id: disconnectProc
        stdout: SplitParser {
            onRead: root.refreshNetworks()
        }
        onExited: savedConnectionsProc.running = true
    }

    Process {
        id: forgetProc
        onExited: {
            savedConnectionsProc.running = true;
            root.refreshNetworks();
        }
    }

    Process {
        id: changePasswordProc
        stderr: StdioCollector {
            id: changePasswordErr
        }
        onExited: (exitCode, exitStatus) => {
            if (root.wifiConnectTarget && exitCode !== 0) {
                const lastLine = changePasswordErr.text.trim().split("\n").pop() ?? ""
                root.wifiConnectTarget.connectionError = lastLine.replace(/^Error:\s*/, "")
            }
            root.wifiConnectTarget = null
            root.refreshNetworks()
            root.update()
            savedConnectionsProc.running = true
        }
    }

    Process {
        id: rescanProcess
        command: ["nmcli", "dev", "wifi", "list", "--rescan", "yes"]
        onExited: {
            wifiScanning = false;
            root.refreshNetworks();
        }
    }

    // Status update
    property bool pendingUpdate: false

    function update() {
        if (updateConnectionType.running || wifiStatusProcess.running ||
            updateNetworkName.running || updateNetworkStrength.running) {
            pendingUpdate = true;
            return;
        }
        updateConnectionType.startCheck();
        wifiStatusProcess.running = true;
        updateNetworkName.running = true;
        updateNetworkStrength.running = true;
    }

    function maybeRunPendingUpdate() {
        if (!pendingUpdate)
            return;
        if (updateConnectionType.running || wifiStatusProcess.running ||
            updateNetworkName.running || updateNetworkStrength.running)
            return;
        pendingUpdate = false;
        update();
    }

    // Startup reaper: Terminate any leftover orphaned nmcli monitor processes from previous runs
    Process {
        id: orphanReaper
        command: ["sh", "-c", "pkill -P 1 -f '^/usr/bin/nmcli monitor|^nmcli monitor' 2>/dev/null || true"]
        Component.onCompleted: running = true
    }

    Process {
        id: subscriber
        running: true
        // Kernel PR_SET_PDEATHSIG ensures nmcli terminates immediately if Quickshell dies/crashes
        command: ["python3", "-c", "import ctypes, os; ctypes.CDLL(None).prctl(1, 15); os.execvp('nmcli', ['nmcli', 'monitor'])"]
        stdout: SplitParser {
            onRead: root.update()
        }
    }

    Component.onDestruction: {
        if (subscriber.running) {
            subscriber.signal(15);
            subscriber.running = false;
        }
    }

    Process {
        id: updateConnectionType
        property string buffer
        command: ["sh", "-c", "nmcli -t -f TYPE,STATE d status && nmcli -t -f CONNECTIVITY g"]
        running: true
        function startCheck() {
            buffer = "";
            updateConnectionType.running = true;
        }
        stdout: SplitParser {
            onRead: data => {
                updateConnectionType.buffer += data + "\n";
            }
        }
        onExited: (exitCode, exitStatus) => {
            const lines = updateConnectionType.buffer.trim().split('\n');
            const connectivity = lines.pop();
            let hasEthernet = false;
            let hasWifi = false;
            let wifiStatus = "disconnected";

            lines.forEach(line => {
                if (line.includes("ethernet") && line.includes("connected"))
                    hasEthernet = true;
                else if (line.includes("wifi:")) {
                    if (line.includes("disconnected")) {
                        wifiStatus = "disconnected";
                        root.networkName = "";
                    }
                    else if (line.includes("connected")) {
                        hasWifi = true;
                        wifiStatus = "connected";
                        if (connectivity === "limited") {
                            hasWifi = false;
                            wifiStatus = "limited";
                        }
                    }
                    else if (line.includes("connecting")) {
                        wifiStatus = "connecting"
                    }
                    else if (line.includes("unavailable")) {
                        wifiStatus = "disabled"
                        root.clearWifiState();
                    }
                }
            });
            root.wifiStatus = wifiStatus;
            root.ethernet = hasEthernet;
            root.wifi = hasWifi;
        }
        onRunningChanged: if (!running) root.maybeRunPendingUpdate()
    }

    Process {
        id: updateNetworkName
        // Only returns a name if the connection type is NOT loopback
        command: ["sh", "-c", "nmcli -t -f NAME,TYPE connection show --active | grep -E -v ':(loopback|lo)$' | cut -d: -f1 | head -1"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                root.networkName = data.trim();
            }
        }
        onRunningChanged: if (!running) root.maybeRunPendingUpdate()
    }

    Process {
        id: updateNetworkStrength
        running: true
        command: ["sh", "-c", "nmcli -t -f IN-USE,SIGNAL device wifi | awk -F: '$1 == \"*\" {print $2; exit}'"]
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        stdout: StdioCollector {
            onStreamFinished: {
                const parsedStrength = parseInt(text.trim(), 10);
                root.networkStrength = Number.isFinite(parsedStrength)
                    ? parsedStrength
                    : (root.active?.strength ?? 0);
            }
        }
        onRunningChanged: if (!running) root.maybeRunPendingUpdate()
    }

    Process {
        id: wifiStatusProcess
        command: ["nmcli", "radio", "wifi"]
        Component.onCompleted: running = true
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        stdout: StdioCollector {
            onStreamFinished: {
                root.wifiEnabled = text.trim() === "enabled";
            }
        }
        onRunningChanged: if (!running) root.maybeRunPendingUpdate()
    }

    Process {
        id: savedConnectionsProc
        // NAME (escaped) + TYPE. TYPE has no colons, so the first one splits.
        command: ["nmcli", "-t", "-f", "TYPE,NAME", "connection", "show"]
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        Component.onCompleted: running = true
        stdout: StdioCollector {
            onStreamFinished: {
                const names = new Set();
                for (const line of text.trim().split("\n")) {
                    if (line.length === 0)
                        continue;
                    const parts = line.split(":");
                    const type = parts.shift();
                    if (type !== "802-11-wireless")
                        continue;
                    const name = parts.join(":").replace(/\\:/g, ":").replace(/\\\\/g, "\\");
                    names.add(name);
                }
                root.savedConnectionNames = names;
                // Apply to the rows already on screen, so a network's isSaved
                // does not wait for the next scan.
                for (const network of root.wifiNetworks)
                    network.lastIpcObject = Object.assign({}, network.lastIpcObject, { isSaved: names.has(network.ssid) });
                // Then redo them from a fresh scan.
                root.refreshNetworks();
            }
        }
    }

    Process {
        id: getNetworks
        running: true
        command: ["nmcli", "-g", "ACTIVE,SIGNAL,FREQ,SSID,BSSID,SECURITY", "d", "w"]
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        // A read asked for while this one was running is served now that the
        // output has been parsed.
        onExited: {
            if (root.networksRefreshQueued)
                Qt.callLater(root.refreshNetworks);
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const PLACEHOLDER = "STRINGWHICHHOPEFULLYWONTBEUSED";
                const rep = new RegExp("\\\\:", "g");
                const rep2 = new RegExp(PLACEHOLDER, "g");

                const allNetworks = text.trim().split("\n").map(n => {
                    const net = n.replace(rep, PLACEHOLDER).split(":");
                    return {
                        active: net[0] === "yes",
                        strength: parseInt(net[1]),
                        frequency: parseInt(net[2]),
                        ssid: net[3],
                        bssid: net[4]?.replace(rep2, ":") ?? "",
                        security: net[5] || "",
                        isSaved: root.savedConnectionNames.has(net[3])
                    };
                }).filter(n => n.ssid && n.ssid.length > 0);

                // Group networks by SSID and prioritize connected ones
                const networkMap = new Map();
                for (const network of allNetworks) {
                    const existing = networkMap.get(network.ssid);
                    if (!existing) {
                        networkMap.set(network.ssid, network);
                    } else {
                        // Prioritize active/connected networks
                        if (network.active && !existing.active) {
                            networkMap.set(network.ssid, network);
                        } else if (!network.active && !existing.active) {
                            // If both are inactive, keep the one with better signal
                            if (network.strength > existing.strength) {
                                networkMap.set(network.ssid, network);
                            }
                        }
                        // If existing is active and new is not, keep existing
                    }
                }

                const wifiNetworks = Array.from(networkMap.values());

                const rNetworks = root.wifiNetworks;

                const destroyed = rNetworks.filter(rn => !wifiNetworks.find(n => n.frequency === rn.frequency && n.ssid === rn.ssid && n.bssid === rn.bssid));
                for (const network of destroyed)
                    rNetworks.splice(rNetworks.indexOf(network), 1).forEach(n => n.destroy());

                for (const network of wifiNetworks) {
                    const match = rNetworks.find(n => n.frequency === network.frequency && n.ssid === network.ssid && n.bssid === network.bssid);
                    if (match) {
                        match.lastIpcObject = network;
                    } else {
                        rNetworks.push(apComp.createObject(root, {
                            lastIpcObject: network
                        }));
                    }
                }
            }
        }
    }

    Component {
        id: apComp

        WifiAccessPoint {}
    }
}
