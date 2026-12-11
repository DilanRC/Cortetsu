import QtQuick
import Quickshell
import "../bar" as Bar
import "../dashboard" as Dashboard
import "../launcher" as Launcher
import "../notifications" as Notifications
import "../osd" as Osd
import "../session" as Session
import "../sidebar" as Sidebar
import ".."
import "../../components"
import "../utilities" as Utilities
import "../bar/popouts" as BarPopouts
import "../../theme"
import "../HubAnchor.js" as HubAnchor
import "../HubMetrics.js" as HubMetrics

Item {
    id: root
    required property ShellScreen screen
    required property ScreenState screenState
    required property Bar.BarWrapper bar
    required property real borderThickness

    readonly property alias osd: osd
    readonly property alias osdWrapper: osdWrapper
    readonly property alias notifications: notifications
    readonly property alias session: session
    readonly property alias sessionWrapper: sessionWrapper
    readonly property alias launcher: launcher
    readonly property alias dashboard: dashboard
    readonly property alias popouts: popoutsWrapper.content
    readonly property alias popoutsWrapper: popoutsWrapper
    readonly property alias utilities: utilities
    readonly property alias sidebar: sidebar

    // What the Hub takes from each edge of this screen. The panels that
    // share an edge with it stand clear by this much.
    // The compact Hub (SurfaceRegistry: bar) takes less of its edge.
    readonly property real hubHeight: HubMetrics.reserve(CortetsuConfig.compactHub, CortetsuDesign.rowHeight, CortetsuDesign.bottomHubHeight)
    readonly property var hubReserved: HubAnchor.reserved(
        CortetsuConfig.bottomHub.anchorFor(root.screen?.name ?? ""), root.hubHeight)

    anchors.fill: parent
    anchors.margins: borderThickness
    anchors.leftMargin: bar.implicitWidth

    function miniClearance(left: real, panelWidth: real): real {
        // ponytail: only the top capsule or pill pushes panels down; at the bottom
        // it sits centred above the Hub, where no panel docks, and the
        // floating slab keeps to the middle of the right edge.
        // Revisit if a bottom-centred panel appears.
        if (miniOsd.atBottom || miniOsd.floating || miniOsd.opacity <= 0 || left >= miniOsd.x + miniOsd.width || left + panelWidth <= miniOsd.x)
            return 0;
        return miniOsd.height + CortetsuDesign.spacingStandard * 2;
    }

    // The floating slab steps left of the notification drawer and the cards
    // where they cover its height, as the capsule pushes them down.
    function besideRightPanels(edgeX: real, top: real, slabWidth: real, slabHeight: real): real {
        let x = edgeX;
        for (const panel of [sidebar, notifications]) {
            if (!panel.visible || panel.width <= 0 || panel.height <= 0
                    || panel.y >= top + slabHeight || panel.y + panel.height <= top
                    || panel.x >= x + slabWidth || panel.x + panel.width <= x)
                continue;
            x = Math.min(x, panel.x - slabWidth - CortetsuDesign.spacingStandard);
        }
        return x;
    }

    Component.onCompleted: CortetsuShellState.registerComponents(root.screen, root)
    Component.onDestruction: CortetsuShellState.unregisterComponents(root.screen, root)

    Item {
        id: osdWrapper
        // Keep transient OSD cards clear of the Hub, wherever it sits.
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.hubReserved.bottom + CortetsuDesign.spacingStandard
        anchors.right: parent.right
        anchors.rightMargin: sessionWrapper.anchors.rightMargin + session.width * (1 - session.offsetScale)
        clip: session.visible
        implicitWidth: osd.implicitWidth * (1 - osd.offsetScale)
        implicitHeight: osd.implicitHeight
        Osd.Wrapper {
            id: osd
            screen: root.screen
            screenState: root.screenState
            sidebarOrSessionVisible: session.visible
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
        }
    }

    // The mini OSD, in the variant chosen in Settings (SurfaceRegistry.js,
    // components): the capsule or the minimal pill at the top centre of this
    // monitor (bottom centre when this screen says so), or the floating slab
    // at the right edge, each clear of the Hub on its edge. It takes no
    // pointer and no focus (no region in the input mask), and is independent
    // of where the control center opens. Only the chosen variant exists, and it is built
    // with the drawer window, not when it shows: its first frame is one
    // vsync. Choosing another variant rebuilds it once.
    Loader {
        id: miniOsd
        objectName: "miniOsd"
        readonly property string variant: CortetsuConfig.variantFor("miniOsd")
        readonly property bool floating: variant === "floating"
        readonly property bool shown: osd.miniShown
        readonly property bool atBottom: !floating && CortetsuConfig.forScreen(root.screen, "osd.position") === "bottom"
        // A hidden reading moves 12 px back towards its edge and fades.
        property real hiddenShift: shown ? 0 : 12
        active: true
        asynchronous: false
        // ponytail: one component per variant, chosen by name; placement and
        // the room other panels leave (miniClearance, besideRightPanels) are
        // per variant. Another variant adds its entry here, its Component
        // below, its placement, and its option in OsdVariantPicker.qml.
        readonly property var sources: ({ capsule: capsuleMini, floating: floatingMini, minimal: minimalMini })
        sourceComponent: sources[variant] ?? capsuleMini
        // Placed by position, not by anchors that change with the variant:
        // the top and centre anchors held together for one update fix the
        // height, and the Loader then forces it on the next variant (at
        // start-up the capsule loads before the preferences do).
        x: floating
            ? root.besideRightPanels(parent.width - width - root.hubReserved.right - CortetsuDesign.spacingStandard + hiddenShift
                - session.width * (1 - session.offsetScale), y, width, height)
            : (parent.width - width) / 2
        y: floating ? (parent.height - height) / 2
            : atBottom ? parent.height - height - root.hubReserved.bottom - CortetsuDesign.spacingStandard + hiddenShift
            : root.hubReserved.top + CortetsuDesign.spacingStandard - hiddenShift
        visible: opacity > 0
        opacity: shown ? 1 : 0
        z: 50

        Behavior on opacity {
            NumberAnimation { duration: CortetsuDesign.motionFastMs; easing.type: Easing.OutCubic }
        }
        Behavior on hiddenShift {
            NumberAnimation { duration: CortetsuDesign.motionFastMs; easing.type: Easing.OutCubic }
        }
    }

    Component {
        id: capsuleMini
        Osd.MiniSlider {
            kind: osd.compactKind
            value: osd.miniValue
            maximum: osd.miniMaximum
            available: osd.miniAvailable
            muted: osd.miniMuted
            name: osd.miniName
            detail: osd.miniDetail
            art: osd.miniArt
        }
    }

    Component {
        id: minimalMini
        Osd.MiniMinimal {
            kind: osd.compactKind
            value: osd.miniValue
            maximum: osd.miniMaximum
            available: osd.miniAvailable
            muted: osd.miniMuted
            name: osd.miniName
            detail: osd.miniDetail
            art: osd.miniArt
        }
    }

    Component {
        id: floatingMini
        Osd.MiniFloating {
            kind: osd.compactKind
            value: osd.miniValue
            maximum: osd.miniMaximum
            available: osd.miniAvailable
            muted: osd.miniMuted
            name: osd.miniName
            detail: osd.miniDetail
            art: osd.miniArt
        }
    }

    Notifications.Wrapper {
        id: notifications
        screenState: root.screenState
        popupsHere: CortetsuConfig.forScreen(root.screen, "notifications.popups") !== false
        sidebarPanel: sidebar
        osdPanel: osdWrapper
        sessionPanel: sessionWrapper
        utilitiesPanel: utilities
        anchors.top: parent.top
        anchors.right: parent.right
        // The same inset as the notification drawer on this edge
        // (sidebar/Wrapper.qml), so a card never touches the screen corner.
        anchors.topMargin: CortetsuDesign.spacingCompact + root.hubReserved.top
            + root.miniClearance(x, width)
        anchors.rightMargin: CortetsuDesign.spacingCompact + root.hubReserved.right
    }

    Item {
        id: sessionWrapper
        visible: false
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: parent.right
        anchors.rightMargin: root.hubReserved.right
        clip: false
        implicitWidth: session.implicitWidth * (1 - session.offsetScale)
        implicitHeight: session.implicitHeight
    Session.Wrapper {
        id: session
        visible: false
            screenState: root.screenState
            sidebarVisible: sidebar.visible
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
        }
    }

    Launcher.Wrapper {
        id: launcher
        visible: false
        screen: root.screen
        screenState: root.screenState
        panels: root
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
    }
    Dashboard.Wrapper {
        id: dashboard
        visible: false
        screenState: root.screenState
        hubReserved: root.hubReserved
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
    }
    BarPopouts.ClipWrapper { id: popoutsWrapper; screen: root.screen; borderThickness: root.borderThickness }
    BarPopouts.CortetsuWindowInfoPopup {
        id: windowInfo
        screen: root.screen
        client: CortetsuHypr.activeToplevel
        popouts: popoutsWrapper.content
        visible: popoutsWrapper.content.detachedMode === "winfo"
        anchors.centerIn: parent
        z: 100
    }
    Utilities.Wrapper {
        id: utilities
        screenState: root.screenState
        popouts: popoutsWrapper.content
        anchors.bottom: parent.bottom
        anchors.right: parent.right
    }
    // The notification center: as tall as its content, opening out of the
    // Hub's system island towards the middle of the screen, wherever the Hub
    // sits (HubAnchor.popoutPosition, the same rule as the attached popouts).
    Sidebar.Wrapper {
        id: sidebar
        readonly property string hubAnchorId: CortetsuConfig.bottomHub.anchorFor(root.screen?.name ?? "")
        // The island's position in screen coordinates, to this item's.
        readonly property real along: (root.screenState?.sidebarAlong ?? -1) < 0 ? -1
            : root.screenState.sidebarAlong - (HubAnchor.describe(hubAnchorId).vertical ? root.y : root.x)
        readonly property var spot: HubAnchor.popoutPosition(hubAnchorId, along, width, height,
            root.width, root.height, root.hubHeight, 8, 8)
        screenState: root.screenState
        hubReserved: root.hubReserved
        travel: HubAnchor.popoutTravel(hubAnchorId)
        readonly property real miniGap: root.miniClearance(x, width)
        availableHeight: root.height - 16 - root.hubReserved.top - root.hubReserved.bottom - miniGap
        x: HubAnchor.popoutPosition(hubAnchorId, along, width, 0,
            root.width, root.height, root.hubHeight, 8, 8).x
        y: miniGap > 0 ? Math.max(spot.y, root.hubReserved.top + miniGap) : spot.y
    }
}
