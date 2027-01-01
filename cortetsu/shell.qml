//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1
//@ pragma DefaultEnv QS_DROP_EXPENSIVE_FONTS=1
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
//@ pragma DefaultEnv QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
//@ pragma DefaultEnv QML_DISK_CACHE=aot,qmlc-read
//@ pragma DefaultEnv QV4_GC_TIMELIMIT=0
// QML_DISK_CACHE: read the compiled QML, never write it. Qt syncs every file it
// writes to disk, 1.7 s more on a start without a cache; cortetsu-qml-cache
// writes it outside the start.
// QV4_GC_TIMELIMIT: collect garbage in one pass. The incremental collector of
// Qt 6.12.1 can free the properties of a live QML object ("Cannot find member
// data"): the Hub popouts then stop opening and clicks cross the drawers.

import QtQuick
import Quickshell
import "modules"
import "modules/drawers"
import "modules/background"
import "modules/areapicker"
import "modules/screenshare"
import "modules/lock"
import "modules/alarm"
import "modules/pomodoro"
import "services"

ShellRoot {
    id: root
    settings.watchFiles: false
    // The first icon-theme lookup initialises the platform theme's icon
    // engine (qtengine). Done here, on the GUI thread, before any
    // asynchronous `image://icon` load; otherwise the pixmap reader thread
    // does it and Qt warns that it parented objects across threads.
    readonly property string iconThemeWarmup: Quickshell.iconPath("application-x-executable", true)
    // Keep the wallpaper lifecycle controller alive with the shell so its
    // monitor-aware IPC contract is available before the first visual open.
    readonly property var wallpaperController: WallpaperController
    // Owns the active scheme and feeds it to the design tokens from startup.
    readonly property var colours: CortetsuColours
    // Owns the Pomodoro daemon and its phase-end toasts from startup.
    readonly property var pomodoro: Pomodoro
    // Owns the alarm daemon from startup, so an alarm rings with the Calendar closed.
    readonly property var alarm: Alarm
    // Owns the lyrics bridge from startup, so the spicetify extension's
    // answer for the current song is there before the dashboard opens.
    readonly property var lyrics: Lyrics
    // Restores a saved display colour filter at start.
    readonly property var displayCalibration: DisplayCalibration
    // Asks Hyprland to reread the window look after Settings or a context changes it.
    readonly property var hyprWindowStyle: HyprWindowStyle
    // Re-applies the saved icon theme if something else replaced it.
    readonly property var iconThemes: IconThemes
    // The area picker, for surfaces that offer a capture (control center).
    readonly property var screenshotPicker: areaPicker
    Binding { target: ShellState; property: "shellRoot"; value: root }
    ShellLifecycle {}
    // One coordinator belongs to this shell session. All automation domains
    // remain disabled until the user grants consent in Settings.
    readonly property bool policySessionAvailable: (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "").length > 0
        && (Quickshell.env("XDG_RUNTIME_DIR") || "").length > 0
    readonly property var policyBridge: policyBridgeLoader.item
    Loader {
        id: policyBridgeLoader
        active: root.policySessionAvailable
        source: "modules/CortetsuPolicyBridge.qml"
    }
    Loader {
        active: CortetsuConfig.crashNotice
        source: "modules/CrashWatch.qml"
    }
    Loader {
        active: CortetsuConfig.longJobSeconds > 0
        source: "modules/LongJobs.qml"
    }
    Loader {
        active: CortetsuConfig.gameSummary
        source: "modules/GameLogs.qml"
    }
    Loader {
        active: CortetsuConfig.gameReplay
        source: "modules/GameReplay.qml"
    }
    Loader {
        active: CortetsuConfig.hooks
        source: "modules/HookEvents.qml"
    }
    ServiceLoader {}
    WarmUp {}
    Background {}
    Drawers {}
    BottomHub {}
    AreaPicker { id: areaPicker; locked: lock.lockReady }
    // Screencast picker for xdg-desktop-portal-hyprland (cortetsu-share-picker).
    ScreenShare { areaPicker: areaPicker; locked: lock.lockReady }
    DashboardHost {}
    // Closed at start, and everything built here keeps the bar waiting: these
    // two come right after it, or at once for whoever asks first.
    property bool barUp: false
    Timer { interval: 300; running: true; onTriggered: root.barUp = true }
    Loader {
        active: root.barUp || CortetsuShellState.allStates().some(state => state.launcher)
        source: "modules/LauncherHost.qml"
    }
    SettingsHost {}
    Loader {
        active: root.barUp || CortetsuShellState.allStates().some(state => state.session)
        Component.onCompleted: setSource("modules/SessionHost.qml", { lockController: lock })
    }
    PolkitHost {}
    SecretPromptHost {}
    FileChooserHost {}
    RetainedSurfacesHost {}
    SurfaceWindowsHost {}
    Lock { id: lock }
    Binding { target: Orbital; property: "locked"; value: lock.lockReady }
    Binding { target: Players; property: "locked"; value: lock.lockReady }
    Shortcuts {}
    GestureShortcuts { lockController: lock }
    BatteryMonitor {}
    OverviewController {}
    MiniOsdController {}
    VariantsController {}
    SwitcherController { lockController: lock }
    CalendarController {}
    ClipboardController {}
    HardwareController {}
    CenterController {}
    KeyboardsController {}
    CheatsheetController {}
    ClaudeController {}
    DesktopWidgetsController {}
    DisplayController {}
    IdleMonitors { lock: lock }
    LidMonitor {}
}
