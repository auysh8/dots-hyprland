import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

RippleButton {
    id: root
    Layout.fillHeight: true
    Layout.topMargin: Appearance.sizes.elevationMargin - Appearance.sizes.hyprlandGapsOut
    implicitWidth: implicitHeight - topInset - bottomInset
    buttonRadius: Appearance.rounding.full

    property var windows: []
    property int cycleIndex: -1

    function focusNextWindow() {
        const list = root.windows ?? [];
        if (list.length === 0)
            return false;
        root.cycleIndex = (root.cycleIndex + 1) % list.length;
        list[root.cycleIndex].activate();
        return true;
    }

    property real wheelAccum: 0
    property var wheelTarget: null

    Timer {
        id: wheelTargetReset
        interval: 600
        onTriggered: root.wheelTarget = null
    }

    WheelHandler {
        enabled: (Config.options.dock.scrollToCycleWindows ?? false) && (root.windows?.length ?? 0) > 0
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            root.wheelAccum += event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
            if (Math.abs(root.wheelAccum) < 120)
                return;
            const step = root.wheelAccum > 0 ? -1 : 1;
            root.wheelAccum = 0;
            const list = root.windows;
            let current = root.wheelTarget ? list.indexOf(root.wheelTarget) : -1;
            if (current < 0)
                current = list.findIndex(t => t.activated);
            const next = current < 0
                ? (step > 0 ? 0 : list.length - 1)
                : (current + step + list.length) % list.length;
            root.wheelTarget = list[next];
            wheelTargetReset.restart();
            root.cycleIndex = next;
            list[next].activate();
        }
    }

    background.implicitHeight: 50
}
