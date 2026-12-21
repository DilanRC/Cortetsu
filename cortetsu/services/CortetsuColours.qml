pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../modules"
import "../theme"
import "../theme/CortetsuDesignDefaults.js" as Defaults
import "../theme/ThemeProfiles.js" as ThemeProfiles
import "../modules/ThemePreferences.js" as ThemePreferences

Singleton {
    id: root
    property bool showPreview: false
    property string scheme: "cortetsu"
    property string flavour: "dark"
    property string variant: "tonal-spot"
    property string origin: "theme"
    property bool currentLight: false
    property bool previewLight: false
    readonly property bool light: showPreview ? previewLight : currentLight
    readonly property string schemePath: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/cortetsu/scheme.json`
    property var currentColours: ({})
    property var previewColours: ({})
    readonly property var activeColours: showPreview && Object.keys(previewColours).length > 0
        ? previewColours
        : currentColours
    // The active scheme's own accent, before the design tokens adjust it.
    readonly property QtObject palette: QtObject {
        readonly property color m3primary: root.schemeColour("primary", Defaults.colorPrimary)
    }

    function normaliseHex(value): string {
        const text = String(value ?? "").trim();
        const hex = text.startsWith("#") ? text : `#${text}`;
        return /^#[0-9a-fA-F]{6}$/.test(hex) ? hex : "";
    }

    function schemeColour(name: string, fallback): color {
        const values = activeColours || {};
        return normaliseHex(values[name]) || fallback;
    }

    // The design tokens follow the same scheme, preview included, so every
    // surface repaints together without reloading the shell.
    Binding {
        target: CortetsuDesign
        property: "scheme"
        value: root.activeColours
    }

    Binding {
        target: CortetsuDesign
        property: "themeTokens"
        value: ThemeProfiles.tokens(CortetsuThemes.previewId || CortetsuConfig.themeId)
    }

    Binding {
        target: CortetsuDesign
        property: "userTokens"
        value: CortetsuThemes.previewId && CortetsuThemes.previewId !== CortetsuConfig.themeId
            ? ThemePreferences.sanitise(CortetsuConfig.themePreferences[CortetsuThemes.previewId]?.tokens)
            : CortetsuConfig.activeThemeOverrides
    }

    Binding {
        target: CortetsuDesign
        property: "reducedMotion"
        value: CortetsuConfig.reducedMotion
    }

    Binding {
        target: CortetsuDesign
        property: "motionScale"
        value: CortetsuConfig.motionScale
    }

    FileView {
        id: schemeFile
        path: root.schemePath
        watchChanges: true
        printErrors: false
        onLoaded: root.load(text(), false)
        // text() is the last loaded content; a change on disk needs a reload,
        // which reports back through onLoaded.
        onFileChanged: reload()
        onLoadFailed: root.currentColours = ({})
    }

    function load(data, isPreview) {
        try {
            const value = JSON.parse(data);
            if (!value || typeof value.colours !== "object" || Array.isArray(value.colours)) {
                if (isPreview)
                    clearPreview();
                else
                    currentColours = ({});
                return;
            }
            if (isPreview) {
                previewColours = value.colours;
                previewLight = value.mode === "light";
                showPreview = true;
            } else {
                currentColours = value.effectiveColours || value.colours;
                // Same fallbacks as `cortetsu-scheme get`, so both name the scheme alike.
                scheme = value.name ?? "dynamic";
                flavour = value.flavour ?? "default";
                variant = value.variant ?? "tonal-spot";
                origin = value.origin ?? "theme";
                currentLight = value.mode === "light";
            }
        } catch (_) {
            if (isPreview)
                clearPreview();
            else
                currentColours = ({});
        }
    }
    function clearPreview(): void {
        previewColours = ({});
        previewLight = currentLight;
        showPreview = false;
    }
}
