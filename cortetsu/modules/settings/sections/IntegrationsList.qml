pragma ComponentBehavior: Bound

import QtQuick
import "../.."
import ".."
import "../controls"
import "../../center/CenterNav.js" as Nav

// The way from Ajustes to the Integrations Center, where every integration is
// turned on, signed in and used (docs/INTEGRATIONS_CENTER.md). No switches here:
// a second place for them is a second thing to look at.
SettingsGroup {
    title: qsTr("Integraciones")
    icon: "hub"
    detail: qsTr("Servicios externos opcionales, todos en el Centro de Integraciones (SUPER+O). Apagados no abren procesos ni conexiones, ni leen sus credenciales. Wallhaven está en Orbital.")

    Repeater {
        model: Nav.all().filter(entry => entry.ids.length > 0)
        SettingNavRow {
            required property var modelData
            readonly property bool active: CortetsuConfig.integrationEnabled(modelData.ids[0])
            objectName: "integration-" + modelData.id
            title: modelData.title
            icon: modelData.icon
            value: active ? qsTr("Activa") : qsTr("Apagada")
            // The state is the point of this list, so the screen reader hears it.
            Accessible.name: qsTr("%1, %2").arg(title).arg(value)
            onActivated: CortetsuShellState.openCenter(modelData.id)
        }
    }
}
