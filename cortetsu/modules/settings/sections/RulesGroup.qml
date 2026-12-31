pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../services"
import "../controls"
import "../.."

// The user's rules: when, only if, except if, and what. Each can be tried on
// examples before it is turned on, and the trial writes nothing.
SettingsGroup {
    id: root

    title: qsTr("Tus reglas")
    icon: "rule"
    detail: qsTr("Cuando pasa algo, cambia un ajuste conocido. Tus scripts van aparte, abajo")

    property string openId: ""
    property string againstId: ""
    property bool tried: false
    readonly property var rule: CortetsuRules.find(openId)
    readonly property var yesNo: [{ value: "true", label: qsTr("Activar") }, { value: "false", label: qsTr("Desactivar") }]
    readonly property var triggers: [
        { value: "power-disconnected", label: qsTr("Se desconecta el cargador") }, { value: "power-connected", label: qsTr("Se conecta el cargador") },
        { value: "battery-low", label: qsTr("La batería baja de un nivel") }, { value: "game-started", label: qsTr("Empieza un juego de Steam") },
        { value: "game-ended", label: qsTr("Termina el juego") }, { value: "context-changed", label: qsTr("Cambia el contexto") },
        { value: "monitor-added", label: qsTr("Se conecta un monitor") }, { value: "monitor-removed", label: qsTr("Se quita un monitor") }
    ]
    readonly property var contextOptions: CortetsuContexts.contexts.map(item => ({ value: item.id, label: item.name }))
    readonly property var conditions: [
        { kind: "onBattery", title: qsTr("Con batería") }, { kind: "gameRunning", title: qsTr("Con un juego abierto") }, { kind: "externalMonitor", title: qsTr("Con un monitor externo") }
    ]
    readonly property var actions: [
        { kind: "context", title: qsTr("Contexto"), options: contextOptions.concat([{ value: "", label: qsTr("Salir del activo") }]) },
        { kind: "dnd", title: qsTr("No molestar"), options: yesNo }, { kind: "gameMode", title: qsTr("Modo juego"), options: yesNo },
        { kind: "powerProfile", title: qsTr("Perfil de energía"), options: [{ value: "power-saver", label: qsTr("Ahorro") }, { value: "balanced", label: qsTr("Equilibrado") }, { value: "performance", label: qsTr("Rendimiento") }] },
        { kind: "scene", title: qsTr("Proponer una escena"), options: DesktopScenes.scenes.map(scene => ({ value: scene.id, label: scene.label })) }
    ]

    function conditionOf(kind: string): var { return rule?.conditions.find(item => item.kind === kind) ?? null; }
    function actionOf(kind: string): var { return rule?.actions.find(item => item.kind === kind); }
    function triggerLabel(rule: var): string {
        const label = triggers.find(item => item.value === rule.trigger)?.label ?? "";
        return rule.trigger === "battery-low" ? qsTr("La batería baja al %1 %").arg(rule.below) : label;
    }
    function actionText(kind: string, value: var): string {
        if (kind === "notice")
            return qsTr("avisa «%1»").arg(value);
        const action = actions.find(item => item.kind === kind);
        return `${action.title}: ${action.options.find(item => item.value === String(value))?.label ?? qsTr("ya no está")}`;
    }
    function conditionName(kind: string): string {
        return conditions.find(item => item.kind === kind)?.title ?? (kind === "time" ? qsTr("el horario") : qsTr("el contexto activo"));
    }
    // The lines of a trial: what would change, and why the rest would not.
    // With another rule beside it: each alone and both together, on the same
    // clock, so what one takes from the other can be read.
    function trials(): var {
        const now = Date.now(), other = CortetsuRules.find(againstId);
        const named = (ids, name) => lines(ids, now).map(line => ({ title: name ? `${name} · ${line.title}` : line.title, detail: line.detail }));
        return !other ? named([openId], "") : named([openId], qsTr("Solo «%1»").arg(rule.name)).concat(named([againstId], qsTr("Solo «%1»").arg(other.name)), named([openId, againstId], qsTr("Las dos")));
    }
    function lines(ids: var, now: real): var {
        const moments = [qsTr("Al ocurrir"), qsTr("Otra vez a los 0,3 s"), qsTr("Otra vez a los 0,9 s"), qsTr("Con el reloj una hora atrás")];
        let moment = -1;
        return CortetsuRules.simulate(ids, now).map(line => {
            if (line.chain === 0)
                moment++;
            const said = line.run.map(action => actionText(action.kind, action.value)).concat(line.notes.map(note => ({
                owned: qsTr("%1 no se toca: la automatización lo conserva").arg(actions.find(item => item.kind === note.detail)?.title ?? ""),
                "too-soon": qsTr("no se repite todavía"), condition: qsTr("no se cumple: %1").arg(conditionName(note.detail)),
                unknown: qsTr("no se puede saber: falta el dato de «%1»").arg(conditionName(note.detail)), "own-cycle": qsTr("se detiene: volvería a dispararse"),
                conflict: qsTr("%1: gana la otra regla").arg(actions.find(item => item.kind === note.detail)?.title ?? "")
            })[note.reason]));
            return { title: line.chain > 0 ? qsTr("Y eso provoca un cambio de contexto") : moments[moment] ?? "", detail: said.length > 0 ? said.join(" · ") : qsTr("No cambia nada") };
        });
    }

    StoredFileRows {
        owner: CortetsuRules
        disk: CortetsuRules.disk
        readable: CortetsuRules.rules.length === 1 ? qsTr("1 regla") : qsTr("%1 reglas").arg(CortetsuRules.rules.length)
    }
    SettingTextRow {
        objectName: "ruleAdd"
        title: qsTr("Regla nueva")
        detail: CortetsuRules.state === "ok" && CortetsuRules.error || qsTr("Escribe un nombre y pulsa Intro. Nace apagada")
        placeholderText: qsTr("Sin cargador")
        disabled: !CortetsuRules.writable
        value: ""
        onCommitted: name => { root.openId = CortetsuRules.add(name) || root.openId; root.tried = false; }
    }
    Repeater {
        model: ScriptModel { values: CortetsuRules.rules.map(rule => rule.id) }
        delegate: SettingActionRow {
            required property string modelData
            readonly property var rule: CortetsuRules.find(modelData)
            objectName: `rule-${modelData}`
            title: rule?.name ?? ""
            detail: !rule ? "" : rule.unknown > 0 ? qsTr("Pide algo que esta versión no conoce; se conserva apagada")
                : [root.triggerLabel(rule), rule.actions.map(action => root.actionText(action.kind, action.value)).join(", ") || qsTr("sin acciones")].join(" → ")
                    + (CortetsuRules.state !== "failed" || rule.enabled === (CortetsuRules.confirmed.find(item => item.id === modelData)?.enabled ?? false) ? ""
                        : rule.enabled ? qsTr(" · No actúa hasta que se guarde") : qsTr(" · Ya no actúa, falta guardarlo"))
            actionLabel: rule?.enabled ? qsTr("Apagar") : qsTr("Encender")
            actionIcon: rule?.enabled ? "toggle_on" : "toggle_off"
            actionDisabled: !CortetsuRules.writable && CortetsuRules.state !== "conflict" || !rule?.enabled && (!rule?.actions.length || rule?.unknown > 0)
            onActivated: CortetsuRules.change(modelData, { enabled: !rule.enabled })
            interactive: true
            onClicked: { root.openId = root.openId === modelData ? "" : modelData; root.againstId = ""; root.tried = false; }
        }
    }

    // The open rule.
    SettingSelectRow {
        objectName: "ruleTrigger"
        visible: root.rule !== null && !root.rule.unknown
        presentation: "dropdown"
        title: qsTr("Cuando")
        options: root.triggers
        current: root.rule?.trigger
        onChosen: value => CortetsuRules.change(root.openId, { trigger: value })
    }
    SettingSliderRow {
        objectName: "ruleBelow"
        visible: root.rule?.trigger === "battery-low" && !root.rule.unknown
        title: qsTr("Nivel")
        from: 5; to: 95; step: 5
        value: root.rule?.below ?? 20
        valueText: qsTr("%1 %").arg(value)
        onMoved: value => CortetsuRules.change(root.openId, { below: value })
    }
    Repeater {
        model: root.rule && !root.rule.unknown ? root.conditions : []
        delegate: SettingSelectRow {
            required property var modelData
            readonly property var condition: root.conditionOf(modelData.kind)
            objectName: `ruleIf-${modelData.kind}`
            title: modelData.title
            options: [{ value: "", label: qsTr("Da igual") }, { value: "only", label: qsTr("Solo si") }, { value: "not", label: qsTr("Excepto si") }]
            current: !condition ? "" : condition.not ? "not" : "only"
            onChosen: value => CortetsuRules.setCondition(root.openId, modelData.kind, value === "" ? undefined : true, value === "not")
        }
    }
    SettingSelectRow {
        objectName: "ruleIf-context"
        visible: root.rule !== null && !root.rule.unknown
        presentation: "dropdown"
        title: qsTr("Contexto activo")
        readonly property var condition: root.conditionOf("context")
        options: [{ value: "-", label: qsTr("Da igual") }, { value: "+", label: qsTr("Solo sin contexto") }].concat(root.contextOptions.map(item => ({ value: `+${item.value}`, label: qsTr("Solo en %1").arg(item.label) })),
            root.contextOptions.map(item => ({ value: `!${item.value}`, label: qsTr("Excepto en %1").arg(item.label) })))
        current: !condition ? "-" : `${condition.not ? "!" : "+"}${condition.value}`
        onChosen: value => CortetsuRules.setCondition(root.openId, "context", value === "-" ? undefined : value.slice(1), value[0] === "!")
    }
    SettingTextRow {
        objectName: "ruleIf-time"
        visible: root.rule !== null && !root.rule.unknown
        title: qsTr("Solo en este horario")
        detail: qsTr("Como 22:00-07:00. Vacío: a cualquier hora")
        placeholderText: "22:00-07:00"
        value: root.conditionOf("time")?.value ?? ""
        onCommitted: value => CortetsuRules.setCondition(root.openId, "time", value.replace(/\s/g, "") || undefined)
    }
    Repeater {
        model: root.rule && !root.rule.unknown ? root.actions.filter(action => action.options.length > 0) : []
        delegate: SettingSelectRow {
            required property var modelData
            readonly property var action: root.actionOf(modelData.kind)
            objectName: `ruleDo-${modelData.kind}`
            presentation: modelData.options.length > 3 ? "dropdown" : "auto"
            title: qsTr("Entonces · %1").arg(modelData.title)
            detail: CortetsuContexts.ownedByAutomation(modelData.kind) ? qsTr("Lo conserva la automatización: la regla no lo tocará") : ""
            options: [{ value: "-", label: qsTr("Sin cambio") }].concat(modelData.options)
            current: action === undefined ? "-" : String(action.value)
            onChosen: value => CortetsuRules.setAction(root.openId, modelData.kind, value === "-" ? undefined : root.actions.find(item => item.kind === modelData.kind).options === root.yesNo ? value === "true" : value)
        }
    }
    SettingTextRow {
        objectName: "ruleDo-notice"
        visible: root.rule !== null && !root.rule.unknown
        title: qsTr("Entonces · Avisar")
        placeholderText: qsTr("Conecta el cargador")
        value: root.actionOf("notice")?.value ?? ""
        onCommitted: value => CortetsuRules.setAction(root.openId, "notice", value.trim().slice(0, 120) || undefined)
    }
    SettingSelectRow {
        objectName: "ruleEvery"
        visible: root.rule !== null && !root.rule.unknown
        title: qsTr("No repetir antes de")
        options: [{ value: 60, label: qsTr("1 min") }, { value: 600, label: qsTr("10 min") }, { value: 3600, label: qsTr("1 h") }, { value: 86400, label: qsTr("1 día") }]
        current: root.rule?.minSeconds
        onChosen: value => CortetsuRules.change(root.openId, { minSeconds: value })
    }
    SettingSelectRow {
        objectName: "rulePriority"
        visible: root.rule !== null && !root.rule.unknown && CortetsuRules.rules.length > 1
        title: qsTr("Si otra regla pide lo contrario")
        options: [{ value: 25, label: qsTr("Cede") }, { value: 50, label: qsTr("Normal") }, { value: 75, label: qsTr("Manda") }]
        current: root.rule?.priority
        onChosen: value => CortetsuRules.change(root.openId, { priority: value })
    }
    SettingSelectRow {
        objectName: "ruleAgainst"
        visible: root.rule !== null && !root.rule.unknown && CortetsuRules.rules.length > 1
        presentation: "dropdown"
        title: qsTr("Comparar con")
        options: [{ value: "", label: qsTr("Ninguna") }].concat(CortetsuRules.rules.filter(rule => rule.id !== root.openId && !rule.unknown).map(rule => ({ value: rule.id, label: rule.name })))
        current: root.againstId
        onChosen: value => { root.againstId = value; root.tried = true; }
    }
    SettingActionRow {
        objectName: "ruleTry"
        visible: root.rule !== null && !root.rule.unknown
        title: qsTr("Probar sin cambiar nada")
        detail: qsTr("La misma decisión, con ejemplos: el suceso, una ráfaga y un cambio de hora")
        actionLabel: root.tried ? qsTr("Ocultar") : qsTr("Probar")
        actionIcon: "preview"
        actionDisabled: !root.rule?.actions.length
        onActivated: root.tried = !root.tried
    }
    Repeater {
        model: root.tried && root.rule?.actions.length ? root.trials() : []
        delegate: SettingValueRow {
            required property var modelData
            objectName: "ruleTrial"
            title: modelData.title
            detail: modelData.detail
        }
    }
    SettingActionRow {
        objectName: "ruleRemove"
        visible: root.rule !== null
        title: qsTr("Borrar esta regla")
        detail: qsTr("Devuelve lo que cambió y nadie ha tocado después")
        actionLabel: qsTr("Borrar")
        actionIcon: "delete"
        danger: true
        confirm: true
        onActivated: { const id = root.openId; root.openId = ""; CortetsuRules.remove(id); }
    }
}
