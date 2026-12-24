pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../components"
import "../../../services"
import "../../../theme"
import "../.."
import "../controls"
import "../../CortetsuTypography.js" as CortetsuTypography

// Icon themes installed on the system, each with six of its own icons. The
// choice goes to GTK (GNOME interface key) and to Qt through qtengine;
// applications already open pick it up when reopened.
SettingsGroup {
    id: root

    title: qsTr("Tema de iconos")
    icon: "category"
    detail: IconThemes.state === "failed" ? IconThemes.error
        : CortetsuConfig.iconTheme === ""
            ? qsTr("Se usa el del sistema (%1). Elegir uno lo aplica a GTK y Qt").arg(IconThemes.activeId || qsTr("desconocido"))
            : qsTr("GTK lo aplica al momento; las aplicaciones Qt al reabrirlas")

    Component.onCompleted: IconThemes.refresh()

    SettingActionRow {
        objectName: "iconTheme-system"
        title: qsTr("Usar el tema del sistema")
        detail: CortetsuConfig.iconTheme === ""
            ? qsTr("Activo: Cortetsu no cambia el tema de iconos")
            : qsTr("Devuelve el tema que había antes de elegir uno aquí")
        actionLabel: qsTr("Usar el del sistema")
        actionIcon: "restart_alt"
        actionDisabled: CortetsuConfig.iconTheme === "" || IconThemes.state === "applying"
        onActivated: IconThemes.choose("")
    }

    CortetsuStateMessage {
        Layout.fillWidth: true
        visible: IconThemes.loaded && IconThemes.themes.length === 0
        icon: "hide_image"
        title: qsTr("No hay temas de iconos instalados")
        detail: qsTr("Se buscan en ~/.local/share/icons, ~/.icons y /usr/share/icons")
        actionLabel: qsTr("Volver a buscar")
        actionIcon: "refresh"
        onActivated: IconThemes.refresh()
    }

    GridLayout {
        id: grid
        objectName: "iconThemeGrid"
        Layout.fillWidth: true
        Layout.margins: CortetsuDesign.spacingStandard
        columns: Math.max(1, Math.floor((width + columnSpacing) / (220 + columnSpacing)))
        columnSpacing: CortetsuDesign.spacingStandard
        rowSpacing: CortetsuDesign.spacingStandard

        Repeater {
            model: IconThemes.themes

            Rectangle {
                id: card
                required property var modelData
                required property int index
                readonly property bool chosen: CortetsuConfig.iconTheme === modelData.id
                readonly property bool active: IconThemes.activeId === modelData.id
                readonly property bool busy: IconThemes.state === "applying" && CortetsuConfig.iconTheme === modelData.id

                objectName: "iconTheme-" + modelData.id
                Layout.fillWidth: true
                implicitHeight: body.implicitHeight + CortetsuDesign.spacingStandard * 2
                radius: CortetsuDesign.radiusMedium
                color: card.chosen ? Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.55)
                    : tap.hovered ? Qt.alpha(CortetsuDesign.colorOnSurface, 0.05) : "transparent"
                border.width: card.activeFocus ? 2 : 1
                border.color: card.activeFocus ? Qt.alpha(CortetsuDesign.colorWashi, 0.82)
                    : card.chosen ? CortetsuDesign.colorPrimary : Qt.alpha(CortetsuDesign.colorOutline, 0.35)
                activeFocusOnTab: true

                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData.name
                Accessible.checkable: true
                Accessible.checked: card.chosen
                Accessible.onPressAction: IconThemes.choose(card.modelData.id)
                Keys.onReturnPressed: IconThemes.choose(card.modelData.id)
                Keys.onSpacePressed: IconThemes.choose(card.modelData.id)

                HoverHandler { id: tap; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        card.forceActiveFocus();
                        IconThemes.choose(card.modelData.id);
                    }
                }

                ColumnLayout {
                    id: body
                    anchors.fill: parent
                    anchors.margins: CortetsuDesign.spacingStandard
                    spacing: CortetsuDesign.spacingCompact

                    Row {
                        objectName: "iconThemeSamples"
                        spacing: CortetsuDesign.spacingCompact
                        Repeater {
                            model: card.modelData.samples
                            Item {
                                required property var modelData
                                width: 28
                                height: 28
                                Image {
                                    anchors.fill: parent
                                    visible: parent.modelData !== null
                                    source: parent.modelData ? "file://" + parent.modelData : ""
                                    sourceSize: Qt.size(56, 56)
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    smooth: true
                                }
                                Rectangle {
                                    anchors.centerIn: parent
                                    visible: parent.modelData === null
                                    width: 6
                                    height: 6
                                    radius: 3 // design-lint: allow token-literal-radius: a 6 px dot for a missing icon
                                    color: Qt.alpha(CortetsuDesign.colorOnSurfaceVariant, 0.35)
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: CortetsuDesign.spacingCompact
                        CortetsuText {
                            Layout.fillWidth: true
                            text: card.modelData.name
                            textSize: CortetsuTypography.bodyPx
                            font.weight: card.chosen ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }
                        CortetsuIcon {
                            visible: card.chosen || card.busy
                            text: card.busy ? "progress_activity" : "check_circle"
                            iconSize: CortetsuTypography.iconSmallPx
                            color: CortetsuDesign.colorPrimary
                        }
                    }

                    CortetsuText {
                        Layout.fillWidth: true
                        text: card.active && CortetsuConfig.iconTheme === "" ? qsTr("En uso por el sistema")
                            : card.active ? qsTr("En uso") : card.modelData.id
                        textSize: CortetsuTypography.bodySmallPx
                        color: CortetsuDesign.colorOnSurfaceVariant
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
