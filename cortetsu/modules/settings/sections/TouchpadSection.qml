pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../../services"
import "../.."
import "../../launcher/services"
import "../controls"
import "../../Gestures.js" as Gestures

// Scrolling, tapping and what each gesture does. Changes are written to
// preferences.json and HyprWindowStyle asks Hyprland to read them again.
SettingsFlow {
    id: root

    // The most fingers this touchpad reports: it is not offered more.
    readonly property int fingers: Gestures.touchpadFingers(devices.text())
    readonly property bool present: root.fingers > 0
    readonly property bool failed: HyprWindowStyle.state === "failed"
    readonly property string failure: qsTr("Hyprland no aplicó el cambio: %1").arg(HyprWindowStyle.error)

    function value(key: string): var {
        return Gestures.touchpad(CortetsuConfig.touchpad, key);
    }

    readonly property var labels: ({
        "none": qsTr("Nada"),
        "special": qsTr("Escritorio especial"),
        "specialClose": qsTr("Mostrar u ocultar el especial"),
        "surface:launcher": qsTr("Lanzador"),
        "surface:overview": qsTr("Vista general"),
        "surface:dashboard": qsTr("Panel"),
        "surface:sidebar": qsTr("Notificaciones"),
        "surface:osd": qsTr("Acciones rápidas"),
        "surface:session": qsTr("Menú de sesión"),
        "surface:settings": qsTr("Ajustes"),
        "surface:hardware": qsTr("Hardware"),
        "surface:clipboard": qsTr("Portapapeles"),
        "surface:calendar": qsTr("Calendario"),
        "window:close": qsTr("Cerrar la ventana"),
        "window:fullscreen": qsTr("Pantalla completa"),
        "window:maximize": qsTr("Maximizar la ventana"),
        "window:float": qsTr("Ventana flotante"),
        "media:playPause": qsTr("Pausar o reproducir"),
        "media:next": qsTr("Pista siguiente"),
        "media:previous": qsTr("Pista anterior"),
        "capture:area": qsTr("Capturar un área"),
        "capture:record": qsTr("Grabar un área"),
        "dnd": qsTr("No molestar"),
        "lock": qsTr("Bloquear la sesión")
    })
    readonly property var actions: ["none", "special", "specialClose", ...Gestures.SHELL]
        .map(value => ({ value, label: root.labels[value] }))
        .concat([{ value: "app", label: qsTr("Abrir una aplicación") }])
    readonly property var apps: Apps.applications.filter(app => Apps.isLaunchable(app) && Gestures.validApp(app.id))
        .map(app => ({ value: `app:${app.id}`, label: app.name }))
        .sort((a, b) => a.label.localeCompare(b.label))
    // The continuous ones follow the fingers and take the place of the two
    // below them.
    readonly property var directions: [
        { id: "horizontal", title: qsTr("A los lados"), options: [
            { value: "workspace", label: qsTr("Cambiar de escritorio") },
            { value: "none", label: qsTr("Cada lado, lo suyo") }
        ] },
        { id: "left", title: qsTr("Hacia la izquierda") },
        { id: "right", title: qsTr("Hacia la derecha") },
        { id: "up", title: qsTr("Hacia arriba") },
        { id: "down", title: qsTr("Hacia abajo") },
        { id: "pinch", title: qsTr("Pellizcar"), options: [
            { value: "zoom", label: qsTr("Ampliar la pantalla") },
            { value: "none", label: qsTr("Juntar y separar, lo suyo") }
        ] },
        { id: "pinchin", title: qsTr("Juntar los dedos") },
        { id: "pinchout", title: qsTr("Separar los dedos") }
    ]

    FileView {
        id: devices
        path: "/proc/bus/input/devices"
        blockLoading: true
        printErrors: false
    }

    SettingsGroup {
        layoutMode: "boxed"
        title: qsTr("Touchpad")
        icon: "trackpad_input"

        SettingValueRow {
            objectName: "touchpadMissing"
            visible: !root.present
            title: qsTr("No se detecta un touchpad")
            detail: qsTr("Lo que elijas aquí se aplicará cuando haya uno")
        }
        SettingToggleRow {
            objectName: "touchpad-naturalScroll"
            title: qsTr("Desplazamiento natural")
            detail: qsTr("El contenido sigue a los dedos, como en un móvil")
            checked: root.value("naturalScroll")
            defaultValue: Gestures.TOUCHPAD.naturalScroll
            status: root.failed ? "error" : ""
            statusText: root.failed ? root.failure : ""
            onToggled: value => CortetsuConfig.setTouchpad("naturalScroll", value)
        }
        SettingToggleRow {
            objectName: "touchpad-tapToClick"
            title: qsTr("Tocar para hacer clic")
            checked: root.value("tapToClick")
            defaultValue: Gestures.TOUCHPAD.tapToClick
            onToggled: value => CortetsuConfig.setTouchpad("tapToClick", value)
        }
        SettingToggleRow {
            objectName: "touchpad-disableWhileTyping"
            title: qsTr("Ignorarlo mientras escribes")
            detail: qsTr("Apágalo si juegas con el touchpad y el teclado a la vez")
            checked: root.value("disableWhileTyping")
            defaultValue: Gestures.TOUCHPAD.disableWhileTyping
            onToggled: value => CortetsuConfig.setTouchpad("disableWhileTyping", value)
        }
        SettingSliderRow {
            objectName: "touchpad-scrollFactor"
            title: qsTr("Velocidad de desplazamiento")
            from: Gestures.LIMITS.scrollFactor[0]
            to: Gestures.LIMITS.scrollFactor[1]
            step: Gestures.LIMITS.scrollFactor[2]
            value: root.value("scrollFactor")
            valueText: `×${root.value("scrollFactor").toFixed(2)}`
            defaultValue: Gestures.TOUCHPAD.scrollFactor
            defaultText: `×${Gestures.TOUCHPAD.scrollFactor.toFixed(2)}`
            onMoved: next => CortetsuConfig.setTouchpad("scrollFactor", next)
        }
        SettingSliderRow {
            objectName: "touchpad-swipeDistance"
            title: qsTr("Recorrido para cambiar de escritorio")
            detail: qsTr("Menos recorrido, cambio más sensible")
            from: Gestures.LIMITS.swipeDistance[0]
            to: Gestures.LIMITS.swipeDistance[1]
            step: Gestures.LIMITS.swipeDistance[2]
            value: root.value("swipeDistance")
            valueText: String(root.value("swipeDistance"))
            defaultValue: Gestures.TOUCHPAD.swipeDistance
            defaultText: String(Gestures.TOUCHPAD.swipeDistance)
            onMoved: next => CortetsuConfig.setTouchpad("swipeDistance", next)
        }
    }

    Repeater {
        model: Gestures.FINGERS.filter(count => count <= Math.max(4, root.fingers))

        SettingsGroup {
            id: group
            required property int modelData
            function key(direction: string): string {
                return `${group.modelData}:${direction}`;
            }

            objectName: `gestures-${modelData}`
            layoutMode: "expander"
            expanded: modelData <= 4
            title: qsTr("Gestos con %1 dedos").arg(modelData)
            icon: "swipe"
            detail: qsTr("%1 en uso").arg(Gestures.active(CortetsuConfig.gestures).filter(gesture => gesture.fingers === modelData).length)

            Repeater {
                model: root.directions

                ColumnLayout {
                    id: gesture
                    required property var modelData
                    readonly property string key: group.key(modelData.id)
                    readonly property string action: Gestures.action(CortetsuConfig.gestures, key)
                    readonly property bool opensApp: action.startsWith("app:")
                    readonly property string spoken: qsTr("%1, %2 dedos").arg(modelData.title).arg(group.modelData)
                    // «Open an application» was chosen, but not yet which.
                    property bool choosing: false

                    Layout.fillWidth: true
                    visible: Gestures.coveredBy(CortetsuConfig.gestures, group.modelData, modelData.id) === ""
                    spacing: 0

                    SettingSelectRow {
                        objectName: `gesture-${group.modelData}-${gesture.modelData.id}`
                        Layout.fillWidth: true
                        presentation: "dropdown"
                        title: gesture.modelData.title
                        accessibleName: gesture.spoken
                        options: gesture.modelData.options ?? root.actions
                        current: gesture.opensApp || gesture.choosing ? "app" : gesture.action
                        defaultValue: Gestures.action({}, gesture.key)
                        onChosen: value => {
                            gesture.choosing = value === "app";
                            if (value !== "app")
                                CortetsuConfig.setGesture(gesture.key, value);
                        }
                    }
                    SettingSelectRow {
                        objectName: `gesture-${group.modelData}-${gesture.modelData.id}-app`
                        Layout.fillWidth: true
                        visible: gesture.opensApp || gesture.choosing
                        presentation: "dropdown"
                        title: qsTr("Aplicación")
                        accessibleName: qsTr("Aplicación, %1").arg(gesture.spoken)
                        detail: gesture.opensApp && !root.apps.some(app => app.value === gesture.action)
                            ? qsTr("La elegida ya no está instalada") : ""
                        options: root.apps
                        current: gesture.action
                        onChosen: value => {
                            gesture.choosing = false;
                            CortetsuConfig.setGesture(gesture.key, value);
                        }
                    }
                }
            }
        }
    }

    SettingsGroup {
        layoutMode: "boxed"

        SettingActionRow {
            objectName: "gesturesReset"
            title: qsTr("Volver a los gestos de Cortetsu")
            actionLabel: qsTr("Restablecer")
            actionIcon: "restart_alt"
            // Switched off, not hidden: the button keeps the keyboard focus.
            actionDisabled: Object.keys(CortetsuConfig.gestures).length === 0
            onActivated: CortetsuConfig.resetGestures()
        }
    }
}
