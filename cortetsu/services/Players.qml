pragma Singleton

import QtQml
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "../modules"

Singleton {
    id: root
    readonly property list<MprisPlayer> list: Mpris.players.values
    // The one chosen by hand; else what sounds (the default player first),
    // else the last that did.
    readonly property MprisPlayer active: list.find(p => p === manualActive)
        ?? list.find(p => p.isPlaying && getIdentity(p) === CortetsuConfig.defaultPlayer)
        ?? list.find(p => p.isPlaying)
        ?? list.find(p => p === lastPlaying)
        ?? list.find(p => getIdentity(p) === CortetsuConfig.defaultPlayer) ?? list[0] ?? null
    property MprisPlayer manualActive: null
    property MprisPlayer lastPlaying: null

    // Something to show in the Hub: a track that plays, or that stopped less
    // than five minutes ago. A browser tab paused in the morning is neither.
    readonly property bool present: (active?.trackTitle ?? "").length > 0 && (active.isPlaying || (active === lastPlaying && pausedLately.running))
    readonly property bool playing: active?.isPlaying ?? false
    // What the Hub's media island draws.
    readonly property var track: present && active ? ({ title: active.trackTitle, artist: active.trackArtist ?? "", art: getArtUrl(active), playing: playing }) : null
    onPlayingChanged: playing ? pausedLately.stop() : pausedLately.restart()
    // Also when the turn passes between two that play.
    readonly property MprisPlayer sounding: playing ? active : null
    onSoundingChanged: if (sounding) lastPlaying = sounding
    readonly property Timer pausedLately: Timer { interval: 5 * 60 * 1000 }
    property bool activePlayerKnown: false
    property string lastAnnouncedTrack: ""

    function announceNowPlaying(player: MprisPlayer): void {
        if (!player || player.playbackState !== MprisPlaybackState.Playing)
            return;
        const title = player.trackTitle?.trim() ?? "";
        const key = `${player.identity}\u001f${title}`;
        if (!title || key === lastAnnouncedTrack)
            return;
        lastAnnouncedTrack = key;
        if (CortetsuConfig.toastNowPlaying)
            // Later: a player may send the cover just after the title.
            Qt.callLater(() => CortetsuToaster.toast(title, player?.trackArtist || root.getIdentity(player), "music_note", 0, root.getArtUrl(player)));
    }

    readonly property Connections trackAnnouncements: Connections {
        target: root.active
        function onTrackTitleChanged(): void { root.announceNowPlaying(target); }
        function onPlaybackStateChanged(): void { root.announceNowPlaying(target); }
    }

    onActiveChanged: {
        if (activePlayerKnown)
            announceNowPlaying(active);
        activePlayerKnown = true;
    }

    function getIdentity(player: MprisPlayer): string {
        if (!player) return "";
        const alias = CortetsuConfig.playerAliases.find(a => a.from === player.identity);
        return alias?.to ?? player.identity;
    }

    // Fed by shell.qml from the session lock. Locked, a new song downloads
    // nothing: only a cover on this disk, or the one there was, is shown.
    property bool locked: false
    property string artAtLock: ""
    onLockedChanged: artAtLock = locked ? artUrl(active) : ""

    function getArtUrl(player: MprisPlayer): string {
        const url = artUrl(player);
        return locked && /^https?:/i.test(url) && url !== artAtLock ? "" : url;
    }

    function artUrl(player: MprisPlayer): string {
        if (!player) return "";
        if (player.trackArtUrl) return player.trackArtUrl;
        const url = player.metadata["xesam:url"] ?? "";
        const id = url.match(/[?&]v=([\w-]{11})/)?.[1];
        return id ? `https://img.youtube.com/vi/${id}/hqdefault.jpg` : "";
    }

    CortetsuShortcut { name: "mediaToggle"; onPressed: root.active?.togglePlaying() }
    CortetsuShortcut { name: "mediaPrev"; onPressed: root.active?.previous() }
    CortetsuShortcut { name: "mediaNext"; onPressed: root.active?.next() }
    CortetsuShortcut { name: "mediaStop"; onPressed: root.active?.stop() }

    IpcHandler {
        target: "mpris"
        function getActive(prop: string): string { return root.active ? root.active[prop] ?? "Invalid property" : "No active player"; }
        function list(): string { return root.list.map(p => root.getIdentity(p)).join("\n"); }
        function play(): void { root.active?.play(); }
        function pause(): void { root.active?.pause(); }
        function playPause(): void { root.active?.togglePlaying(); }
        function previous(): void { root.active?.previous(); }
        function next(): void { root.active?.next(); }
        function stop(): void { root.active?.stop(); }
    }
}
