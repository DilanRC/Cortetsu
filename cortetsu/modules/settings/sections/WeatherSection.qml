pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../../services"
import "../../../theme"
import "../controls"

// One group: where the forecast is for, and how often it is asked.
ColumnLayout {
    id: root
    property string locationError: ""
    readonly property bool enabledForecast: CortetsuConfig.integrationEnabled("INT-INFO-01")
    spacing: CortetsuDesign.spacingSection

    SettingsGroup {
        title: qsTr("Clima")
        icon: "partly_cloudy_day"
        detail: qsTr("Para qué lugar se pide el pronóstico y con qué frecuencia")

        // INT-INFO-01, opt-in: off means no forecast anywhere in the shell.
        SettingToggleRow {
            objectName: "openMeteoToggle"
            title: qsTr("Consultar el pronóstico")
            detail: qsTr("Pide a open-meteo.com el tiempo del lugar elegido, sin cuenta. Apagado, el clima desaparece del Dashboard, del bloqueo y del escritorio")
            checked: root.enabledForecast
            onToggled: checked => CortetsuConfig.setIntegrationEnabled("INT-INFO-01", checked)
        }
        SettingTextRow {
            objectName: "weatherLocation"
            visible: root.enabledForecast
            title: qsTr("Ciudad o coordenadas")
            detail: CortetsuConfig.weatherLocation ? qsTr("Vacío para usar la ciudad de la zona horaria del equipo")
                : Weather.city ? qsTr("Se usa «%1», la ciudad de la zona horaria del equipo. Escribe la tuya si es otra").arg(Weather.city)
                : qsTr("La zona horaria del equipo no indica una ciudad: escribe la tuya")
            status: root.locationError ? "error" : ""
            statusText: root.locationError
            value: CortetsuConfig.weatherLocation
            placeholderText: qsTr("San José o 9.93,-84.08")
            onCommitted: next => {
                const value = next.trim();
                const parsed = CortetsuRegional.parseLocationQuery(value);
                if (parsed?.type === "coords") {
                    const parts = value.split(",").map(part => Number(part.trim()));
                    if (value.split(",").some(part => !part.trim()) || parts.length !== 2 || !parts.every(Number.isFinite) || Math.abs(parts[0]) > 90 || Math.abs(parts[1]) > 180) {
                        root.locationError = qsTr("Latitud entre −90 y 90; longitud entre −180 y 180");
                        return;
                    }
                }
                root.locationError = "";
                CortetsuConfig.weatherLocation = value;
                CortetsuConfig.save();
            }
        }

        // INT-INFO-02, opt-in: only coordinates need it to have a name.
        SettingToggleRow {
            objectName: "placeNamesToggle"
            visible: root.enabledForecast
            title: qsTr("Nombrar las coordenadas")
            detail: qsTr("Con coordenadas en vez de ciudad, pregunta a OpenStreetMap (Nominatim) cómo se llama el lugar y lo recuerda")
            checked: CortetsuConfig.integrationEnabled("INT-INFO-02")
            onToggled: checked => CortetsuConfig.setIntegrationEnabled("INT-INFO-02", checked)
        }

        SettingSliderRow {
            objectName: "weatherRefreshInterval"
            visible: root.enabledForecast
            title: qsTr("Actualizar cada")
            from: 5
            to: 240
            step: 5
            value: CortetsuConfig.weatherRefreshInterval / 60000
            defaultValue: CortetsuConfig.defaultOf("weatherRefreshInterval") / 60000
            valueText: value < 60 ? qsTr("%1 min").arg(value)
                : value % 60 === 0 ? qsTr("%1 h").arg(value / 60)
                : qsTr("%1 h %2 min").arg(Math.floor(value / 60)).arg(value % 60)
            onMoved: next => {
                CortetsuConfig.weatherRefreshInterval = Math.round(next * 60000);
                CortetsuConfig.save();
            }
        }
    }
}
