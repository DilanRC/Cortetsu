import QtQml
import Quickshell
import "../modules"
import "../modules/SurfaceRegistry.js" as Surfaces

PersistentProperties {
    id: root
    required property ShellScreen modelData

    readonly property CortetsuScreenState cortetsuState: CortetsuScreenState {
        legacyState: root
        showWindow: flag => CortetsuShellState.showWindow(flag)
    }

    property bool bar
    property bool osd
    property bool session
    property bool launcher
    property bool dashboard
    // Opened by touching the top edge. DashboardHost then owns closing it,
    // because its layer takes the pointer away from the drawers window.
    property string dashboardOpenedBy: ""
    property bool settings
    property bool sidebar
    // Where the Hub's system island (the bell) sits along the Hub's edge, in
    // screen coordinates; -1 without a Hub. The notification center opens there.
    property real sidebarAlong: -1
    property int dashboardTab

    property bool overview
    property bool calendar
    property bool clipboard
    property bool hardware
    property bool center
    property bool displayManager
    property bool wallpaperManager
    property bool keyboards
    property bool cheatsheet
    property bool claude
    property bool desktopWidgets

    // Derived input/layer flags live only in cortetsuState.
    function resetTransientState(): void {
        for (const flag of Surfaces.names)
            root[flag] = false;
    }

    Component.onCompleted: {
        // Overlay visibility and input ownership are session state, never preferences.
        root.resetTransientState();
        CortetsuShellState.registerState(modelData, root);
    }
    Component.onDestruction: CortetsuShellState.unregisterState(modelData, root)
}
