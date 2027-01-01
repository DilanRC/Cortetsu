pragma Singleton

import QtQml
import Quickshell
import Quickshell.Io
import "ThemePreferences.js" as ThemePreferences
import "HubAnchor.js" as HubAnchor
import "WindowStyle.js" as WindowStyle
import "WindowPrivacy.js" as WindowPrivacy
import "Gestures.js" as Gestures
import "OverviewStyle.js" as OverviewStyle
import "ScreenPrefs.js" as ScreenPrefs
import "SurfaceRegistry.js" as SurfaceRegistry
import "CarryOver.js" as CarryOver
import "CortetsuTypography.js" as Typography
import "desktop/DesktopLayout.js" as DesktopLayout
import "../theme/ThemeProfiles.js" as ThemeProfiles
import "../services/SpectrumForms.js" as SpectrumForms

// Functional preferences owned by Cortetsu. Design tokens remain separate.
QtObject {
    id: root

    readonly property string path: `${Quickshell.env("XDG_CONFIG_HOME") || `${Quickshell.env("HOME")}/.config`}/cortetsu/preferences.json`
    property list<string> favouriteApps: []
    property list<string> hiddenApps: []
    property list<string> hiddenTrayIcons: []
    property list<string> terminalCommand: ["kitty"]
    onTerminalCommandChanged: if (loaded) save()
    property list<string> audioCommand: ["pwvucontrol"]
    onAudioCommandChanged: if (loaded) save()
    property list<string> playbackCommand: ["mpv"]
    onPlaybackCommandChanged: if (loaded) save()
    property list<string> explorerCommand: ["dolphin"]
    onExplorerCommandChanged: if (loaded) save()
    property int gpuType: 0
    onGpuTypeChanged: if (loaded) save()
    property int lyricsBackend: 0
    onLyricsBackendChanged: if (loaded) save()
    property list<var> statusIcons: [
        { id: "lockStatus", enabled: true },
        { id: "audio", enabled: false },
        { id: "microphone", enabled: false },
        { id: "kbLayout", enabled: false },
        { id: "network", enabled: true },
        { id: "bluetooth", enabled: true },
        { id: "battery", enabled: true }
    ]
    onStatusIconsChanged: if (loaded) save()
    readonly property QtObject bottomHub: QtObject {
        // Where the Hub sits (HubAnchor.js). `anchor` is the place of every
        // screen without its own. A screen's own place, its distance from a
        // corner (`offset`, px) and its free point on the edge (`position`,
        // 0..1) are screen exceptions (ADR-010: bottomHub.anchor / offset /
        // position), so they follow the monitor to another port.
        // `anchors`, `offsets` and `positions` are the per-connector maps of
        // 3.0: an entry is moved into `screens` when its connector is seen
        // (adoptHubLegacy) and read as is until then. Callers keep passing a
        // connector name; IPC and Settings did not change.
        property string anchor: HubAnchor.fallback
        onAnchorChanged: if (root.loaded) root.save()
        property var anchors: ({})
        property var offsets: ({})
        property var positions: ({})
        function anchorFor(monitorName: string): string {
            const own = root.hubOwn(monitorName, "bottomHub.anchor", anchors);
            return HubAnchor.valid(own) ? own : HubAnchor.normalize(anchor);
        }
        function positionFor(monitorName: string): real {
            return root.hubOwn(monitorName, "bottomHub.position", positions) ?? -1;
        }
        function offsetFor(monitorName: string): real {
            return root.hubOwn(monitorName, "bottomHub.offset", offsets) ?? 0;
        }
        function setPosition(monitorName: string, fraction: real): void {
            root.setHubOwn(monitorName, "bottomHub.position", fraction < 0 ? undefined : fraction);
        }
        function setOffset(monitorName: string, px: real): void {
            if (positionFor(monitorName) >= 0) setPosition(monitorName, -1);
            root.setHubOwn(monitorName, "bottomHub.offset", Math.max(0, Math.min(8192, Math.round(px))));
        }
        // "" as the monitor sets the anchor of every monitor without its own.
        function setAnchor(monitorName: string, id: string): void {
            if (!HubAnchor.valid(id))
                return;
            if (monitorName.length === 0) {
                anchor = id;
                return;
            }
            if (positionFor(monitorName) >= 0) setPosition(monitorName, -1);
            root.setHubOwn(monitorName, "bottomHub.anchor", id);
        }
        // Whether the screen has a place of its own (anchor, point or offset).
        function hasOwnPlace(monitorName: string): bool {
            return ["bottomHub.anchor", "bottomHub.position", "bottomHub.offset"].some(path =>
                root.hubOwn(monitorName, path, { "bottomHub.anchor": anchors, "bottomHub.position": positions, "bottomHub.offset": offsets }[path]) !== undefined);
        }
        // Back to the common place: drops the screen's anchor, point and offset.
        function clearAnchor(monitorName: string): void {
            for (const path of ["bottomHub.position", "bottomHub.offset", "bottomHub.anchor"])
                root.setHubOwn(monitorName, path, undefined);
        }
        // The App Rail's window preview: whether resting the pointer on a
        // running app opens it (the Menu key always does), and whether its
        // cards take a frame of each window or show the app's icon.
        property bool windowPreviews: true
        onWindowPreviewsChanged: if (root.loaded) root.save()
        property bool windowThumbnails: true
        onWindowThumbnailsChanged: if (root.loaded) root.save()
        // Space between the islands: "compact" | "standard" | "airy".
        property string spacing: "standard"
        onSpacingChanged: if (root.loaded) root.save()
        // The three groups from the start of the edge: a permutation of
        // "core", "apps" and "system". `mirrored` is kept for older
        // versions and derived from it.
        property list<string> order: ["core", "apps", "system"]
        onOrderChanged: if (root.loaded) root.save()
        readonly property bool mirrored: order[0] === "system" && order[2] === "core"
        function setOrder(next: var): void {
            if (Array.isArray(next) && next.length === 3 && ["core", "apps", "system"].every(group => next.includes(group)))
                order = next;
        }
        readonly property QtObject segments: QtObject {
            property bool mode: true
            onModeChanged: if (root.loaded) root.save()
            property bool apps: true
            onAppsChanged: if (root.loaded) root.save()
            property bool tray: true
            onTrayChanged: if (root.loaded) root.save()
            property bool status: true
            onStatusChanged: if (root.loaded) root.save()
            // What is playing (CortetsuMediaSegment).
            property bool media: true
            onMediaChanged: if (root.loaded) root.save()
        }
        readonly property QtObject statusCluster: QtObject {
            property bool audio: true
            onAudioChanged: if (root.loaded) root.save()
            property bool network: true
            onNetworkChanged: if (root.loaded) root.save()
            property bool bluetooth: true
            onBluetoothChanged: if (root.loaded) root.save()
            property bool battery: true
            onBatteryChanged: if (root.loaded) root.save()
            property bool showNotificationCount: true
            onShowNotificationCountChanged: if (root.loaded) root.save()
            // The reading beside the network and battery glyphs (signal and
            // charge, in percent) on a horizontal Hub.
            property bool showValues: true
            onShowValuesChanged: if (root.loaded) root.save()
        }
    }
    property list<var> quickToggles: [
        { id: "wifi", enabled: true },
        { id: "bluetooth", enabled: true },
        { id: "mic", enabled: true },
        { id: "settings", enabled: true },
        { id: "gameMode", enabled: true },
        { id: "dnd", enabled: true },
        { id: "vpn", enabled: true }
    ]
    onQuickTogglesChanged: if (loaded) save()
    readonly property QtObject vpn: QtObject {
        property list<var> providers: []
        onProvidersChanged: if (root.loaded) root.save()
        property string selectedProvider: ""
        onSelectedProviderChanged: if (root.loaded) root.save()
        property bool enabled: false
        onEnabledChanged: if (root.loaded) root.save()
    }
    property string actionPrefix: ">"
    property string specialPrefix: "@"
    property var actions: []
    property bool enableDangerousActions: true
    property bool useFuzzyApps: true
    property bool useFuzzyWallpapers: true
    property bool useFuzzyActions: true
    onUseFuzzyActionsChanged: if (loaded) save()
    property bool useFuzzySchemes: true
    onUseFuzzySchemesChanged: if (loaded) save()
    property bool useFuzzyVariants: true
    onUseFuzzyVariantsChanged: if (loaded) save()
    property bool smartScheme: true
    property var themeIntegrations: ({hyprland: true, kitty: true, gtk: true, qt: true})
    onThemeIntegrationsChanged: if (loaded) save()
    property string wallpaperDirectory: "~/Imágenes/Wallpapers"
    property bool wallpaperEnabled: true
    // Dim layer over the desktop wallpaper, 0 (none, no layer exists) to 80 %.
    property int wallpaperDim: 0
    onWallpaperDimChanged: if (loaded) save()
    // Automatic rotation: "off", "15m", "30m", "1h", "3h" or "1d" (see
    // modules/wallpaper/WallpaperRotation.js). Its progress is state, not a
    // preference: it lives in state/cortetsu/wallpaper/rotation.json.
    property string wallpaperRotation: "off"
    // "", "folder:<name>" or "label:<name>": modules/wallpaper/WallpaperLists.js.
    property string wallpaperList: ""
    onWallpaperRotationChanged: if (loaded) save()
    property bool transparencyEnabled: false
    onTransparencyEnabledChanged: if (loaded) save()
    property var themePreferences: ({})
    readonly property var activeThemeOverrides: ThemePreferences.sanitise(themePreferences[themeId]?.tokens)
    function setThemeToken(name: string, value: var): void {
        const preferences = Object.assign({}, themePreferences);
        const profile = Object.assign({}, preferences[themeId] || {});
        profile.tokens = ThemePreferences.sanitise(Object.assign({}, profile.tokens || {}, {[name]: value}));
        preferences[themeId] = profile;
        themePreferences = preferences;
        save();
    }
    function clearThemeToken(name: string): void {
        const preferences = Object.assign({}, themePreferences);
        const profile = Object.assign({}, preferences[themeId] || {});
        const tokens = Object.assign({}, profile.tokens || {});
        if (!(name in tokens))
            return;
        delete tokens[name];
        profile.tokens = tokens;
        preferences[themeId] = profile;
        themePreferences = preferences;
        save();
    }
    function resetThemeTokens(): void {
        const preferences = Object.assign({}, themePreferences);
        preferences[themeId] = Object.assign({}, preferences[themeId] || {}, {tokens: {}});
        themePreferences = preferences;
        save();
    }
    function selectTheme(id: string): void {
        if (!ThemeProfiles.has(id) || id === themeId)
            return;
        const saved = Object.assign({}, themePreferences);
        saved[themeId] = Object.assign({}, saved[themeId] || {}, { transparencyEnabled, reducedMotion, smartScheme, borderThickness });
        themePreferences = saved;
        const next = Object.assign({transparencyEnabled: false, reducedMotion: false, smartScheme: true, borderThickness: 1}, saved[id] || {});
        if (next) {
            if (typeof next.transparencyEnabled === "boolean") transparencyEnabled = next.transparencyEnabled;
            if (typeof next.reducedMotion === "boolean") reducedMotion = next.reducedMotion;
            if (typeof next.smartScheme === "boolean") smartScheme = next.smartScheme;
            if (Number.isInteger(next.borderThickness)) borderThickness = Math.max(0, Math.min(20, next.borderThickness));
        }
        themeId = id;
    }
    property string themeId: "ink"
    onThemeIdChanged: if (loaded) save()
    property bool reducedMotion: false
    onReducedMotionChanged: if (loaded) save()
    // Multiplies every shell animation and Hyprland's own (WindowStyle.js).
    property real motionScale: 1
    // Text size by role (CortetsuTypography.textRole); 1 is the theme size.
    readonly property QtObject textScale: QtObject {
        property real secondary: 1
        onSecondaryChanged: if (root.loaded) root.save()
        property real body: 1
        onBodyChanged: if (root.loaded) root.save()
        property real title: 1
        onTitleChanged: if (root.loaded) root.save()
        property real display: 1
        onDisplayChanged: if (root.loaded) root.save()
    }
    function textPx(px: real): int {
        return Typography.scaledPx(px, textScale);
    }
    onMotionScaleChanged: if (loaded) save()
    // Hyprland window look; only the keys the user changed (WindowStyle.js).
    property var windows: ({})
    onWindowsChanged: if (loaded) save()
    // Window classes Hyprland hides from screen sharing (WindowPrivacy.js).
    property list<string> privateApps: []
    // What opens beside the editor of a project (">proy"): "terminal",
    // "browser". Empty: the editor alone, wherever you are.
    property list<string> projectSpace: []
    // Touchpad gestures by "fingers:direction" and its scroll and swipe; only
    // what the user changed (Gestures.js).
    property var gestures: ({})
    property var touchpad: ({})
    function setGesture(key: string, action: string): void {
        gestures = Gestures.withAction(gestures, key, action);
        save();
    }
    function resetGestures(): void {
        gestures = ({});
        save();
    }
    function setTouchpad(key: string, value: var): void {
        touchpad = Gestures.sanitiseTouchpad(Object.assign({}, touchpad, { [key]: value }));
        save();
    }
    function setWindowStyle(key: string, value: var): void {
        windows = WindowStyle.withValue(windows, key, value);
    }
    // GTK/Qt icon theme chosen in Ajustes; "" leaves the system's own.
    // IconThemes applies it (cortetsu-scheme icons apply).
    property string iconTheme: ""
    function setIconTheme(id: string): void {
        iconTheme = typeof id === "string" ? id.slice(0, 128) : "";
        save();
    }

    // Visual variants (SurfaceRegistry.js, components): the stored choices
    // (none for a component that follows its fallback). `variantsForeign` holds a
    // stored value of a newer schema, written back as it was until a variant
    // is chosen here.
    property var variants: ({})
    property var variantsForeign: null
    property var variantsUnknown: ({})
    // The Hub on `screen`: drawn thin (SurfaceRegistry: bar; HubMetrics.js),
    // and as one band instead of islands (SurfaceRegistry: hub). A screen's
    // own choice (ScreenPrefs.js) wins over the variant chosen for all. Both
    // take the screen, so the Hub and what stands clear of it cannot read
    // the general choice by accident.
    function hubCompactOn(screen: var): bool {
        return forScreen(screen, "hub.density") === "compact";
    }
    function hubBandedOn(screen: var): bool {
        return forScreen(screen, "hub.shape") === "band";
    }
    function variantFor(name: string): string {
        return SurfaceRegistry.variantFor(variants, name);
    }
    function setVariant(name: string, variant: string): bool {
        // Nothing is written that could not be saved, and choosing what
        // already shows keeps a newer schema intact.
        if (!SurfaceRegistry.isVariant(name, variant) || !loaded || futureSchema)
            return false;
        // Choosing what shows says goodbye to a name this version cannot draw.
        if (variant === variantFor(name) && !(name in variantsUnknown))
            return true;
        const unknown = Object.assign({}, variantsUnknown);
        delete unknown[name];
        variantsUnknown = unknown;
        const next = Object.assign({}, variants);
        if (variant === SurfaceRegistry.fallbackOf(name))
            delete next[name];
        else
            next[name] = variant;
        variants = next;
        variantsForeign = null;
        save();
        return true;
    }

    // Overview choices; only the keys that differ (OverviewStyle.js).
    property var overview: ({})
    function setOverview(key: string, value: var): void {
        overview = OverviewStyle.withValue(overview, key, value);
        save();
    }
    function resetOverview(): void {
        overview = ({});
        save();
    }

    // Per-screen exceptions (ScreenPrefs.js). A path a screen does not
    // override inherits the global value.
    property var screens: ({})
    function globalValue(path: string): var {
        if (path.startsWith("overview."))
            return OverviewStyle.value(overview, path.slice(9));
        if (path === "bottomHub.spacing")
            return bottomHub.spacing;
        if (path === "bottomHub.anchor")
            return HubAnchor.normalize(bottomHub.anchor);
        if (path === "bottomHub.order")
            return bottomHub.order.join(",");
        if (path === "bottomHub.hidden")
            return ScreenPrefs.HUB_PARTS.filter(part => !bottomHub.segments[part]).join(",");
        if (path === "bottomHub.offset")
            return 0;
        if (path === "bottomHub.position")
            return -1;
        if (ScreenPrefs.HUB_VARIANTS[path])
            return variantFor(ScreenPrefs.HUB_VARIANTS[path]);
        if (path === "workspacesShown")
            return workspacesShown;
        // The capsule and the minimal pill sit at the top (the floating
        // slab, the default, ignores it) and popups show on every screen
        // unless a screen says otherwise; there is no general control.
        if (path === "osd.position")
            return "top";
        if (path === "notifications.popups")
            return true;
        if (path === "transparencyEnabled")
            return transparencyEnabled;
        if (path === "wallpaper.list")
            return wallpaperList;
        return undefined;
    }
    function screenOverride(screen: var, path: string): var {
        return ScreenPrefs.override(screens, ScreenPrefs.keyFor(screen), path);
    }
    // What `screen` uses for `path`: its exception, else the global value.
    // A scene on trial says it first; it is never saved from here.
    property var screenPreview: ({})
    function forScreen(screen: var, path: string): var {
        const own = screenPreview[screen?.name]?.[path] ?? screenOverride(screen, path);
        return own !== undefined ? own : globalValue(path);
    }
    function setScreenOverride(screen: var, path: string, value: var): void {
        screens = ScreenPrefs.withOverride(screens, screen, path, value);
        save();
    }
    function clearScreenOverride(key: string, path: string): void {
        screens = ScreenPrefs.withoutOverride(screens, key, path);
        save();
    }
    function forgetScreen(key: string): void {
        screens = ScreenPrefs.withoutScreen(screens, key);
        save();
    }

    // The Hub's place on a connector (bottomHub.anchor / offset / position):
    // the connected screen's exception, else a legacy per-connector entry
    // not adopted yet. undefined means "inherit".
    function hubScreen(monitorName: string): var {
        return Quickshell.screens.find(screen => screen.name === monitorName) ?? null;
    }
    function hubOwn(monitorName: string, path: string, legacy: var): var {
        const screen = hubScreen(monitorName);
        const own = screen ? screenOverride(screen, path) : undefined;
        return own !== undefined ? own : legacy[monitorName];
    }
    // value undefined clears. A connector with no screen (an IPC call for an
    // output not plugged in) keeps the legacy map, adopted when it appears.
    function setHubOwn(monitorName: string, path: string, value: var): void {
        const map = { "bottomHub.anchor": "anchors", "bottomHub.offset": "offsets", "bottomHub.position": "positions" }[path];
        const screen = hubScreen(monitorName);
        if (bottomHub[map][monitorName] !== undefined) {
            const rest = Object.assign({}, bottomHub[map]);
            delete rest[monitorName];
            bottomHub[map] = rest;
        }
        if (screen && value === undefined)
            screens = ScreenPrefs.withoutOverride(screens, ScreenPrefs.keyFor(screen), path);
        else if (screen)
            screens = ScreenPrefs.withOverride(screens, screen, path, value);
        else if (value !== undefined) {
            const next = Object.assign({}, bottomHub[map]);
            next[monitorName] = value;
            bottomHub[map] = map === "anchors" ? HubAnchor.sanitizeMap(next)
                : map === "offsets" ? HubAnchor.sanitizeOffsets(next) : HubAnchor.sanitizePositions(next);
        }
        save();
    }
    // Moves the legacy entries of every connected screen into `screens`.
    function adoptHubLegacy(): void {
        let legacy = { anchors: bottomHub.anchors, offsets: bottomHub.offsets, positions: bottomHub.positions };
        let next = screens;
        let changed = false;
        for (const screen of Quickshell.screens) {
            const step = ScreenPrefs.adoptHubLegacy(next, screen, legacy);
            next = step.screens;
            legacy = step.legacy;
            changed = changed || step.changed;
        }
        if (!changed)
            return;
        screens = next;
        bottomHub.anchors = legacy.anchors;
        bottomHub.offsets = legacy.offsets;
        bottomHub.positions = legacy.positions;
        save();
    }
    property Connections hubScreenWatch: Connections {
        target: Quickshell
        function onScreensChanged(): void {
            if (root.loaded)
                root.adoptHubLegacy();
        }
    }

    function resetWindowStyle(): void {
        windows = {};
    }
    // A write reached the disk. Hyprland reads the window keys from there.
    signal stored()
    // Every save() is a revision. Who needs to know that its own change is on
    // disk waits for `storedRevision` to reach the one it got; `stored` alone
    // may be the write of somebody else.
    property int revision: 0
    property int storedRevision: 0
    property int failedRevision: 0
    property bool desktopClockEnabled: false
    function normaliseClockPosition(value: string): string {
        const position = value.replace(/([a-z])([A-Z])/g, "$1-$2").toLowerCase();
        return /^(top|middle|bottom)-(left|center|right)$/.test(position) ? position : "top-left";
    }
    property string desktopClockPosition: "top-left"
    property bool desktopClockShowDate: true
    // Desktop widgets (services/DesktopWidgets.qml owns the edits). Each
    // entry: id, type, screen, cx/cy (centre as a fraction of the monitor),
    // size s|m|l, and showDate (clock) or text (note).
    property var desktopWidgets: []
    onDesktopWidgetsChanged: if (loaded) save()
    property int borderThickness: 1
    property bool borderSmoothing: true
    property bool useTwelveHourClock: false
    property bool useSecondPrecision: false
    property bool useFahrenheit: false
    property bool useFahrenheitPerformance: false
    property int batteryLowWarningPercent: 10
    property string weatherLocation: ""
    property string screenRecordSavePath: ""
    onScreenRecordSavePathChanged: if (loaded) save()
    property string screenSnipSavePath: ""
    onScreenSnipSavePathChanged: if (loaded) save()
    property int weatherRefreshInterval: 3600000
    property real audioIncrement: 0.1
    property real brightnessIncrement: 0.1
    property int osdTimeoutMs: 1500
    onOsdTimeoutMsChanged: if (loaded) save()
    property real maxVolume: 1.0
    property bool audioProtectionEnabled: false
    onAudioProtectionEnabledChanged: if (loaded) save()
    property real audioMaxIncrease: 0.15
    // Opt-in equalizer (services/CortetsuEqualizer.qml): ten gains in dB,
    // -12..12, and the switch. Without the filter-chain node they are kept
    // and nothing is applied.
    property bool eqEnabled: false
    property var eqGains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    onAudioMaxIncreaseChanged: if (loaded) save()
    property bool colorCalibrationEnabled: false
    property int colorTemperature: 4500
    property int colorGamma: 100
    // Night light: the colour filter above, switched on and off by the
    // clock. "HH:mm"; a range that crosses midnight is allowed.
    property bool nightLightSchedule: false
    property string nightLightFrom: "20:00"
    property string nightLightTo: "07:00"
    function validClock(value: var): bool {
        return typeof value === "string" && /^([01]\d|2[0-3]):[0-5]\d$/.test(value);
    }
    property int visualiserBars: 60
    // SpectrumForms.js names the forms.
    property string visualiserForm: "bars"
    property bool visualiserEnabled: false
    property bool visualiserAutoHide: true
    property bool visualiserBlur: false
    property real visualiserSpacing: 1
    property real visualiserRounding: 1
    property string defaultPlayer: "Spotify"
    property var playerAliases: [{ from: "com.github.th_ch.youtube_music", to: "YT Music" }]
    property bool toastAudioOutputChanged: true
    property bool toastAudioInputChanged: true
    property bool toastNowPlaying: false
    // A program that closed by itself (CrashWatch.qml); off, nothing watches.
    property bool crashNotice: false
    // Seconds that a terminal command has to last to tell its end (LongJobs.qml); 0, never.
    property int longJobSeconds: 0
    // How each game went, from the log of MangoHud (GameLogs.qml); off, no log is kept.
    property bool gameSummary: false
    // Keeps the last 30 seconds of a game in memory (GameReplay.qml).
    property bool gameReplay: false
    // Tearing in games while game mode is on; cortetsu-gamemode reads it from the file.
    property bool gameTearing: false
    // Runs the scripts of ~/.config/cortetsu/hooks (HookEvents.qml).
    property bool hooks: false
    // The agents whose hooks say who waits (`cortetsu-waiting`): claude, codex.
    property list<string> waitingAgents: []
    property string toastFullscreen: "off"
    onToastFullscreenChanged: if (loaded) save()
    property int maxToasts: 4
    onMaxToastsChanged: if (loaded) save()
    property bool toastChargingChanged: true
    onToastChargingChanged: if (loaded) save()
    property bool toastCapsLockChanged: true
    onToastCapsLockChanged: if (loaded) save()
    property bool toastNumLockChanged: true
    onToastNumLockChanged: if (loaded) save()
    property bool toastKbLayoutChanged: true
    onToastKbLayoutChanged: if (loaded) save()
    property bool toastKbLimit: true
    onToastKbLimitChanged: if (loaded) save()
    property bool toastVpnChanged: true
    onToastVpnChanged: if (loaded) save()
    property bool notificationExpire: true
    onNotificationExpireChanged: if (loaded) save()
    property bool suppressNotificationsInFullscreen: false
    property int notificationDefaultExpireTimeout: 5000
    onNotificationDefaultExpireTimeoutChanged: if (loaded) save()
    property int notificationFullscreenExpireTimeout: 2000
    // Saved notifications, in total and by app; 0 keeps them up to the 2048
    // the history accepts. The oldest leave first.
    property int notificationHistoryLimit: 0
    property int notificationHistoryAppLimit: 0
    property bool notificationActionOnClick: false
    property bool notificationOpenExpanded: false
    // Apps whose notifications go to the history without a popup (a
    // critical one still pops up). Matched by the app name they send.
    property list<string> mutedNotificationApps: []
    onMutedNotificationAppsChanged: if (loaded) save()
    function setNotificationAppMuted(app: string, muted: bool): void {
        const name = String(app ?? "").trim();
        if (!name)
            return;
        const others = mutedNotificationApps.filter(value => value !== name);
        mutedNotificationApps = muted ? others.concat([name]) : others;
    }
    onNotificationOpenExpandedChanged: if (loaded) save()
    // External integrations the user turned on (docs/roadmap/4.0-borrador/
    // integraciones-registro.csv). Off by default: an integration that is
    // not listed makes no network request, starts no process, reads no
    // token and loads no QML of its own.
    property list<string> enabledIntegrations: []
    // 2: every integration has a switch. Before, the ones below worked with
    // none; a file without the mark keeps them as they were (load).
    // ponytail: an older generation drops the mark when it saves, so coming
    // back from it brings these nine on again; remove with 5.0's schema.
    readonly property int integrationsRevision: 2
    readonly property list<string> formerlyNative: ["INT-PROD-01", "INT-DEV-05", "INT-DEV-06", "INT-DEV-07", "INT-PERS-02", "INT-INFO-01", "INT-INFO-02"]
    readonly property var vpnIntegrations: ({ warp: "INT-DEV-03", tailscale: "INT-DISP-05" })
    // What an old file had working: the switchless ones, and WARP or
    // Tailscale only when that provider was configured.
    function inheritedIntegrations(data: var): list<string> {
        const names = (Array.isArray(data.vpn?.providers) ? data.vpn.providers : []).map(entry => typeof entry === "string" ? entry : entry?.name);
        return formerlyNative.concat(Object.keys(vpnIntegrations).filter(name => names.includes(name)).map(name => vpnIntegrations[name]));
    }
    onEnabledIntegrationsChanged: if (loaded) save()
    // The ones that work on what another brings: with that one off they are
    // off too, whatever their own switch says.
    readonly property var integrationParents: ({ "INT-PROD-02": "INT-PROD-01", "INT-DEV-06": "INT-DEV-07", "INT-PERS-03": "INT-INFO-01", "INT-INFO-02": "INT-INFO-01" })
    // Alerts with the Center closed (a poll now and then). Apart from the
    // integration: having GitHub in the Center does not mean polling it.
    property list<string> integrationAlerts: []
    onIntegrationAlertsChanged: if (loaded) save()
    function setIntegrationAlerts(id: string, on: bool): void {
        const others = integrationAlerts.filter(value => value !== id);
        integrationAlerts = on ? others.concat([id]) : others;
    }
    function alertsEnabled(id: string): bool { return integrationAlerts.includes(id) && integrationEnabled(id); }
    function integrationEnabled(id: string): bool {
        const parent = integrationParents[id];
        return enabledIntegrations.includes(id) && (parent === undefined || enabledIntegrations.includes(parent));
    }
    function setIntegrationEnabled(id: string, enabled: bool): void {
        const others = enabledIntegrations.filter(value => value !== id);
        enabledIntegrations = enabled ? others.concat([id]) : others;
    }
    property bool toastDndChanged: true
    property bool toastGameModeChanged: true
    property bool lockRecolourLogo: true
    onLockRecolourLogoChanged: if (loaded) save()
    property bool lockHideNotifs: false
    // Private mode: notifications show who sent them, never what they say,
    // in toasts, the center and its history alike.
    property bool notificationPrivate: false
    onNotificationPrivateChanged: if (loaded) save()
    // The control center in its wide layout (02-quick-settings): cards two
    // to a row instead of one column.
    property bool quickSettingsExpanded: false
    onQuickSettingsExpandedChanged: if (loaded) save()
    // Launcher browsing (03-launcher): apps as a list instead of a grid,
    // and "name", "name-desc" or "recent" order.
    // Wallpapers: the wide library is the default; the compact orbit is the
    // option (it floats over everything when chosen).
    property bool wallpaperCompact: false
    onWallpaperCompactChanged: if (loaded) save()
    property bool launcherListView: false
    onLauncherListViewChanged: if (loaded) save()
    property string launcherSort: "name"
    onLauncherSortChanged: if (loaded) save()
    // Search providers: their order, and the ones switched off.
    property var launcherProviderOrder: []
    onLauncherProviderOrderChanged: if (loaded) save()
    property var launcherProvidersOff: []
    onLauncherProvidersOffChanged: if (loaded) save()
    // World clock: IANA zone names the user chose, in display order.
    property var worldClockZones: []
    onWorldClockZonesChanged: if (loaded) save()
    onLockHideNotifsChanged: if (loaded) save()
    property bool lockEnableFprint: true
    onLockEnableFprintChanged: if (loaded) save()
    property int lockMaxFprintTries: 3
    onLockMaxFprintTriesChanged: if (loaded) save()
    property bool lockEnableHowdy: true
    onLockEnableHowdyChanged: if (loaded) save()
    property int lockMaxHowdyTries: 3
    onLockMaxHowdyTriesChanged: if (loaded) save()
    property bool lockTriggerHowdyOnWake: true
    onLockTriggerHowdyOnWakeChanged: if (loaded) save()
    property bool vimKeybinds: true
    property int workspacesShown: 5
    property int dashboardMediaUpdateInterval: 500
    onDashboardMediaUpdateIntervalChanged: if (loaded) save()
    property int dashboardResourceUpdateInterval: 1500
    onDashboardResourceUpdateIntervalChanged: if (loaded) save()
    property int nexusWallpapersPerRow: 4
    onNexusWallpapersPerRowChanged: if (loaded) save()
    property int nexusMaxNetworksShown: 5
    onNexusMaxNetworksShownChanged: if (loaded) save()
    property int nexusNetworkRescanInterval: 15000
    onNexusNetworkRescanIntervalChanged: if (loaded) save()
    property bool idleInhibitWhenAudio: true
    property bool idleInhibitWhenCharging: false
    property bool idleLockBeforeSleep: true
    // Idle actions with timeouts in milliseconds: "lock", "dpms" (screen off)
    // and "suspend", plus any Hyprland dispatch or command. Screen off and
    // suspend are absent by default: neither runs until chosen in Settings.
    property list<var> idleTimeouts: [{ enabled: true, timeout: 900000, respectInhibitors: true, idleAction: "lock" }]
    property bool idleSuspendOnBatteryOnly: true
    // Lid closed with another output active: the internal panel is turned off
    // (and back on when the lid opens) so focus and windows leave the closed
    // lid. logind decides what the lid does; this only keeps the panel honest.
    property bool lidInternalOffWithExternal: true
    // A focused fullscreen window (a game on a controller, a video) is
    // activity the compositor cannot see.
    property bool idleInhibitWhenFullscreen: true
    property bool loaded: false
    property bool writing: false
    property bool saveQueued: false
    property int writingRevision: 0
    // After a write that failed FileView keeps the text it could not write, and
    // the same one again would pass for saved: the disk is read first.
    property bool resync: false
    // idle | pending | saving | saved | failed. A surface that edits
    // preferences shows this instead of assuming every write lands.
    property string saveState: "idle"
    property string saveError: ""
    // Set when preferences.json could not be parsed at start-up.
    property string loadError: ""
    // preferences.json written by a newer Cortetsu (schema other than 1):
    // its known fields are read, but the file is never rewritten, so the
    // newer format survives an older shell (4.0 F2: future formats are kept).
    property bool futureSchema: false

    readonly property QtObject dashboard: QtObject {
        property bool enabled: true
        onEnabledChanged: if (root.loaded) root.save()
        property bool showOnHover: false
        onShowOnHoverChanged: if (root.loaded) root.save()
        property bool showDashboard: true
        onShowDashboardChanged: if (root.loaded) root.save()
        property bool showMedia: true
        onShowMediaChanged: if (root.loaded) root.save()
        property bool showPerformance: true
        onShowPerformanceChanged: if (root.loaded) root.save()
        property bool showWeather: true
        onShowWeatherChanged: if (root.loaded) root.save()
        property int dragThreshold: 24
        onDragThresholdChanged: if (root.loaded) root.save()
        readonly property QtObject performance: QtObject {
            property bool showCpu: true
            onShowCpuChanged: if (root.loaded) root.save()
            property bool showGpu: true
            onShowGpuChanged: if (root.loaded) root.save()
            property bool showMemory: true
            onShowMemoryChanged: if (root.loaded) root.save()
            property bool showStorage: true
            onShowStorageChanged: if (root.loaded) root.save()
            property bool showNetwork: true
            onShowNetworkChanged: if (root.loaded) root.save()
            property bool showBattery: true
            onShowBatteryChanged: if (root.loaded) root.save()
        }
    }

    readonly property QtObject launcher: QtObject {
        property bool enabled: true
        onEnabledChanged: if (root.loaded) root.save()
        property bool showOnHover: false
        onShowOnHoverChanged: if (root.loaded) root.save()
        property int maxShown: 8
        onMaxShownChanged: if (root.loaded) root.save()
        property int maxWallpapers: 8
        onMaxWallpapersChanged: if (root.loaded) root.save()
        property int dragThreshold: 24
        onDragThresholdChanged: if (root.loaded) root.save()
    }

    readonly property QtObject sidebar: QtObject {
        property bool enabled: true
        onEnabledChanged: if (root.loaded) root.save()
        property bool showOnHover: true
        onShowOnHoverChanged: if (root.loaded) root.save()
        property int dragThreshold: 24
        onDragThresholdChanged: if (root.loaded) root.save()
        property int minHoverThreshold: 24
        onMinHoverThresholdChanged: if (root.loaded) root.save()
    }

    // Its panel is retired; still stored so an older generation reads its choice.
    readonly property QtObject utilities: QtObject {
        property bool enabled: true
        onEnabledChanged: if (root.loaded) root.save()
        readonly property QtObject cards: QtObject {
            property bool keepAwake: true
            onKeepAwakeChanged: if (root.loaded) root.save()
            property bool recorder: true
            onRecorderChanged: if (root.loaded) root.save()
            property bool quickToggles: true
            onQuickTogglesChanged: if (root.loaded) root.save()
        }
    }

    readonly property QtObject bar: QtObject {
        property bool showOnHover: false
        onShowOnHoverChanged: if (root.loaded) root.save()
        property int dragThreshold: 24
        onDragThresholdChanged: if (root.loaded) root.save()
        readonly property QtObject scrollActions: QtObject {
            property bool volume: true
            onVolumeChanged: if (root.loaded) root.save()
        }
        readonly property QtObject tray: QtObject {
            property bool background: true
            onBackgroundChanged: if (root.loaded) root.save()
            property bool recolour: false
            onRecolourChanged: if (root.loaded) root.save()
        }
        readonly property QtObject activeWindow: QtObject {
            property bool inverted: false
            onInvertedChanged: if (root.loaded) root.save()
            property bool showOnHover: false
            onShowOnHoverChanged: if (root.loaded) root.save()
        }
        readonly property QtObject popouts: QtObject {
            property bool activeWindow: true
            onActiveWindowChanged: if (root.loaded) root.save()
            property bool statusIcons: true
            onStatusIconsChanged: if (root.loaded) root.save()
            property bool tray: true
            onTrayChanged: if (root.loaded) root.save()
        }
        readonly property QtObject clock: QtObject {
            property bool background: true
            onBackgroundChanged: if (root.loaded) root.save()
            property bool showIcon: false
            onShowIconChanged: if (root.loaded) root.save()
        }
        readonly property QtObject workspaces: QtObject {
            property bool activeIndicator: true
            onActiveIndicatorChanged: if (root.loaded) root.save()
            property bool activeTrail: false
            onActiveTrailChanged: if (root.loaded) root.save()
            property bool occupiedBg: false
            onOccupiedBgChanged: if (root.loaded) root.save()
            property bool showWindows: false
            property bool showAppIcons: false
            onShowWindowsChanged: if (root.loaded) root.save()
            onShowAppIconsChanged: if (root.loaded) root.save()
            property bool monochromeIcons: false
            onMonochromeIconsChanged: if (root.loaded) root.save()
            property bool showWindowsOnSpecialWorkspaces: true
            onShowWindowsOnSpecialWorkspacesChanged: if (root.loaded) root.save()
            property int maxWindowIcons: 5
            onMaxWindowIconsChanged: if (root.loaded) root.save()
            property bool perMonitorWorkspaces: true
            onPerMonitorWorkspacesChanged: if (root.loaded) root.save()
            property int displayType: 0 // 0 = shapes, 1 = text
            property string label: "  "
            property string occupiedLabel: "󰮯"
            property string activeLabel: "󰮯"
            property int capitalisation: 0 // 0 = preserve, 1 = upper, 2 = lower
        }
        property list<var> entries: [
            { id: "logo", enabled: true },
            { id: "workspaces", enabled: true },
            { id: "spacer", enabled: true },
            { id: "activeWindow", enabled: true },
            { id: "spacer", enabled: true },
            { id: "tray", enabled: true },
            { id: "clock", enabled: true },
            { id: "statusIcons", enabled: true },
            { id: "power", enabled: true }
        ]
    }

    // What every preference holds before preferences.json is read: the one
    // source for "back to default" (Settings rows, contexts). Captured once,
    // before the first load can change anything.
    property var defaults: null
    function captureDefaults(): void {
        if (defaults)
            return;
        defaults = JSON.parse(JSON.stringify(Object.assign(snapshot(), {
            colorCalibrationEnabled, colorTemperature, colorGamma,
            nightLightSchedule, nightLightFrom, nightLightTo
        })));
    }
    Component.onCompleted: captureDefaults()

    // The default of a dotted path ("dashboard.showMedia"), or undefined for a
    // path that has none (per-device maps, lists the user builds).
    function defaultOf(path: string): var {
        captureDefaults();
        let node = defaults;
        for (const part of path.split(".")) {
            if (node === null || typeof node !== "object" || !(part in node))
                return undefined;
            node = node[part];
        }
        return node;
    }

    function load(raw: string): void {
        captureDefaults();
        loaded = false;
        futureSchema = false;
        let data;
        try {
            data = JSON.parse(raw);
            if (!data || typeof data !== "object" || Array.isArray(data))
                throw new Error("not an object");
        } catch (parseError) {
            // A damaged file is copied aside before anything can overwrite
            // it: the defaults stand and the next change writes a fresh
            // file, but what the user had is kept to recover by hand.
            recovery.setText(raw);
            loadError = qsTranslate("CortetsuConfig", "preferences.json estaba dañado; se guardó una copia en %1").arg(recovery.path);
            Quickshell.execDetached(["notify-send", "--app-name=Cortetsu", qsTranslate("CortetsuConfig", "Preferencias dañadas"), loadError]);
            loaded = true;
            return;
        }
        if (data.schema !== undefined && data.schema !== 1) {
            futureSchema = true;
            loadError = qsTranslate("CortetsuConfig", "preferences.json usa un formato que esta versión no conoce (schema %1); se lee sin modificarlo").arg(JSON.stringify(data.schema));
            Quickshell.execDetached(["notify-send", "--app-name=Cortetsu", qsTranslate("CortetsuConfig", "Preferencias de una versión más nueva"), loadError]);
        }
        try {
            if (data.themeIntegrations && typeof data.themeIntegrations === "object") {
                const integrations = Object.assign({}, themeIntegrations);
                for (const key of ["hyprland", "kitty", "gtk", "qt"])
                    if (typeof data.themeIntegrations[key] === "boolean") integrations[key] = data.themeIntegrations[key];
                themeIntegrations = integrations;
            }
            if (Array.isArray(data.favouriteApps))
                favouriteApps = data.favouriteApps.filter(value => typeof value === "string");
            if (Array.isArray(data.hiddenApps))
                hiddenApps = data.hiddenApps.filter(value => typeof value === "string");
            if (Array.isArray(data.hiddenTrayIcons))
                hiddenTrayIcons = data.hiddenTrayIcons.filter(value => typeof value === "string");
            if (Array.isArray(data.terminalCommand))
                terminalCommand = data.terminalCommand.filter(value => typeof value === "string");
            for (const key of ["audioCommand", "playbackCommand", "explorerCommand"])
                if (Array.isArray(data[key])) root[key] = data[key].filter(value => typeof value === "string");
            if (Number.isInteger(data.gpuType))
                gpuType = Math.max(0, Math.min(4, data.gpuType));
            if (Number.isInteger(data.lyricsBackend))
                lyricsBackend = Math.max(0, Math.min(3, data.lyricsBackend));
            if (Array.isArray(data.statusIcons))
                statusIcons = data.statusIcons.filter(value => value && typeof value === "object" && typeof value.id === "string").map(value => ({ id: value.id, enabled: value.enabled !== false }));
            if (data.bottomHub && typeof data.bottomHub === "object") {
                // An unknown anchor reads as the bottom, never as nowhere.
                bottomHub.anchor = HubAnchor.normalize(data.bottomHub.anchor);
                bottomHub.anchors = HubAnchor.sanitizeMap(data.bottomHub.anchors);
                bottomHub.offsets = HubAnchor.sanitizeOffsets(data.bottomHub.offsets);
                bottomHub.positions = HubAnchor.sanitizePositions(data.bottomHub.positions);
                if (typeof data.bottomHub.windowPreviews === "boolean")
                    bottomHub.windowPreviews = data.bottomHub.windowPreviews;
                if (typeof data.bottomHub.windowThumbnails === "boolean")
                    bottomHub.windowThumbnails = data.bottomHub.windowThumbnails;
                if (["compact", "standard", "airy"].includes(data.bottomHub.spacing))
                    bottomHub.spacing = data.bottomHub.spacing;
                if (Array.isArray(data.bottomHub.order))
                    bottomHub.setOrder(data.bottomHub.order);
                else if (data.bottomHub.mirrored === true)
                    bottomHub.setOrder(["system", "apps", "core"]);
                if (data.bottomHub.segments && typeof data.bottomHub.segments === "object")
                    for (const key of ["mode", "apps", "tray", "status", "media"])
                        if (typeof data.bottomHub.segments[key] === "boolean")
                            bottomHub.segments[key] = data.bottomHub.segments[key];
                if (data.bottomHub.statusCluster && typeof data.bottomHub.statusCluster === "object")
                    for (const key of ["audio", "network", "bluetooth", "battery"])
                        if (typeof data.bottomHub.statusCluster[key] === "boolean")
                            bottomHub.statusCluster[key] = data.bottomHub.statusCluster[key];
                if (typeof data.bottomHub.statusCluster?.showNotificationCount === "boolean")
                    bottomHub.statusCluster.showNotificationCount = data.bottomHub.statusCluster.showNotificationCount;
                if (typeof data.bottomHub.statusCluster?.showValues === "boolean")
                    bottomHub.statusCluster.showValues = data.bottomHub.statusCluster.showValues;
            }
            if (Array.isArray(data.quickToggles))
                quickToggles = data.quickToggles.filter(value => value && typeof value === "object" && typeof value.id === "string").map(value => ({ id: value.id, enabled: value.enabled !== false }));
            if (data.vpn && typeof data.vpn === "object") {
                if (Array.isArray(data.vpn.providers))
                    vpn.providers = data.vpn.providers.filter(value => typeof value === "string" || (value && typeof value === "object" && typeof value.name === "string"));
                if (typeof data.vpn.selectedProvider === "string")
                    vpn.selectedProvider = data.vpn.selectedProvider;
                if (typeof data.vpn.enabled === "boolean")
                    vpn.enabled = data.vpn.enabled;
            }
            if (Array.isArray(data.actions))
                actions = data.actions.filter(value => value && typeof value === "object");
            if (typeof data.actionPrefix === "string" && data.actionPrefix.length > 0)
                actionPrefix = data.actionPrefix;
            if (typeof data.specialPrefix === "string" && data.specialPrefix.length > 0)
                specialPrefix = data.specialPrefix;
            if (typeof data.enableDangerousActions === "boolean")
                enableDangerousActions = data.enableDangerousActions;
            if (typeof data.useFuzzyApps === "boolean")
                useFuzzyApps = data.useFuzzyApps;
            if (typeof data.useFuzzyWallpapers === "boolean")
                useFuzzyWallpapers = data.useFuzzyWallpapers;
            if (typeof data.useFuzzyActions === "boolean")
                useFuzzyActions = data.useFuzzyActions;
            if (typeof data.useFuzzySchemes === "boolean")
                useFuzzySchemes = data.useFuzzySchemes;
            if (typeof data.useFuzzyVariants === "boolean")
                useFuzzyVariants = data.useFuzzyVariants;
            for (const key of ["lockRecolourLogo", "lockHideNotifs", "notificationPrivate", "quickSettingsExpanded", "launcherListView", "wallpaperCompact", "lockEnableFprint", "lockEnableHowdy", "lockTriggerHowdyOnWake"])
                if (typeof data[key] === "boolean") root[key] = data[key];
            for (const key of ["lockMaxFprintTries", "lockMaxHowdyTries"])
                if (Number.isInteger(data[key])) root[key] = Math.max(1, Math.min(20, data[key]));
            if (["name", "name-desc", "recent"].includes(data.launcherSort))
                launcherSort = data.launcherSort;
            if (Array.isArray(data.launcherProviderOrder))
                launcherProviderOrder = data.launcherProviderOrder.filter(id => typeof id === "string");
            if (Array.isArray(data.launcherProvidersOff))
                launcherProvidersOff = data.launcherProvidersOff.filter(id => typeof id === "string");
            if (Array.isArray(data.worldClockZones))
                worldClockZones = data.worldClockZones.filter(zone => typeof zone === "string").slice(0, 12);
            if (typeof data.toastFullscreen === "string" && ["off", "important", "all"].includes(data.toastFullscreen))
                toastFullscreen = data.toastFullscreen;
            if (Number.isInteger(data.maxToasts))
                maxToasts = Math.max(1, Math.min(20, data.maxToasts));
            for (const key of ["toastChargingChanged", "toastCapsLockChanged", "toastNumLockChanged", "toastKbLayoutChanged", "toastKbLimit", "toastVpnChanged"])
                if (typeof data[key] === "boolean") root[key] = data[key];
            if (typeof data.notificationExpire === "boolean")
                notificationExpire = data.notificationExpire;
            if (Number.isInteger(data.notificationDefaultExpireTimeout))
                notificationDefaultExpireTimeout = Math.max(0, data.notificationDefaultExpireTimeout);
            if (typeof data.notificationOpenExpanded === "boolean")
                notificationOpenExpanded = data.notificationOpenExpanded;
            if (Number.isInteger(data.dashboardMediaUpdateInterval))
                dashboardMediaUpdateInterval = Math.max(50, data.dashboardMediaUpdateInterval);
            if (Number.isInteger(data.dashboardResourceUpdateInterval))
                dashboardResourceUpdateInterval = Math.max(1000, Math.min(5000,
                    Math.round(data.dashboardResourceUpdateInterval / 250) * 250));
            if (Number.isInteger(data.nexusWallpapersPerRow))
                nexusWallpapersPerRow = Math.max(1, Math.min(12, data.nexusWallpapersPerRow));
            if (Number.isInteger(data.nexusMaxNetworksShown))
                nexusMaxNetworksShown = Math.max(1, Math.min(50, data.nexusMaxNetworksShown));
            if (Number.isInteger(data.nexusNetworkRescanInterval))
                nexusNetworkRescanInterval = Math.max(1000, data.nexusNetworkRescanInterval);
            if (data.dashboard && typeof data.dashboard === "object") {
                for (const key of ["enabled", "showOnHover", "showDashboard", "showMedia", "showPerformance", "showWeather"])
                    if (typeof data.dashboard[key] === "boolean") dashboard[key] = data.dashboard[key];
                if (Number.isFinite(data.dashboard.dragThreshold)) dashboard.dragThreshold = Math.max(0, data.dashboard.dragThreshold);
                if (data.dashboard.performance && typeof data.dashboard.performance === "object") {
                    for (const key of ["showCpu", "showGpu", "showMemory", "showStorage", "showNetwork", "showBattery"])
                        if (typeof data.dashboard.performance[key] === "boolean") dashboard.performance[key] = data.dashboard.performance[key];
                }
            }
            for (const group of ["launcher", "sidebar"])
                if (data[group] && typeof data[group] === "object") {
                    for (const key of ["enabled", "showOnHover"])
                        if (typeof data[group][key] === "boolean") root[group][key] = data[group][key];
                    for (const key of ["maxShown", "maxWallpapers", "dragThreshold", "minHoverThreshold"])
                        if (Number.isFinite(data[group][key]) && key in root[group])
                            root[group][key] = ["maxShown", "maxWallpapers"].includes(key)
                                ? Math.max(1, Math.min(50, data[group][key]))
                                : Math.max(0, data[group][key]);
                }
            if (data.utilities && typeof data.utilities === "object") {
                if (typeof data.utilities.enabled === "boolean") utilities.enabled = data.utilities.enabled;
                if (data.utilities.cards && typeof data.utilities.cards === "object")
                    for (const key of ["keepAwake", "recorder", "quickToggles"])
                        if (typeof data.utilities.cards[key] === "boolean") utilities.cards[key] = data.utilities.cards[key];
            }
            if (data.bar && data.bar.workspaces && typeof data.bar.workspaces === "object") {
                for (const key of ["activeIndicator", "activeTrail", "occupiedBg", "showWindows", "showAppIcons", "monochromeIcons", "showWindowsOnSpecialWorkspaces", "perMonitorWorkspaces"])
                    if (typeof data.bar.workspaces[key] === "boolean") bar.workspaces[key] = data.bar.workspaces[key];
                if (Number.isInteger(data.bar.workspaces.maxWindowIcons))
                    bar.workspaces.maxWindowIcons = Math.max(0, Math.min(20, data.bar.workspaces.maxWindowIcons));
                if (Number.isInteger(data.bar.workspaces.displayType))
                    bar.workspaces.displayType = Math.max(0, Math.min(1, data.bar.workspaces.displayType));
                for (const key of ["label", "occupiedLabel", "activeLabel"])
                    if (typeof data.bar.workspaces[key] === "string") bar.workspaces[key] = data.bar.workspaces[key];
                if (Number.isInteger(data.bar.workspaces.capitalisation))
                    bar.workspaces.capitalisation = Math.max(0, Math.min(2, data.bar.workspaces.capitalisation));
            }
            if (data.bar && typeof data.bar === "object") {
                // Old preferences may still contain removed top-bar keys.
                for (const key of ["showOnHover"])
                    if (key in bar && typeof data.bar[key] === "boolean") bar[key] = data.bar[key];
                if (Number.isInteger(data.bar.dragThreshold))
                    bar.dragThreshold = Math.max(0, data.bar.dragThreshold);
                for (const group of ["scrollActions", "tray", "activeWindow", "popouts", "clock"])
                    if (data.bar[group] && typeof data.bar[group] === "object")
                        for (const key of Object.keys(data.bar[group]))
                            if (key in bar[group] && typeof data.bar[group][key] === "boolean") bar[group][key] = data.bar[group][key];
                if (Array.isArray(data.bar.entries))
                    bar.entries = data.bar.entries.filter(value => value && typeof value.id === "string").map(value => ({ id: value.id, enabled: value.enabled !== false }));
            }
            if (typeof data.smartScheme === "boolean")
                smartScheme = data.smartScheme;
            if (typeof data.wallpaperDirectory === "string" && data.wallpaperDirectory.length > 0)
                wallpaperDirectory = data.wallpaperDirectory;
            if (typeof data.wallpaperEnabled === "boolean")
                wallpaperEnabled = data.wallpaperEnabled;
            if (Number.isFinite(data.wallpaperDim))
                wallpaperDim = Math.max(0, Math.min(80, Math.round(data.wallpaperDim)));
            if (typeof data.wallpaperRotation === "string")
                wallpaperRotation = ["off", "15m", "30m", "1h", "3h", "1d"].includes(data.wallpaperRotation) ? data.wallpaperRotation : "off";
            if (typeof data.wallpaperList === "string" && /^((folder|label):.{1,255})?$/.test(data.wallpaperList))
                wallpaperList = data.wallpaperList;
            if (typeof data.transparencyEnabled === "boolean")
                transparencyEnabled = data.transparencyEnabled;
            if (data.themePreferences && typeof data.themePreferences === "object" && !Array.isArray(data.themePreferences))
                themePreferences = data.themePreferences;
            if (ThemeProfiles.has(data.themeId))
                themeId = data.themeId;
            if (typeof data.reducedMotion === "boolean")
                reducedMotion = data.reducedMotion;
            if (typeof data.iconTheme === "string")
                iconTheme = data.iconTheme.slice(0, 128);
            if (data.overview !== undefined)
                overview = OverviewStyle.sanitise(data.overview);
            {
                const stored = SurfaceRegistry.sanitiseVariants(data.variants);
                variants = stored.choices;
                variantsForeign = stored.foreign;
                variantsUnknown = stored.unknown;
            }
            if (data.screens !== undefined)
                screens = ScreenPrefs.sanitise(data.screens);
            if (data.motionScale !== undefined)
                motionScale = WindowStyle.cleanMotionScale(data.motionScale);
            if (data.textScale && typeof data.textScale === "object")
                for (const role of Typography.TEXT_ROLES)
                    if (data.textScale[role] !== undefined)
                        textScale[role] = Typography.cleanTextScale(data.textScale[role]);
            if (data.windows !== undefined)
                windows = WindowStyle.sanitise(data.windows);
            if (data.gestures !== undefined)
                gestures = Gestures.sanitise(data.gestures);
            if (data.touchpad !== undefined)
                touchpad = Gestures.sanitiseTouchpad(data.touchpad);
            if (data.privateApps !== undefined)
                privateApps = WindowPrivacy.sanitise(data.privateApps);
            if (Array.isArray(data.projectSpace))
                projectSpace = ["terminal", "browser"].filter(part => data.projectSpace.includes(part));
            if (typeof data.borderSmoothing === "boolean")
                borderSmoothing = data.borderSmoothing;
            if (typeof data.desktopClockEnabled === "boolean")
                desktopClockEnabled = data.desktopClockEnabled;
            if (typeof data.desktopClockPosition === "string" && data.desktopClockPosition.length > 0)
                desktopClockPosition = normaliseClockPosition(data.desktopClockPosition);
            if (typeof data.desktopClockShowDate === "boolean")
                desktopClockShowDate = data.desktopClockShowDate;
            // The widget list replaces the single clock of 2.x: without a
            // list yet, an enabled clock becomes the first widget.
            if (Array.isArray(data.desktopWidgets))
                desktopWidgets = DesktopLayout.sanitiseList(data.desktopWidgets);
            else if (data.desktopClockEnabled === true)
                desktopWidgets = [DesktopLayout.legacyClock(desktopClockPosition, desktopClockShowDate)];
            if (Number.isInteger(data.borderThickness))
                borderThickness = Math.max(0, Math.min(20, data.borderThickness));
            if (typeof data.useTwelveHourClock === "boolean")
                useTwelveHourClock = data.useTwelveHourClock;
            if (typeof data.useSecondPrecision === "boolean")
                useSecondPrecision = data.useSecondPrecision;
            if (typeof data.useFahrenheit === "boolean")
                useFahrenheit = data.useFahrenheit;
            if (typeof data.useFahrenheitPerformance === "boolean")
                useFahrenheitPerformance = data.useFahrenheitPerformance;
            if (Number.isInteger(data.batteryLowWarningPercent))
                batteryLowWarningPercent = Math.max(0, Math.min(100, Math.round(data.batteryLowWarningPercent / 5) * 5));
            if (typeof data.weatherLocation === "string")
                weatherLocation = data.weatherLocation;
            if (typeof data.screenRecordSavePath === "string")
                screenRecordSavePath = data.screenRecordSavePath;
            if (typeof data.screenSnipSavePath === "string")
                screenSnipSavePath = data.screenSnipSavePath;
            if (Number.isInteger(data.weatherRefreshInterval))
                weatherRefreshInterval = Math.max(300000, Math.min(14400000, data.weatherRefreshInterval));
            if (typeof data.audioIncrement === "number")
                audioIncrement = Math.max(0.01, Math.min(1, data.audioIncrement));
            if (typeof data.brightnessIncrement === "number")
                brightnessIncrement = Math.max(0.01, Math.min(1, data.brightnessIncrement));
            if (typeof data.maxVolume === "number")
                maxVolume = Math.max(0, Math.min(2, data.maxVolume));
            if (Number.isInteger(data.osdTimeoutMs)) osdTimeoutMs = Math.max(500, Math.min(5000, data.osdTimeoutMs));
            if (typeof data.audioProtectionEnabled === "boolean") audioProtectionEnabled = data.audioProtectionEnabled;
            if (Number.isFinite(data.audioMaxIncrease)) audioMaxIncrease = Math.max(0.01, Math.min(1, data.audioMaxIncrease));
            if (typeof data.eqEnabled === "boolean") eqEnabled = data.eqEnabled;
            if (Array.isArray(data.eqGains) && data.eqGains.length === 10 && data.eqGains.every(Number.isFinite))
                eqGains = data.eqGains.map(value => Math.round(Math.max(-12, Math.min(12, value))));
            if (data.displayCalibration && typeof data.displayCalibration === "object") {
                if (typeof data.displayCalibration.enabled === "boolean")
                    colorCalibrationEnabled = data.displayCalibration.enabled;
                if (Number.isInteger(data.displayCalibration.temperature))
                    colorTemperature = Math.max(2500, Math.min(6500, data.displayCalibration.temperature));
                if (Number.isInteger(data.displayCalibration.gamma))
                    colorGamma = Math.max(50, Math.min(150, data.displayCalibration.gamma));
                const schedule = data.displayCalibration.schedule;
                if (schedule && typeof schedule === "object") {
                    if (typeof schedule.enabled === "boolean") nightLightSchedule = schedule.enabled;
                    if (validClock(schedule.from)) nightLightFrom = schedule.from;
                    if (validClock(schedule.to)) nightLightTo = schedule.to;
                }
            }
            if (SpectrumForms.valid(data.visualiserForm))
                visualiserForm = data.visualiserForm;
            if (Number.isInteger(data.visualiserBars))
                visualiserBars = Math.max(1, Math.min(256, data.visualiserBars));
            if (typeof data.visualiserEnabled === "boolean")
                visualiserEnabled = data.visualiserEnabled;
            if (typeof data.visualiserAutoHide === "boolean")
                visualiserAutoHide = data.visualiserAutoHide;
            if (typeof data.visualiserBlur === "boolean")
                visualiserBlur = data.visualiserBlur;
            if (typeof data.visualiserSpacing === "number")
                visualiserSpacing = Math.max(0, Math.min(10, data.visualiserSpacing));
            if (typeof data.visualiserRounding === "number")
                visualiserRounding = Math.max(0, Math.min(10, data.visualiserRounding));
            if (typeof data.defaultPlayer === "string")
                defaultPlayer = data.defaultPlayer;
            if (Array.isArray(data.playerAliases))
                playerAliases = data.playerAliases.filter(value => value && typeof value === "object");
            if (typeof data.toastAudioOutputChanged === "boolean")
                toastAudioOutputChanged = data.toastAudioOutputChanged;
            if (typeof data.toastAudioInputChanged === "boolean")
                toastAudioInputChanged = data.toastAudioInputChanged;
            if (typeof data.toastNowPlaying === "boolean")
                toastNowPlaying = data.toastNowPlaying;
            if (typeof data.crashNotice === "boolean")
                crashNotice = data.crashNotice;
            if (typeof data.gameSummary === "boolean")
                gameSummary = data.gameSummary;
            if (typeof data.gameReplay === "boolean")
                gameReplay = data.gameReplay;
            if (typeof data.gameTearing === "boolean")
                gameTearing = data.gameTearing;
            if (typeof data.hooks === "boolean")
                hooks = data.hooks;
            if (Number.isInteger(data.longJobSeconds))
                longJobSeconds = Math.max(0, Math.min(86400, data.longJobSeconds));
            if (Array.isArray(data.waitingAgents))
                waitingAgents = data.waitingAgents.filter(value => value === "claude" || value === "codex");
            if (typeof data.notificationExpire === "boolean")
                notificationExpire = data.notificationExpire;
            if (typeof data.suppressNotificationsInFullscreen === "boolean")
                suppressNotificationsInFullscreen = data.suppressNotificationsInFullscreen;
            if (Number.isInteger(data.notificationDefaultExpireTimeout))
                notificationDefaultExpireTimeout = Math.max(0, data.notificationDefaultExpireTimeout);
            if (Number.isInteger(data.notificationFullscreenExpireTimeout))
                notificationFullscreenExpireTimeout = Math.max(0, data.notificationFullscreenExpireTimeout);
            for (const key of ["notificationHistoryLimit", "notificationHistoryAppLimit"])
                if (Number.isInteger(data[key])) root[key] = Math.max(0, Math.min(2048, data[key]));
            if (typeof data.notificationActionOnClick === "boolean")
                notificationActionOnClick = data.notificationActionOnClick;
            if (typeof data.toastDndChanged === "boolean")
                toastDndChanged = data.toastDndChanged;
            const integrations = Array.isArray(data.enabledIntegrations) ? data.enabledIntegrations : [];
            enabledIntegrations = (Number.isInteger(data.integrationsRevision) ? integrations : integrations.concat(inheritedIntegrations(data)))
                .filter(value => typeof value === "string" && /^INT-[A-Z0-9]+-[0-9]{2}$/.test(value)).filter((value, index, all) => all.indexOf(value) === index).slice(0, 64);
            // Before the Center, having GitHub or Vercel on was having its alerts.
            integrationAlerts = ["INT-DEV-01", "INT-DEV-02"].filter(id => (Array.isArray(data.integrationAlerts) ? data.integrationAlerts : enabledIntegrations).includes(id));
            if (Array.isArray(data.mutedNotificationApps))
                mutedNotificationApps = data.mutedNotificationApps.filter(value => typeof value === "string" && value.trim().length > 0).slice(0, 64);
            if (typeof data.toastGameModeChanged === "boolean")
                toastGameModeChanged = data.toastGameModeChanged;
            if (typeof data.vimKeybinds === "boolean")
                vimKeybinds = data.vimKeybinds;
            if (Number.isInteger(data.workspacesShown))
                workspacesShown = Math.max(1, Math.min(20, data.workspacesShown));
            if (typeof data.idleInhibitWhenAudio === "boolean")
                idleInhibitWhenAudio = data.idleInhibitWhenAudio;
            if (typeof data.idleInhibitWhenCharging === "boolean")
                idleInhibitWhenCharging = data.idleInhibitWhenCharging;
            if (typeof data.idleLockBeforeSleep === "boolean")
                idleLockBeforeSleep = data.idleLockBeforeSleep;
            if (typeof data.idleSuspendOnBatteryOnly === "boolean")
                idleSuspendOnBatteryOnly = data.idleSuspendOnBatteryOnly;
            if (typeof data.lidInternalOffWithExternal === "boolean")
                lidInternalOffWithExternal = data.lidInternalOffWithExternal;
            if (typeof data.idleInhibitWhenFullscreen === "boolean")
                idleInhibitWhenFullscreen = data.idleInhibitWhenFullscreen;
            if (Array.isArray(data.idleTimeouts))
                idleTimeouts = data.idleTimeouts.filter(value => value && typeof value === "object").map(value => {
                    // Saved preferences may still carry the removed "unlock" return action.
                    if (value.returnAction !== "unlock")
                        return value;
                    const migrated = Object.assign({}, value);
                    delete migrated.returnAction;
                    return migrated;
                });
        } catch (_) {}
        loaded = true;
        adoptHubLegacy();
    }


    // An idle action's timeout in whole minutes, 0 when it is absent or off.
    // A timeout under a minute still reads as 1 so an active lock never
    // shows as "never".
    function idleMinutes(action: string): int {
        const entry = idleTimeouts.find(value => value.idleAction === action);
        return entry && (entry.enabled ?? true) ? Math.max(1, Math.round((entry.timeout ?? 0) / 60000)) : 0;
    }
    function setIdleMinutes(action: string, minutes: int): void {
        const entry = idleTimeouts.find(value => value.idleAction === action)
            ?? { respectInhibitors: true, idleAction: action };
        const others = idleTimeouts.filter(value => value.idleAction !== action);
        if (minutes <= 0 && action !== "lock") {
            idleTimeouts = others;
            return;
        }
        const updated = Object.assign({}, entry, minutes > 0 ? { enabled: true, timeout: minutes * 60000 } : { enabled: false });
        idleTimeouts = [...others, updated];
    }

    // Changes are written once they settle: dragging a slider or flipping
    // several switches in a row costs one write, not one per step.
    function save(): void {
        if (!loaded)
            return;
        revision++;
        if (futureSchema) {
            failedRevision = revision;
            saveState = "failed";
            saveError = qsTranslate("CortetsuConfig", "preferences.json tiene un formato más nuevo; no se modifica");
            return;
        }
        saveState = "pending";
        saveDelay.restart();
    }
    function reloadPreferences(): void {
        if (!writing && !resync && !saveDelay.running)
            storage.reload();
    }

    // `cortetsu config import|restore` (INT-PERS-04) replaced the file: reread
    // it, or the next save would write the in-memory copy back over it.
    property IpcHandler ipc: IpcHandler {
        target: "config"
        // load() only assigns the keys a file has: start from the defaults so a
        // key the new file lacks (or a removed file) does not keep its old value.
        function reload(): bool {
            if (root.writing || root.resync || saveDelay.running)
                return false;
            root.load(JSON.stringify(root.defaults));
            storage.reload();
            return true;
        }
    }

    function flush(): void {
        if (!saveDelay.running)
            return;
        saveDelay.stop();
        writeState();
    }

    function resynced(): void {
        resync = false;
        if (saveQueued)
            writeState();
    }

    function writeState(): void {
        if (!loaded)
            return;
        if (writing || resync) {
            saveQueued = true;
            return;
        }
        saveQueued = false;
        saveError = "";
        writingRevision = revision;
        const text = JSON.stringify(snapshot(), null, 2) + "\n";
        // FileView skips identical text and never emits saved: a value set and
        // set back inside one delay would leave writing stuck and every later
        // change queued forever.
        if (text === storage.text()) {
            saveState = "saved";
            storedRevision = writingRevision;
            stored();
            return;
        }
        writing = true;
        saveState = "saving";
        storage.setText(text);
    }

    // An older generation writes only the keys it knows. What it drops comes
    // back from the copy kept here, on the first start of this one after it.
    readonly property KeptCopy keptCopy: KeptCopy { name: "preferences" }
    property bool carried: false
    function carry(raw: string): string {
        let data;
        try {
            data = JSON.parse(raw);
        } catch (damaged) {
            return raw;
        }
        if (data?.schema !== 1)
            return raw;
        captureDefaults();
        const known = JSON.parse(JSON.stringify(snapshot()));
        const absent = CarryOver.missing(data, known);
        const kept = absent.length > 0 ? keptCopy.recall() : null;
        if (absent.length > 0) {
            // What could not be given back, and whether the user may still want it.
            lost = CarryOver.unusable(data, kept, known);
            if (keptCopy.foreign)
                offered = { absent, data: keptCopy.foreign, was: known };
        }
        const whole = kept ? CarryOver.preferences(data, kept, known) : data;
        return whole === data ? raw : JSON.stringify(whole);
    }

    property var lost: []
    // Values of a copy of another user or machine: never used without asking.
    property var offered: null
    function useOffered(): void {
        const now = JSON.parse(JSON.stringify(snapshot()));
        const { absent, data, was } = offered;
        offered = null;
        const known = Object.assign({}, now);
        for (const key of CarryOver.untouched(absent, was, now))
            delete now[key];
        load(JSON.stringify(CarryOver.preferences(now, data, known)));
        save();
    }

    // Every key, always: a missing one says an older generation wrote the file.
    function snapshot(): var {
        return ({ schema: 1, favouriteApps, hiddenApps, hiddenTrayIcons, terminalCommand, audioCommand, playbackCommand, explorerCommand, gpuType, lyricsBackend, statusIcons, quickToggles, vpn: { providers: vpn.providers, selectedProvider: vpn.selectedProvider, enabled: vpn.enabled }, actions, actionPrefix, specialPrefix, enableDangerousActions, useFuzzyApps, useFuzzyWallpapers, useFuzzyActions, useFuzzySchemes, useFuzzyVariants, smartScheme, wallpaperDirectory, wallpaperEnabled, wallpaperDim, wallpaperRotation, wallpaperList, wallpaperByScreen: true, transparencyEnabled, themeId, themePreferences, reducedMotion, motionScale, textScale: { secondary: textScale.secondary, body: textScale.body, title: textScale.title, display: textScale.display }, windows, privateApps, gestures, touchpad, projectSpace, iconTheme, overview, variants: SurfaceRegistry.serialiseVariants(variants, variantsForeign, variantsUnknown), screens, desktopClockEnabled, desktopClockPosition, desktopClockShowDate, desktopWidgets, borderThickness, borderSmoothing, useTwelveHourClock, useSecondPrecision, useFahrenheit, useFahrenheitPerformance, batteryLowWarningPercent, weatherLocation, screenRecordSavePath, screenSnipSavePath, weatherRefreshInterval, audioIncrement, brightnessIncrement, maxVolume, visualiserBars, visualiserForm, visualiserEnabled, visualiserAutoHide, visualiserBlur, visualiserSpacing, visualiserRounding, defaultPlayer, playerAliases, toastAudioOutputChanged, toastAudioInputChanged, toastNowPlaying, toastFullscreen, maxToasts, toastChargingChanged, toastCapsLockChanged, toastNumLockChanged, toastKbLayoutChanged, toastKbLimit, toastVpnChanged, notificationExpire, suppressNotificationsInFullscreen, notificationDefaultExpireTimeout, notificationFullscreenExpireTimeout, notificationHistoryLimit, notificationHistoryAppLimit, notificationActionOnClick, notificationOpenExpanded, mutedNotificationApps, enabledIntegrations, integrationsRevision, integrationAlerts, toastDndChanged, toastGameModeChanged, lockRecolourLogo, lockHideNotifs, notificationPrivate, quickSettingsExpanded, launcherListView, launcherSort, launcherProviderOrder, launcherProvidersOff, worldClockZones, wallpaperCompact, lockEnableFprint, lockMaxFprintTries, lockEnableHowdy, lockMaxHowdyTries, lockTriggerHowdyOnWake, vimKeybinds, workspacesShown, dashboardMediaUpdateInterval, dashboardResourceUpdateInterval, nexusWallpapersPerRow, nexusMaxNetworksShown, nexusNetworkRescanInterval, dashboard: { enabled: dashboard.enabled, showOnHover: dashboard.showOnHover, showDashboard: dashboard.showDashboard, showMedia: dashboard.showMedia, showPerformance: dashboard.showPerformance, showWeather: dashboard.showWeather, dragThreshold: dashboard.dragThreshold, performance: { showCpu: dashboard.performance.showCpu, showGpu: dashboard.performance.showGpu, showMemory: dashboard.performance.showMemory, showStorage: dashboard.performance.showStorage, showNetwork: dashboard.performance.showNetwork, showBattery: dashboard.performance.showBattery } }, launcher: { enabled: launcher.enabled, showOnHover: launcher.showOnHover, maxShown: launcher.maxShown, maxWallpapers: launcher.maxWallpapers, dragThreshold: launcher.dragThreshold }, sidebar: { enabled: sidebar.enabled, showOnHover: sidebar.showOnHover, dragThreshold: sidebar.dragThreshold, minHoverThreshold: sidebar.minHoverThreshold }, utilities: { enabled: utilities.enabled, cards: { keepAwake: utilities.cards.keepAwake, recorder: utilities.cards.recorder, quickToggles: utilities.cards.quickToggles } }, bar: { showOnHover: bar.showOnHover, dragThreshold: bar.dragThreshold, entries: bar.entries, scrollActions: { volume: bar.scrollActions.volume }, tray: { background: bar.tray.background, recolour: bar.tray.recolour }, activeWindow: { inverted: bar.activeWindow.inverted, showOnHover: bar.activeWindow.showOnHover }, popouts: { activeWindow: bar.popouts.activeWindow, statusIcons: bar.popouts.statusIcons, tray: bar.popouts.tray }, clock: { background: bar.clock.background, showIcon: bar.clock.showIcon }, workspaces: { activeIndicator: bar.workspaces.activeIndicator, activeTrail: bar.workspaces.activeTrail, occupiedBg: bar.workspaces.occupiedBg, showWindows: bar.workspaces.showWindows, showAppIcons: bar.workspaces.showAppIcons, monochromeIcons: bar.workspaces.monochromeIcons, maxWindowIcons: bar.workspaces.maxWindowIcons, showWindowsOnSpecialWorkspaces: bar.workspaces.showWindowsOnSpecialWorkspaces, perMonitorWorkspaces: bar.workspaces.perMonitorWorkspaces, displayType: bar.workspaces.displayType, label: bar.workspaces.label, occupiedLabel: bar.workspaces.occupiedLabel, activeLabel: bar.workspaces.activeLabel, capitalisation: bar.workspaces.capitalisation } }, idleInhibitWhenAudio, idleInhibitWhenCharging, idleLockBeforeSleep, idleTimeouts, idleSuspendOnBatteryOnly, lidInternalOffWithExternal, idleInhibitWhenFullscreen,
            themeIntegrations,
            audioProtectionEnabled, audioMaxIncrease, eqEnabled, eqGains, crashNotice, longJobSeconds, gameSummary, gameReplay, gameTearing, hooks, waitingAgents,
            osdTimeoutMs,
            bottomHub: {
                anchor: bottomHub.anchor,
                anchors: bottomHub.anchors,
                offsets: bottomHub.offsets,
                positions: bottomHub.positions,
                windowPreviews: bottomHub.windowPreviews,
                windowThumbnails: bottomHub.windowThumbnails,
                spacing: bottomHub.spacing,
                order: bottomHub.order,
                mirrored: bottomHub.mirrored,
                segments: { mode: bottomHub.segments.mode, apps: bottomHub.segments.apps, tray: bottomHub.segments.tray, status: bottomHub.segments.status, media: bottomHub.segments.media },
                statusCluster: { audio: bottomHub.statusCluster.audio, network: bottomHub.statusCluster.network, bluetooth: bottomHub.statusCluster.bluetooth, battery: bottomHub.statusCluster.battery, showNotificationCount: bottomHub.statusCluster.showNotificationCount, showValues: bottomHub.statusCluster.showValues }
            },
            displayCalibration: { enabled: colorCalibrationEnabled, temperature: colorTemperature, gamma: colorGamma,
                schedule: { enabled: nightLightSchedule, from: nightLightFrom, to: nightLightTo } } });
    }

    property Timer saveDelay: Timer {
        interval: 300
        onTriggered: root.writeState()
    }

    // A change still waiting when the shell goes away is written at once.
    Component.onDestruction: {
        storage.blockWrites = true;
        flush();
    }

    function setFavouriteApps(values: list<string>): void {
        favouriteApps = values.filter(value => typeof value === "string");
        save();
    }

    function setWorkspacesShown(value: int): void {
        workspacesShown = Math.max(1, Math.min(20, value));
        save();
    }

    property var recovery: FileView {
        path: root.path + ".damaged"
        watchChanges: false
        printErrors: false
        blockLoading: false
        onSaveFailed: error => root.loadError += " (" + FileViewError.toString(error) + ")"
    }

    property var storage: FileView {
        path: root.path
        // The shell owns this file. Watching our own atomic writes caused the
        // initial snapshot to race with the new favourite-app list.
        watchChanges: false
        printErrors: false
        onLoaded: {
            if (root.resync) {
                root.resynced();
                return;
            }
            // Once, at the start: a file imported later says what it says.
            const raw = text(), whole = root.carried ? raw : root.carry(raw);
            root.carried = true;
            root.load(whole);
            if (whole !== raw)
                root.save();
            else if (!root.futureSchema && !root.loadError)
                Qt.callLater(() => root.keptCopy.keep(raw));
        }
        // No file yet (a first run): the defaults stand and the first change
        // creates it. Without this nothing would ever be saved.
        onLoadFailed: error => {
            if (root.resync)
                root.resynced();
            else if (error === FileViewError.FileNotFound)
                root.loaded = true;
        }
        onSaved: {
            root.writing = false;
            root.storedRevision = root.writingRevision;
            if (root.saveQueued) {
                root.writeState();
                return;
            }
            // A change that arrived while this write was in flight is still
            // waiting on its own delay.
            if (!root.saveDelay.running)
                root.saveState = "saved";
            root.keptCopy.keep(root.storage.text());
            root.stored();
        }
        onSaveFailed: error => {
            root.writing = false;
            root.resync = true;
            Qt.callLater(() => root.storage.reload());
            root.saveState = "failed";
            root.saveError = FileViewError.toString(error);
            root.failedRevision = root.saveQueued ? root.revision : root.writingRevision;
            root.saveQueued = false;
        }
    }
}
