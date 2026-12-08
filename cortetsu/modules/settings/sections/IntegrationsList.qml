pragma ComponentBehavior: Bound

import QtQuick
import "../.."
import ".."
import "../controls"

// Read-only overview of the opt-in integrations (INT-*). Each one is switched
// on where it is used; a row only says whether it is on and leads there.
SettingsGroup {
    title: qsTr("Integraciones")
    icon: "hub"
    detail: qsTr("Servicios externos opcionales. Cada uno se activa en la sección donde se usa y no hace peticiones mientras está desactivado.")

    Repeater {
        // page: the Ajustes page holding the switch; "" when it lives elsewhere.
        model: [
            {id: "INT-DEV-01", title: qsTr("GitHub"), page: "notifications", setting: qsTr("Avisar de notificaciones de GitHub")},
            {id: "INT-DEV-02", title: qsTr("Vercel"), page: "notifications", setting: qsTr("Avisar de despliegues fallidos en Vercel")},
            {id: "INT-DEV-04", title: qsTr("Noticias de Arch"), page: "updates", setting: qsTr("Consultar noticias de Arch")},
            {id: "INT-DEV-07", title: qsTr("Arch Security"), page: "updates", setting: qsTr("Consultar Arch Security")},
            {id: "INT-PERS-01", title: qsTr("Wallhaven"), page: "background", setting: qsTr("Buscar fondos en Wallhaven")},
            {id: "INT-PERS-03", title: qsTr("Fondo según el clima"), page: "background", setting: qsTr("Fondo según el clima")},
            {id: "INT-PROD-02", title: qsTr("Google Tasks"), page: "", setting: ""}
        ]
        SettingNavRow {
            required property var modelData
            readonly property bool linked: modelData.page.length > 0
            readonly property bool active: CortetsuConfig.integrationEnabled(modelData.id)
            objectName: "integration-" + modelData.id
            title: modelData.title
            icon: active ? "check_circle" : "radio_button_unchecked"
            value: active ? qsTr("Activa") : qsTr("Inactiva")
            detail: linked ? qsTr("Se cambia en «%1»").arg(modelData.setting) : qsTr("Se cambia desde Calendario")
            interactive: linked
            activeFocusOnTab: interactive
            // The state is the point of this list, so the screen reader hears it;
            // the Tasks row has no destination and is not announced as a link.
            Accessible.name: qsTr("%1, %2").arg(title).arg(value)
            Accessible.role: interactive ? Accessible.Link : Accessible.StaticText
            onActivated: {
                if (linked)
                    SettingsController.openResult(modelData.page, modelData.setting);
            }
        }
    }
}
