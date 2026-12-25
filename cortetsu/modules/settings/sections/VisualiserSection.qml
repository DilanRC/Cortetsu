pragma ComponentBehavior: Bound

import QtQuick
import "../.."
import "../controls"

SettingsGroup {
    title: qsTr("Visualizador de audio")
    icon: "graphic_eq"
    detail: qsTr("Sobre el fondo mientras suena algo")

    SettingToggleRow {
        objectName: "visualiserEnabled"
        title: qsTr("Visualizador de audio")
        checked: CortetsuConfig.visualiserEnabled
        preference: "visualiserEnabled"
        onToggled: value => { CortetsuConfig.visualiserEnabled = value; CortetsuConfig.save(); }
    }

    SettingToggleRow {
        title: qsTr("Solo con ventanas flotantes")
        detail: qsTr("Ocultarlo cuando el espacio no tiene ventanas flotantes")
        checked: CortetsuConfig.visualiserAutoHide
        preference: "visualiserAutoHide"
        disabled: !CortetsuConfig.visualiserEnabled
        onToggled: value => { CortetsuConfig.visualiserAutoHide = value; CortetsuConfig.save(); }
    }

    SettingSelectRow {
        objectName: "visualiserForm"
        presentation: "dropdown"
        title: qsTr("Forma")
        detail: qsTr("También la usa el reproductor del Hub")
        options: [
            { value: "bars", label: qsTr("Barras") },
            { value: "mirror", label: qsTr("Espejo") },
            { value: "dots", label: qsTr("Puntos") },
            { value: "wave", label: qsTr("Onda") },
            { value: "ring", label: qsTr("Anillo") },
            { value: "horizon", label: qsTr("Horizonte") }
        ]
        current: CortetsuConfig.visualiserForm
        preference: "visualiserForm"
        onChosen: value => { CortetsuConfig.visualiserForm = value; CortetsuConfig.save(); }
    }

    SettingSliderRow {
        objectName: "visualiserBars"
        title: qsTr("Número de barras")
        valueText: String(CortetsuConfig.visualiserBars)
        from: 8
        to: 128
        step: 4
        value: CortetsuConfig.visualiserBars
        preference: "visualiserBars"
        disabled: !CortetsuConfig.visualiserEnabled
        onMoved: next => { CortetsuConfig.visualiserBars = Math.round(next / 4) * 4; CortetsuConfig.save(); }
    }
}
