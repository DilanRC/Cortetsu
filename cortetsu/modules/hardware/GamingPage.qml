pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import ".."
import "../../components"
import "../../services"
import "../../theme"
import "../settings" as Settings
import "../CortetsuTypography.js" as CortetsuTypography
import "../CortetsuOverlayPolicy.js" as OverlayPolicy
import "Format.js" as Format
import "../../services/Reading.js" as Reading

Flickable {
    id: root

    required property var snapshot
    required property var screenState
    // The page compares once when it opens: what it says is what Hyprland has.
    Component.onCompleted: GameMode.check()

    readonly property var optionNames: ({
        "animations:enabled": qsTr("animaciones"), "decoration:shadow:enabled": qsTr("sombras"),
        "decoration:blur:enabled": qsTr("desenfoque"), "general:gaps_in": qsTr("huecos interiores"),
        "general:gaps_out": qsTr("huecos exteriores"), "general:border_size": qsTr("borde"),
        "decoration:rounding": qsTr("esquinas"), "general:allow_tearing": qsTr("tearing")
    })
    readonly property var steamGames: CortetsuHypr.steamGameWindows

    property var benchmark: null
    signal processRequested(int pid, real startTicks)

    // startup inventory: cortetsu:mangohud-log (on demand)
    Process {
        id: benchmarkProbe
        stdout: StdioCollector { id: benchmarkOutput }
        onExited: () => {
            try { root.benchmark = JSON.parse(benchmarkOutput.text); }
            catch (_) { root.benchmark = { error: qsTr("No se pudo leer el registro") }; }
        }
    }

    clip: true
    contentHeight: sections.implicitHeight

    Column {
        id: sections
        width: root.width
        spacing: CortetsuDesign.spacingStandard

        CortetsuSectionHeader { title: qsTr("Gaming") }

        CortetsuText {
            width: parent.width
            wrapMode: Text.Wrap
            text: CortetsuContexts.activeId === "gaming"
                ? qsTr("Perfil Gaming activo")
                : CortetsuContexts.active ? qsTr("Perfil activo: %1").arg(CortetsuContexts.active.name)
                    : qsTr("Perfil Gaming inactivo")
        }

        Flow {
            width: parent.width
            spacing: CortetsuDesign.spacingCompact

            CortetsuButton {
                compact: true
                icon: "sports_esports"
                label: CortetsuContexts.activeId === "gaming" ? qsTr("Salir de Gaming") : qsTr("Activar Gaming")
                active: CortetsuContexts.activeId === "gaming"
                disabled: !CortetsuContexts.loaded || GameMode.busy
                onClicked: CortetsuContexts.toggle("gaming")
            }
            CortetsuButton {
                compact: true
                icon: "tune"
                label: qsTr("Automatización")
                onClicked: {
                    Settings.SettingsController.select("contexts");
                    OverlayPolicy.open(CortetsuShellState.allStates(), root.screenState, "settings");
                }
            }
            CortetsuButton {
                compact: true
                icon: "screenshot_monitor"
                label: qsTr("Capturas y grabaciones")
                onClicked: {
                    Settings.SettingsController.select("capture");
                    OverlayPolicy.open(CortetsuShellState.allStates(), root.screenState, "settings");
                }
            }
        }

        CortetsuText {
            width: parent.width
            wrapMode: Text.Wrap
            text: GameMode.reading.quality === "error" && !GameMode.busy ? qsTr("Modo juego: %1. %2").arg(Reading.qualityLabel("error").toLowerCase()).arg(GameMode.error).trim()
                : GameMode.error || (GameMode.modified
                    ? qsTr("Modificado fuera del modo juego: %1. Se conserva al desactivarlo.").arg(GameMode.changed.map(key => root.optionNames[key] ?? key).join(", ")) : "") || (Orbital.hold ? qsTr("Fondos animados en pausa por el perfil") : "")
            visible: text.length > 0
            color: CortetsuDesign.colorOnSurfaceVariant
        }

        CortetsuSectionHeader { title: qsTr("Juegos de Steam detectados") }
        CortetsuText {
            visible: root.steamGames.length === 0
            text: qsTr("Ninguna ventana de Steam identificada como juego")
            color: CortetsuDesign.colorOnSurfaceVariant
        }
        Repeater {
            model: root.steamGames
            delegate: CortetsuText {
                required property var modelData
                width: sections.width
                text: modelData.lastIpcObject?.title || modelData.lastIpcObject?.class || ""
                elide: Text.ElideRight
            }
        }

        CortetsuSectionHeader { title: qsTr("Tarjetas gráficas") }
        CortetsuText {
            visible: !root.snapshot?.gpus?.length
            text: qsTr("Sin lectura de GPU disponible")
            color: CortetsuDesign.colorOnSurfaceVariant
        }
        Repeater {
            model: root.snapshot?.gpus ?? []
            delegate: CortetsuText {
                required property var modelData
                width: sections.width
                wrapMode: Text.Wrap
                text: Format.join([modelData.name || modelData.vendor, Format.gpuState(modelData),
                    Format.percent(modelData.usage), Format.celsius(modelData.temp_c), Format.watts(modelData.power_w)])
            }
        }

        GpuUsers {
            width: parent.width
            onProcessRequested: (pid, startTicks) => root.processRequested(pid, startTicks)
        }

        Loader {
            width: parent.width
            visible: active
            active: CortetsuConfig.gameSummary
            source: "GamesList.qml"
        }

        CortetsuSectionHeader { title: qsTr("Registro de MangoHud") }
        Flow {
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            TextField {
                id: benchmarkPath
                width: Math.min(440, sections.width)
                placeholderText: qsTr("Ruta absoluta al CSV de MangoHud")
                maximumLength: 4096
                font.family: CortetsuDesign.fontUi
                font.pixelSize: CortetsuTypography.bodyPx
                color: CortetsuDesign.colorOnSurface
                onAccepted: if (!readBenchmark.disabled) readBenchmark.clicked()
            }
            CortetsuButton {
                id: readBenchmark
                compact: true
                icon: "file_open"
                label: qsTr("Leer registro")
                disabled: benchmarkProbe.running || !benchmarkPath.text.startsWith("/")
                onClicked: {
                    root.benchmark = null;
                    benchmarkProbe.command = [Quickshell.env("HOME") + "/.local/bin/cortetsu-hardware-probe",
                        "--mangohud-log", benchmarkPath.text];
                    benchmarkProbe.running = true;
                }
            }
        }
        CortetsuText {
            width: parent.width
            wrapMode: Text.Wrap
            text: benchmarkProbe.running ? qsTr("Leyendo MangoHud…")
                : root.benchmark?.error ?? (root.benchmark
                    ? qsTr("%1 muestras · %2 FPS de media · %3 ms p95").arg(root.benchmark.samples)
                        .arg(root.benchmark.mean_fps).arg(root.benchmark.frametime_p95_ms)
                    : "")
            visible: text.length > 0
        }
    }
}
