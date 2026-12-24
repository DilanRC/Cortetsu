pragma ComponentBehavior: Bound

import QtQuick
import "../.."
import ".."
import "../controls"

// The opt-in integrations (INT-*). Each one is switched on where it is used: its
// row says whether it is on and leads there. The ones with no page of their
// own have their switch here.
SettingsGroup {
    title: qsTr("Integraciones")
    icon: "hub"
    detail: qsTr("Servicios externos opcionales. Todos vienen apagados. Mientras lo están no abren procesos ni conexiones, ni leen sus credenciales.")

    Repeater {
        id: linked
        // page: the Ajustes page holding the switch, titled as `setting`.
        model: [
            {id: "INT-DEV-01", title: qsTr("GitHub"), page: "notifications", setting: qsTr("Avisar de notificaciones de GitHub")},
            {id: "INT-DEV-02", title: qsTr("Vercel"), page: "notifications", setting: qsTr("Avisar de despliegues fallidos en Vercel")},
            {id: "INT-DEV-04", title: qsTr("Noticias de Arch"), page: "updates", setting: qsTr("Consultar noticias de Arch")},
            {id: "INT-DEV-05", title: qsTr("AUR"), page: "updates", setting: qsTr("Incluir AUR")},
            {id: "INT-DEV-07", title: qsTr("Avisos de seguridad de Arch"), page: "updates", setting: qsTr("Consultar los avisos de Arch")},
            {id: "INT-DEV-06", title: qsTr("OSV"), page: "updates", setting: qsTr("Resumir cada CVE con OSV")},
            {id: "INT-PERS-02", title: qsTr("Steam Workshop"), page: "background", setting: qsTr("Explorar Steam Workshop")},
            {id: "INT-PERS-01", title: qsTr("Wallhaven"), page: "background", setting: qsTr("Buscar fondos en Wallhaven")},
            {id: "INT-PERS-03", title: qsTr("Fondo según el clima"), page: "background", setting: qsTr("Fondo según el clima")},
            {id: "INT-INFO-01", title: qsTr("Open-Meteo"), page: "weather", setting: qsTr("Consultar el pronóstico")},
            {id: "INT-INFO-02", title: qsTr("OpenStreetMap"), page: "weather", setting: qsTr("Nombrar las coordenadas")}
        ]
        SettingNavRow {
            required property var modelData
            readonly property bool active: CortetsuConfig.integrationEnabled(modelData.id)
            // Off because the one it works on is: its own switch would do
            // nothing, or is not even shown, so the row leads to that one.
            readonly property string parentId: CortetsuConfig.integrationParents[modelData.id] ?? ""
            readonly property bool blocked: parentId !== "" && !CortetsuConfig.integrationEnabled(parentId)
            readonly property var target: blocked ? linked.model.find(entry => entry.id === parentId) : modelData
            objectName: "integration-" + modelData.id
            title: modelData.title
            icon: active ? "check_circle" : "radio_button_unchecked"
            value: active ? qsTr("Activa") : qsTr("Inactiva")
            detail: (blocked ? qsTr("Necesita «%1»") : qsTr("Se cambia en «%1»")).arg(target.setting)
            // The state is the point of this list, so the screen reader hears it.
            Accessible.name: qsTr("%1, %2").arg(title).arg(value)
            onActivated: SettingsController.openResult(target.page, target.setting)
        }
    }

    Repeater {
        model: [
            {id: "INT-PROD-01", title: qsTr("Google Calendar"), detail: qsTr("Al abrir el Calendario baja tus eventos con la sesión que autorizaste; solo lectura")},
            {id: "INT-PROD-02", title: qsTr("Google Tasks"), detail: qsTr("Añade al Calendario tus tareas con fecha; pide su permiso la primera vez. Necesita Google Calendar")},
            {id: "INT-DEV-03", title: qsTr("Cloudflare WARP"), detail: qsTr("Permite usar warp-cli si WARP es tu proveedor de VPN. Apagarlo no corta un túnel abierto")},
            {id: "INT-DISP-05", title: qsTr("Tailscale"), detail: qsTr("Permite usar tailscale si es tu proveedor de VPN. Apagarlo no corta un túnel abierto")},
            {id: "INT-PERS-04", title: qsTr("Sincronización de configuraciones"), detail: qsTr("Permite cortetsu config export e import; Cortetsu no envía nada, el fichero lo mueves tú")}
        ]
        SettingToggleRow {
            required property var modelData
            objectName: "integration-" + modelData.id
            title: modelData.title
            detail: modelData.detail
            readonly property string parentId: CortetsuConfig.integrationParents[modelData.id] ?? ""
            disabled: parentId !== "" && !CortetsuConfig.integrationEnabled(parentId)
            checked: CortetsuConfig.integrationEnabled(modelData.id)
            onToggled: checked => CortetsuConfig.setIntegrationEnabled(modelData.id, checked)
        }
    }
}
