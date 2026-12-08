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

    readonly property bool recording: root.action === RegionSelection.SnipAction.Record || root.action === RegionSelection.SnipAction.RecordWithSound
    readonly property var screenshotActions: [
        {"icon": "content_copy", "tip": Translation.tr("Copy to clipboard (right click to annotate)"), "action": RegionSelection.SnipAction.Copy},
        {"icon": "edit", "tip": Translation.tr("Annotate"), "action": RegionSelection.SnipAction.Edit},
        {"icon": "image_search", "tip": Translation.tr("Search with Google Lens"), "action": RegionSelection.SnipAction.Search},
        {"icon": "document_scanner", "tip": Translation.tr("Recognize text"), "action": RegionSelection.SnipAction.CharRecognition},
        {"icon": "qr_code_scanner", "tip": Translation.tr("Scan QR code"), "action": RegionSelection.SnipAction.QrCode}
    ]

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

    Rectangle {
        visible: !root.recording
        Layout.alignment: Qt.AlignVCenter
        implicitWidth: 1
        implicitHeight: 24
        color: Appearance.colors.colOutlineVariant
    }

    Repeater {
        model: root.recording ? [] : root.screenshotActions
        delegate: IconToolbarButton {
            required property var modelData
            text: modelData.icon
            toggled: root.action === modelData.action
            onClicked: root.action = modelData.action
            StyledToolTip {
                text: modelData.tip
            }
        }
    }
}
