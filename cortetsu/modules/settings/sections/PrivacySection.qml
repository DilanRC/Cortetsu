pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../services"
import "../.."
import "../controls"

// One page with what is kept, what is hidden and who may see or hear
// (docs/PRIVACY.md). Each fact says who knows it; what nobody tells the shell
// reads «Sin información», never «nada».
SettingsFlow {
    id: root

    required property var context

    SettingsGroup {
        objectName: "privacyNow"
        title: qsTr("Ahora mismo")
        icon: "visibility"

        SettingValueRow {
            objectName: "privacyMicrophone"
            title: qsTr("Micrófono")
            detail: qsTr("Lo que PipeWire ve. Un programa que abra el dispositivo por su cuenta no aparece")
            value: CortetsuAudio.microphoneInUse ? CortetsuAudio.microphoneUserNames : qsTr("Nadie por PipeWire")
            attention: CortetsuAudio.microphoneInUse
        }
        SettingValueRow {
            objectName: "privacyRecording"
            title: qsTr("Grabadora de Cortetsu")
            value: CortetsuRecorder.running ? qsTr("Grabando") : qsTr("Parada")
            attention: CortetsuRecorder.running
        }
        SettingValueRow {
            objectName: "privacyCamera"
            title: qsTr("Cámara")
            detail: qsTr("Ningún servicio dice al shell quién la usa")
            value: qsTr("Sin información")
        }
        SettingValueRow {
            objectName: "privacySharing"
            title: qsTr("Pantalla compartida")
            detail: qsTr("La eliges en la ventana de Cortetsu, pero el portal no dice cuándo termina")
            value: qsTr("Sin información")
        }
    }

    SettingsGroup {
        objectName: "privacyHidden"
        title: qsTr("Lo que se oculta")
        icon: "visibility_off"

        SettingToggleRow {
            objectName: "notificationPrivate"
            title: qsTr("Modo privado")
            detail: qsTr("Los avisos dicen quién y no qué, y el portapapeles no enseña lo copiado. El contexto Presentación lo enciende")
            checked: CortetsuConfig.notificationPrivate
            preference: "notificationPrivate"
            onToggled: value => CortetsuConfig.notificationPrivate = value
        }
        SettingToggleRow {
            objectName: "privacyLock"
            title: qsTr("Avisos en la pantalla de bloqueo")
            detail: qsTr("Solo el nombre de la aplicación, nunca el texto. Lo copiado no sale nunca ahí")
            checked: !CortetsuConfig.lockHideNotifs
            onToggled: value => { CortetsuConfig.lockHideNotifs = !value; CortetsuConfig.save(); }
        }
        SettingValueRow {
            objectName: "privacyWindows"
            readonly property int count: Array.from(CortetsuConfig.privateApps).length
            title: qsTr("Ventanas privadas")
            detail: HyprWindowStyle.state === "failed" ? qsTr("Hyprland no aplicó el cambio: se siguen viendo") : qsTr("Se eligen en Ventanas")
            value: count === 0 ? qsTr("Ninguna") : count === 1 ? qsTr("1 aplicación") : qsTr("%1 aplicaciones").arg(count)
            attention: count > 0 && HyprWindowStyle.state === "failed"
        }
    }

    ClipboardPrivacyGroup {}
    PermissionsGroup {}

    SettingsGroup {
        objectName: "privacyKept"
        title: qsTr("Lo que guarda Cortetsu")
        icon: "history"
        detail: qsTr("Todo en este equipo")

        SettingValueRow {
            objectName: "privacyNotices"
            title: qsTr("Avisos")
            detail: qsTr("Con su texto, hasta que los borres en el centro de avisos")
            value: String(CortetsuNotifications.history.length)
        }
        SettingValueRow {
            objectName: "privacyDecisions"
            title: qsTr("Decisiones")
            detail: qsTr("En memoria, sin nombres ni rutas. Se olvidan al cerrar sesión")
            value: DecisionLog.paused ? qsTr("En pausa") : String(DecisionLog.entries.length)
        }
        SettingActionRow {
            objectName: "privacyFolder"
            title: qsTr("Los archivos")
            detail: qsTr("~/.local/state/cortetsu")
            actionLabel: qsTr("Abrir")
            actionIcon: "folder_open"
            onActivated: CortetsuProcessLauncher.openUri(Quickshell.env("XDG_STATE_HOME") ? Quickshell.env("XDG_STATE_HOME") + "/cortetsu" : Quickshell.env("HOME") + "/.local/state/cortetsu")
        }
    }
}
