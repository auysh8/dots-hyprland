import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth

import qs.modules.ii.sidebarRight.quickToggles.androidStyle

AbstractQuickPanel {
    id: root
    property bool editMode: false
    Layout.fillWidth: true

    // Sizes
    implicitHeight: (editMode ? contentItem.implicitHeight : (usedRowsStaticLoader.item?.implicitHeight ?? 0)) + root.padding * 2
    Behavior on implicitHeight {
        animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
    }
    property real spacing: 6
    property real padding: 6
    readonly property real baseCellWidth: {
        const availableWidth = root.width - (root.padding * 2) - (root.spacing * (root.columns - 1))
        return Math.max(0, Math.floor(availableWidth / root.columns))
    }
    readonly property real baseCellHeight: 56

    // Toggles
    readonly property list<string> availableToggleTypes: ["network", "bluetooth", "idleInhibitor", "easyEffects", "nightLight", "darkMode", "cloudflareWarp", "gameMode", "screenSnip", "screenRecord", "colorPicker", "onScreenKeyboard", "mic", "audio", "notifications", "powerProfile","musicRecognition", "antiFlashbang"]
    readonly property int columns: Config.options.sidebar.quickToggles.android.columns
    readonly property list<var> toggles: Config.ready ? Config.options.sidebar.quickToggles.android.toggles : []

    function migrateRecorderToggle() {
        if (!Config.ready || Config.options.sidebar.quickToggles.android.recorderToggleMigrationDone) return;
        const androidConfig = Config.options.sidebar.quickToggles.android;
        if (!androidConfig.toggles.some(toggle => toggle?.type === "screenRecord")) {
            androidConfig.toggles.push({ "size": 1, "type": "screenRecord" });
        }
        androidConfig.recorderToggleMigrationDone = true;
    }

    Component.onCompleted: {
        migrateRecorderToggle()
        if (editMode) syncWorkingFromConfig()
    }
    Connections {
        target: Config
        function onReadyChanged() {
            root.migrateRecorderToggle()
            if (root.editMode && root.dragType === "") root.syncWorkingFromConfig()
        }
    }
    onEditModeChanged: {
        if (editMode) {
            syncWorkingFromConfig()
        } else {
            dragType = ""
            preDragToggles = []
            dragStartHeight = 0
        }
    }
    onTogglesChanged: {
        if (editMode && dragType === "") {
            syncWorkingFromConfig()
        }
    }
    readonly property list<var> toggleRows: toggleRowsForList(toggles)
    readonly property list<var> unusedToggles: {
        const types = availableToggleTypes.filter(type => !toggles.some(toggle => (toggle && toggle.type === type)))
        return types.map(type => { return { type: type, size: 1 } })
    }
    readonly property list<var> unusedToggleRows: toggleRowsForList(unusedToggles)

    property string dragType: ""
    property real dragCursorX: 0
    property real dragCursorY: 0
    property real dragPressOffsetX: 0
    property real dragPressOffsetY: 0
    property real dragStartHeight: 0
    property int lastSwapFromIdx: -1
    property real lastSwapX: -1
    property real lastSwapY: -1
    property var workingToggles: []
    property var preDragToggles: []
    property var stableEditItems: []
    property string _stableTypesKey: ""
    readonly property var editLayout: computeLayout(root.workingToggles)

    function cloneToggleList(list) {
        const arr = [];
        const len = list ? list.length : 0;
        for (let i = 0; i < len; i++) {
            if (!list[i] || !list[i].type) continue;
            arr.push({ type: list[i].type, size: list[i].size ?? 1 });
        }
        return arr;
    }

    function toggleListsEqual(a, b) {
        if (!a || !b || a.length !== b.length) return false;
        for (let i = 0; i < a.length; i++) {
            if (!a[i] || !b[i]) return false;
            if (a[i].type !== b[i].type || (a[i].size ?? 1) !== (b[i].size ?? 1)) return false;
        }
        return true;
    }

    function updateStableEditItems(list) {
        const types = [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].type) types.push(list[i].type);
        }
        types.sort();
        const key = types.join(",");
        if (key === root._stableTypesKey) return;
        root._stableTypesKey = key;
        const items = [];
        for (let i = 0; i < types.length; i++) {
            const t = types[i];
            const found = list.find(e => e && e.type === t);
            items.push({ type: t, size: found?.size ?? 1 });
        }
        root.stableEditItems = items;
    }

    function syncWorkingFromConfig() {
        const cloned = cloneToggleList(root.toggles);
        if (!toggleListsEqual(root.workingToggles, cloned)) {
            root.workingToggles = cloned;
        }
        updateStableEditItems(cloned);
    }

    function findWorkingIndex(type) {
        if (!type) return -1;
        for (let i = 0; i < root.workingToggles.length; i++) {
            if (root.workingToggles[i]?.type === type) return i;
        }
        return -1;
    }

    function computeLayout(togglesList) {
        const items = [];
        const byType = ({});
        const strideX = root.baseCellWidth + root.spacing;
        const strideY = root.baseCellHeight + root.spacing;
        let row = 0;
        let col = 0;
        const len = togglesList ? togglesList.length : 0;
        for (let i = 0; i < len; i++) {
            const t = togglesList[i];
            if (!t || !t.type) continue;
            const size = Math.max(1, Math.min(root.columns, t.size ?? 1));
            if (col > 0 && col + size > root.columns) {
                row += 1;
                col = 0;
            }
            const x = col * strideX;
            const y = row * strideY;
            const w = root.baseCellWidth * size + root.spacing * (size - 1);
            const h = root.baseCellHeight;
            const rect = { index: i, type: t.type, size: size, row: row, col: col, x: x, y: y, w: w, h: h };
            items.push(rect);
            byType[t.type] = rect;
            col += size;
        }
        const rowCount = items.length > 0 ? (row + 1) : 0;
        const height = rowCount > 0 ? (rowCount * root.baseCellHeight + (rowCount - 1) * root.spacing) : 0;
        return { items: items, byType: byType, rowCount: rowCount, height: height };
    }

    function moveArrayItem(list, fromIdx, toIdx) {
        const arr = cloneToggleList(list);
        if (fromIdx < 0 || fromIdx >= arr.length || toIdx < 0 || toIdx >= arr.length || fromIdx === toIdx)
            return arr;
        const moved = arr.splice(fromIdx, 1)[0];
        arr.splice(toIdx, 0, moved);
        return arr;
    }

    // Strict hit-test against actual rendered tile rects (used on press so empty space doesn't click a tile).
    function toggleTypeAt(x, y) {
        const items = root.editLayout.items;
        for (let i = 0; i < items.length; i++) {
            const it = items[i];
            if (x >= it.x && x <= it.x + it.w && y >= it.y && y <= it.y + it.h) {
                return it.type;
            }
        }
        return "";
    }

    // Forgiving drop-target resolver for dragging anywhere in the grid (including row ends & below last row).
    function dropTargetIndexAt(x, y, fromIdx) {
        const layout = root.editLayout;
        if (layout.items.length === 0 || fromIdx < 0) return -1;
        if (y >= layout.height + root.spacing * 0.5) return layout.items.length - 1;
        if (y < -root.spacing * 0.5) return 0;

        const strideY = root.baseCellHeight + root.spacing;
        const rowIdx = Math.max(0, Math.min(layout.rowCount - 1, Math.floor(Math.max(0, y) / strideY)));
        const rowItems = [];
        for (let i = 0; i < layout.items.length; i++) {
            if (layout.items[i].row === rowIdx) rowItems.push(layout.items[i]);
        }
        if (rowItems.length === 0) return -1;

        const lastInRow = rowItems[rowItems.length - 1];
        if (x > lastInRow.x + lastInRow.w) {
            return fromIdx <= lastInRow.index ? lastInRow.index : Math.min(layout.items.length - 1, lastInRow.index + 1);
        }

        const firstInRow = rowItems[0];
        if (x < firstInRow.x) {
            return fromIdx >= firstInRow.index ? firstInRow.index : Math.max(0, firstInRow.index - 1);
        }

        for (let i = 0; i < rowItems.length; i++) {
            const it = rowItems[i];
            const rightBound = (i < rowItems.length - 1) ? (rowItems[i + 1].x) : (it.x + it.w);
            if (x <= rightBound) {
                if (it.index === fromIdx) return fromIdx;
                const mid = it.x + it.w / 2;
                if (it.row === (layout.items[fromIdx]?.row ?? -1)) {
                    if (fromIdx < it.index) return x >= mid ? it.index : -1;
                    return x <= mid ? it.index : -1;
                }
                // Moving across rows: insert before or after hovered tile based on horizontal midpoint.
                if (x < mid) {
                    return fromIdx > it.index ? it.index : Math.max(0, it.index - 1);
                }
                return fromIdx < it.index ? it.index : Math.min(layout.items.length - 1, it.index + 1);
            }
        }
        return -1;
    }

    function removeToggleByType(type) {
        if (!type) return;
        const arr = cloneToggleList(root.workingToggles).filter(t => t.type !== type);
        root.workingToggles = arr;
        updateStableEditItems(arr);
        Config.options.sidebar.quickToggles.android.toggles = cloneToggleList(arr);
    }

    function resizeToggleByType(type) {
        if (!type) return;
        const arr = cloneToggleList(root.workingToggles);
        const idx = arr.findIndex(t => t.type === type);
        if (idx < 0) return;
        arr[idx].size = 3 - (arr[idx].size ?? 1);
        root.workingToggles = arr;
        Config.options.sidebar.quickToggles.android.toggles = cloneToggleList(arr);
    }

    function toggleRowsForList(togglesList) {
        var rows = [];
        var row = [];
        var totalSize = 0; // Total cols taken in current row
        for (var i = 0; i < togglesList.length; i++) {
            if (!togglesList[i]) continue;
            if (totalSize + togglesList[i].size > columns) {
                rows.push(row);
                row = [];
                totalSize = 0;
            }
            row.push(togglesList[i]);
            totalSize += togglesList[i].size;
        }
        if (row.length > 0) {
            rows.push(row);
        }
        return rows;
    }

    Column {
        id: contentItem
        anchors {
            fill: parent
            margins: root.padding
        }
        spacing: 12
        
        Loader {
            id: usedRowsStaticLoader
            active: !root.editMode
            visible: active
            sourceComponent: Column {
                spacing: root.spacing

                Repeater {
                    model: ScriptModel {
                        values: Array(root.toggleRows.length)
                    }
                    delegate: ButtonGroup {
                        id: toggleRowStatic
                        required property int index
                        property var modelData: root.toggleRows[index]
                        property int startingIndex: {
                            const rows = root.toggleRows;
                            let sum = 0;
                            for (let i = 0; i < index; i++) {
                                sum += rows[i].length;
                            }
                            return sum;
                        }
                        spacing: root.spacing

                        Repeater {
                            model: ScriptModel {
                                values: modelData ?? []
                                objectProp: "type"
                            }
                            delegate: AndroidToggleDelegateChooser {
                                startingIndex: toggleRowStatic.startingIndex
                                editMode: false
                                dragIndex: -1
                                dragType: ""
                                baseCellWidth: root.baseCellWidth
                                baseCellHeight: root.baseCellHeight
                                spacing: root.spacing
                                onOpenAudioOutputDialog: (sourceItem) => root.openAudioOutputDialog(sourceItem)
                                onOpenAudioInputDialog: (sourceItem) => root.openAudioInputDialog(sourceItem)
                                onOpenBluetoothDialog: (sourceItem) => root.openBluetoothDialog(sourceItem)
                                onOpenNightLightDialog: (sourceItem) => root.openNightLightDialog(sourceItem)
                                onOpenWifiDialog: (sourceItem) => root.openWifiDialog(sourceItem)
                            }
                        }
                    }
                }
            }
        }

        Loader {
            id: usedRowsEditLoader
            active: root.editMode
            visible: active
            sourceComponent: Item {
                id: usedRows
                width: contentItem.width
                height: root.editLayout.height
                implicitWidth: contentItem.width
                implicitHeight: root.editLayout.height
                property int clickIndex: -1
                property int childrenCount: usedTogglesRepeater.count

                Repeater {
                    id: usedTogglesRepeater
                    model: ScriptModel {
                        values: root.stableEditItems
                        objectProp: "type"
                    }
                    onItemAdded: (index, item) => {
                        if (!item || !item.buttonData) return;
                        const type = item.buttonData.type;
                        item.cellSize = Qt.binding(() => root.editLayout.byType[type]?.size ?? 1);
                        item.expandedSize = Qt.binding(() => (root.editLayout.byType[type]?.size ?? 1) > 1);
                        item.buttonIndex = Qt.binding(() => root.editLayout.byType[type]?.index ?? -1);
                        item.x = Qt.binding(() => {
                            if (item.isBeingDragged) {
                                const maxX = Math.max(0, usedRows.width - item.width);
                                return Math.max(0, Math.min(maxX, root.dragCursorX - root.dragPressOffsetX));
                            }
                            return root.editLayout.byType[type]?.x ?? 0;
                        });
                        item.y = Qt.binding(() => {
                            if (item.isBeingDragged) {
                                const maxY = Math.max(0, usedRows.height - item.height);
                                return Math.max(0, Math.min(maxY, root.dragCursorY - root.dragPressOffsetY));
                            }
                            return root.editLayout.byType[type]?.y ?? 0;
                        });
                    }
                    delegate: AndroidToggleDelegateChooser {
                        startingIndex: 0
                        editMode: root.editMode
                        dragIndex: -1
                        dragType: root.dragType
                        hideWhileDragging: false
                        dragCursorX: root.dragCursorX
                        dragCursorY: root.dragCursorY
                        dragPressOffsetX: root.dragPressOffsetX
                        dragPressOffsetY: root.dragPressOffsetY
                        baseCellWidth: root.baseCellWidth
                        baseCellHeight: root.baseCellHeight
                        spacing: root.spacing
                        onOpenAudioOutputDialog: (sourceItem) => root.openAudioOutputDialog(sourceItem)
                        onOpenAudioInputDialog: (sourceItem) => root.openAudioInputDialog(sourceItem)
                        onOpenBluetoothDialog: (sourceItem) => root.openBluetoothDialog(sourceItem)
                        onOpenNightLightDialog: (sourceItem) => root.openNightLightDialog(sourceItem)
                        onOpenWifiDialog: (sourceItem) => root.openWifiDialog(sourceItem)
                    }
                }
            }
        }

        FadeLoader {
            shown: root.editMode
            anchors {
                left: parent.left
                right: parent.right
                leftMargin: root.baseCellHeight / 2
                rightMargin: root.baseCellHeight / 2
            }
            sourceComponent: Rectangle {
                implicitHeight: 1
                color: Appearance.colors.colOutlineVariant
            }
        }

        FadeLoader {
            shown: root.editMode
            sourceComponent: Column {
                id: unusedRows
                spacing: root.spacing

                Repeater {
                    model: ScriptModel {
                        values: Array(root.unusedToggleRows.length)
                    }
                    delegate: ButtonGroup {
                        id: unusedToggleRow
                        required property int index
                        property var modelData: root.unusedToggleRows[index]
                        spacing: root.spacing

                        Repeater {
                            model: ScriptModel {
                                values: unusedToggleRow?.modelData ?? []
                                objectProp: "type"
                            }
                            delegate: AndroidToggleDelegateChooser {
                                startingIndex: -1
                                editMode: root.editMode
                                dragType: ""
                                baseCellWidth: root.baseCellWidth
                                baseCellHeight: root.baseCellHeight
                                spacing: root.spacing
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Edit-mode drag overlay ───────────────────────────────────────────────
    // Direct child of root so it floats above contentItem (z:100).
    // Positioned to exactly cover usedRows in root's coordinate space:
    //   contentItem has margins=root.padding, usedRows is contentItem's first child.
    // Intercepts all pointer events on the used-section buttons so drag, click,
    // and resize are all handled here. Unused-section buttons sit below this
    // overlay's height, so their own editModeInteraction MouseArea still fires.
    MouseArea {
        id: editDragOverlay
        z: 100
        x: root.padding
        y: root.padding
        width:  usedRowsEditLoader.item?.width ?? 0
        height: Math.max(usedRowsEditLoader.item?.height ?? 0, root.dragType !== "" ? root.dragStartHeight : 0)
        visible: root.editMode
        enabled: root.editMode
        hoverEnabled: true
        cursorShape: root.dragType !== "" ? Qt.ClosedHandCursor : Qt.OpenHandCursor

        property string sourceType:    ""
        property bool   dragActive:    false
        property real   pressX:        0
        property real   pressY:        0
        property int    pressedButton: Qt.NoButton
        readonly property real dragThreshold: 6

        function resetDragState() {
            root.dragType = ""
            root.dragCursorX = 0
            root.dragCursorY = 0
            root.dragPressOffsetX = 0
            root.dragPressOffsetY = 0
            root.dragStartHeight = 0
            root.lastSwapFromIdx = -1
            root.lastSwapX = -1
            root.lastSwapY = -1
            root.preDragToggles = []
            sourceType = ""
            dragActive = false
            pressedButton = Qt.NoButton
        }

        onPressed: (mouse) => {
            pressX        = mouse.x
            pressY        = mouse.y
            root.dragCursorX = mouse.x
            root.dragCursorY = mouse.y
            root.dragPressOffsetX = 0
            root.dragPressOffsetY = 0
            dragActive    = false
            pressedButton = mouse.button
            const hitType = root.toggleTypeAt(mouse.x, mouse.y)
            sourceType    = hitType
            const rect = hitType !== "" ? root.editLayout.byType[hitType] : null
            if (rect) {
                root.dragPressOffsetX = mouse.x - rect.x
                root.dragPressOffsetY = mouse.y - rect.y
            }
            if (mouse.button === Qt.RightButton && hitType !== "") {
                root.resizeToggleByType(hitType)
                sourceType = ""
            }
        }

        onPositionChanged: (mouse) => {
            if (!dragActive && pressedButton === Qt.LeftButton && sourceType !== "") {
                const dx = mouse.x - pressX
                const dy = mouse.y - pressY
                if (Math.hypot(dx, dy) > dragThreshold) {
                    dragActive = true
                    root.preDragToggles = root.cloneToggleList(root.workingToggles)
                    root.dragStartHeight = usedRowsEditLoader.item?.height ?? 0
                    root.dragType = sourceType
                }
            }
            if (dragActive && root.dragType !== "") {
                root.dragCursorX = mouse.x
                root.dragCursorY = mouse.y
                const fromIdx = root.findWorkingIndex(root.dragType)
                const targetIdx = root.dropTargetIndexAt(mouse.x, mouse.y, fromIdx)
                if (fromIdx >= 0 && targetIdx >= 0 && targetIdx !== fromIdx) {
                    const isImmediateReverse = (targetIdx === root.lastSwapFromIdx)
                    const distFromLastSwap = Math.hypot(mouse.x - root.lastSwapX, mouse.y - root.lastSwapY)
                    if (!isImmediateReverse || distFromLastSwap >= 14) {
                        root.lastSwapFromIdx = fromIdx
                        root.lastSwapX = mouse.x
                        root.lastSwapY = mouse.y
                        root.workingToggles = root.moveArrayItem(root.workingToggles, fromIdx, targetIdx)
                    }
                }
            }
        }

        onPressAndHold: {
            if (sourceType !== "" && !dragActive) {
                root.resizeToggleByType(sourceType)
                sourceType = ""   // suppress the upcoming release click
            }
        }

        onReleased: (mouse) => {
            if (dragActive && root.dragType !== "") {
                if (!root.toggleListsEqual(root.workingToggles, root.preDragToggles)) {
                    Config.options.sidebar.quickToggles.android.toggles = root.cloneToggleList(root.workingToggles)
                }
            } else if (!dragActive && mouse.button === Qt.LeftButton && sourceType !== "") {
                root.removeToggleByType(sourceType)
            }
            resetDragState()
        }

        onCanceled: {
            if (dragActive) {
                root.workingToggles = root.cloneToggleList(root.preDragToggles)
            }
            resetDragState()
        }

        // Consume wheel events — scroll-to-reorder is replaced by drag
        onWheel: (wheel) => wheel.accepted = true
    }
}
