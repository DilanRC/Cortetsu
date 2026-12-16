pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../settings" as SettingsModule
import "../../CortetsuOverlayPolicy.js" as OverlayPolicy

// Every connected output as Hyprland reports it; the controls live in
// Ajustes → Pantalla, one click away.
ColumnLayout {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    spacing: widget.px(CortetsuDesign.spacingCompact)
    RowLayout {
        Layout.fillWidth: true
        spacing: widget.px(CortetsuDesign.spacingCompact)
        Repeater {
            model: CortetsuHypr.monitors.values.filter(monitor => !(monitor.lastIpcObject?.disabled ?? false)).slice(0, 3)
            delegate: Item {
                id: output
                required property var modelData
                readonly property var info: modelData.lastIpcObject ?? {}
                readonly property bool current: CortetsuHypr.focusedMonitor?.name === modelData.name
                Layout.fillWidth: true
                implicitHeight: widget.px(84)
                CortetsuSurface {
                    anchors.fill: parent
                    radiusValue: CortetsuDesign.radiusMedium
                    active: output.current
                    baseColor: Qt.alpha(CortetsuDesign.colorSurfaceGlassStrong, 0.5)
                    activeColor: Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.55)
                }
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: widget.px(10)
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        CortetsuIcon {
                            text: (output.info.name ?? "").startsWith("eDP") ? "laptop" : "monitor"
                            iconSize: widget.px(CortetsuTypography.iconSmallPx)
                            color: output.current ? CortetsuDesign.colorPrimary : CortetsuDesign.colorOnSurfaceVariant
                        }
                        CortetsuText {
                            Layout.fillWidth: true
                            text: output.modelData.name
                            textSize: widget.px(CortetsuTypography.bodySmallPx)
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                    }
                    CortetsuText {
                        Layout.fillWidth: true
                        text: `${output.info.width ?? output.modelData.width} × ${output.info.height ?? output.modelData.height}`
                            + (output.info.refreshRate ? ` · ${Math.round(output.info.refreshRate)} Hz` : "")
                        textSize: widget.px(CortetsuTypography.labelSmallPx)
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                    }
                    CortetsuText {
                        Layout.fillWidth: true
                        text: output.current ? qsTr("Activa · escala %1").arg(output.info.scale ?? 1) : qsTr("Escala %1").arg(output.info.scale ?? 1)
                        textSize: widget.px(CortetsuTypography.labelSmallPx)
                        color: CortetsuDesign.colorOnSurfaceVariant
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
    CortetsuButton {
        compact: true
        pill: true
        enabled: !widget.editing
        icon: "tune"
        label: qsTr("Ajustes de pantalla")
        onClicked: {
            const state = CortetsuShellState.forActive();
            if (!state)
                return;
            SettingsModule.SettingsController.select("display");
            if (!state.settings)
                OverlayPolicy.open(CortetsuShellState.allStates(), state, "settings");
        }
    }
}
