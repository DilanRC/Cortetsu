pragma ComponentBehavior: Bound

import QtQuick
import "../../../services"
import "../../../theme/ThemeProfiles.js" as ThemeProfiles
import "../controls"
import "../.."

// «¿Por qué está así?»: for each setting something can change by itself, what
// was wanted, what there is, and whose it is. An origin nobody noted is said
// to be unknown, never put down to the user.
SettingsGroup {
    id: root

    title: qsTr("¿Por qué está así?")
    icon: "help"
    detail: qsTr("Los ajustes que Cortetsu puede cambiar por su cuenta, y quién manda en cada uno ahora")

    function text(key: string, value: var): string {
        if (typeof value === "boolean")
            return value ? qsTr("Activado") : qsTr("Desactivado");
        if (key === "themeId")
            return ThemeProfiles.catalog.find(theme => theme.id === value)?.name ?? value;
        return ({ "power-saver": qsTr("Ahorro"), balanced: qsTr("Equilibrado"), performance: qsTr("Rendimiento"),
            compact: qsTr("Compacta"), standard: qsTr("Normal"), airy: qsTr("Amplia") })[value] ?? String(value ?? qsTr("Sin información"));
    }
    // { effective, wanted, owner, note }
    function explain(key: string): var {
        const effective = CortetsuContexts.observed(key);
        const note = DecisionLog.last(key);
        const when = note ? qsTr("última decisión a las %1").arg(Qt.formatTime(new Date(note.at), CortetsuRegional.clockPattern)) : "";
        if (CortetsuContexts.ownedByAutomation(key))
            return { effective, wanted: undefined, note: [key === "powerProfile" ? qsTr("La automatización conserva el perfil") : qsTr("La automatización conserva este ajuste"),
                CortetsuContexts.skipped.includes(key) ? qsTr("«%1» no lo tocó").arg(CortetsuContexts.active?.name ?? "") : "", when].filter(Boolean).join(" · ") };
        const applied = CortetsuContexts.record.applied;
        const rule = CortetsuRules.rules.find(item => CortetsuRules.wrote[item.id]?.[key]?.after === effective);
        if (rule)
            return { effective, wanted: effective, note: [qsTr("Lo puso la regla «%1»").arg(rule.name), when].filter(Boolean).join(" · ") };
        if (key in applied)
            return { effective, wanted: applied[key], note: [CortetsuContexts.standingLabel(key), applied[key] === effective ? qsTr("Lo puso el contexto «%1»").arg(CortetsuContexts.active?.name ?? "")
                : CortetsuContexts.failures.includes(key) ? qsTr("«%1» lo pidió y no se vio el cambio").arg(CortetsuContexts.active?.name ?? "")
                : qsTr("Cambió después de «%1»; se conserva").arg(CortetsuContexts.active?.name ?? ""), when].filter(Boolean).join(" · ") };
        return { effective, wanted: undefined, note: [qsTr("Origen desconocido: ningún contexto ni regla lo tiene"), when].filter(Boolean).join(" · ") };
    }

    // A scene and an output are not a switch: what the context did with them.
    function device(name: string): string { return CortetsuAudio.nodeLabel(CortetsuAudio.sinks.find(node => node.name === name)); }
    SettingValueRow {
        objectName: "why-scene"
        visible: CortetsuContexts.record.scene !== null
        title: CortetsuContexts.describe("scene")
        value: CortetsuContexts.record.scene?.label ?? ""
        detail: `${CortetsuContexts.standingLabel("scene")} · ` + (DesktopScenes.holds(CortetsuContexts.record.scene) ? qsTr("La puso el contexto «%1»; al salir vuelve lo que había").arg(CortetsuContexts.active?.name ?? "") : qsTr("Cambió después de «%1»; se conserva").arg(CortetsuContexts.active?.name ?? ""))
    }
    SettingValueRow {
        objectName: "why-output"
        readonly property var output: CortetsuContexts.record.output
        visible: output !== null
        title: CortetsuContexts.describe("output")
        value: CortetsuAudio.nodeLabel(CortetsuAudio.sink)
        detail: `${CortetsuContexts.standingLabel("output")} · ` + (CortetsuAudio.sink?.name === output?.after ? qsTr("La puso el contexto «%1»; al salir vuelve %2").arg(CortetsuContexts.active?.name ?? "").arg(root.device(output?.before ?? ""))
            : CortetsuContexts.failures.includes("output") ? qsTr("«%1» la pidió y no se vio el cambio").arg(CortetsuContexts.active?.name ?? "") : qsTr("Cambió después de «%1»; se conserva").arg(CortetsuContexts.active?.name ?? ""))
        attention: CortetsuContexts.failures.includes("output")
    }
    Repeater {
        // Those another program or the automation can move, and the rest only
        // while a context holds them.
        model: Object.keys(CortetsuContexts.keys).filter(key => CortetsuContexts.keys[key].domain || key in CortetsuContexts.record.applied)
        delegate: SettingValueRow {
            required property string modelData
            readonly property var why: root.explain(modelData)
            objectName: `why-${modelData}`
            title: CortetsuContexts.describe(modelData)
            value: root.text(modelData, why.effective)
            detail: why.wanted !== undefined && why.wanted !== why.effective ? qsTr("%1 · se pidió: %2").arg(why.note).arg(root.text(modelData, why.wanted)) : why.note
            attention: CortetsuContexts.failures.includes(modelData)
        }
    }
}
