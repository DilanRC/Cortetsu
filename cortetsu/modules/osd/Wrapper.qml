import QtQuick
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import ".."
import "../../theme"
import "../../services"
import "../CortetsuOverlayPolicy.js" as OverlayPolicy

Item {
    id: root

    required property var screen
    required property var screenState
    required property bool sidebarOrSessionVisible
    readonly property var monitor: Brightness.getMonitorForScreen(screen)
    property real offsetScale: screenState?.osd ? 0 : 1
    property real sidebarOffset: sidebarOrSessionVisible ? CortetsuDesign.spacingStandard : 0
    property real volume: CortetsuAudio.volume
    property bool muted: CortetsuAudio.muted
    readonly property bool volumeAvailable: !!CortetsuAudio.sink?.ready && !!CortetsuAudio.sink?.audio
    property real brightness: monitor?.supported ? monitor.brightness : -1
    property bool compactVisible: false
    // "volume" | "brightness" | "microphone" | "profile" | "media"
    property string compactKind: "volume"
    // power-profiles-daemon reports its first value after start-up; that
    // reading is not a change the user made and is not announced.
    property bool profileSettled: false
    // The last media state announced (player, track, playing): a repeated
    // metadata signal or a seek is not a new event.
    property string lastMediaKey: ""
    // The microphone whose mute state has been seen settled. A mute change
    // that arrives with a new default source is that source's own state,
    // not something the user just did, and is not announced.
    property var settledSource: CortetsuAudio.source
    readonly property bool fullVisible: !!screenState?.osd
    // Interactions.qml controls hover state through the wrapper instance.
    property bool hovered: false
    onFullVisibleChanged: if (fullVisible) content.active = true

    function show(): void {
        if (!screenState)
            return;
        compactTimer.stop();
        compactVisible = false;
        OverlayPolicy.open(CortetsuShellState.allStates(), screenState, "osd");
    }

    function showMini(kind: string): void {
        if (!screenState || screenState.osd
                || screenState.cortetsuState?.fullscreenTransitionProgress >= 1)
            return;
        compactKind = kind;
        compactVisible = true;
        compactTimer.restart();
    }

    visible: offsetScale < 1
    anchors.rightMargin:
        (-implicitWidth - CortetsuDesign.spacingStandard - sidebarOffset) * offsetScale
    implicitWidth: content.implicitWidth
    implicitHeight: content.implicitHeight
    opacity: 1 - offsetScale
    // design-lint: allow motion-scale-from-zero: 0.98 to 1, slides in with the fade
    scale: 1 - 0.015 * offsetScale
    transformOrigin: Item.Right

    Connections {
        target: CortetsuAudio
        function onVolumeChanged(): void {
            root.volume = CortetsuAudio.volume;
            if (CortetsuShellState.forActive() === root.screenState)
                root.showMini("volume");
        }
        function onMutedChanged(): void {
            root.muted = CortetsuAudio.muted;
            if (CortetsuShellState.forActive() === root.screenState)
                root.showMini("volume");
        }
        function onSourceChanged(): void {
            Qt.callLater(() => root.settledSource = CortetsuAudio.source);
        }
        function onSourceMutedChanged(): void {
            if (CortetsuAudio.source && root.settledSource === CortetsuAudio.source
                    && CortetsuShellState.forActive() === root.screenState)
                root.showMini("microphone");
        }
    }

    Connections {
        target: PowerProfiles
        function onProfileChanged(): void {
            if (root.profileSettled && CortetsuShellState.forActive() === root.screenState)
                root.showMini("profile");
        }
    }

    // Play, pause and a new track of the active player, on the active
    // monitor. A player that just became the active one is not a change the
    // user made; the same player, track and state again is not news.
    function announceMedia(): void {
        const player = Players.active;
        if (!player || CortetsuShellState.forActive() !== root.screenState)
            return;
        const playing = player.playbackState === MprisPlaybackState.Playing;
        if (!playing && player.playbackState !== MprisPlaybackState.Paused)
            return;
        const key = `${player.identity}\u001f${player.trackTitle ?? ""}\u001f${playing}`;
        if (key === root.lastMediaKey)
            return;
        root.lastMediaKey = key;
        root.showMini("media");
    }

    Connections {
        target: Players.active
        function onPlaybackStateChanged(): void { root.announceMedia(); }
        function onTrackTitleChanged(): void {
            if (Players.active?.playbackState === MprisPlaybackState.Playing)
                root.announceMedia();
        }
    }

    Timer {
        running: true
        interval: 3000
        onTriggered: root.profileSettled = true
    }

    Connections {
        target: monitor
        function onBrightnessChanged(): void {
            root.brightness = monitor?.supported ? monitor.brightness : -1;
            root.showMini("brightness");
        }
    }

    Connections {
        target: root.screenState
        function onOsdChanged(): void {
            // The control center stays until it is dismissed (Escape, its
            // close button, a click outside, or the pointer leaving after a
            // hover open); only the transient OSD times out.
            if (root.screenState?.osd) {
                compactTimer.stop();
                root.compactVisible = false;
            }
        }
    }

    Behavior on offsetScale {
        NumberAnimation {
            duration: screenState?.osd
                ? CortetsuDesign.motionStandardMs
                : CortetsuDesign.motionFastMs
            easing.type: Easing.OutCubic
        }
    }

    Timer {
        id: compactTimer
        interval: Math.max(500, CortetsuConfig.osdTimeoutMs - 200)
        onTriggered: root.compactVisible = false
    }

    // The control center, built on its first opening and kept. The mini OSD
    // does not wait for it.
    Loader {
        id: content
        active: false
        Component.onCompleted: if (root.fullVisible) active = true
        visible: root.fullVisible
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        sourceComponent: Content {
            monitor: root.monitor
            screenState: root.screenState
            screen: root.screen
            volume: root.volume
            muted: root.muted
            brightness: root.brightness
            onHoveredChanged: root.hovered = hovered
        }
    }

    // What the mini OSD shows. The capsule itself sits at the top centre of
    // this monitor (drawers/Panels.qml), apart from the control center.
    readonly property bool miniShown: root.compactVisible && !root.fullVisible
    readonly property real miniValue: root.compactKind === "volume" ? root.volume
        : root.compactKind === "microphone" ? CortetsuAudio.sourceVolume
        : root.compactKind === "profile" ? PowerProfiles.profile
        : root.compactKind === "media" ? (Players.active?.playbackState === MprisPlaybackState.Playing ? 1 : 0)
        : root.brightness
    readonly property real miniMaximum: root.compactKind === "brightness" ? 1 : CortetsuConfig.maxVolume
    readonly property bool miniAvailable: root.compactKind === "volume" ? root.volumeAvailable
        : root.compactKind === "microphone" ? !!CortetsuAudio.source?.audio
        : root.compactKind === "profile" ? true
        : root.compactKind === "media" ? !!Players.active : root.brightness >= 0
    readonly property bool miniMuted: root.compactKind === "microphone" ? CortetsuAudio.sourceMuted
        : root.compactKind === "profile" || root.compactKind === "media" ? false : root.muted
    // The output's own name, so a change of device is told apart.
    readonly property string miniName: root.compactKind === "volume" ? (CortetsuAudio.sink?.description ?? "")
        : root.compactKind === "media" ? (Players.active?.trackTitle?.trim() ?? "") : ""
    readonly property string miniDetail: root.compactKind === "media" ? (Players.active?.trackArtist?.trim() ?? "") : ""
    readonly property string miniArt: root.compactKind === "media" ? Players.getArtUrl(Players.active) : ""
}
