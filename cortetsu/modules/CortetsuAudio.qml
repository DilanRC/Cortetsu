pragma Singleton

import Quickshell
import Quickshell.Services.Pipewire
import QtQml
import "../services"
import "AudioPolicy.js" as AudioPolicy

Singleton {
    id: root

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool muted: !!sink?.audio?.muted
    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property var source: Pipewire.defaultAudioSource
    readonly property bool sourceMuted: !!source?.audio?.muted
    readonly property real sourceVolume: source?.audio?.volume ?? 0
    property list<var> sinks: []
    property list<var> sources: []
    // Applications playing audio. Capture streams are kept apart: a
    // recording app is not a playback channel for the mixer.
    property list<var> audioStreams: []
    readonly property var streams: audioStreams.filter(node => !root.isCapture(node))
    readonly property var captureStreams: audioStreams.filter(node => root.isCapture(node))
    // Who is listening to a microphone right now. A capture of a sink's
    // monitor (CAVA, a screen recorder taking desktop audio) is not the mic.
    readonly property var microphoneUsers: captureStreams.filter(node =>
        node?.properties?.["stream.capture.sink"] !== "true")
    readonly property bool microphoneInUse: microphoneUsers.length > 0
    readonly property string microphoneUserNames: Array.from(new Set(microphoneUsers.map(node => getStreamName(node)))).join(", ")
    readonly property var cava: CortetsuSpectrum
    readonly property QtObject beatTracker: QtObject { property real bpm: 60 }

    function setVolume(value: real): void {
        if (!sink?.ready || !sink?.audio)
            return;
        sink.audio.muted = false;
        sink.audio.volume = AudioPolicy.request(volume, value, CortetsuConfig.maxVolume,
            CortetsuConfig.audioProtectionEnabled, CortetsuConfig.audioMaxIncrease);
    }

    function incrementVolume(amount: real): void {
        setVolume(volume + (amount || CortetsuConfig.audioIncrement));
    }

    function decrementVolume(amount: real): void {
        setVolume(volume - (amount || CortetsuConfig.audioIncrement));
    }

    function setSourceVolume(value: real): void {
        if (!source?.ready || !source.audio) return;
        source.audio.muted = false;
        source.audio.volume = Math.max(0, Math.min(CortetsuConfig.maxVolume, value));
    }
    function toggleSourceMuted(): void { if (source?.ready && source.audio) source.audio.muted = !source.audio.muted; }
    function incrementSourceVolume(amount: real): void { setSourceVolume(sourceVolume + (amount || CortetsuConfig.audioIncrement)); }
    function decrementSourceVolume(amount: real): void { setSourceVolume(sourceVolume - (amount || CortetsuConfig.audioIncrement)); }
    function setAudioSink(node): void { sinkSwitch.request(node); }
    function setAudioSource(node): void { sourceSwitch.request(node); }

    // MIC-03: each switch is read back from PipeWire's default; one that
    // does not take within the window is reported, never assumed. Output
    // and input are watched apart, so changing one does not drop the other.
    readonly property int switchConfirmMs: 3000
    component DeviceSwitch: QtObject {
        id: change
        required property bool isSink
        readonly property var current: isSink ? root.sink : root.source
        property var wanted: null
        function request(node): void {
            if (!node)
                return;
            wanted = { id: node.id, name: node.description || node.name || "" };
            if (isSink)
                Pipewire.preferredDefaultAudioSink = node;
            else
                Pipewire.preferredDefaultAudioSource = node;
            confirm();
            if (wanted)
                timeout.restart();
        }
        function confirm(): void {
            if (wanted && AudioPolicy.switchConfirmed(wanted.id, current)) {
                wanted = null;
                timeout.stop();
            }
        }
        onCurrentChanged: confirm()
        property Timer timeout: Timer {
            interval: root.switchConfirmMs
            onTriggered: {
                const want = change.wanted;
                change.wanted = null;
                if (want)
                    CortetsuToaster.toast(change.isSink ? qsTr("Salida de audio sin cambiar") : qsTr("Entrada de audio sin cambiar"),
                        qsTr("PipeWire no confirmó %1 como predeterminado").arg(want.name), "error", 2);
            }
        }
    }
    readonly property DeviceSwitch sinkSwitch: DeviceSwitch { isSink: true }
    readonly property DeviceSwitch sourceSwitch: DeviceSwitch { isSink: false }
    function setStreamVolume(node, value: real): void { if (node?.ready && node.audio) node.audio.volume = Math.max(0, Math.min(CortetsuConfig.maxVolume, value)); }
    function setStreamMuted(node, value: bool): void { if (node?.ready && node.audio) node.audio.muted = value; }
    function getStreamVolume(node): real { return node?.audio?.volume ?? 0; }
    function getStreamMuted(node): bool { return !!node?.audio?.muted; }
    function getStreamName(node): string { return node?.properties?.["application.name"] || node?.description || node?.name || qsTr("Aplicación desconocida"); }
    // isSink does not tell a capture stream from a playback one (both
    // report false); the PipeWire media class does.
    function isCapture(node): bool { return node?.properties?.["media.class"] === "Stream/Input/Audio"; }
    function refreshNodes(): void {
        const nextSinks = [], nextSources = [], nextStreams = [];
        for (const node of Pipewire.nodes.values) {
            if (!node.isStream) {
                if (node.isSink) nextSinks.push(node);
                else if (node.audio) nextSources.push(node);
            } else if (node.audio) nextStreams.push(node);
        }
        sinks = nextSinks; sources = nextSources; audioStreams = nextStreams;
    }
    Component.onCompleted: refreshNodes()
    Connections { target: Pipewire.nodes; function onValuesChanged(): void { root.refreshNodes(); } }

    PwObjectTracker {
        objects: [root.sink, root.source, ...root.sinks, ...root.sources, ...root.audioStreams].filter(node => node)
    }
}
