pragma ComponentBehavior: Bound

import QtQuick
import "../.."
import "../controls"

// Where one application sounds: read from its links in PipeWire, not from what
// was asked. Without a second output there is nothing to choose.
SettingSelectRow {
    id: root

    required property var stream
    readonly property var target: CortetsuAudio.streamTarget(stream)

    presentation: "dropdown"
    title: qsTr("%1 suena por").arg(CortetsuAudio.getStreamName(stream))
    detail: target ? qsTr("Ahora: %1").arg(CortetsuAudio.nodeLabel(target)) : qsTr("Sin conectar a ninguna salida")
    options: [{ value: "", label: qsTr("La salida predeterminada") }].concat(CortetsuAudio.sinks.map(node => ({ value: node.name, label: CortetsuAudio.nodeLabel(node) })))
    // Following the default and being sent to the same device look alike in
    // PipeWire's links; only another device is a choice for sure.
    current: target && target.name !== CortetsuAudio.sink?.name ? target.name : ""
    onChosen: value => CortetsuAudio.routeStream(stream, CortetsuAudio.sinks.find(node => node.name === value) ?? null)
}
