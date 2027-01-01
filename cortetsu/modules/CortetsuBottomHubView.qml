import QtQuick
import Quickshell
import "../theme"
import "HubAnchor.js" as HubAnchor
import "HubLayout.js" as HubLayout
import "HubMetrics.js" as HubMetrics
import "WindowPreview.js" as WindowPreview

// The Hub's islands on one edge of a monitor. `anchor` (HubAnchor.js) says
// which edge and how they are packed: spread along it, or together at one
// end. A lateral Hub stacks the same islands; nothing is rotated.
//
// Positions that leave this item (popout anchors) are measured along the
// edge: x on a horizontal Hub, y on a lateral one.
Item {
    id: root

    property string anchor: HubAnchor.fallback
    // The anchor the islands are laid out for. It follows `anchor` with
    // the layout animations off: a Hub that changes edge is placed at once,
    // while islands that grow or appear on the same edge glide.
    property string layoutAnchor: HubAnchor.fallback
    property bool glide: false
    onAnchorChanged: {
        glide = false;
        layoutAnchor = anchor;
        glideOn.restart();
    }
    Component.onCompleted: {
        layoutAnchor = anchor;
        glideOn.restart();
    }
    // One shot after an edge change: the window takes its new size from the
    // compositor a moment later, and that reflow must not glide either.
    Timer {
        id: glideOn
        interval: 250
        onTriggered: root.glide = true
    }
    readonly property var place: HubAnchor.describe(layoutAnchor)
    // Towards the middle of the screen: where an engaged island leans.
    readonly property var inward: {
        const travel = HubAnchor.popoutTravel(layoutAnchor);
        return Qt.point(-travel.x, -travel.y);
    }
    readonly property bool vertical: place.vertical
    readonly property string tooltipPlacement: place.edge === "top" ? "below"
        : place.edge === "left" ? "right" : place.edge === "right" ? "left" : "above"
    // The largest tooltip any Hub control can show (CortetsuTooltip reports
    // it; it only grows). The window keeps that much room on its inner side,
    // outside its input mask, so a tooltip never lands on its own control.
    property size tooltipExtent: Qt.size(0, 0)
    // A popout or panel from the Hub is showing: its tooltips step aside so
    // none lands on it (CortetsuTooltip reads this from its host).
    readonly property bool tooltipsSuppressed: engagedPopout.length > 0 || statusPanelOpen || launcherActive
    readonly property real tooltipRoom: tooltipExtent.height <= 0 ? 0
        : (vertical ? tooltipExtent.width : tooltipExtent.height) + CortetsuDesign.spacingCompact + 6

    required property bool launcherActive
    required property int workspaceCount
    required property int workspaceDisplayType
    required property bool workspaceShowAppIcons
    required property bool workspaceMonochromeIcons
    property bool trayMonochromeIcons: false
    property var trayMenuKeyHandler: null
    property var appPreviewKeyHandler: null
    property string openPopoutName: ""
    // The popout showing on this screen, "" while none is or it is closing.
    property string engagedPopout: ""
    // A panel opened from the status island (notifications, calendar,
    // session) is showing on this screen.
    property bool statusPanelOpen: false
    required property var workspaceAppIconSources
    required property int workspaceOffset
    required property int activeWsId
    required property var occupiedWorkspaceIds
    required property var dockItems
    required property var trayItems
    readonly property var dockDelegateModel: ScriptModel {
        values: root.dockItems
        objectProp: "key"
    }
    readonly property var trayDelegateModel: ScriptModel {
        values: root.trayItems
        objectProp: "key"
    }
    required property bool modeVisible
    required property bool appsVisible
    required property bool trayVisible
    required property bool statusVisible
    // The media island (CortetsuMediaSegment.track); optional like the rest of
    // what older callers do not know.
    property var mediaTrack: null
    property bool mediaLively: true

    required property string volumeIcon
    required property bool volumeMuted
    required property string networkIcon
    required property string networkTooltip
    required property bool networkActive
    required property string bluetoothIcon
    required property bool bluetoothActive
    required property string batteryIcon
    property real batteryLevel: -1
    property string batteryState: "none"
    property string networkTrack: ""
    required property bool batteryCritical
    required property string batteryTooltip
    required property bool audioVisible
    required property bool networkVisible
    required property bool bluetoothVisible
    required property bool batteryVisible
    required property bool statusPopoutsEnabled
    required property int notificationCount
    required property bool sidebarActive
    required property bool recordingActive
    property bool microphoneActive: false
    property bool microphoneMuted: false
    property string microphoneUsers: ""
    property var waiting: null
    required property bool dndActive
    required property bool idleInhibited
    required property date now
    required property bool sessionActive

    signal launcherRequested()
    signal workspaceRequested(int workspaceId)
    signal appActivateRequested(string key)
    signal appTogglePinnedRequested(string key)
    signal appCloseRequested(string key)
    signal appCycleRequested(string key, int direction)
    signal appPreviewHoverRequested(string key, real centerX)
    signal appPreviewHoverEnded(string key)
    signal appPreviewRequested(string key, real centerX)
    signal trayHoverRequested(string itemKey, real centerX)
    signal trayHoverEnded(string itemKey)
    signal trayActivateRequested(string itemKey)
    signal traySecondaryActivateRequested(string itemKey)
    // One notch (120) of wheel anywhere on the Hub that no control takes:
    // +1 is the next workspace, as SUPER + wheel down.
    signal workspaceWheel(int step)
    signal traySecondaryRequested(string itemKey, real centerX)
    signal attachedControlRequested(string mode, real centerX)
    signal attachedControlEntered(string mode, real centerX)
    signal systemControlsEntered()
    signal systemControlsExited()
    signal detachedControlRequested(string mode)
    signal volumeMuteRequested()
    signal volumeWheel(real delta)
    signal notificationsRequested()
    signal stopRecordingRequested()
    signal toggleDndRequested()
    signal toggleMicrophoneRequested()
    signal waitingRequested()
    signal toggleIdleInhibitorRequested()
    signal calendarRequested()
    signal sessionRequested()
    signal mediaToggleRequested()
    signal mediaStepRequested(int direction)
    signal mediaOpenRequested(real centerX)
    signal mediaHoverRequested(real centerX)
    signal mediaHoverEnded()
    signal moreRequested(real centerX, bool byKeyboard)
    signal moreHoverRequested(real centerX)
    signal moreHoverEnded()
    property var moreKeyHandler: null

    readonly property Item notificationsButton: statusSegment.notificationsButton
    readonly property Item batteryControl: statusSegment.batteryControl
    readonly property Item traySegmentItem: traySegment
    readonly property Item appRailItem: appSegment
    readonly property Item launcherButton: leftSegment.launcherButtonItem

    // What the Hub takes from its edge.
    // Settings → Hub → density (SurfaceRegistry: bar); HubMetrics.js sizes.
    property bool compact: false
    // Settings → Hub → shape (SurfaceRegistry: hub): one band along the edge
    // instead of four islands. The islands keep their place and sizes and only
    // stop drawing their own ground (CortetsuIsland).
    property bool banded: false
    readonly property Item band: bandItem
    readonly property var metrics: HubMetrics.of(compact, CortetsuDesign.rowHeight)
    readonly property real thickness: metrics.hub
    // The popouts the status island opens.
    readonly property var statusModes: ["audio", "network", "bluetooth", "battery", "kblayout", "lockstatus", "activewindow"]
    readonly property real edgeGap: 8
    // Between the three groups (Núcleo, Aplicaciones, Sistema), and between
    // the two islands of Sistema (tray and status) and the two of Núcleo
    // (mode and media), which belong together.
    // Settings → Hub: "compact" | "standard" | "airy". Optional so older
    // callers and tests keep the standard rhythm.
    property string spacing: "standard"
    readonly property real gap: spacing === "compact" ? 8 : spacing === "airy" ? 20 : 12
    readonly property real pairGap: spacing === "compact" ? 3 : spacing === "airy" ? 6 : 4
    // The order of the three groups along the edge, from its start:
    // a permutation of "core" (Núcleo), "apps" and "system" (tray + status).
    // Optional so older callers and tests keep the classic order.
    property var order: ["core", "apps", "system"]
    readonly property var groups: ["core", "apps", "system"].every(g => (order ?? []).includes(g)) && (order ?? []).length === 3
        ? order : ["core", "apps", "system"]

    implicitWidth: thickness
    implicitHeight: thickness

    // The islands the pointer can reach, in this item's coordinates. The
    // window's input mask is exactly these, so the air between two islands
    // belongs to whatever is behind the Hub.
    readonly property var islands: [leftSegment, appSegment, traySegment, statusSegment, mediaSegment, moreSegment]
    function along(item: Item): real { return !item.visible ? 0 : root.vertical ? item.height : item.width; }
    function across(item: Item): real {
        return Math.round(((root.vertical ? root.width : root.height) - (root.vertical ? item.width : item.height)) / 2);
    }
    function step(item: Item): real { return root.along(item) > 0 ? root.along(item) + root.gap : 0; }

    readonly property real length: vertical ? height : width
    // What does not fit waits behind «Más» (HubLayout.folded). It is worked
    // out from what each part would take, never from what is drawn now, and
    // the media island counts with its full room: a short title must not
    // bring it back for one song.
    readonly property real mediaRoom: Math.min(200, Math.round(length * 0.09))
    readonly property var fit: HubLayout.folded(length - edgeGap * 2 - (position >= 0 ? HubAnchor.dragTravel(length) : 0), {
        mode: modeVisible ? leftSegment.fullLength : 0,
        spaces: modeVisible ? leftSegment.spaces : 0,
        status: statusVisible ? statusSegment.fullLength : 0,
        controls: statusVisible ? statusSegment.controlsLength : 0,
        day: statusVisible ? statusSegment.dayLength : 0,
        apps: appsVisible && dockItems.length > 0
            ? Math.min(position >= 0 ? thickness + CortetsuDesign.spacingStandard : 180,
                dockItems.length * ((vertical ? metrics.appItemLong : metrics.appItem) + HubMetrics.pillSpacing) + 24) : 0,
        tray: trayVisible && trayItems.length > 0
            ? trayItems.length * ((vertical ? metrics.trayItemLong : metrics.trayItem) + 2) + 18 : 0,
        media: !mediaTrack?.title ? 0 : 20 + metrics.island - 16 + CortetsuDesign.spacingCompact + 22
            + (vertical || mediaRoom < 60 ? 0 : mediaRoom + CortetsuDesign.spacingCompact),
        more: metrics.island
    }, gap, pairGap)
    // As text: a new list that says the same must not build anything again.
    readonly property string foldedNames: fit.parts.join(",")
    readonly property var folded: foldedNames.length > 0 ? foldedNames.split(",") : []
    readonly property real mediaLength: along(mediaSegment)
    // A control that had the keyboard and is folded leaves it to «Más», and
    // «Más» to the launcher when nothing is behind it any more. One that hides
    // keeps the keyboard in Qt; a workspace that goes away loses it.
    readonly property Item keyboardItem: Window.activeFocusItem
    property bool keyboardInside: false
    function within(item: Item): bool {
        for (let at = item; at; at = at.parent)
            if (at === root)
                return true;
        return false;
    }
    function settleKeyboard(): void {
        if (keyboardInside && (!keyboardItem?.visible || !within(keyboardItem)))
            (moreSegment.visible ? moreSegment.buttonItem : leftSegment.launcherButtonItem).forceActiveFocus();
        keyboardInside = within(keyboardItem);
    }
    onKeyboardItemChanged: {
        if (within(keyboardItem))
            keyboardInside = true;
        else if (!settling)
            keyboardInside = false;
    }
    // True from the moment something folds until the keyboard has its place.
    property bool settling: false
    onFoldedChanged: {
        settling = true;
        keyboardSettle.restart();
    }
    // Once everything that depends on what is folded has been told.
    Timer {
        id: keyboardSettle
        interval: 0
        onTriggered: { root.settleKeyboard(); root.settling = false; }
    }
    readonly property real coreLength: along(leftSegment) + mediaLength + (along(leftSegment) > 0 && mediaLength > 0 ? pairGap : 0)
    readonly property real appsLength: along(appSegment)
    readonly property real trayLength: along(traySegment)
    readonly property real statusLength: along(statusSegment)
    readonly property real moreStep: folded.length > 0 ? moreSegment.implicitWidth + pairGap : 0
    readonly property real systemLength: moreStep + trayLength + statusLength + (trayLength > 0 && statusLength > 0 ? pairGap : 0)
    // The visible groups end to end, without a gap after the last one.
    readonly property real packedLength: {
        const steps = groupStep("core") + groupStep("apps") + groupStep("system");
        return Math.max(0, steps > 0 ? steps - gap : 0);
    }
    property real position: -1
    readonly property bool spread: place.pack === "spread" && position < 0
    // A corner Hub's distance from its corner (Ajustes → Hub, per monitor).
    property real offset: 0
    readonly property real packedStart: position >= 0
        ? HubAnchor.fractionStart(position, length, edgeGap, packedLength)
        : HubAnchor.packedStart(place.pack, length, edgeGap, packedLength, offset)

    // Every position below is read from lengths only, never from another
    // island's position: a pack, edge or order change cannot form a loop.
    function groupLength(group: string): real {
        return group === "core" ? coreLength : group === "apps" ? appsLength : systemLength;
    }
    function groupStep(group: string): real {
        const size = groupLength(group);
        return size > 0 ? size + gap : 0;
    }
    // Spread: the first slot starts at the edge, the second is centred and
    // the third ends at the far edge, whatever group holds each. Packed: the
    // groups follow one another from packedStart.
    function groupAt(group: string): real {
        const slot = groups.indexOf(group);
        if (spread) {
            if (slot === 0)
                return edgeGap;
            if (slot === 2)
                return length - edgeGap - groupLength(group);
            // Centred, but never over its neighbours: a long Sistema on a
            // lateral Hub would otherwise run into the middle group. When the
            // three do not fit at all, the middle one follows the first.
            const centred = Math.round((length - groupLength(group)) / 2);
            const low = edgeGap + groupStep(groups[0]);
            const high = length - edgeGap - groupStep(groups[2]) - groupLength(group);
            return low > high ? low : Math.max(low, Math.min(high, centred));
        }
        let at = packedStart;
        for (let i = 0; i < slot; ++i)
            at += groupStep(groups[i]);
        return at;
    }

    readonly property real modeAt: groupAt("core")
    readonly property real mediaAt: modeAt + (along(leftSegment) > 0 ? along(leftSegment) + pairGap : 0)
    readonly property real appsAt: groupAt("apps")
    // Inside Sistema «Más» comes first, then the tray and the status island.
    readonly property real moreAt: groupAt("system")
    readonly property real trayAt: moreAt + moreStep
    readonly property real statusAt: trayAt + (trayLength > 0 ? trayLength + pairGap : 0)

    // The rail grows as far as its slot allows. Centred (spread, middle
    // slot): the longer neighbour bounds it on both sides. At a spread end:
    // up to the centred group. Packed: whatever the other groups leave.
    readonly property real appRailMaxWidth: {
        const others = groups.filter(group => group !== "apps");
        const slot = groups.indexOf("apps");
        if (spread && slot === 1)
            return Math.max(180, length - Math.max(groupLength(others[0]), groupLength(others[1])) * 2 - 64);
        if (spread)
            return Math.max(180, (length - groupLength(groups[1])) / 2 - edgeGap - gap * 2);
        return Math.max(180, length - edgeGap * 2 - groupStep(others[0]) - groupStep(others[1]));
    }

    // Touchpads send small deltas: add them up to whole notches.
    WheelHandler {
        property real pending: 0
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            pending += event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
            while (Math.abs(pending) >= 120) {
                const step = pending < 0 ? 1 : -1;
                pending += step * 120;
                root.workspaceWheel(step);
            }
        }
    }

    Item {
        id: bandItem
        // The thickest island and the 2 px an engaged island leans inward
        // (HubLean), so nothing it draws crosses the band's edge.
        readonly property real depth: root.metrics.tray + 4
        // From the first visible group to the last: spread across the edge it
        // is the whole edge, packed in a corner it wraps the groups only, as
        // HubAnchor.footprint does, and with no group there is no band. It
        // reads where the islands are drawn, not where they are going, so an
        // island gliding to its new place never leaves the band.
        readonly property var span: {
            const shown = root.islands.filter(island => root.along(island) > 0);
            const start = island => root.vertical ? island.y : island.x;
            const end = island => start(island) + root.along(island);
            return shown.length ? [Math.min(...shown.map(start)), Math.max(...shown.map(end))] : null;
        }
        visible: root.banded && span !== null
        z: -1
        x: root.vertical ? Math.round((root.width - depth) / 2) : span?.[0] ?? 0
        y: root.vertical ? span?.[0] ?? 0 : Math.round((root.height - depth) / 2)
        width: root.vertical ? depth : span ? span[1] - span[0] : 0
        height: root.vertical ? (span ? span[1] - span[0] : 0) : depth

        CortetsuIsland {}
    }

    // An engaged island leans 2 px towards its popout; islands that grow
    // or appear glide to their new place (layoutAnchor keeps an edge change
    // instant). Durations are motion tokens, so reduced motion is instant.
    CortetsuModeSegment {
        id: leftSegment

        engaged: root.launcherActive
        transform: HubLean { engaged: leftSegment.engaged; inward: root.inward }
        // design-lint: allow motion-layout-property: an island glides to the place its neighbours left it; the input mask follows
        Behavior on x { enabled: root.glide; HubGlide {} }
        // design-lint: allow motion-layout-property: same glide along a lateral Hub
        Behavior on y { enabled: root.glide; HubGlide {} }

        visible: root.modeVisible
        brief: root.folded.includes("spaces")
        vertical: root.vertical
        compact: root.compact
        banded: root.banded
        tooltipPlacement: root.tooltipPlacement
        x: root.vertical ? root.across(leftSegment) : root.modeAt
        y: root.vertical ? root.modeAt : root.across(leftSegment)
        launcherActive: root.launcherActive
        workspaceCount: root.workspaceCount
        workspaceDisplayType: root.workspaceDisplayType
        workspaceShowAppIcons: root.workspaceShowAppIcons
        workspaceMonochromeIcons: root.workspaceMonochromeIcons
        workspaceAppIconSources: root.workspaceAppIconSources
        workspaceOffset: root.workspaceOffset
        activeWsId: root.activeWsId
        occupiedWorkspaceIds: root.occupiedWorkspaceIds
        onLauncherRequested: root.launcherRequested()
        onWorkspaceRequested: workspaceId => root.workspaceRequested(workspaceId)
    }

    CortetsuMediaSegment {
        id: mediaSegment

        engaged: root.engagedPopout === "media"
        transform: HubLean { engaged: mediaSegment.engaged; inward: root.inward }
        // design-lint: allow motion-layout-property: an island glides to the place its neighbours left it; the input mask follows
        Behavior on x { enabled: root.glide; HubGlide {} }
        // design-lint: allow motion-layout-property: same glide along a lateral Hub
        Behavior on y { enabled: root.glide; HubGlide {} }

        vertical: root.vertical
        compact: root.compact
        banded: root.banded
        tooltipPlacement: root.tooltipPlacement
        x: root.vertical ? root.across(mediaSegment) : root.mediaAt
        y: root.vertical ? root.mediaAt : root.across(mediaSegment)
        track: root.folded.includes("media") ? null : root.mediaTrack
        lively: root.mediaLively && root.visible
        textRoom: root.mediaRoom
        roomy: root.vertical || root.fit.spare >= root.mediaRoom * 0.6
        onToggleRequested: root.mediaToggleRequested()
        onStepRequested: direction => root.mediaStepRequested(direction)
        onOpenRequested: centerX => root.mediaOpenRequested(root.mediaAt + centerX)
        onHoverRequested: centerX => root.mediaHoverRequested(root.mediaAt + centerX)
        onHoverEnded: root.mediaHoverEnded()
    }

    CortetsuAppRail {
        id: appSegment

        engaged: root.engagedPopout.startsWith(WindowPreview.prefix)
        transform: HubLean { engaged: appSegment.engaged; inward: root.inward }
        // design-lint: allow motion-layout-property: an island glides to the place its neighbours left it; the input mask follows
        Behavior on x { enabled: root.glide; HubGlide {} }
        // design-lint: allow motion-layout-property: same glide along a lateral Hub
        Behavior on y { enabled: root.glide; HubGlide {} }

        visible: root.appsVisible && root.dockItems.length > 0 && !root.folded.includes("apps")
        vertical: root.vertical
        compact: root.compact
        banded: root.banded
        tooltipPlacement: root.tooltipPlacement
        x: root.vertical ? root.across(appSegment) : root.appsAt
        y: root.vertical ? root.appsAt : root.across(appSegment)
        items: root.dockItems
        delegateModel: root.dockDelegateModel
        maxWidth: root.position < 0 ? root.appRailMaxWidth : Math.min(root.appRailMaxWidth,
            Math.max(root.thickness + CortetsuDesign.spacingStandard,
                root.length - root.edgeGap * 2 - root.coreLength - root.systemLength
                - root.gap * 2 - HubAnchor.dragTravel(root.length)))
        onActivateRequested: key => root.appActivateRequested(key)
        onTogglePinnedRequested: key => root.appTogglePinnedRequested(key)
        onCloseRequested: key => root.appCloseRequested(key)
        onCycleRequested: (key, direction) => root.appCycleRequested(key, direction)
        previewKeyHandler: root.appPreviewKeyHandler
        onPreviewHoverRequested: (key, centerX) => root.appPreviewHoverRequested(key, root.appsAt + centerX)
        onPreviewHoverEnded: key => root.appPreviewHoverEnded(key)
        onPreviewRequested: (key, centerX) => root.appPreviewRequested(key, root.appsAt + centerX)
    }

    CortetsuMoreSegment {
        id: moreSegment

        engaged: root.engagedPopout === "hubmore" || (statusSegment.controlsFolded && root.statusModes.includes(root.engagedPopout))
        transform: HubLean { engaged: moreSegment.engaged; inward: root.inward }
        // design-lint: allow motion-layout-property: an island glides to the place its neighbours left it; the input mask follows
        Behavior on x { enabled: root.glide; HubGlide {} }
        // design-lint: allow motion-layout-property: same glide along a lateral Hub
        Behavior on y { enabled: root.glide; HubGlide {} }

        visible: root.folded.length > 0
        vertical: root.vertical
        compact: root.compact
        banded: root.banded
        tooltipPlacement: root.tooltipPlacement
        attention: (root.folded.includes("tray") && root.trayItems.some(item => item.needsAttention))
            || (statusSegment.controlsFolded && root.batteryVisible && root.batteryCritical)
        keyHandler: root.moreKeyHandler
        x: root.vertical ? root.across(moreSegment) : root.moreAt
        y: root.vertical ? root.moreAt : root.across(moreSegment)
        onOpenRequested: (centerX, byKeyboard) => root.moreRequested(root.moreAt + centerX, byKeyboard)
        onHoverRequested: centerX => root.moreHoverRequested(root.moreAt + centerX)
        onHoverEnded: root.moreHoverEnded()
    }

    CortetsuTraySegment {
        id: traySegment

        engaged: root.engagedPopout.startsWith("traymenu")
        transform: HubLean { engaged: traySegment.engaged; inward: root.inward }
        // design-lint: allow motion-layout-property: an island glides to the place its neighbours left it; the input mask follows
        Behavior on x { enabled: root.glide; HubGlide {} }
        // design-lint: allow motion-layout-property: same glide along a lateral Hub
        Behavior on y { enabled: root.glide; HubGlide {} }

        visible: root.trayVisible && root.trayItems.length > 0 && !root.folded.includes("tray")
        vertical: root.vertical
        compact: root.compact
        banded: root.banded
        tooltipPlacement: root.tooltipPlacement
        x: root.vertical ? root.across(traySegment) : root.trayAt
        y: root.vertical ? root.trayAt : root.across(traySegment)
        items: root.trayItems
        delegateModel: root.trayDelegateModel
        monochromeIcons: root.trayMonochromeIcons
        menuKeyHandler: root.trayMenuKeyHandler
        openPopoutName: root.openPopoutName
        onHoverRequested: (itemKey, centerX) => root.trayHoverRequested(itemKey, root.trayAt + centerX)
        onHoverEnded: itemKey => root.trayHoverEnded(itemKey)
        onActivateRequested: itemKey => root.trayActivateRequested(itemKey)
        onSecondaryActivateRequested: itemKey => root.traySecondaryActivateRequested(itemKey)
        onSecondaryRequested: (itemKey, centerX) => root.traySecondaryRequested(itemKey, root.trayAt + centerX)
    }

    CortetsuStatusSegment {
        id: statusSegment

        engaged: root.statusPanelOpen || (!controlsFolded && root.statusModes.includes(root.engagedPopout))
        controlsFolded: root.folded.includes("controls")
        dayFolded: root.folded.includes("day")
        transform: HubLean { engaged: statusSegment.engaged; inward: root.inward }
        // design-lint: allow motion-layout-property: an island glides to the place its neighbours left it; the input mask follows
        Behavior on x { enabled: root.glide; HubGlide {} }
        // design-lint: allow motion-layout-property: same glide along a lateral Hub
        Behavior on y { enabled: root.glide; HubGlide {} }

        visible: root.statusVisible
        vertical: root.vertical
        compact: root.compact
        banded: root.banded
        tooltipPlacement: root.tooltipPlacement
        x: root.vertical ? root.across(statusSegment) : root.statusAt
        y: root.vertical ? root.statusAt : root.across(statusSegment)
        volumeIcon: root.volumeIcon
        volumeMuted: root.volumeMuted
        networkIcon: root.networkIcon
        networkTooltip: root.networkTooltip
        networkActive: root.networkActive
        bluetoothIcon: root.bluetoothIcon
        bluetoothActive: root.bluetoothActive
        batteryIcon: root.batteryIcon
        batteryLevel: root.batteryLevel
        batteryState: root.batteryState
        networkTrack: root.networkTrack
        batteryCritical: root.batteryCritical
        batteryTooltip: root.batteryTooltip
        audioVisible: root.audioVisible
        networkVisible: root.networkVisible
        bluetoothVisible: root.bluetoothVisible
        batteryVisible: root.batteryVisible
        statusPopoutsEnabled: root.statusPopoutsEnabled
        notificationCount: root.notificationCount
        sidebarActive: root.sidebarActive
        recordingActive: root.recordingActive
        microphoneActive: root.microphoneActive
        microphoneMuted: root.microphoneMuted
        microphoneUsers: root.microphoneUsers
        waiting: root.waiting
        dndActive: root.dndActive
        idleInhibited: root.idleInhibited
        now: root.now
        sessionActive: root.sessionActive
        onAttachedControlRequested: (mode, centerX) => root.attachedControlRequested(mode, root.statusAt + centerX)
        onAttachedControlEntered: (mode, centerX) => root.attachedControlEntered(mode, root.statusAt + centerX)
        onSystemControlsEntered: root.systemControlsEntered()
        onSystemControlsExited: root.systemControlsExited()
        onDetachedControlRequested: mode => root.detachedControlRequested(mode)
        onVolumeMuteRequested: root.volumeMuteRequested()
        onVolumeWheel: delta => root.volumeWheel(delta)
        onNotificationsRequested: root.notificationsRequested()
        onStopRecordingRequested: root.stopRecordingRequested()
        onToggleDndRequested: root.toggleDndRequested()
        onToggleMicrophoneRequested: root.toggleMicrophoneRequested()
        onWaitingRequested: root.waitingRequested()
        onToggleIdleInhibitorRequested: root.toggleIdleInhibitorRequested()
        onCalendarRequested: root.calendarRequested()
        onSessionRequested: root.sessionRequested()
    }
}
