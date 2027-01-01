pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "../../../services"
import "../../../utils"
import "../../CortetsuPolicyModel.js" as PolicyModel
import "../controls"
import ".."
import "../.."

// What contexts, rules and the coordinator decided in this session.
SettingsGroup {
    id: root

    required property var bridge
    required property var domainTitle
    required property var decisionLabel
    required property var decisionReason
    property string filter: ""
    property string notice: ""
    readonly property var coordinator: PolicyModel.fresh(bridge?.snapshot?.decisions || [], DecisionLog.coordinatorCleared)
    readonly property var own: DecisionLog.entries.filter(entry => filter === "" || entry.source === filter)

    title: qsTr("Decisiones recientes")
    icon: "history"
    detail: qsTr("Qué ocurrió y por qué. Vive en memoria: al cerrar sesión se olvida")

    function origin(entry: var): string {
        return entry.source === "rule" ? qsTr("Regla «%1»").arg(CortetsuRules.find(entry.ref)?.name ?? qsTr("borrada"))
            : qsTr("Contexto «%1»").arg(CortetsuContexts.contexts.find(item => item.id === entry.ref)?.name ?? qsTr("borrado"));
    }
    function outcome(entry: var): string {
        return ({ applied: qsTr("Aplicada"), asked: qsTr("Pedida"), skipped: qsTr("Omitida"), failed: qsTr("Sin confirmar"), restored: qsTr("Devuelta") })[entry.outcome] ?? entry.outcome;
    }
    function reason(entry: var): string {
        return ({ owned: qsTr("La automatización conserva este ajuste"), "too-soon": qsTr("Pasó hace poco; se respeta la espera entre repeticiones"),
            condition: qsTr("No se cumple una condición"), unknown: qsTr("Falta un dato para decidir"), "own-cycle": qsTr("La regla se habría disparado a sí misma"),
            conflict: qsTr("Otra regla con más prioridad ya lo cambió"), missing: qsTr("Lo que pide ya no está"), already: qsTr("Ya tenía ese valor"),
            unconfirmed: qsTr("Se pidió y no se vio el cambio"), unsaved: qsTr("No se pudo guardar cómo volver; no se pidió"), retry: qsTr("La volviste a pedir"), choose: qsTr("Falta elegir qué monitor es cada uno"),
            changed: qsTr("Cambió después; se conserva"), trial: qsTr("Había una escena a prueba") })[entry.reason] ?? "";
    }
    // What was asked for. Whether it is still so is said in «¿Por qué está así?».
    function wanted(entry: var): string {
        return entry.wanted === "true" ? qsTr("se pidió activarlo") : entry.wanted === "false" ? qsTr("se pidió desactivarlo") : "";
    }
    // Whoever decided it, if it still exists.
    signal ruleAsked(string id)
    function known(entry: var): bool {
        return entry.source === "rule" ? !!CortetsuRules.find(entry.ref) : CortetsuContexts.contexts.some(item => item.id === entry.ref);
    }
    function openOrigin(entry: var): void {
        if (entry.source === "rule")
            ruleAsked(entry.ref);
        else
            SettingsController.openResult("contexts", qsTr("Contextos"));
    }
    function subject(entry: var): string {
        return ({ context: qsTr("Contexto"), scene: qsTr("Escena"), output: qsTr("Salida de audio"), notice: qsTr("Aviso") })[entry.key] ?? (entry.key && CortetsuContexts.keys[entry.key] ? CortetsuContexts.describe(entry.key) : qsTr("Regla"));
    }

    SettingToggleRow {
        objectName: "decisionsPaused"
        title: qsTr("Apuntar las decisiones")
        detail: qsTr("Sin nombres de aplicaciones, rutas, títulos ni redes")
        checked: !DecisionLog.paused
        onToggled: value => DecisionLog.paused = !value
    }
    SettingSelectRow {
        objectName: "decisionsFilter"
        visible: DecisionLog.entries.length > 0
        title: qsTr("De quién")
        options: [{ value: "", label: qsTr("Todas") }, { value: "context", label: qsTr("Contextos") }, { value: "rule", label: qsTr("Reglas") }]
        current: root.filter
        onChosen: value => root.filter = value
    }
    SettingValueRow {
        objectName: "policyNoDecisions"
        visible: root.own.length === 0 && root.coordinator.length === 0
        title: qsTr("Sin decisiones recientes")
        detail: qsTr("Las decisiones aparecerán al cambiar el estado del escritorio")
    }
    Repeater {
        model: root.own.slice(-12).reverse()
        delegate: SettingValueRow {
            required property var modelData
            title: `${Qt.formatTime(new Date(modelData.at), CortetsuRegional.clockPattern)} · ${root.subject(modelData)}`
            value: root.outcome(modelData)
            interactive: root.known(modelData)
            onClicked: root.openOrigin(modelData)
            detail: [root.origin(modelData), root.wanted(modelData), root.reason(modelData)].filter(Boolean).join(" · ")
            attention: modelData.outcome === "failed"
        }
    }
    Repeater {
        model: root.filter === "" ? root.coordinator.slice(-12).reverse() : []
        delegate: SettingValueRow {
            required property var modelData
            title: root.domainTitle(modelData.resource)
            value: root.decisionLabel(modelData)
            detail: root.decisionReason(modelData)
            attention: modelData.reason === "APPLY_VERIFICATION_FAILED"
        }
    }
    SettingActionRow {
        objectName: "decisionsExport"
        visible: DecisionLog.entries.length > 0
        title: qsTr("Guardar un resumen")
        detail: root.notice || qsTr("Horas, ajustes y resultados en %1").arg(Paths.shortenHome(file.path))
        actionLabel: qsTr("Guardar")
        actionIcon: "save"
        onActivated: file.setText(DecisionLog.exportText())
    }
    SettingActionRow {
        objectName: "decisionsClear"
        visible: DecisionLog.entries.length > 0 || root.coordinator.length > 0
        title: qsTr("Borrar las decisiones")
        detail: qsTr("No cambia ningún ajuste")
        actionLabel: qsTr("Borrar")
        actionIcon: "delete_sweep"
        onActivated: DecisionLog.clear(root.bridge?.snapshot?.decisions || [])
    }
    FileView {
        id: file
        path: `${Paths.home}/cortetsu-decisiones.json`
        preload: false
        printErrors: false
        atomicWrites: true
        onSaved: root.notice = qsTr("Guardado en %1").arg(Paths.shortenHome(path))
        onSaveFailed: root.notice = qsTr("No se pudo guardar")
    }
}
