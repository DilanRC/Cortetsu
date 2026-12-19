pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower
import "../../../components"
import "../../../services"
import "../../../theme"
import "../.."
import "../controls"

SettingsFlow {
    id: root

    required property var context


    // What the machine runs on comes first, as one surface: three facts to
    // scan and, under a hairline, the warning level that belongs to the battery.
    SettingsGroup {
        objectName: "batteryGroup"
        layoutMode: "boxed"
        title: CortetsuPower.hasBattery ? qsTr("Batería") : qsTr("Alimentación")
        icon: CortetsuPower.hasBattery ? "battery_horiz_075" : "power"

        RowLayout {
            objectName: "batteryFacts"
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.topMargin: 10
            Layout.bottomMargin: 10
            spacing: CortetsuDesign.spacingStandard
            uniformCellSizes: true
            visible: CortetsuPower.hasBattery

            SettingFact {
                objectName: "batteryLevel"
                label: qsTr("Carga")
                value: qsTr("%1 %").arg(CortetsuPower.percent)
                attention: CortetsuPower.critical
            }
            SettingFact {
                label: qsTr("Fuente")
                value: CortetsuPower.onBattery ? qsTr("Batería")
                    : CortetsuPower.charging ? qsTr("Corriente, cargando") : qsTr("Corriente")
            }
            SettingFact {
                label: CortetsuPower.charging ? qsTr("Carga completa en") : qsTr("Autonomía estimada")
                value: root.context.formatDuration(CortetsuPower.charging ? CortetsuPower.timeToFull : CortetsuPower.timeToEmpty)
            }
        }

        SettingValueRow {
            objectName: CortetsuPower.hasBattery ? "" : "noBattery"
            visible: !CortetsuPower.hasBattery
            title: qsTr("Fuente")
            detail: CortetsuPower.laptopBattery ? qsTr("UPower no da una lectura de la batería")
                : qsTr("Este equipo no informa de una batería")
            value: CortetsuPower.onBattery ? qsTr("Batería")
                : CortetsuPower.charging ? qsTr("Corriente, cargando") : qsTr("Corriente")
        }

        SettingSliderRow {
            objectName: "batteryLowWarning"
            visible: CortetsuPower.hasBattery
            title: qsTr("Avisar con la batería al")
            valueText: CortetsuConfig.batteryLowWarningPercent > 0
                ? qsTr("%1 %").arg(CortetsuConfig.batteryLowWarningPercent) : qsTr("Nunca")
            from: 0
            to: 100
            step: 5
            value: CortetsuConfig.batteryLowWarningPercent
            preference: "batteryLowWarningPercent"
            onMoved: value => {
                CortetsuConfig.batteryLowWarningPercent = Math.round(value / 5) * 5;
                CortetsuConfig.save();
            }
        }
    }

    // The same choice as the Hub popout and Ajustes rápidos, read back from
    // power-profiles-daemon. Limits and automation stay in Hardware.
    SettingsGroup {
        title: qsTr("Perfil de energía")

        SettingSelectRow {
            objectName: "powerProfile"
            leadingIcon: "bolt"
            presentation: "segmented"
            title: qsTr("Modo de energía")
            options: [
                { value: PowerProfile.PowerSaver, label: qsTr("Ahorro"), name: "profile-saver" },
                { value: PowerProfile.Balanced, label: qsTr("Equilibrado"), name: "profile-balanced" }
            ].concat(PowerProfiles.hasPerformanceProfile
                ? [{ value: PowerProfile.Performance, label: qsTr("Rendimiento"), name: "profile-performance" }]
                : [])
            current: PowerProfiles.profile
            status: PowerProfiles.degradationReason !== PerformanceDegradationReason.None ? "error" : ""
            statusText: qsTr("Rendimiento limitado: %1").arg(
                PerformanceDegradationReason.toString(PowerProfiles.degradationReason))
            onChosen: value => PowerProfiles.profile = value
        }

        SettingActionRow {
            leadingIcon: "memory"
            title: qsTr("Límites y automatización")
            detail: qsTr("Límites de potencia y cambio de perfil automático, en Hardware → Energía")
            actionLabel: qsTr("Abrir Hardware")
            onActivated: root.context.openSurface("hardware")
        }
    }

    SettingsGroup {
        layoutMode: "boxed"
        title: qsTr("Reposo y pantalla")
        icon: "bedtime"
        detail: qsTr("Cuándo se mantiene despierta la sesión")

        SettingToggleRow {
            objectName: "keepAwake"
            title: qsTr("Mantener despierto")
            detail: CortetsuIdleInhibitor.enabled
                ? qsTr("Sin bloqueo, apagado ni suspensión por inactividad; Suspender sigue funcionando")
                : qsTr("Desactivado · también con SUPER+ALT+K o desde la barra inferior")
            checked: CortetsuIdleInhibitor.enabled
            onToggled: value => CortetsuIdleInhibitor.enabled = value
        }

        Repeater {
            model: [
                { action: "lock", name: "idleLock", title: qsTr("Bloquear tras inactividad"), to: 60, step: 1 },
                { action: "dpms", name: "idleScreenOff", title: qsTr("Apagar la pantalla tras inactividad"), to: 60, step: 1 },
                { action: "suspend", name: "idleSuspend", title: qsTr("Suspender tras inactividad"), to: 120, step: 5 }
            ]

            delegate: SettingSliderRow {
                id: idleRow
                required property var modelData
                readonly property int minutes: CortetsuConfig.idleMinutes(modelData.action)
                // Suspend that logind refuses is shown, with the reason, but cannot be set.
                readonly property string refusal: modelData.action === "suspend" ? CortetsuSession.reason("suspend") : ""

                objectName: modelData.name
                title: modelData.title
                valueText: refusal || (minutes > 0 ? qsTr("%1 min").arg(minutes) : qsTr("Nunca"))
                disabled: refusal.length > 0
                from: 0
                to: Math.max(modelData.to, minutes)
                step: modelData.step
                value: minutes
                onMoved: next => {
                    CortetsuConfig.setIdleMinutes(modelData.action, Math.round(next));
                    CortetsuConfig.save();
                }
            }
        }

        SettingToggleRow {
            title: qsTr("Suspender por inactividad solo con batería")
            detail: qsTr("Nunca con una pantalla externa conectada")
            checked: CortetsuConfig.idleSuspendOnBatteryOnly
            preference: "idleSuspendOnBatteryOnly"
            onToggled: value => { CortetsuConfig.idleSuspendOnBatteryOnly = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            title: qsTr("Bloquear antes de suspender")
            detail: qsTr("Pedir la contraseña al volver de la suspensión")
            checked: CortetsuConfig.idleLockBeforeSleep
            preference: "idleLockBeforeSleep"
            onToggled: value => { CortetsuConfig.idleLockBeforeSleep = value; CortetsuConfig.save(); }
        }
    }

    // What logind does with the lid, read back and never changed here. A value
    // that could not be read says «Desconocido»; nothing is assumed.
    SettingsGroup {
        objectName: "lidGroup"
        layoutMode: "boxed"
        visible: CortetsuPower.laptopBattery
        title: qsTr("Tapa")
        icon: "laptop_mac"
        detail: qsTr("Lo que hace el equipo al cerrarla, tal como lo informa logind. Esta política no se cambia desde aquí")

        Component.onCompleted: CortetsuSession.refreshLid()

        Connections {
            target: CortetsuSession
            function onLidChanged(): void { CortetsuSession.refreshLid(); }
            function onResumed(): void { CortetsuSession.refreshLid(); }
        }

        SettingValueRow {
            objectName: "lidState"
            title: qsTr("Tapa ahora")
            value: CortetsuSession.lidClosed === null ? qsTr("Desconocido")
                : CortetsuSession.lidClosed ? qsTr("Cerrada") : qsTr("Abierta")
        }
        SettingValueRow {
            objectName: "lidAction"
            title: qsTr("Al cerrarla")
            detail: qsTr("HandleLidSwitch")
            value: CortetsuSession.lidActionLabel(CortetsuSession.lidAction)
        }
        SettingValueRow {
            objectName: "lidActionExternalPower"
            title: qsTr("Al cerrarla con corriente")
            detail: CortetsuSession.lidActionExternalPower === ""
                ? qsTr("HandleLidSwitchExternalPower sin valor: logind usa el de arriba")
                : qsTr("HandleLidSwitchExternalPower")
            value: CortetsuSession.lidActionExternalPower === ""
                ? CortetsuSession.lidActionLabel(CortetsuSession.lidAction)
                : CortetsuSession.lidActionLabel(CortetsuSession.lidActionExternalPower)
        }
        SettingValueRow {
            objectName: "lidActionDocked"
            title: qsTr("Al cerrarla con pantalla externa")
            detail: qsTr("HandleLidSwitchDocked: con otra pantalla o una base conectada")
            value: CortetsuSession.lidActionLabel(CortetsuSession.lidActionDocked)
        }
        SettingValueRow {
            objectName: "lidDocked"
            title: qsTr("Con pantalla externa o base ahora")
            value: CortetsuSession.docked === null ? qsTr("Desconocido")
                : CortetsuSession.docked ? qsTr("Sí") : qsTr("No")
        }

        SettingValueRow {
            objectName: "lidInhibitors"
            title: qsTr("Programas que lo bloquean o retrasan")
            detail: qsTr("Inhibidores de logind activos")
            value: CortetsuSession.inhibitors === null ? qsTr("Desconocido")
                : CortetsuSession.inhibitors.length === 0 ? qsTr("Ninguno")
                : String(CortetsuSession.inhibitors.length)
        }
        Repeater {
            model: CortetsuSession.inhibitors ?? []
            delegate: SettingValueRow {
                required property var modelData
                title: modelData.who
                detail: modelData.why
                value: modelData.mode === "block" ? qsTr("%1 · bloquea").arg(modelData.what)
                    : qsTr("%1 · retrasa").arg(modelData.what)
            }
        }

        SettingToggleRow {
            objectName: "lidInternalOff"
            title: qsTr("Apagar la pantalla interna con la tapa cerrada")
            detail: qsTr("Solo con otra pantalla activa: el foco y las ventanas pasan a la externa, y al abrir vuelve igual. Sin pantalla externa decide logind")
            checked: CortetsuConfig.lidInternalOffWithExternal
            preference: "lidInternalOffWithExternal"
            onToggled: value => { CortetsuConfig.lidInternalOffWithExternal = value; CortetsuConfig.save(); }
        }
    }

    SettingsGroup {
        title: qsTr("Pantalla de bloqueo")
        icon: "lock"
        detail: qsTr("Cómo se ve; la contraseña se comprueba igual")

        LockVariantPicker {}
    }

    SettingsGroup {
        title: qsTr("Excepciones al reposo")
        icon: "do_not_disturb_on"
        detail: qsTr("Cuándo no se apaga la pantalla ni se suspende; el bloqueo sigue")
        collapsible: true

        SettingToggleRow {
            title: qsTr("Evitar reposo en pantalla completa")
            detail: qsTr("No apaga la pantalla ni suspende; el bloqueo sigue activo")
            checked: CortetsuConfig.idleInhibitWhenFullscreen
            preference: "idleInhibitWhenFullscreen"
            onToggled: value => { CortetsuConfig.idleInhibitWhenFullscreen = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            title: qsTr("Evitar reposo durante el audio")
            detail: qsTr("No apaga la pantalla ni suspende mientras algo suena; el bloqueo sigue activo")
            checked: CortetsuConfig.idleInhibitWhenAudio
            preference: "idleInhibitWhenAudio"
            onToggled: value => { CortetsuConfig.idleInhibitWhenAudio = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            title: qsTr("Evitar reposo mientras carga")
            detail: qsTr("No apaga la pantalla ni suspende enchufado; el bloqueo sigue activo")
            checked: CortetsuConfig.idleInhibitWhenCharging
            preference: "idleInhibitWhenCharging"
            onToggled: value => { CortetsuConfig.idleInhibitWhenCharging = value; CortetsuConfig.save(); }
        }
    }
}
