import QtQuick
// Not used here: without the disk cache Quickshell serves the shell itself,
// and only prepares the folders that some import names. Without this one the
// pages would not find their sections (test-early-open-nested.py).
import "pages"

// What each destination shows: a file of pages/, read and compiled the first
// time it is visited. Settings used to compile the whole of them to show one.
// Each page only arranges sections; a section reads and writes its own service.
QtObject {
    // Written out: check-qml-compile.sh finds the files a surface loads by
    // these literals, to check them and to keep them in the disk cache.
    readonly property var pages: ({
        home: Qt.resolvedUrl("pages/HomePage.qml"),
        about: Qt.resolvedUrl("pages/AboutPage.qml"),
        display: Qt.resolvedUrl("pages/DisplayPage.qml"),
        sound: Qt.resolvedUrl("pages/SoundPage.qml"),
        power: Qt.resolvedUrl("pages/PowerPage.qml"),
        shortcuts: Qt.resolvedUrl("pages/ShortcutsPage.qml"),
        touchpad: Qt.resolvedUrl("pages/TouchpadPage.qml"),
        capture: Qt.resolvedUrl("pages/CapturePage.qml"),
        bluetooth: Qt.resolvedUrl("pages/BluetoothPage.qml"),
        input: Qt.resolvedUrl("pages/InputPage.qml"),
        wifi: Qt.resolvedUrl("pages/WifiPage.qml"),
        screens: Qt.resolvedUrl("pages/ScreensPage.qml"),
        clock: Qt.resolvedUrl("pages/ClockPage.qml"),
        icons: Qt.resolvedUrl("pages/IconsPage.qml"),
        themes: Qt.resolvedUrl("pages/ThemesPage.qml"),
        windows: Qt.resolvedUrl("pages/WindowsPage.qml"),
        background: Qt.resolvedUrl("pages/BackgroundPage.qml"),
        bottomhub: Qt.resolvedUrl("pages/BottomhubPage.qml"),
        launcher: Qt.resolvedUrl("pages/LauncherPage.qml"),
        notifications: Qt.resolvedUrl("pages/NotificationsPage.qml"),
        automation: Qt.resolvedUrl("pages/AutomationPage.qml"),
        weather: Qt.resolvedUrl("pages/WeatherPage.qml"),
        motion: Qt.resolvedUrl("pages/MotionPage.qml"),
        sync: Qt.resolvedUrl("pages/SyncPage.qml"),
        profiles: Qt.resolvedUrl("pages/ProfilesPage.qml"),
        contexts: Qt.resolvedUrl("pages/ContextsPage.qml"),
        privacy: Qt.resolvedUrl("pages/PrivacyPage.qml"),
        library: Qt.resolvedUrl("pages/LibraryPage.qml"),
        updates: Qt.resolvedUrl("pages/UpdatesPage.qml"),
        diagnostics: Qt.resolvedUrl("pages/DiagnosticsPage.qml")
    })

    function source(id: string): url { return pages[id] ?? ""; }
}
