import QtQuick
import "../.."

// The real Hub (CortetsuBottomHubView) with sample data, for the Hub's
// variant pickers: three workspaces, two apps, a track, one tray icon and the
// status island. Its controls emit nowhere; the status island still reads the
// battery charge and the clock format of the session.
CortetsuBottomHubView {
    width: 900
    height: thickness
    Accessible.ignored: true
    anchor: "bottom-center"
    launcherActive: false
    workspaceCount: 3; workspaceDisplayType: 0; workspaceShowAppIcons: false; workspaceMonochromeIcons: false
    workspaceAppIconSources: ({}); workspaceOffset: 0; activeWsId: 1; occupiedWorkspaceIds: [1, 2]
    dockItems: [
        { key: "terminal", title: qsTr("Terminal"), active: true, pinned: true, running: true, windowCount: 1, iconSource: "image://icon/kitty" },
        { key: "browser", title: qsTr("Navegador"), active: false, pinned: true, running: true, windowCount: 2, iconSource: "image://icon/firefox" },
        { key: "files", title: qsTr("Archivos"), active: false, pinned: true, running: false, windowCount: 0, iconSource: "image://icon/org.gnome.Nautilus" }
    ]
    trayItems: [{ key: "sample", id: "sample", title: qsTr("Bandeja"), needsAttention: false, iconSource: "image://icon/input-keyboard", onlyMenu: false, hasMenu: true }]
    modeVisible: true; appsVisible: true; trayVisible: true; statusVisible: true
    // A sample track: the analyser stays off.
    mediaTrack: ({ title: qsTr("Canción"), artist: qsTr("Artista"), art: "", playing: true }); mediaLively: false
    volumeIcon: "volume_up"; volumeMuted: false; networkIcon: "wifi"; networkTooltip: ""; networkActive: true
    bluetoothIcon: "bluetooth"; bluetoothActive: false; batteryIcon: "battery_5_bar"; batteryLevel: 0.72; batteryState: "discharging"
    batteryCritical: false; batteryTooltip: ""
    audioVisible: true; networkVisible: true; bluetoothVisible: true; batteryVisible: true
    statusPopoutsEnabled: false; notificationCount: 2; sidebarActive: false; recordingActive: false
    dndActive: false; idleInhibited: false; now: new Date(2026, 11, 11, 12, 4); sessionActive: false
}
