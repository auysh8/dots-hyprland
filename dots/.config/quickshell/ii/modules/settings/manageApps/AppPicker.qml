pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

// A field naming an app, and a popup to choose another one. Given a role, the
// apps offered are the ones that can do that job, best fit first; given none,
// every app on the machine.
Item {
    id: picker

    // The job being filled, as scripts/apps/default-apps.sh names it. Empty
    // offers everything installed.
    property string roleKey: ""
    // The app shown in the field, by desktop id.
    property string currentId: ""
    property string placeholderText: Translation.tr("Choose an app")
    // Shown instead of an app icon when the field stands for an action rather
    // than a current choice.
    property string fieldIcon: ""
    property bool busy: false

    signal picked(string entryId)

    implicitHeight: 40

    function entryFor(entryId) {
        // byId() is a plain call and registers no dependency, so a binding
        // through it would keep whatever it got while the catalog was still
        // filling in: the raw id in place of the app's name, for the life of
        // the page. Reading the entry list makes the catalog itself the
        // dependency. The value, not its length: a rescan after a .desktop
        // file changes replaces the entries while the count stays put.
        DesktopEntries.applications.values;
        if (!entryId || entryId.length === 0) return null;
        return DesktopEntries.byId(entryId) ?? DesktopEntries.heuristicLookup(entryId);
    }

    function nameFor(entryId) {
        const entry = picker.entryFor(entryId);
        if (entry && entry.name.length > 0) {
            const executable = entry.command[0]?.split("/").pop();
            return picker.roleKey === "browser" && executable === "flatpak" ? `${entry.name} (Flatpak)` : entry.name;
        }
        // A default set by something else can name an app that is no longer
        // installed. Saying the id is more use than saying nothing.
        return entryId ?? "";
    }

    function iconFor(entryId) {
        const entry = picker.entryFor(entryId);
        const name = (entry?.icon && entry.icon.length > 0) ? entry.icon : AppSearch.guessIcon(entryId);
        return Quickshell.iconPath(name, "application-x-executable");
    }

    // Every app the machine has, for the "show everything" case and as the
    // fallback when a role's own list comes back empty. Quickshell's list
    // already leaves out NoDisplay entries and holds one entry per id.
    readonly property var allEntries: DesktopEntries.applications.values.map(entry => ({ id: entry.id, rank: 1 }))

    // Pre-scanned candidates from DefaultApps, so opening the popup is instant.
    readonly property var roleCandidates: picker.roleKey.length > 0 ? DefaultApps.candidatesFor(picker.roleKey) : []
    readonly property bool candidatesLoaded: picker.roleKey.length === 0 || DefaultApps.candidatesLoaded

    // Worked out only while the list is open: a page holds a picker per role.
    readonly property var offeredEntries: {
        if (!popup.visible) return [];
        const base = (picker.roleKey.length === 0 || showAllSwitch.checked || (picker.candidatesLoaded && picker.roleCandidates.length === 0))
            ? picker.allEntries
            : picker.roleCandidates;
        const query = searchField.text.trim().toLowerCase();
        const rows = base.map(item => ({
            id: item.id,
            rank: item.rank,
            name: picker.nameFor(item.id),
        }));
        const matching = query.length === 0 ? rows : rows.filter(row =>
            row.name.toLowerCase().includes(query) || row.id.toLowerCase().includes(query));
        matching.sort((a, b) => a.rank !== b.rank ? a.rank - b.rank : a.name.localeCompare(b.name));
        return matching;
    }

    // Show the list where there is room for it: a row near the bottom of a page
    // drops upward rather than getting a sliver.
    function openList() {
        searchField.text = "";
        showAllSwitch.checked = false;
        if (picker.roleKey.length > 0 && !DefaultApps.candidatesLoaded) {
            DefaultApps.refreshCandidates();
        }
        const overlay = Overlay.overlay;
        const topY = field.mapToItem(overlay, 0, 0).y;
        const overlayHeight = overlay ? overlay.height : 750;
        const spaceBelow = overlayHeight - (topY + field.height) - 8;
        const spaceAbove = topY - 8;
        popup.dropUp = spaceBelow < 300 && spaceAbove > spaceBelow;
        popup.listHeight = Math.max(180, Math.min(360, popup.dropUp ? spaceAbove : spaceBelow));
        popup.open();
    }

    Rectangle {
        id: field
        anchors.fill: parent
        radius: popup.visible ? Appearance.rounding.small : height / 2
        color: {
            if (picker.busy) return Appearance.colors.colSecondaryContainer;
            if (fieldArea.pressed) return Appearance.colors.colSecondaryContainerActive;
            if (fieldArea.containsMouse || popup.visible) return Appearance.colors.colSecondaryContainerHover;
            return Appearance.colors.colSecondaryContainer;
        }
        opacity: picker.busy ? 0.6 : 1

        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
        Behavior on radius {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 12
            spacing: 8

            MaterialSymbol {
                visible: picker.fieldIcon.length > 0
                text: picker.fieldIcon
                iconSize: Appearance.font.pixelSize.larger
                color: Appearance.colors.colOnSecondaryContainer
            }

            IconImage {
                visible: picker.fieldIcon.length === 0 && picker.currentId.length > 0
                implicitSize: 22
                source: picker.currentId.length > 0 ? picker.iconFor(picker.currentId) : ""
            }

            StyledText {
                Layout.fillWidth: true
                text: picker.currentId.length > 0 ? picker.nameFor(picker.currentId) : picker.placeholderText
                color: picker.currentId.length > 0
                    ? Appearance.colors.colOnSecondaryContainer
                    : Appearance.colors.colSubtext
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
            }

            MaterialSymbol {
                text: "keyboard_arrow_down"
                iconSize: Appearance.font.pixelSize.larger
                color: Appearance.colors.colOnSecondaryContainer
                rotation: popup.visible ? 180 : 0
                Behavior on rotation {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
            }
        }

        MouseArea {
            id: fieldArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: !picker.busy
            cursorShape: Qt.PointingHandCursor
            onClicked: picker.openList()
        }
    }

    Popup {
        id: popup
        property bool dropUp: false
        property real listHeight: 360
        y: dropUp ? -(height + 6) : (field.height + 6)
        width: Math.max(field.width, 320)
        x: field.width - width
        height: listHeight
        padding: 10
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        transformOrigin: dropUp ? Item.BottomRight : Item.TopRight
        onOpened: {
            optionList.currentIndex = -1;
            searchField.forceActiveFocus();
        }

        enter: Transition {
            ParallelAnimation {
                NumberAnimation {
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: Appearance.animation.elementMoveFast.duration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                }
                NumberAnimation {
                    property: "scale"
                    from: 0.94
                    to: 1.0
                    duration: Appearance.animation.elementMoveSmall.duration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.animation.elementMoveSmall.bezierCurve
                }
            }
        }

        exit: Transition {
            ParallelAnimation {
                NumberAnimation {
                    property: "opacity"
                    to: 0
                    duration: Appearance.animation.elementMoveFast.duration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                }
                NumberAnimation {
                    property: "scale"
                    to: 0.96
                    duration: Appearance.animation.elementMoveFast.duration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                }
            }
        }

        background: Item {
            StyledRectangularShadow { target: popupBackground }
            Rectangle {
                id: popupBackground
                anchors.fill: parent
                radius: Appearance.rounding.large
                color: Appearance.m3colors.m3surfaceContainerHigh
                border.width: 1
                border.color: ColorUtils.transparentize(Appearance.m3colors.m3outlineVariant, 0.5)
            }
        }

        contentItem: ColumnLayout {
            spacing: 8

            MaterialTextField {
                id: searchField
                Layout.fillWidth: true
                leadingIcon: "search"
                clearable: true
                cornerRadius: Appearance.rounding.full
                colBackground: Appearance.m3colors.m3surfaceContainerHighest
                colBackgroundHover: Appearance.colors.colSurfaceContainerHighestHover
                colBackgroundFocused: Appearance.m3colors.m3surfaceContainerHighest
                placeholderText: Translation.tr("Search apps…")

                onTextChanged: optionList.currentIndex = text.length > 0 && optionList.count > 0 ? 0 : -1

                Keys.onDownPressed: event => {
                    if (optionList.count > 0) {
                        optionList.currentIndex = (optionList.currentIndex + 1) % optionList.count;
                        optionList.positionViewAtIndex(optionList.currentIndex, ListView.Contain);
                        event.accepted = true;
                    }
                }
                Keys.onUpPressed: event => {
                    if (optionList.count > 0) {
                        optionList.currentIndex = (optionList.currentIndex - 1 + optionList.count) % optionList.count;
                        optionList.positionViewAtIndex(optionList.currentIndex, ListView.Contain);
                        event.accepted = true;
                    }
                }
                Keys.onReturnPressed: event => {
                    const idx = optionList.currentIndex >= 0 ? optionList.currentIndex : (optionList.count > 0 ? 0 : -1);
                    if (idx >= 0) {
                        const chosen = picker.offeredEntries[idx];
                        if (chosen) {
                            popup.close();
                            picker.picked(chosen.id);
                            event.accepted = true;
                        }
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                StyledText {
                    anchors.centerIn: parent
                    visible: !picker.candidatesLoaded && picker.offeredEntries.length === 0
                    text: Translation.tr("Looking for apps…")
                    color: Appearance.colors.colSubtext
                }

                StyledText {
                    anchors.centerIn: parent
                    visible: picker.candidatesLoaded && picker.offeredEntries.length === 0
                    text: Translation.tr("No matching apps")
                    color: Appearance.colors.colSubtext
                }

                StyledListView {
                    id: optionList
                    anchors.fill: parent
                    clip: true
                    spacing: 4
                    animateAppearance: false
                    model: picker.offeredEntries

                    delegate: Rectangle {
                        id: option
                        required property var modelData
                        required property int index
                        readonly property bool isSelected: option.modelData.id === picker.currentId
                        readonly property bool isHighlighted: optionList.currentIndex === option.index
                        width: ListView.view.width
                        implicitHeight: 44
                        radius: isSelected ? Appearance.rounding.full : Appearance.rounding.small
                        color: {
                            if (isSelected) {
                                return optionArea.pressed
                                    ? Appearance.colors.colSecondaryContainerActive
                                    : (optionArea.containsMouse ? Appearance.colors.colSecondaryContainerHover : Appearance.colors.colSecondaryContainer);
                            }
                            if (optionArea.pressed) return Appearance.colors.colLayer3Active;
                            if (optionArea.containsMouse || isHighlighted) return Appearance.colors.colLayer3Hover;
                            return "transparent";
                        }

                        Behavior on color {
                            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                        }
                        Behavior on radius {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            IconImage {
                                implicitSize: 26
                                source: picker.iconFor(option.modelData.id)
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: option.modelData.name
                                color: option.isSelected
                                    ? Appearance.colors.colOnSecondaryContainer
                                    : Appearance.colors.colOnLayer1
                                elide: Text.ElideRight
                                verticalAlignment: Text.AlignVCenter
                            }
                            MaterialSymbol {
                                visible: option.isSelected
                                text: "check"
                                iconSize: Appearance.font.pixelSize.large
                                color: Appearance.colors.colOnSecondaryContainer
                            }
                        }

                        MouseArea {
                            id: optionArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                popup.close();
                                picker.picked(option.modelData.id);
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: picker.roleKey.length > 0
                Layout.fillWidth: true
                implicitHeight: 1
                color: ColorUtils.transparentize(Appearance.m3colors.m3outlineVariant, 0.5)
            }

            ConfigSwitch {
                id: showAllSwitch
                visible: picker.roleKey.length > 0
                Layout.fillWidth: true
                text: Translation.tr("Show every app")
                checked: false
            }
        }
    }
}
