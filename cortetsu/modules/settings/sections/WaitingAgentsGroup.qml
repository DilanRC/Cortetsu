pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../../../theme"
import "../.."
import "../controls"

// Connects Claude Code and Codex with the Hub's sign of who waits. It adds
// hooks to a file of theirs, so it shows first what and where; `cortetsu-waiting`
// keeps a copy and puts it back when disconnected.
SettingsGroup {
    id: root

    objectName: "waitingAgents"
    title: qsTr("Agentes que te esperan")
    icon: "front_hand"
    detail: qsTr("El Hub dice qué sesión necesita tu respuesta o ha terminado, y un clic te lleva a su ventana. Todo queda en este equipo")

    property var agents: []
    // The agent of the last order, its failure and how long it takes.
    property string asked: ""
    property string failure: ""
    readonly property bool busy: helper.running
    readonly property var present: root.agents.filter(agent => agent.installed || agent.connected)

    function change(agent: var): void {
        if (helper.running)
            return;
        root.asked = agent.id;
        root.failure = "";
        helper.exec(["cortetsu-waiting", agent.connected ? "disconnect" : "connect", agent.id]);
    }

    function receive(text: string): void {
        root.agents = JSON.parse(text);
        // The hooks are the truth: they may have been taken out by hand.
        // One that cannot be read now stays as it was known.
        const connected = root.agents.filter(agent => agent.error ? CortetsuConfig.waitingAgents.includes(agent.id) : agent.connected)
            .map(agent => agent.id);
        if (connected.join() !== Array.from(CortetsuConfig.waitingAgents).join()) {
            CortetsuConfig.waitingAgents = connected;
            CortetsuConfig.save();
        }
    }

    // startup inventory: cortetsu:settings-waiting-agents (while this page is open)
    Process {
        id: helper
        running: true
        command: ["cortetsu-waiting", "status"]
        stdout: StdioCollector { id: answer }
        stderr: StdioCollector { id: complaint }
        onExited: code => {
            if (code === 0)
                root.receive(answer.text);
            else
                root.failure = complaint.text.trim() || qsTr("No se pudo leer su configuración");
        }
    }

    SettingValueRow {
        visible: root.present.length === 0
        title: root.failure !== "" ? qsTr("No se pudo consultar") : root.busy ? qsTr("Consultando…") : qsTr("No están instalados")
        detail: root.failure || qsTr("Funciona con Claude Code y con Codex")
        attention: root.failure !== ""
    }

    Repeater {
        model: root.present

        delegate: ColumnLayout {
            id: entry
            required property var modelData
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingUnit

            SettingActionRow {
                objectName: `waitingAgent-${entry.modelData.id}`
                readonly property bool failed: root.failure !== "" && root.asked === entry.modelData.id
                title: entry.modelData.name
                detail: entry.modelData.connected
                    ? qsTr("Conectado. Al desconectar, su configuración vuelve a como estaba")
                    : qsTr("Añade %1 ganchos a %2 y guarda antes una copia").arg(entry.modelData.events.length).arg(entry.modelData.path)
                detailMaxLines: 4
                status: root.busy && root.asked === entry.modelData.id ? "busy" : failed || entry.modelData.error ? "error" : ""
                statusText: failed ? root.failure : entry.modelData.error ?? ""
                actionLabel: entry.modelData.connected ? qsTr("Desconectar") : qsTr("Conectar")
                actionIcon: entry.modelData.connected ? "link_off" : "add_link"
                actionDisabled: root.busy || !!entry.modelData.error
                confirm: true
                onActivated: root.change(entry.modelData)
            }

            SettingRow {
                objectName: `waitingPreview-${entry.modelData.id}`
                visible: !entry.modelData.connected
                title: qsTr("Lo que se añade")
                detail: qsTr("En %1, esta orden:").arg(entry.modelData.events.join(", ")) + "\n" + entry.modelData.command
                    + (entry.modelData.id === "codex" ? "\n" + qsTr("Codex te pedirá aprobarla con /hooks") : "")
                detailMaxLines: 12
            }
        }
    }
}
