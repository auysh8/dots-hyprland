import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    property bool isOverlay: false
    property int initialStep: 0
    signal closeRequested()

    // 0 = Choose provider, 1 = API key, 2 = Pick model
    property int step: initialStep
    property string selectedProviderId: Ai.currentProviderId && (Ai.currentProviderId in Ai.providers)
        ? Ai.currentProviderId
        : "openrouter"
    property var selectedProvider: Ai.providers[selectedProviderId]
    property bool showKey: false
    property string modelFilter: ""
    property bool freeOnlyFilter: false
    property string modelAccessError: ""
    property string verifyingModelId: ""

    readonly property var providerBadges: ({
        "openrouter": Translation.tr("Free & Paid"),
        "gemini": Translation.tr("Free tier"),
        "groq": Translation.tr("Ultra fast"),
        "cerebras": Translation.tr("Free tier"),
        "mistral": Translation.tr("Official"),
        "deepseek": Translation.tr("Reasoning"),
        "openai": Translation.tr("Official"),
        "ollama": Translation.tr("Local")
    })

    Component.onCompleted: {
        if (!KeyringStorage.loaded) {
            KeyringStorage.fetchKeyringData();
        }
        syncKeyInput();
        if (step === 2) {
            root.freeOnlyFilter = (root.selectedProviderId === "openrouter" && Ai.openRouterIsFreeTier);
            Qt.callLater(() => modelSearchInput.forceActiveFocus());
        }
    }

    onSelectedProviderIdChanged: {
        syncKeyInput();
        Ai.providerFetchError = "";
    }

    onStepChanged: {
        if (step === 1) {
            Qt.callLater(() => apiKeyInput.forceActiveFocus());
        } else if (step === 2) {
            root.freeOnlyFilter = (root.selectedProviderId === "openrouter" && Ai.openRouterIsFreeTier);
            Qt.callLater(() => modelSearchInput.forceActiveFocus());
        }
    }

    function syncKeyInput() {
        const p = Ai.providers[root.selectedProviderId];
        if (!p || !p.requires_key) {
            apiKeyInput.text = "";
            return;
        }
        apiKeyInput.text = Ai.apiKeys[p.key_id] ?? "";
    }

    function formatAccessError(message) {
        let text = (message ?? "").trim();
        if (/subscription|billing|budget|credits|payment/i.test(text)) {
            text += "\n" + Translation.tr("Enable billing for this provider or choose a different provider.");
        }
        return Translation.tr("Not available with your API key:\n%1").arg(text);
    }

    function selectModel(modelId) {
        if (root.verifyingModelId.length > 0) return;
        const access = Ai.modelAccessCache[modelId] ?? null;
        if (access?.status === "denied") {
            root.modelAccessError = root.formatAccessError(access?.message ?? "");
            return;
        }
        root.verifyingModelId = modelId;
        root.modelAccessError = "";
        Ai.verifyModelAccess(modelId, (allowed, message) => {
            root.verifyingModelId = "";
            if (!allowed) {
                root.modelAccessError = root.formatAccessError(message);
                return;
            }
            Persistent.states.ai.provider = root.selectedProviderId;
            Ai.currentProviderId = root.selectedProviderId;
            Ai.setModel(modelId, false, true);
            root.closeRequested();
        });
    }

    function chooseProvider(providerId) {
        root.selectedProviderId = providerId;
        root.modelFilter = "";
        Ai.providerFetchError = "";
        const p = Ai.providers[providerId];
        if (!p.requires_key) {
            Persistent.states.ai.provider = p.id;
            Ai.currentProviderId = p.id;
            Ai.fetchProviderModels(p.id);
            root.step = 2;
        } else {
            root.step = 1;
        }
    }

    function connectProvider() {
        const p = Ai.providers[root.selectedProviderId];
        if (!p) return;
        if (p.requires_key) {
            const cleanKey = apiKeyInput.text.replace(/\s+/g, "");
            if (cleanKey.length === 0) {
                Ai.providerFetchError = Translation.tr("Please enter an API key.");
                return;
            }
            Ai.setProviderApiKey(p.id, cleanKey);
        }
        Persistent.states.ai.provider = p.id;
        Ai.currentProviderId = p.id;
        Ai.fetchProviderModels(p.id, (ok, models) => {
            if (ok) {
                root.step = 2;
            }
        });
    }

    property var filteredModels: {
        const p = root.selectedProvider;
        if (!p) return [];
        const q = root.modelFilter.trim().toLowerCase();
        const result = [];
        for (let i = 0; i < Ai.modelList.length; i++) {
            const id = Ai.modelList[i];
            const m = Ai.models[id];
            if (!m) continue;
            const belongs = p.id === "ollama"
                ? m.endpoint === "http://localhost:11434/v1/chat/completions"
                : (m.key_id === p.key_id && m.endpoint !== "http://localhost:11434/v1/chat/completions");
            if (!belongs) continue;
            if (Ai.modelAccessCache[id]?.status === "denied") continue;
            if (p.id === "openrouter" && root.freeOnlyFilter && !(m.model ?? "").endsWith(":free")) {
                continue;
            }
            if (q.length === 0 || m.name.toLowerCase().includes(q) || m.model.toLowerCase().includes(q)) {
                result.push({ id: id, model: m });
            }
        }
        return result;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 12

        // Material 3 Top App Bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            IconToolbarButton {
                visible: root.step > 0
                Layout.fillHeight: false
                implicitWidth: 36
                implicitHeight: 36
                colBackground: Appearance.colors.colLayer2
                text: "arrow_back"
                onClicked: {
                    Ai.providerFetchError = "";
                    if (root.step === 2 && !(root.selectedProvider?.requires_key ?? true)) {
                        root.step = 0;
                    } else {
                        root.step = Math.max(0, root.step - 1);
                    }
                }
            }

            // Segmented step progress bar
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: 3
                    delegate: Rectangle {
                        required property int index
                        Layout.fillWidth: true
                        height: 4
                        radius: 2
                        color: root.step >= index
                            ? Appearance.m3colors.m3primary
                            : Appearance.colors.colLayer3
                        Behavior on color {
                            ColorAnimation { duration: 200 }
                        }
                    }
                }
            }

            IconToolbarButton {
                visible: root.isOverlay
                Layout.fillHeight: false
                implicitWidth: 36
                implicitHeight: 36
                colBackground: Appearance.colors.colLayer2
                text: "close"
                onClicked: root.closeRequested()
            }
        }

        // STEP 0: Material 3 Expressive Provider Grid
        ColumnLayout {
            visible: root.step === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 14

            // Hero Card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: heroCol.implicitHeight + 28
                radius: Appearance.rounding.large
                color: Appearance.colors.colLayer2

                ColumnLayout {
                    id: heroCol
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        margins: 16
                    }
                    spacing: 6

                    RowLayout {
                        spacing: 12

                        Rectangle {
                            implicitWidth: 44
                            implicitHeight: 44
                            radius: Appearance.rounding.normal
                            color: Appearance.m3colors.m3primaryContainer

                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "neurology"
                                iconSize: 24
                                color: Appearance.m3colors.m3onPrimaryContainer
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            StyledText {
                                Layout.fillWidth: true
                                text: root.isOverlay
                                    ? Translation.tr("Switch AI Provider")
                                    : Translation.tr("Welcome to Intelligence")
                                font.pixelSize: Appearance.font.pixelSize.large
                                font.weight: Font.DemiBold
                                color: Appearance.m3colors.m3onSurface
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: Translation.tr("Pick a provider to connect and load models")
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colSubtext
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }
            }

            // 2-Column Provider Cards
            GridView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                cellWidth: Math.floor(width / 2)
                cellHeight: 92
                model: Ai.providerOrder

                delegate: Item {
                    required property string modelData
                    readonly property var p: Ai.providers[modelData]
                    readonly property bool isCurrent: Ai.currentProviderId === modelData
                    readonly property bool hasKey: Ai.hasApiKeyForProvider(modelData)

                    width: GridView.view.cellWidth
                    height: GridView.view.cellHeight

                    RippleButton {
                        anchors.fill: parent
                        anchors.margins: 4
                        buttonRadius: Appearance.rounding.normal
                        colBackground: isCurrent
                            ? Appearance.m3colors.m3primaryContainer
                            : Appearance.colors.colLayer2
                        colBackgroundHover: isCurrent
                            ? Appearance.m3colors.m3primaryContainer
                            : Appearance.colors.colLayer2Hover

                        onClicked: root.chooseProvider(modelData)

                        contentItem: ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true

                                Rectangle {
                                    implicitWidth: 28
                                    implicitHeight: 28
                                    radius: Appearance.rounding.full
                                    color: isCurrent
                                        ? Appearance.m3colors.m3primary
                                        : Appearance.colors.colLayer3

                                    CustomIcon {
                                        anchors.centerIn: parent
                                        width: 16
                                        height: 16
                                        source: p.icon
                                        colorize: true
                                        color: isCurrent
                                            ? Appearance.m3colors.m3onPrimary
                                            : Appearance.m3colors.m3onSurface
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    visible: (p.requires_key && hasKey) || !p.requires_key
                                    implicitHeight: 20
                                    implicitWidth: badgeText.implicitWidth + 12
                                    radius: Appearance.rounding.full
                                    color: hasKey && p.requires_key
                                        ? Appearance.m3colors.m3secondaryContainer
                                        : Appearance.colors.colLayer3

                                    StyledText {
                                        id: badgeText
                                        anchors.centerIn: parent
                                        text: p.requires_key ? Translation.tr("Saved") : Translation.tr("Local")
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                        color: hasKey && p.requires_key
                                            ? Appearance.m3colors.m3onSecondaryContainer
                                            : Appearance.colors.colSubtext
                                    }
                                }

                                Rectangle {
                                    visible: p.requires_key && !hasKey
                                    implicitHeight: 20
                                    implicitWidth: tagText.implicitWidth + 12
                                    radius: Appearance.rounding.full
                                    color: Appearance.colors.colLayer3

                                    StyledText {
                                        id: tagText
                                        anchors.centerIn: parent
                                        text: root.providerBadges[modelData] ?? ""
                                        font.pixelSize: 10
                                        color: Appearance.colors.colSubtext
                                    }
                                }
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: p.name
                                elide: Text.ElideRight
                                font.pixelSize: Appearance.font.pixelSize.small
                                font.weight: Font.DemiBold
                                color: isCurrent
                                    ? Appearance.m3colors.m3onPrimaryContainer
                                    : Appearance.m3colors.m3onSurface
                            }
                        }
                    }
                }
            }
        }

        // STEP 1: Material 3 Connect API Key Screen
        ColumnLayout {
            visible: root.step === 1
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 16

            Item { Layout.preferredHeight: 16 }

            // Centered Provider Hero
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 64
                    implicitHeight: 64
                    radius: Appearance.rounding.large
                    color: Appearance.m3colors.m3primaryContainer

                    CustomIcon {
                        anchors.centerIn: parent
                        width: 32
                        height: 32
                        source: root.selectedProvider?.icon ?? "openrouter-symbolic"
                        colorize: true
                        color: Appearance.m3colors.m3onPrimaryContainer
                    }
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: Translation.tr("Connect %1").arg(root.selectedProvider?.name ?? "")
                    font.pixelSize: Appearance.font.pixelSize.larger
                    font.weight: Font.DemiBold
                    color: Appearance.m3colors.m3onSurface
                }

                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: root.selectedProvider?.description ?? ""
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtext
                    wrapMode: Text.WordWrap
                }
            }

            // Key Input Card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: keyCardCol.implicitHeight + 24
                radius: Appearance.rounding.large
                color: Appearance.colors.colLayer2

                ColumnLayout {
                    id: keyCardCol
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        margins: 14
                    }
                    spacing: 10

                    StyledText {
                        text: Translation.tr("API Key")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: Font.Medium
                        color: Appearance.colors.colSubtext
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 46
                        radius: Appearance.rounding.normal
                        color: Appearance.colors.colLayer1

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 8
                            spacing: 6

                            TextInput {
                                id: apiKeyInput
                                Layout.fillWidth: true
                                color: Appearance.m3colors.m3onSurface
                                selectionColor: Appearance.colors.colSecondaryContainer
                                selectedTextColor: Appearance.m3colors.m3onSecondaryContainer
                                font.pixelSize: Appearance.font.pixelSize.small
                                echoMode: root.showKey ? TextInput.Normal : TextInput.Password
                                clip: true
                                onAccepted: root.connectProvider()

                                StyledText {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    visible: apiKeyInput.text.length === 0
                                    text: Translation.tr("Paste your key here...")
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    color: Appearance.colors.colSubtext
                                }
                            }

                            IconToolbarButton {
                                Layout.fillHeight: false
                                implicitWidth: 32
                                implicitHeight: 32
                                colBackground: "transparent"
                                text: root.showKey ? "visibility_off" : "visibility"
                                onClicked: root.showKey = !root.showKey
                            }
                        }
                    }

                    StyledText {
                        visible: Ai.providerFetchError.length > 0
                        Layout.fillWidth: true
                        text: Ai.providerFetchError
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.m3colors.m3error
                        wrapMode: Text.WordWrap
                    }

                    RippleButton {
                        Layout.fillWidth: true
                        implicitHeight: 44
                        buttonRadius: Appearance.rounding.full
                        enabled: !Ai.fetchingProviderModels
                        toggled: true
                        onClicked: root.connectProvider()
                        contentItem: StyledText {
                            anchors.centerIn: parent
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: Ai.fetchingProviderModels
                                ? Translation.tr("Connecting & fetching models...")
                                : Translation.tr("Continue")
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.DemiBold
                            color: Appearance.m3colors.m3onPrimary
                        }
                    }
                }
            }

            // Secondary tonal button to get key
            RippleButtonWithIcon {
                visible: (root.selectedProvider?.key_get_link ?? "").length > 0
                Layout.alignment: Qt.AlignHCenter
                implicitHeight: 38
                buttonRadius: Appearance.rounding.full
                colBackground: Appearance.colors.colLayer2
                materialIcon: "open_in_new"
                mainText: Translation.tr("Get %1 API key").arg(root.selectedProvider?.name ?? "")
                onClicked: Qt.openUrlExternally(root.selectedProvider.key_get_link)
            }

            Item { Layout.fillHeight: true }
        }

        // STEP 2: Material 3 Model Picker Screen
        ColumnLayout {
            visible: root.step === 2
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                StyledText {
                    text: Translation.tr("Choose a model")
                    font.pixelSize: Appearance.font.pixelSize.large
                    font.weight: Font.DemiBold
                    color: Appearance.m3colors.m3onSurface
                }

                StyledText {
                    text: Translation.tr("%1 • %2 models available")
                        .arg(root.selectedProvider?.name ?? "")
                        .arg(root.filteredModels.length)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }

            // Pill Search Bar + Free-only toggle
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                ToolbarTextField {
                    id: modelSearchInput
                    Layout.fillWidth: true
                    Layout.fillHeight: false
                    implicitHeight: 40
                    colBackground: Appearance.colors.colLayer2
                    placeholderText: Translation.tr("Search models (e.g. free, flash, llama)...")
                    onTextChanged: root.modelFilter = text
                }

                ToolbarButton {
                    id: freeFilterBtn
                    visible: root.selectedProviderId === "openrouter"
                    Layout.fillHeight: false
                    implicitHeight: 40
                    horizontalPadding: 14
                    toggled: root.freeOnlyFilter
                    colBackground: Appearance.colors.colLayer2
                    onClicked: root.freeOnlyFilter = !root.freeOnlyFilter
                    contentItem: StyledText {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: Translation.tr("Free")
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.Medium
                        color: freeFilterBtn.toggled ? Appearance.m3colors.m3onPrimary : Appearance.m3colors.m3onSurface
                    }
                    StyledToolTip {
                        text: Translation.tr("Show only free-tier models")
                    }
                }
            }

            StyledText {
                visible: root.modelAccessError.length > 0
                Layout.fillWidth: true
                text: root.modelAccessError
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.m3colors.m3error
                wrapMode: Text.WordWrap
            }

            StyledText {
                visible: root.filteredModels.length === 0
                Layout.fillWidth: true
                Layout.topMargin: 16
                horizontalAlignment: Text.AlignHCenter
                text: Translation.tr("No models available with this API key.\nEnable billing on the provider dashboard or choose another provider.")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
                wrapMode: Text.WordWrap
            }

            StyledListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                popin: false
                model: root.filteredModels

                delegate: RippleButton {
                    id: modelRow
                    required property var modelData
                    readonly property bool isCurrent: Ai.currentModelId === modelData.id
                    readonly property bool isFree: (modelData.model.model ?? "").endsWith(":free")
                    readonly property var access: Ai.modelAccessCache[modelData.id] ?? null
                    readonly property bool isDenied: access?.status === "denied"
                    readonly property bool checking: root.verifyingModelId === modelData.id

                    width: ListView.view.width
                    implicitHeight: 54
                    buttonRadius: Appearance.rounding.normal
                    colBackground: isCurrent
                        ? Appearance.m3colors.m3primaryContainer
                        : Appearance.colors.colLayer2
                    colBackgroundHover: isCurrent
                        ? Appearance.m3colors.m3primaryContainer
                        : Appearance.colors.colLayer2Hover

                    onClicked: root.selectModel(modelData.id)

                    contentItem: RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 12
                        spacing: 10

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                spacing: 6
                                StyledText {
                                    Layout.fillWidth: true
                                    text: modelData.model.name
                                    elide: Text.ElideRight
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    font.weight: Font.DemiBold
                                    color: isCurrent
                                        ? Appearance.m3colors.m3onPrimaryContainer
                                        : Appearance.m3colors.m3onSurface
                                }
                                Rectangle {
                                    visible: isFree
                                    implicitHeight: 18
                                    implicitWidth: freeLbl.implicitWidth + 10
                                    radius: Appearance.rounding.full
                                    color: Appearance.m3colors.m3secondaryContainer
                                    StyledText {
                                        id: freeLbl
                                        anchors.centerIn: parent
                                        text: "FREE"
                                        font.pixelSize: Appearance.font.pixelSize.smallest
                                        font.weight: Font.Bold
                                        color: Appearance.m3colors.m3onSecondaryContainer
                                    }
                                }

                                Rectangle {
                                    visible: modelRow.isDenied
                                    implicitHeight: 18
                                    implicitWidth: deniedLbl.implicitWidth + 10
                                    radius: Appearance.rounding.full
                                    color: Appearance.m3colors.m3errorContainer
                                    StyledText {
                                        id: deniedLbl
                                        anchors.centerIn: parent
                                        text: Translation.tr("UNAVAILABLE")
                                        font.pixelSize: Appearance.font.pixelSize.smallest
                                        font.weight: Font.Bold
                                        color: Appearance.m3colors.m3onErrorContainer
                                    }
                                }
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: modelData.model.model
                                elide: Text.ElideRight
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtext
                            }
                        }

                        MaterialSymbol {
                            visible: !modelRow.checking
                            text: isCurrent ? "check_circle" : (modelRow.isDenied ? "block" : "chevron_right")
                            iconSize: 20
                            color: isCurrent
                                ? Appearance.m3colors.m3primary
                                : (modelRow.isDenied ? Appearance.m3colors.m3error : Appearance.colors.colSubtext)
                        }

                        MaterialSymbol {
                            visible: modelRow.checking
                            text: "progress_activity"
                            iconSize: 20
                            color: Appearance.colors.colSubtext
                            RotationAnimation on rotation {
                                running: modelRow.checking
                                from: 0
                                to: 360
                                duration: 900
                                loops: Animation.Infinite
                            }
                        }
                    }
                }
            }
        }
    }
}
