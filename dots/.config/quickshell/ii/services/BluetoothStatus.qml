pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property int _deviceChangeRevision: 0

    function _notifyDeviceChange() {
        _deviceChangeCoalesceTimer.stop();
        _deviceChangeRevision++;
    }

    function _scheduleDeviceChange() {
        if (!_deviceChangeCoalesceTimer.running)
            _deviceChangeCoalesceTimer.start();
    }

    Timer {
        id: _deviceChangeCoalesceTimer
        interval: 150
        repeat: false
        onTriggered: root._deviceChangeRevision++
    }

    Connections {
        target: Bluetooth
        function onDefaultAdapterChanged() {
            root._notifyDeviceChange();
        }
    }

    Connections {
        target: Bluetooth.defaultAdapter
        function onEnabledChanged() {
            root._notifyDeviceChange();
        }
        function onStateChanged() {
            root._notifyDeviceChange();
        }
    }

    Instantiator {
        model: Bluetooth.adapters
        onObjectAdded: root._notifyDeviceChange()
        onObjectRemoved: root._notifyDeviceChange()
    }

    Instantiator {
        model: Bluetooth.devices
        delegate: Component {
            QtObject {
                required property BluetoothDevice modelData
                property Connections _conn: Connections {
                    target: modelData
                    function onConnectedChanged() { root._notifyDeviceChange(); }
                    function onPairedChanged() { root._notifyDeviceChange(); }
                    function onNameChanged() { root._scheduleDeviceChange(); }
                }
            }
        }
        onObjectAdded: root._scheduleDeviceChange()
        onObjectRemoved: root._scheduleDeviceChange()
    }

    readonly property bool available: {
        _deviceChangeRevision;
        return Bluetooth.adapters.values.length > 0;
    }
    readonly property bool enabled: {
        _deviceChangeRevision;
        return (Bluetooth.defaultAdapter?.enabled ?? false) || connected;
    }
    readonly property BluetoothDevice firstActiveDevice: {
        _deviceChangeRevision;
        return (Bluetooth.defaultAdapter?.devices.values.find(device => device.connected)
            ?? Bluetooth.devices.values.find(device => device.connected)
            ?? null);
    }
    readonly property int activeDeviceCount: {
        _deviceChangeRevision;
        const count = Bluetooth.defaultAdapter?.devices.values.filter(device => device.connected).length ?? 0;
        return count > 0 ? count : (Bluetooth.devices.values.filter(device => device.connected).length ?? 0);
    }
    readonly property bool connected: {
        _deviceChangeRevision;
        return (firstActiveDevice !== null) || Bluetooth.devices.values.some(d => d.connected);
    }

    // An rfkill soft block sits underneath BlueZ, and an adapter under one
    // cannot be powered on: the assignment goes through, nothing is raised, and
    // the switch that made it springs back by itself. Every control offering to
    // turn Bluetooth on comes through here, so the block is lifted first and the
    // adapter asked again once rfkill has answered.
    //
    // Power is asked for before the unblock as well, so a machine where rfkill
    // is absent or refuses behaves exactly as it did.
    //
    // Turning Bluetooth off leaves any block alone. The switch offers to stop
    // this machine using Bluetooth, not to hold the radio down for everything
    // else on it, and a block laid here would outlive the shell.
    property bool wantEnabled: false

    function setEnabled(on) {
        const adapter = Bluetooth.defaultAdapter;
        if (!adapter)
            return;
        root.wantEnabled = on;
        adapter.enabled = on;
        if (on && !radioUnblock.running)
            radioUnblock.running = true;
    }

    function toggle() {
        root.setEnabled(!root.enabled);
    }

    function toggleBluetooth(enable) {
        if (enable === undefined) {
            root.toggle();
        } else {
            root.setEnabled(enable);
        }
    }

    function connectDevice(device) {
        if (!device)
            return;
        device.trusted = true;
        device.connect();
    }

    function disconnectDevice(device) {
        if (!device)
            return;
        device.disconnect();
    }

    Process {
        id: radioUnblock
        command: ["rfkill", "unblock", "bluetooth"]
        // Asked again rather than assumed: the unblock takes long enough to lose
        // a race against someone turning Bluetooth straight back off, and an
        // answer arriving late must not overrule them.
        onExited: {
            if (root.wantEnabled && Bluetooth.defaultAdapter)
                Bluetooth.defaultAdapter.enabled = true;
        }
    }

    // BlueZ restores the adapter state at login but does not request a new
    // connection to remembered devices. Ask trusted audio devices once during
    // shell startup, after bluetoothd has had a chance to populate the device
    // list.

    function reconnectTrustedAudioDevicesAtStartup() {
        startupReconnectTimer.restart();
    }

    function isAudioDevice(device) {
        return (device.icon ?? "").toLowerCase().includes("audio");
    }

    Timer {
        id: startupReconnectTimer
        interval: 4000
        repeat: false

        onTriggered: {
            for (const device of Bluetooth.devices.values) {
                if (device.trusted && isAudioDevice(device) && !device.connected)
                    device.connect();
            }
        }
    }

    function sortFunction(a, b) {
        // Ones with meaningful names before MAC addresses
        const macRegex = /^([0-9A-Fa-f]{2}-){5}[0-9A-Fa-f]{2}$/;
        const aIsMac = macRegex.test(a.name);
        const bIsMac = macRegex.test(b.name);
        if (aIsMac !== bIsMac)
            return aIsMac ? 1 : -1;

        // Alphabetical by name
        return (a.name || "").localeCompare(b.name || "");
    }

    property list<var> connectedDevices: {
        _deviceChangeRevision;
        return Bluetooth.devices.values.filter(d => d.connected).sort(sortFunction);
    }
    property list<var> pairedButNotConnectedDevices: {
        _deviceChangeRevision;
        return Bluetooth.devices.values.filter(d => d.paired && !d.connected).sort(sortFunction);
    }
    property list<var> unpairedDevices: {
        _deviceChangeRevision;
        return Bluetooth.devices.values.filter(d => !d.paired && !d.connected).sort(sortFunction);
    }
    property list<var> friendlyDeviceList: [
        ...connectedDevices,
        ...pairedButNotConnectedDevices,
        ...unpairedDevices
    ]
}
