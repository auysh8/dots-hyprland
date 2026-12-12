pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.common
import qs.services

/**
 * Owns the AI-generated wallpaper/clock quote.
 *
 * Keeps the current quote in Persistent.states.backgroundQuote so it survives
 * reloads, and regenerates it on wallpaper change (or on demand). Falls back to
 * the configured static quote when AI generation is disabled or unavailable.
 */
Singleton {
    id: root

    readonly property var options: Config.options?.background?.widgets?.clock?.quote
    readonly property bool enabled: options?.aiGenerated ?? false
    readonly property string staticText: options?.text ?? ""
    readonly property string topic: (options?.aiPrompt ?? "").trim()

    property string generatedText: ""
    property bool generating: false
    property real lastRequestAt: 0

    readonly property string displayText: {
        // When AI generation is off, always show the user's static quote.
        // A persisted AI quote must not override it.
        if (!enabled)
            return staticText;
        if (generatedText.length > 0)
            return generatedText;
        if (generating)
            return "…";
        return staticText;
    }

    function cleanQuote(text) {
        if (!text)
            return "";
        let lines = String(text).split("\n").map(line => line.trim()).filter(line => line.length > 0);
        let result = lines.length > 0 ? lines[0] : "";
        result = result.replace(/^["'“”]+|["'“”]+$/g, "").trim();
        // Never surface API/error output as a quote.
        if (result.length === 0
                || result.includes("<")
                || result.startsWith("{")
                || /\*\*Error|Error [0-9]|"error"|API key not valid/i.test(result))
            return "";
        if (result.length > 160)
            result = result.slice(0, 160).trim();
        return result;
    }

    function generate(force) {
        if (!enabled || generating)
            return;
        if (!force && generatedText.length > 0)
            return;
        if (!Ai.currentModelHasApiKey)
            return;

        // Throttle: a fast wallpaper slideshow should not spam the API.
        const now = Date.now();
        if (now - lastRequestAt < 4000)
            return;
        lastRequestAt = now;

        generating = true;
        const subject = topic.length > 0 ? topic : "life, time, or the present moment";
        const systemPrompt = "You write short, original, evocative quotes for a desktop clock. Reply with only the quote text, with no quotation marks and no attribution.";
        const userPrompt = "Write one short, original, thoughtful quote about " + subject + ". Maximum 18 words. Reply with only the quote.";

        Ai.generateOneShot(userPrompt, systemPrompt, function(text) {
            root.generating = false;
            const cleaned = root.cleanQuote(text);
            if (cleaned.length > 0) {
                root.generatedText = cleaned;
                Persistent.states.backgroundQuote.text = cleaned;
                Persistent.states.backgroundQuote.updatedAt = Date.now();
            }
        });
    }

    function regenerate() {
        root.generate(true);
    }

    function loadPersistedQuote() {
        if (!Persistent.ready)
            return;
        const stored = Persistent.states.backgroundQuote.text ?? "";
        if (enabled && stored.length > 0) {
            const cleaned = root.cleanQuote(stored);
            if (cleaned.length > 0)
                root.generatedText = cleaned;
        } else {
            root.generatedText = "";
        }
        root.generate(false);
    }

    Connections {
        target: Persistent
        function onReadyChanged() { root.loadPersistedQuote(); }
    }

    Connections {
        target: Config
        function onReadyChanged() { if (Config.ready) root.loadPersistedQuote(); }
    }

    Connections {
        target: Wallpapers
        function onChanged() { root.generate(true); }
    }

    Connections {
        target: Ai
        function onApiKeysLoadedChanged() {
            // Keyring can finish loading after config/persistent; retry then.
            if (Ai.apiKeysLoaded) root.generate(false);
        }
    }

    Component.onCompleted: root.loadPersistedQuote()
}
