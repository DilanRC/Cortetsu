pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../components"
import "../../../services"
import "../../../theme"
import "../.."
import "../controls"

SettingsFlow {
    id: root

    required property var context

    // A limit written by hand in preferences.json is one more option.
    function limitOptions(steps: var, current: int): var {
        const values = current > 0 && !steps.includes(current) ? steps.concat(current).sort((a, b) => a - b) : steps;
        return [{ value: 0, label: qsTr("Sin tope") }].concat(values.map(value => ({ value, label: String(value) })));
    }

    SettingsGroup {
        title: qsTr("Interrupciones")
        icon: "do_not_disturb_on"

        SettingToggleRow {
            objectName: "dnd"
            title: qsTr("No molestar")
            detail: CortetsuNotifications.dnd
                ? qsTr("Los avisos se guardan en el historial sin aparecer en pantalla")
                : qsTr("Los avisos aparecen en pantalla al llegar")
            checked: CortetsuNotifications.dnd
            onToggled: value => CortetsuNotifications.setDnd(value)
        }

        SettingToggleRow {
            title: qsTr("Ocultar en pantalla completa")
            detail: qsTr("No mostrar avisos sobre una ventana a pantalla completa")
            checked: CortetsuConfig.suppressNotificationsInFullscreen
            preference: "suppressNotificationsInFullscreen"
            onToggled: value => { CortetsuConfig.suppressNotificationsInFullscreen = value; CortetsuConfig.save(); }
        }
    }

    SettingsGroup {
        title: qsTr("Duración de los avisos")
        icon: "timer"
        detail: qsTr("Para avisos nuevos cuando la aplicación no indica una duración")
        SettingSliderRow {
            objectName: "notificationTimeout"
            title: qsTr("Cerrar después de")
            from: 0
            // Preserve and extend long values instead of trapping a saved
            // timeout at its current value when it exceeds the base range.
            to: Math.max(60, Math.ceil(CortetsuConfig.notificationDefaultExpireTimeout / 1000) + 300)
            step: 1
            value: CortetsuConfig.notificationDefaultExpireTimeout / 1000
            defaultValue: CortetsuConfig.defaultOf("notificationDefaultExpireTimeout") / 1000
            valueText: value === 0 ? qsTr("Hasta cerrar manualmente") : qsTr("%1 s").arg(value)
            onMoved: next => { CortetsuConfig.notificationDefaultExpireTimeout = Math.round(next * 1000); CortetsuConfig.save(); }
        }
    }

    SettingsGroup {
        title: qsTr("Avisos")
        icon: "notifications_active"

        NotificationVariantPicker {}

        SettingToggleRow {
            title: qsTr("Avisar del modo de juego")
            detail: qsTr("Un aviso breve al entrar o salir del modo de juego")
            checked: CortetsuConfig.toastGameModeChanged
            preference: "toastGameModeChanged"
            onToggled: value => { CortetsuConfig.toastGameModeChanged = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "toastCapsLockChanged"
            title: qsTr("Avisar de Bloq Mayús")
            detail: qsTr("Un aviso breve al activar o desactivar Bloq Mayús")
            checked: CortetsuConfig.toastCapsLockChanged
            preference: "toastCapsLockChanged"
            onToggled: value => { CortetsuConfig.toastCapsLockChanged = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "toastNumLockChanged"
            title: qsTr("Avisar de Bloq Num")
            detail: qsTr("Un aviso breve al activar o desactivar Bloq Num")
            checked: CortetsuConfig.toastNumLockChanged
            preference: "toastNumLockChanged"
            onToggled: value => { CortetsuConfig.toastNumLockChanged = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "toastKbLayoutChanged"
            title: qsTr("Avisar del cambio de distribución")
            detail: qsTr("Un aviso breve al cambiar la distribución del teclado")
            checked: CortetsuConfig.toastKbLayoutChanged
            preference: "toastKbLayoutChanged"
            onToggled: value => { CortetsuConfig.toastKbLayoutChanged = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "toastDndChanged"
            title: qsTr("Avisar de No molestar")
            detail: qsTr("Un aviso breve al activar o desactivar No molestar")
            checked: CortetsuConfig.toastDndChanged
            preference: "toastDndChanged"
            onToggled: value => { CortetsuConfig.toastDndChanged = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "toastNowPlaying"
            title: qsTr("Avisar de la pista en reproducción")
            detail: qsTr("Un aviso al cambiar de pista o de reproductor")
            checked: CortetsuConfig.toastNowPlaying
            preference: "toastNowPlaying"
            onToggled: value => { CortetsuConfig.toastNowPlaying = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "crashNotice"
            title: qsTr("Avisar si un programa se cierra solo")
            detail: qsTr("Con su traza a mano. Guarda las 20 últimas en este equipo; no envía nada")
            checked: CortetsuConfig.crashNotice
            preference: "crashNotice"
            onToggled: value => { CortetsuConfig.crashNotice = value; CortetsuConfig.save(); }
        }

        SettingSelectRow {
            objectName: "longJobSeconds"
            title: qsTr("Avisar al terminar una orden larga")
            detail: qsTr("En kitty con Fish, si no estás en esa terminal. Vale para las terminales que abras desde ahora")
            options: [
                { value: 0, label: qsTr("Nunca") }, { value: 10, label: qsTr("10 s") }, { value: 30, label: qsTr("30 s") },
                { value: 60, label: qsTr("1 min") }, { value: 300, label: qsTr("5 min") }
            ]
            current: CortetsuConfig.longJobSeconds
            preference: "longJobSeconds"
            onChosen: value => { CortetsuConfig.longJobSeconds = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "notificationOpenExpanded"
            title: qsTr("Abrir avisos expandidos")
            detail: qsTr("Mostrar el cuerpo completo de cada aviso al llegar")
            checked: CortetsuConfig.notificationOpenExpanded
            preference: "notificationOpenExpanded"
            onToggled: value => { CortetsuConfig.notificationOpenExpanded = value; CortetsuConfig.save(); }
        }
    }

    WaitingAgentsGroup {}

    // Muted from a group in the notification center: these apps reach the
    // history without a popup, unless a notification is critical.
    SettingsGroup {
        objectName: "mutedApps"
        title: qsTr("Aplicaciones silenciadas")
        icon: "notifications_off"
        detail: CortetsuConfig.mutedNotificationApps.length === 0
            ? qsTr("Ninguna. Se silencia una desde su grupo en el centro de notificaciones")
            : qsTr("Sus avisos van al historial sin aparecer; los críticos sí aparecen")

        Repeater {
            model: CortetsuConfig.mutedNotificationApps
            delegate: SettingActionRow {
                required property string modelData
                leadingIcon: "apps"
                title: modelData
                actionLabel: qsTr("Reactivar")
                actionIcon: "notifications_active"
                onActivated: CortetsuConfig.setNotificationAppMuted(modelData, false)
            }
        }
    }

    SettingsGroup {
        title: qsTr("Historial")
        icon: "history"

        SettingSelectRow {
            objectName: "historyLimit"
            title: qsTr("Guardar como máximo")
            detail: qsTr("Al bajar el tope se borran los avisos más antiguos que no quepan")
            options: root.limitOptions([100, 300, 1000], CortetsuConfig.notificationHistoryLimit)
            current: CortetsuConfig.notificationHistoryLimit
            preference: "notificationHistoryLimit"
            onChosen: value => { CortetsuConfig.notificationHistoryLimit = value; CortetsuConfig.save(); }
        }

        SettingSelectRow {
            objectName: "historyAppLimit"
            title: qsTr("Por aplicación")
            detail: qsTr("Para que una sola aplicación no llene el historial")
            options: root.limitOptions([10, 30, 100], CortetsuConfig.notificationHistoryAppLimit)
            current: CortetsuConfig.notificationHistoryAppLimit
            preference: "notificationHistoryAppLimit"
            onChosen: value => { CortetsuConfig.notificationHistoryAppLimit = value; CortetsuConfig.save(); }
        }

        SettingActionRow {
            objectName: "clearHistory"
            title: CortetsuNotifications.count === 0
                ? qsTr("El historial está vacío")
                : CortetsuNotifications.count === 1
                    ? qsTr("1 notificación guardada")
                    : qsTr("%1 notificaciones guardadas").arg(CortetsuNotifications.count)
            detail: qsTr("Vaciarlo no cambia No molestar")
            actionLabel: qsTr("Vaciar")
            actionIcon: "delete_sweep"
            confirm: true
            disabled: CortetsuNotifications.count === 0
            onActivated: CortetsuNotifications.clear()
        }
    }

    SettingsGroup {
        objectName: "githubNotifications"
        title: qsTr("Avisos de desarrollo")
        icon: "code"

        SettingToggleRow {
            objectName: "githubToggle"
            title: qsTr("Avisar de notificaciones de GitHub")
            detail: qsTr("Cada 5 minutos consulta GitHub con tu sesión de gh y avisa de lo nuevo sin leer; «Abrir» lleva a la página. La primera consulta solo registra lo que ya había")
            checked: CortetsuConfig.alertsEnabled("INT-DEV-01")
            onToggled: checked => {
                // The alerts need the integration; without them it stays in the Center.
                if (checked) CortetsuConfig.setIntegrationEnabled("INT-DEV-01", true);
                CortetsuConfig.setIntegrationAlerts("INT-DEV-01", checked);
            }
        }

        SettingValueRow {
            visible: Integrations.github !== null
            title: Integrations.github?.state === "error" ? qsTr("No se pudo consultar")
                : Integrations.github?.state === "ready" ? qsTr("%1 sin leer").arg(Integrations.github?.unread)
                : qsTr("Consultando…")
            detail: Integrations.github?.state === "error" ? Integrations.github.error
                : qsTr("Última consulta · %1").arg(Qt.formatTime(Integrations.github?.checkedAt ?? new Date(), "HH:mm"))
            attention: Integrations.github?.state === "error"
        }

        SettingToggleRow {
            objectName: "vercelToggle"
            title: qsTr("Avisar de despliegues fallidos en Vercel")
            detail: qsTr("Cada 10 minutos consulta tus proyectos con tu sesión de vercel y avisa de cada despliegue fallido nuevo; «Abrir» lleva al despliegue. La primera consulta solo registra lo que ya había")
            checked: CortetsuConfig.alertsEnabled("INT-DEV-02")
            onToggled: checked => {
                // The alerts need the integration; without them it stays in the Center.
                if (checked) CortetsuConfig.setIntegrationEnabled("INT-DEV-02", true);
                CortetsuConfig.setIntegrationAlerts("INT-DEV-02", checked);
            }
        }

        SettingValueRow {
            visible: Integrations.vercel !== null
            title: Integrations.vercel?.state === "error" ? qsTr("No se pudo consultar")
                : Integrations.vercel?.state === "ready" ? qsTr("%1 fallidos en 7 días").arg(Integrations.vercel?.failed >= 20 ? "20+" : Integrations.vercel?.failed)
                : qsTr("Consultando…")
            detail: Integrations.vercel?.state === "error" ? Integrations.vercel.error
                : qsTr("Última consulta · %1").arg(Qt.formatTime(Integrations.vercel?.checkedAt ?? new Date(), "HH:mm"))
            attention: Integrations.vercel?.state === "error"
        }
    }
}
