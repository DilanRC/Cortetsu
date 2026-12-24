pragma ComponentBehavior: Bound

import QtQuick
import "../../services"
import "../../components"
import "WeTheme.js" as We

// Configuración → Calidad, laid out as in Wallpaper Engine but for the
// monitor being edited (the presets fill the rows; touching a row makes it
// custom), then the playback rules. Aceptar saves it and replays that
// monitor if it plays a wallpaper; Cancelar drops the draft. Only switches the
// engine really has are offered (linux-wallpaperengine --help).
Item {
    id: root

    required property string monitor
    property var draft: Orbital.qualityFor(root.monitor)
    signal closeRequested()

    readonly property string preset: Orbital.qualityPreset(root.draft)
    function set(changes: var): void { root.draft = Object.assign({}, root.draft, changes); }

    objectName: "weQualityDialog"
    focus: visible
    onVisibleChanged: if (visible) { root.draft = Orbital.qualityFor(root.monitor); root.forceActiveFocus(); }
    Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape
    Keys.onEscapePressed: root.closeRequested()

    Rectangle { anchors.fill: parent; color: We.scrim }
    // design-lint: allow a11y-unnamed-control: a click outside, Escape does the same
    MouseArea { anchors.fill: parent; onClicked: root.closeRequested() }

    Rectangle {
        id: box
        anchors.centerIn: parent
        width: Math.min(600, root.width - 40)
        height: Math.min(root.height - 20, column.implicitHeight + 76)
        color: We.bg
        border.width: 1
        border.color: We.accent
        MouseArea { anchors.fill: parent }

        Flickable {
            x: 1; y: 1
            width: box.width - 2
            height: box.height - 60
            contentHeight: column.implicitHeight + 16
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: column
                x: 16
                y: 14
                width: box.width - 32
                spacing: 12

                CortetsuText { text: qsTr("Configuración · %1").arg(root.monitor); textSize: We.fontLarge; color: We.text }

                WeGroupBox {
                    title: qsTr("Calidad")
                    icon: "workspace_premium"
                    Row {
                        objectName: "weQualityPresets"
                        width: parent.width
                        Repeater {
                            model: [{ key: "low", label: qsTr("Baja") }, { key: "medium", label: qsTr("Media") },
                                { key: "high", label: qsTr("Alta") }, { key: "ultra", label: qsTr("Ultra") }]
                            delegate: WeButton {
                                required property var modelData
                                objectName: "weQuality-" + modelData.key
                                width: parent.width / 4
                                label: modelData.label
                                active: root.preset === modelData.key
                                onClicked: root.set(Orbital.qualityPresets[modelData.key])
                            }
                        }
                    }
                    WePropertyRow {
                        label: qsTr("FPS:"); controlWidth: 270
                        WeSlider { objectName: "weQualityFps"; width: parent.width; from: 1; to: 144; step: 1; value: root.draft.fps; accessibleName: qsTr("FPS"); onMoved: value => root.set({ fps: Math.round(value) }) }
                    }
                    WePropertyRow {
                        label: qsTr("Decodificación de vídeo:"); controlWidth: 270
                        WeCombo {
                            accessibleName: qsTr("Decodificación de vídeo")
                            model: [{ key: "integrated", label: qsTr("Por software (GPU integrada)") }, { key: "system", label: qsTr("Por hardware (GPU del sistema)") }]
                            current: root.draft.gpu
                            onActivated: key => root.set({ gpu: key })
                        }
                    }
                    WePropertyRow {
                        label: qsTr("Partículas:"); controlWidth: 270
                        WeCheck { objectName: "weQualityParticles"; checked: root.draft.particles; onToggled: root.set({ particles: !root.draft.particles }) }
                    }
                    WePropertyRow {
                        label: qsTr("Paralaje:"); controlWidth: 270
                        WeCheck { objectName: "weQualityParallax"; checked: root.draft.parallax; onToggled: root.set({ parallax: !root.draft.parallax }) }
                    }
                }

                WeGroupBox {
                    title: qsTr("Reproducción")
                    icon: "play_circle"
                    WePropertyRow {
                        label: qsTr("Pausar con batería:"); controlWidth: 270
                        WeCheck { checked: root.draft.pauseOnBattery; onToggled: root.set({ pauseOnBattery: !root.draft.pauseOnBattery }) }
                    }
                    WePropertyRow {
                        label: qsTr("Pausar con una ventana en pantalla completa:"); controlWidth: 270
                        WeCheck { checked: root.draft.pauseFullscreen; onToggled: root.set({ pauseFullscreen: !root.draft.pauseFullscreen }) }
                    }
                    WePropertyRow {
                        label: qsTr("Restaurar al iniciar sesión:"); controlWidth: 270
                        WeCheck { checked: root.draft.restoreOnStart; onToggled: root.set({ restoreOnStart: !root.draft.restoreOnStart }) }
                    }
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 16
            spacing: 10
            WeButton {
                objectName: "weQualityAccept"
                width: 100
                tone: "accent"
                label: qsTr("Aceptar")
                onClicked: { Orbital.setQuality(root.monitor, root.draft); root.closeRequested(); }
            }
            WeButton { objectName: "weQualityCancel"; width: 100; label: qsTr("Cancelar"); onClicked: root.closeRequested() }
        }
    }
}
