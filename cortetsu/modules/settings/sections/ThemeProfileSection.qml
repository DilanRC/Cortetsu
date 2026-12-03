pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../../../services"
import "../controls"

SettingsGroup {
    id: root
    readonly property string home: Quickshell.env("HOME") || ""
    property string profilePath: root.home + "/cortetsu-visual-profile.json"
    title: qsTr("Perfiles visuales")
    icon: "save"
    detail: qsTr("Incluye tema, paleta, materiales, aspecto de las ventanas y duración de las animaciones. Conserva comandos y ajustes de otras funciones.")
    SettingTextRow {
        objectName: "themeProfilePath"
        title: qsTr("Archivo del perfil")
        value: root.profilePath
        displayValue: root.home.length > 0 && root.profilePath.startsWith(root.home + "/")
            ? "~" + root.profilePath.slice(root.home.length) : root.profilePath
        placeholderText: qsTr("Ruta absoluta a un archivo JSON")
        fieldWidth: Math.max(260, width * 0.66)
        disabled: CortetsuThemes.busy
        onCommitted: value => root.profilePath = value.trim()
    }
    SettingActionRow {
        objectName: "themeProfileExport"
        title: qsTr("Exportar perfil actual")
        detail: qsTr("Crea un archivo nuevo; si ya existe, elige otra ruta")
        actionLabel: qsTr("Exportar")
        actionDisabled: CortetsuThemes.busy
        onActivated: CortetsuThemes.profile("export", root.profilePath)
    }
    SettingActionRow {
        objectName: "themeProfileImport"
        title: qsTr("Importar perfil visual")
        detail: CortetsuThemes.notice
        actionLabel: qsTr("Importar")
        confirm: true
        status: CortetsuThemes.error ? "error" : ""
        statusText: CortetsuThemes.error
        actionDisabled: CortetsuThemes.busy
        onActivated: CortetsuThemes.profile("import", root.profilePath)
    }
    SettingActionRow {
        objectName: "themeProfileRestoreLast"
        title: qsTr("Deshacer la última importación")
        detail: qsTr("Vuelven el tema y los ajustes visuales de antes; lo demás que cambiaste después se conserva. Repetirlo retrocede una importación más.")
        actionLabel: qsTr("Deshacer")
        actionIcon: "undo"
        confirm: true
        actionDisabled: CortetsuThemes.busy
        onActivated: CortetsuThemes.profile("restore-last", "")
    }
}
