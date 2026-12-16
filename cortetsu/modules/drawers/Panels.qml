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
import "../osd/MiniPlacement.js" as MiniPlacement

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
    readonly property real hubHeight: HubMetrics.reserve(CortetsuConfig.hubCompactOn(root.screen), CortetsuDesign.rowHeight, CortetsuDesign.bottomHubHeight)
    readonly property var hubReserved: HubAnchor.reserved(
        CortetsuConfig.bottomHub.anchorFor(root.screen?.name ?? ""), root.hubHeight)

    anchors.fill: parent
    anchors.margins: borderThickness
    anchors.leftMargin: bar.implicitWidth

    // The panels on the right a reading there keeps clear of: pushed down by
    // a top-right one, stepped aside from by the others (MiniPlacement.pushesPanels).
    readonly property var rightPanels: [sidebar, notifications, utilities]

    function panelRects(panels: var): var {
        return panels.filter(panel => panel.visible && panel.width > 0 && panel.height > 0)
            .map(panel => ({ x: panel.x, y: panel.y, width: panel.width, height: panel.height }));
    }

    function miniClearance(left: real, panelWidth: real): real {
        // ponytail: only a reading on the top edge pushes panels down; on the
        // bottom edge it sits above the Hub and steps left of the cards
        // (besideRightPanels), and the floating slab keeps to the middle of
        // the right edge. Revisit if a bottom-docked panel appears.
        if (!MiniPlacement.pushesPanels(miniOsd.place.edge) || miniOsd.opacity <= 0 || left >= miniOsd.x + miniOsd.width || left + panelWidth <= miniOsd.x)
            return 0;
        return miniOsd.height + CortetsuDesign.spacingStandard * 2;
    }

    // A reading on the right edge or in the bottom-right corner steps left
    // of the right panels where they cover its height.
    function besideRightPanels(edgeX: real, top: real, slabWidth: real, slabHeight: real): real {
        let x = edgeX;
        for (const panel of panelRects(root.rightPanels)) {
            if (panel.y >= top + slabHeight || panel.y + panel.height <= top
                    || panel.x >= x + slabWidth || panel.x + panel.width <= x)
                continue;
            x = Math.min(x, panel.x - slabWidth - CortetsuDesign.spacingStandard);
        }
        return x;
    }

    // Where the mini OSD sits and what it keeps clear of, for `qs ipc call
    // miniOsd placement` (realm qa). The cards count only where they show.
    function miniPlacement(): var {
        const area = { width: root.width, height: root.height };
        const rect = { x: miniOsd.x, y: miniOsd.y, width: miniOsd.width, height: miniOsd.height };
        return {
            variant: miniOsd.variant, position: miniOsd.position, edge: miniOsd.place.edge, side: miniOsd.place.side,
            shown: miniOsd.shown, rect: [rect.x, rect.y, rect.width, rect.height], area: [area.width, area.height],
            hubAnchor: CortetsuConfig.bottomHub.anchorFor(root.screen?.name ?? ""), reserved: root.hubReserved,
            clearOfHub: MiniPlacement.clearOfHub(rect, area, root.hubReserved),
            overPanels: panelRects(root.rightPanels).some(panel => MiniPlacement.overlaps(rect, panel)),
            topCentre: MiniPlacement.atTopCentre(rect, area)
        };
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
    // components) and placed by osd/MiniPlacement.js: the floating slab (the
    // default) in the middle of the right edge, the capsule at the centre of
    // the top or bottom edge, or the minimal pill there or in a corner
    // (osd.position, per screen), each clear of the Hub on every edge. It
    // takes no pointer and no focus (no region in the input mask), and is
    // independent of where the control center opens. Only the chosen variant
    // exists, and it is built with the drawer window, not when it shows: its
    // first frame is one vsync. Choosing another variant rebuilds it once.
    Loader {
        id: miniOsd
        objectName: "miniOsd"
        readonly property string variant: CortetsuConfig.variantFor("miniOsd")
        readonly property bool shown: osd.miniShown
        readonly property string position: CortetsuConfig.forScreen(root.screen, "osd.position")
        // { x, y, edge, side, hide } before the panels it steps aside for.
        readonly property var place: MiniPlacement.place(variant, position,
            { width: parent.width, height: parent.height }, { width, height },
            root.hubReserved, CortetsuDesign.spacingStandard)
        readonly property bool onRight: place.side === "right"
        // One direction only (MiniPlacement.pushesPanels): a top-right
        // reading pushes the right panels down and never steps aside, since
        // their place depends on its own and the two would loop.
        readonly property bool avoidsRightPanels: onRight && !MiniPlacement.pushesPanels(place.edge)
        // A hidden reading moves 12 px back towards its edge and fades.
        property real hiddenShift: shown ? 0 : 12
        active: true
        asynchronous: false
        // ponytail: one component per variant, chosen by name; placement and
        // the room other panels leave (miniClearance, besideRightPanels) are
        // per variant. Another variant adds its entry here, its Component
        // below, its placement, and its option in OsdVariantPicker.qml.
        readonly property var sources: ({ capsule: capsuleMini, floating: floatingMini, minimal: minimalMini })
        sourceComponent: sources[variant] ?? floatingMini
        // Placed by position, not by anchors that change with the variant:
        // the top and centre anchors held together for one update fix the
        // height, and the Loader then forces it on the next variant (at
        // start-up the default loads before the preferences do).
        readonly property real sessionShift: onRight ? session.width * (1 - session.offsetScale) : 0
        x: avoidsRightPanels
            ? root.besideRightPanels(place.x + place.hide.x * hiddenShift - sessionShift, y, width, height)
            : place.x + place.hide.x * hiddenShift - sessionShift
        y: place.y + place.hide.y * hiddenShift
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
