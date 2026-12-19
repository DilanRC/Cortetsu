pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../components"
import "../../../services"
import "../../../theme"
import "../.."
import "../controls"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../../services/DisplayLayout.js" as Arrange

// Sistema → Pantalla, laid out as in Windows 11: the arrangement, brightness
// and colour, then the selected output's scale and modes. The safe apply flow
// is a contextual bar on top: validate (dry run) → preview for 15 s → keep or
// revert → save. Controls appear only for what the probe reports.
ColumnLayout {
    id: root

    required property var context

    readonly property var selected: model.selected
    readonly property var live: model.selectedLive
    readonly property var modes: live?.available_modes ?? []
    readonly property var mode: Arrange.parseMode(selected?.mode)
    readonly property bool nvidiaOutput: String(live?.gpu_vendor ?? "").toUpperCase() === "NVIDIA"
    // Set by previewSelected(): the plan's answer decides whether to preview.
    property bool pendingPreview: false
    readonly property string projection: {
        const copies = model.candidateOutputs.filter(output => (output.enabled ?? true) && output.mirror);
        if (copies.length > 0)
            return "mirror:" + model.duplicateChoices.findIndex(pair => pair.source === copies[0].mirror && pair.dest === copies[0].name);
        const on = model.candidateOutputs.filter(output => output.enabled ?? true);
        if (on.length > 1)
            return "extend";
        return on.length === 1 ? (Arrange.internal(on[0]) ? "laptop" : "external") : "";
    }
    function projectionLabel(internal: bool, fallback: string): string {
        const index = model.candidateOutputs.findIndex(output => Arrange.internal(output) === internal);
        return index < 0 ? fallback : qsTr("Solo %1 (%2)").arg(index + 1).arg(model.candidateOutputs[index].name);
    }

    function capability(value): string {
        if (value === true || Number(value) === 1) return qsTr("Sí");
        if (value === false || Number(value) === 0) return qsTr("No");
        return qsTr("Sin datos");
    }

    // Validate first; preview only a proposal the planner accepted.
    function previewSelected(): void {
        pendingPreview = true;
        model.runPlan();
    }

    spacing: CortetsuDesign.spacingSection

    DisplayModel {
        id: model
        // Logic only: invisible items take no place (nor spacing) in the layout.
        visible: false
        onPlanFinished: ok => {
            if (root.pendingPreview && ok)
                transaction.preview();
            root.pendingPreview = false;
        }
    }

    DisplayTransaction {
        id: transaction
        // Logic only: invisible items take no place (nor spacing) in the layout.
        visible: false
        candidateOutputs: model.candidateOutputs
        // What was kept or restored is the new live state.
        onPhaseChanged: {
            if (phase === "confirmed")
                model.refresh(false);
            else if (phase === "reverted" || phase === "saved")
                model.refresh(true);
        }
    }

    DisplayPresetStore {
        id: presets
        // Logic only: invisible items take no place (nor spacing) in the layout.
        visible: false
        onLoaded: (outputs, name) => {
            if (outputs.length)
                model.replace(outputs.map(item => Object.assign({}, item)), qsTr("Cargada «%1». Previsualízala para aplicarla.").arg(name));
        }
    }

    // What the pinned bar covers at the top of the viewport.
    readonly property real pinnedInset: infoBar.visible ? infoBar.height : 0

    DisplayInfoBar {
        id: infoBar
        model: model
        transaction: transaction
        onPreviewRequested: root.previewSelected()
    }

    Loader {
        id: identify
        visible: false
        // By url: the layer-shell type resolves only when it is first shown.
        Timer {
            id: identifyTimer
            interval: 3000
            onTriggered: identify.source = ""
        }
    }

    // One block: how the screens are used, where they are and, coupled to its
    // foot, what only matters with more than one.
    ColumnLayout {
        Layout.fillWidth: true
        spacing: CortetsuDesign.spacingUnit

        SettingsGroup {
            objectName: "displayArrangementGroup"
            layoutMode: "boxed"

            SettingSelectRow {
                objectName: "displayPreset"
                visible: model.candidateOutputs.length > 1
                leadingIcon: "splitscreen_left"
                presentation: "dropdown"
                title: qsTr("Modo de proyección")
                options: [
                    { value: "extend", label: qsTr("Extender estas pantallas") },
                    { value: "laptop", label: root.projectionLabel(true, qsTr("Solo portátil")) },
                    { value: "external", label: root.projectionLabel(false, qsTr("Solo externa")) }
                ].concat(model.duplicateChoices.map((pair, index) => ({
                    value: "mirror:" + index,
                    label: qsTr("Duplicar %1 en %2").arg(pair.source).arg(pair.dest),
                    name: "displayDuplicate-" + pair.source + "-" + pair.dest
                })))
                current: root.projection
                onChosen: value => {
                    if (String(value).startsWith("mirror:")) {
                        const pair = model.duplicateChoices[Number(String(value).slice(7))];
                        if (pair)
                            model.duplicate(pair.source, pair.dest);
                    } else {
                        model.preset(value);
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.margins: CortetsuDesign.spacingStandard
                implicitHeight: arrangement.implicitHeight

                DisplayArrangement {
                    id: arrangement
                    objectName: "displayArrangement"
                    anchors.fill: parent
                    model: model
                }

                CortetsuButton {
                    objectName: "displayIdentify"
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: CortetsuDesign.spacingCompact
                    z: 3
                    visible: model.candidateOutputs.length > 0
                    compact: true
                    icon: "tag"
                    label: qsTr("Identificar")
                    onClicked: {
                        identify.setSource(Qt.resolvedUrl("DisplayIdentify.qml"), { outputs: model.candidateOutputs });
                        identifyTimer.restart();
                    }
                }
            }

            SettingSelectRow {
                objectName: "displaySelect"
                visible: model.candidateOutputs.length > 1
                presentation: "dropdown"
                title: qsTr("Pantalla que se edita")
                options: model.candidateOutputs.map((output, index) => ({
                    value: index,
                    label: `${index + 1} · ${output.name}${output.enabled ? "" : qsTr(" (apagada)")}`,
                    name: "displaySelect-" + output.name
                }))
                current: model.selectedIndex
                onChosen: value => model.selectedIndex = value
            }

            SettingValueRow {
                objectName: "displayDuplicateState"
                visible: model.activeDuplicates.length > 0
                leadingIcon: "content_copy"
                title: qsTr("Duplicado")
                detail: model.activeDuplicates.map(pair => qsTr("%1 (origen) se muestra también en %2 (destino)").arg(pair.source).arg(pair.dest)).join(" · ")
            }

            SettingValueRow {
                objectName: "displayMessage"
                visible: model.message.length > 0
                title: qsTr("Aviso")
                detail: model.message
            }
        }

        SettingsGroup {
            objectName: "displayPresets"
            layoutMode: "expander"
            title: qsTr("Varias pantallas")
            icon: "desktop_windows"
            detail: presets.state === "error" ? presets.message
                : presets.presets.length ? qsTr("Distribuciones guardadas. Cargar una solo rellena la propuesta")
                : qsTr("Encender o apagar esta pantalla y guardar distribuciones")

            SettingToggleRow {
                objectName: "displayEnabled"
                visible: model.candidateOutputs.length > 1
                title: qsTr("Usar esta pantalla")
                detail: !(root.selected?.enabled ?? true) ? qsTr("Apagada: no muestra escritorio")
                    : model.enabledCount <= 1 ? qsTr("Es la única activa: no se puede apagar")
                    : qsTr("Encendida")
                checked: root.selected?.enabled ?? true
                disabled: model.enabledCount <= 1 && (root.selected?.enabled ?? true)
                onToggled: value => model.setEnabled(value)
            }

            Repeater {
                model: presets.presets

                delegate: SettingActionRow {
                    required property var modelData
                    title: modelData?.name ?? ""
                    readonly property int count: (modelData?.candidate?.outputs ?? modelData?.outputs ?? []).length
                    detail: count === 1 ? qsTr("1 pantalla") : count > 1 ? qsTr("%1 pantallas").arg(count) : ""
                    actionLabel: qsTr("Cargar")
                    actionIcon: "download"
                    actionDisabled: presets.state === "busy" || transaction.active
                    onActivated: presets.load(modelData?.name ?? "")
                }
            }

            SettingTextRow {
                objectName: "displayPresetName"
                title: qsTr("Guardar la propuesta actual")
                detail: qsTr("Escribe un nombre y pulsa Intro")
                placeholderText: qsTr("Escritorio, presentación…")
                onCommitted: value => {
                    if (value.trim().length)
                        presets.save(value.trim(), model.candidateOutputs);
                }
            }
        }
    }

    DisplayColour {
        context: root.context
        selected: root.selected
        live: root.live
    }

    SettingsGroup {
        objectName: "displayProperties"
        visible: !!root.selected
        title: qsTr("Escala y diseño")
        detail: root.selected ? qsTr("Pantalla %1 · %2").arg(model.selectedIndex + 1).arg(root.selected.name) : ""

        SettingSelectRow {
            objectName: "displayScale"
            leadingIcon: "zoom_in"
            title: qsTr("Escala")
            options: [1, 1.25, 1.5, 1.75, 2].map(scale => ({ value: scale, label: `${scale * 100} %`, name: "scale-" + scale }))
            current: Number(root.selected?.scale ?? 1)
            disabled: !(root.selected?.enabled ?? true)
            onChosen: value => model.update("scale", value)
        }

        SettingSelectRow {
            objectName: "displayResolution"
            leadingIcon: "aspect_ratio"
            presentation: "dropdown"
            title: qsTr("Resolución de pantalla")
            options: Arrange.resolutions(root.modes).map(size => ({
                value: size, label: size.replace("x", " × "), name: "resolution-" + size
            }))
            current: `${root.mode.width}x${root.mode.height}`
            disabled: !(root.selected?.enabled ?? true)
            onChosen: value => model.setResolution(value)
        }

        SettingSelectRow {
            objectName: "displayRefresh"
            leadingIcon: "speed"
            presentation: "dropdown"
            title: qsTr("Frecuencia de actualización")
            options: Arrange.rates(root.modes, `${root.mode.width}x${root.mode.height}`).map(rate => ({
                value: rate, label: qsTr("%1 Hz").arg(Math.round(rate * 100) / 100), name: "refresh-" + rate
            }))
            current: root.mode.refresh
            disabled: !(root.selected?.enabled ?? true)
            onChosen: value => model.setRefresh(value)
        }

        SettingSelectRow {
            objectName: "displayRotation"
            leadingIcon: "screen_rotation"
            title: qsTr("Orientación")
            options: [
                { value: 0, label: qsTr("Horizontal") },
                { value: 1, label: qsTr("Vertical") },
                { value: 2, label: qsTr("Horizontal invertida") },
                { value: 3, label: qsTr("Vertical invertida") }
            ]
            current: Number(root.selected?.transform ?? 0)
            disabled: !(root.selected?.enabled ?? true)
            onChosen: value => model.update("transform", value)
        }

        // Shown only when the output reports variable refresh support.
        SettingToggleRow {
            objectName: "displayVrr"
            visible: root.live?.vrr_capable === true
            leadingIcon: "sync"
            title: qsTr("Frecuencia variable (VRR)")
            detail: qsTr("Ajusta la frecuencia a los fotogramas en pantalla completa")
            checked: Number(root.selected?.vrr ?? (root.live?.vrr ? 1 : 0)) > 0
            onToggled: value => model.update("vrr", value ? 1 : 0)
        }
    }

    SettingsGroup {
        objectName: "displayDiagnostics"
        visible: !!root.selected
        layoutMode: "expander"
        title: qsTr("Configuración avanzada")
        icon: "info"
        detail: qsTr("Diagnóstico: lo que informan Hyprland y el kernel")

        SettingValueRow { title: qsTr("GPU"); value: root.live?.gpu_vendor ?? qsTr("Sin datos") }
        SettingValueRow { title: qsTr("Conector DRM"); value: root.live?.drm_connector ?? qsTr("Sin datos") }
        SettingValueRow { title: qsTr("Modo actual"); value: root.live?.width ? qsTr("%1 × %2 a %3 Hz").arg(root.live.width).arg(root.live.height).arg(Number(root.live.refresh_hz ?? 0).toFixed(2)) : qsTr("Sin datos") }
        SettingValueRow { title: qsTr("Formato de color"); value: root.live?.current_format ?? qsTr("Sin datos") }
        SettingValueRow { title: qsTr("VRR / HDR / gama amplia"); value: `${root.capability(root.live?.vrr_capable)} / ${root.capability(root.live?.hdr_capable)} / ${root.capability(root.live?.wide_color_capable)}` }
        SettingValueRow { title: qsTr("Driver NVIDIA"); visible: root.nvidiaOutput && Nvibrant.driver.length > 0; value: Nvibrant.driver }
    }
}
