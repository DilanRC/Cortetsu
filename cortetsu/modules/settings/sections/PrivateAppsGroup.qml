pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../services"
import "../.."
import "../controls"
import "../../WindowPrivacy.js" as WindowPrivacy

// Which applications whoever sees the shared screen must not see. Hyprland
// hides them (dotfiles/home/.config/hypr/hyprland/rules.lua); nothing runs here.
SettingsGroup {
    id: root

    objectName: "privateApps"
    layoutMode: "boxed"
    title: qsTr("Ventanas privadas")
    icon: "visibility_off"
    detail: qsTr("Salen en negro al compartir la pantalla, en tus capturas y en las vistas previas. La grabadora de Cortetsu sí las graba")

    readonly property var open: CortetsuHypr.toplevels.values.map(client => client.wayland?.appId ?? "")
    // The marked ones stay listed while closed, or they could not be unmarked.
    readonly property var apps: WindowPrivacy.sanitise(Array.from(CortetsuConfig.privateApps).concat(root.open))
        .map(id => ({ id, name: DesktopEntries.heuristicLookup(id)?.name ?? id }))
        .sort((a, b) => a.name.localeCompare(b.name))

    SettingValueRow {
        visible: root.apps.length === 0
        title: qsTr("No hay ventanas abiertas")
        detail: qsTr("Abre la aplicación que quieras ocultar y aparecerá aquí")
    }

    Repeater {
        model: ScriptModel {
            values: root.apps
            objectProp: "id"
        }

        delegate: SettingToggleRow {
            required property var modelData
            objectName: `privateApp-${modelData.id}`
            title: modelData.name
            detail: root.open.includes(modelData.id) ? "" : qsTr("Cerrada ahora")
            // A refusal must be read here: the window would still be seen.
            status: checked && HyprWindowStyle.state === "failed" ? "error" : ""
            statusText: qsTr("Hyprland no aplicó el cambio y se sigue viendo: %1").arg(HyprWindowStyle.error)
            checked: WindowPrivacy.isPrivate(modelData.id, CortetsuConfig.privateApps)
            onToggled: hidden => {
                const others = Array.from(CortetsuConfig.privateApps).filter(id => id !== modelData.id);
                CortetsuConfig.privateApps = hidden ? others.concat([modelData.id]) : others;
                CortetsuConfig.save();
            }
        }
    }
}
