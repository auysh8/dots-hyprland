pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Options toolbar
Toolbar {
    id: root

    // Use a synchronizer on these
    property var action
    property var selectionMode
    // Signals
    signal dismiss()

    ToolbarTabBar {
        id: tabBar
        tabButtonList: [
            {"icon": "activity_zone", "name": Translation.tr("Rect")},
            {"icon": "gesture", "name": Translation.tr("Circle")},
            {"icon": "draw", "name": Translation.tr("Draw")}
        ]
        currentIndex: {
            if (root.selectionMode === RegionSelection.SelectionMode.Circle) return 1;
            if (root.selectionMode === RegionSelection.SelectionMode.Annotate) return 2;
            return 0;
        }
        onCurrentIndexChanged: {
            const newMode = currentIndex === 0
                ? RegionSelection.SelectionMode.RectCorners
                : (currentIndex === 1
                    ? RegionSelection.SelectionMode.Circle
                    : RegionSelection.SelectionMode.Annotate);
            if (root.selectionMode !== newMode) {
                root.selectionMode = newMode;
            }
        }
    }
}
