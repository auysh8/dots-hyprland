import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets

Item {
    id: root

    required property var sections
    signal navigateTo(string component, string targetLabel, string targetSection)

    implicitWidth: 320
    implicitHeight: 36

    property string query: searchInput.text.trim()
    property int selectedIndex: 0
    property var pageEntriesMap: ({})
    property int indexVersion: 0

    function focusSearch() {
        searchInput.forceActiveFocus();
        searchInput.selectAll();
    }

    function clearSearch() {
        searchInput.text = "";
        resultsPopup.close();
    }

    property var flatSubpages: {
        let list = [];
        if (!root.sections) return list;
        for (let i = 0; i < root.sections.length; i++) {
            const sec = root.sections[i];
            if (!sec || !sec.subpages) continue;
            for (let j = 0; j < sec.subpages.length; j++) {
                const sub = sec.subpages[j];
                const comp = sub.component || "";
                const slash = comp.lastIndexOf("/");
                const fileName = slash >= 0 ? comp.slice(slash + 1) : comp;
                list.push({
                    sectionGroup: sec.title || "",
                    pageName: sub.name || "",
                    pageIcon: sub.icon || "settings",
                    component: comp,
                    fileName: fileName
                });
            }
        }
        return list;
    }

    function parseQmlPage(pageMeta, content) {
        const entries = [];
        const seen = {};
        const addEntry = (label, section, keywords, isPage, isSection) => {
            const clean = (label || "").trim();
            if (!clean || clean.length < 2) return;
            const key = clean.toLowerCase() + "|" + (section || "").toLowerCase();
            if (seen[key]) {
                if (keywords) seen[key].keywords += " " + keywords;
                return;
            }
            const item = {
                label: clean,
                section: section || "",
                pageName: pageMeta.pageName,
                pageIcon: pageMeta.pageIcon,
                component: pageMeta.component,
                keywords: (keywords || "").toLowerCase(),
                isPage: !!isPage,
                isSection: !!isSection
            };
            seen[key] = item;
            entries.push(item);
        };

        addEntry(pageMeta.pageName, pageMeta.sectionGroup, "", true, false);

        if (!content) return entries;
        const lines = content.split(/\r?\n/);
        let currentSection = "";
        let inSectionHeader = false;
        let inTooltip = false;
        let tooltipDepth = 0;
        let lastEntry = null;

        const trRe = /(?:text|title|label)\s*:\s*Translation\.tr\(\s*"([^"]+)"/;
        const plainTitleRe = /^\s*title\s*:\s*"([^"]+)"/;

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];

            if (/StyledToolTip\s*\{/.test(line)) {
                inTooltip = true;
                tooltipDepth = 0;
            }
            if (inTooltip) {
                for (let c = 0; c < line.length; c++) {
                    if (line[c] === "{") tooltipDepth++;
                    else if (line[c] === "}") tooltipDepth--;
                }
                const tipMatch = line.match(trRe);
                if (tipMatch && lastEntry) {
                    lastEntry.keywords += " " + Translation.tr(tipMatch[1]).toLowerCase();
                }
                if (tooltipDepth <= 0) inTooltip = false;
                continue;
            }

            if (/ContentSection\s*\{/.test(line)) {
                inSectionHeader = true;
                continue;
            }

            const match = line.match(trRe) || (inSectionHeader ? line.match(plainTitleRe) : null);
            if (match) {
                const translated = Translation.tr(match[1]);
                if (inSectionHeader && /^\s*title\s*:/.test(line)) {
                    currentSection = translated;
                    inSectionHeader = false;
                    addEntry(currentSection, "", "", false, true);
                    lastEntry = entries[entries.length - 1];
                } else {
                    if (/^\s*(?:ConfigSwitch|ConfigSpinBox|ConfigSlider|ConfigComboBox|ConfigSelectionArray|ContentSubsectionLabel|GroupedList|ConfigRow)\b/.test(line)) {
                        inSectionHeader = false;
                    }
                    addEntry(translated, currentSection, "", false, false);
                    lastEntry = entries[entries.length - 1];
                }
            } else if (inSectionHeader && /\{/.test(line)) {
                inSectionHeader = false;
            }
        }
        return entries;
    }

    property var searchResults: {
        const _v = root.indexVersion;
        const q = root.query.toLowerCase();
        if (!q) return [];
        const tokens = q.split(/\s+/).filter(t => t.length > 0);
        const scored = [];

        for (let i = 0; i < root.flatSubpages.length; i++) {
            const comp = root.flatSubpages[i].component;
            const list = root.pageEntriesMap[comp];
            if (!list) continue;
            for (let j = 0; j < list.length; j++) {
                const entry = list[j];
                const labelLow = entry.label.toLowerCase();
                const sectionLow = entry.section.toLowerCase();
                const pageLow = entry.pageName.toLowerCase();
                const haystack = labelLow + " " + sectionLow + " " + pageLow + " " + entry.keywords;

                let allMatch = true;
                for (let t = 0; t < tokens.length; t++) {
                    if (haystack.indexOf(tokens[t]) === -1) {
                        allMatch = false;
                        break;
                    }
                }
                if (!allMatch) continue;

                let score = 0;
                if (labelLow === q) score += 100;
                else if (labelLow.startsWith(q)) score += 70;
                else if (labelLow.indexOf(q) !== -1) score += 45;
                else if (sectionLow.indexOf(q) !== -1) score += 25;
                else if (pageLow.indexOf(q) !== -1) score += 15;
                else score += 10;

                if (entry.isSection) score += 5;
                if (entry.isPage) score += 3;

                scored.push({ entry: entry, score: score });
            }
        }

        scored.sort((a, b) => b.score - a.score || a.entry.label.length - b.entry.label.length);
        return scored.slice(0, 12).map(s => s.entry);
    }

    onSearchResultsChanged: {
        root.selectedIndex = 0;
        if (root.query.length > 0 && searchInput.activeFocus) {
            if (!resultsPopup.opened) resultsPopup.open();
        } else {
            resultsPopup.close();
        }
    }

    function activateResult(index) {
        if (index < 0 || index >= root.searchResults.length) return;
        const item = root.searchResults[index];
        resultsPopup.close();
        searchInput.focus = false;
        root.navigateTo(item.component, item.isPage ? "" : item.label, item.section);
    }

    // Index all settings pages once on startup
    Repeater {
        model: root.flatSubpages
        Item {
            required property var modelData
            visible: false
            FileView {
                id: pageFile
                path: Quickshell.shellPath("modules/settings/" + modelData.fileName)
                onLoaded: {
                    const parsed = root.parseQmlPage(modelData, pageFile.text());
                    let nextMap = Object.assign({}, root.pageEntriesMap);
                    nextMap[modelData.component] = parsed;
                    root.pageEntriesMap = nextMap;
                    root.indexVersion++;
                }
            }
        }
    }

    Rectangle {
        id: fieldBg
        anchors.fill: parent
        radius: Appearance.rounding.full
        color: searchInput.activeFocus
            ? Appearance.m3colors.m3surfaceContainerHighest
            : Appearance.m3colors.m3surfaceContainerHigh

        Behavior on color { ColorAnimation { duration: 150 } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 8

            MaterialSymbol {
                text: "search"
                iconSize: 18
                color: searchInput.activeFocus
                    ? Appearance.m3colors.m3primary
                    : Appearance.colors.colSubtext
            }

            TextField {
                id: searchInput
                Layout.fillWidth: true
                Layout.fillHeight: true
                verticalAlignment: TextInput.AlignVCenter
                leftPadding: 0
                rightPadding: 0
                topPadding: 0
                bottomPadding: 0
                placeholderText: Translation.tr("Search settings… (Ctrl+F)")
                placeholderTextColor: Appearance.colors.colSubtext
                color: Appearance.colors.colOnLayer1
                selectedTextColor: Appearance.colors.colOnSecondaryContainer
                selectionColor: Appearance.colors.colSecondaryContainer
                font {
                    family: Appearance.font.family.main
                    pixelSize: Appearance.font.pixelSize.small
                    hintingPreference: Font.PreferFullHinting
                    variableAxes: Appearance.font.variableAxes.main
                }
                renderType: Text.NativeRendering
                background: Item {}

                onActiveFocusChanged: {
                    if (activeFocus && root.query.length > 0) {
                        resultsPopup.open();
                    }
                }

                Keys.onDownPressed: (event) => {
                    if (root.searchResults.length > 0) {
                        root.selectedIndex = (root.selectedIndex + 1) % root.searchResults.length;
                        event.accepted = true;
                    }
                }
                Keys.onUpPressed: (event) => {
                    if (root.searchResults.length > 0) {
                        root.selectedIndex = (root.selectedIndex - 1 + root.searchResults.length) % root.searchResults.length;
                        event.accepted = true;
                    }
                }
                Keys.onReturnPressed: (event) => {
                    if (root.searchResults.length > 0) {
                        root.activateResult(root.selectedIndex);
                        event.accepted = true;
                    }
                }
                Keys.onEnterPressed: (event) => {
                    if (root.searchResults.length > 0) {
                        root.activateResult(root.selectedIndex);
                        event.accepted = true;
                    }
                }
                Keys.onEscapePressed: (event) => {
                    if (searchInput.text.length > 0 || resultsPopup.opened) {
                        root.clearSearch();
                        searchInput.focus = false;
                        event.accepted = true;
                    }
                }
            }

            RippleButton {
                visible: searchInput.text.length > 0
                buttonRadius: Appearance.rounding.full
                implicitWidth: 22
                implicitHeight: 22
                onClicked: root.clearSearch()
                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    text: "close"
                    iconSize: 15
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }

    Popup {
        id: resultsPopup
        x: 0
        y: root.height + 6
        width: root.width
        padding: 8
        closePolicy: Popup.CloseOnPressOutsideParent | Popup.CloseOnEscape
        focus: false

        background: Rectangle {
            radius: Appearance.rounding.normal
            color: Appearance.m3colors.m3surfaceContainerHighest
        }

        contentItem: ColumnLayout {
            spacing: 2

            StyledText {
                visible: root.searchResults.length === 0
                Layout.fillWidth: true
                Layout.margins: 10
                horizontalAlignment: Text.AlignHCenter
                text: Translation.tr("No matching settings")
                color: Appearance.colors.colSubtext
                font.pixelSize: Appearance.font.pixelSize.small
            }

            ListView {
                id: resultsList
                visible: root.searchResults.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(contentHeight, 360)
                clip: true
                spacing: 2
                model: root.searchResults
                currentIndex: root.selectedIndex

                delegate: Rectangle {
                    id: resultRow
                    required property var modelData
                    required property int index

                    width: resultsList.width
                    height: 46
                    radius: Appearance.rounding.small
                    color: (index === root.selectedIndex || rowMouse.containsMouse)
                        ? Appearance.m3colors.m3secondaryContainer
                        : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10

                        MaterialSymbol {
                            text: modelData.pageIcon
                            iconSize: 18
                            color: (index === root.selectedIndex || rowMouse.containsMouse)
                                ? Appearance.m3colors.m3onSecondaryContainer
                                : Appearance.colors.colSubtext
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            StyledText {
                                Layout.fillWidth: true
                                text: modelData.label
                                elide: Text.ElideRight
                                font.pixelSize: Appearance.font.pixelSize.small
                                font.weight: Font.Medium
                                color: (index === root.selectedIndex || rowMouse.containsMouse)
                                    ? Appearance.m3colors.m3onSecondaryContainer
                                    : Appearance.colors.colOnLayer1
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: modelData.section
                                    ? (modelData.pageName + " › " + modelData.section)
                                    : modelData.pageName
                                elide: Text.ElideRight
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: (index === root.selectedIndex || rowMouse.containsMouse)
                                    ? Appearance.m3colors.m3onSecondaryContainer
                                    : Appearance.colors.colSubtext
                                opacity: 0.8
                            }
                        }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.selectedIndex = index
                        onClicked: root.activateResult(index)
                    }
                }
            }
        }
    }
}
