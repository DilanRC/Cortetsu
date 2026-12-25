pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../components"
import "../../../theme"
import "../../../theme/ThemeProfiles.js" as ThemeProfiles
import "../../../services"
import "../.."
import "../../CortetsuTypography.js" as CortetsuTypography
import "../controls"

// One theme large, in its own material, with what it is made of and the two
// things to do with it; below, every theme small. Choosing a small one only
// looks at it. «Probar» shows it on the whole shell and can be undone;
// «Aplicar» saves it. While a preview shows, a bar says so.
SettingsGroup {
    id: root

    // The theme being looked at: the one in use until another is chosen.
    property string chosenId: ""
    readonly property string shownId: ThemeProfiles.has(chosenId) ? chosenId : CortetsuConfig.themeId
    readonly property var shown: ThemeProfiles.catalog.find(theme => theme.id === shownId) ?? ThemeProfiles.catalog[0]
    readonly property bool shownActive: CortetsuConfig.themeId === shown.id
    readonly property bool shownPreviewing: CortetsuThemes.previewId === shown.id
    // "all", "dark" or "light".
    property string tone: "all"
    readonly property var listed: ThemeProfiles.catalog.filter(theme => tone === "all" || theme.light === (tone === "light"))
    readonly property var materials: [qsTr("Tinta"), qsTr("Papel"), qsTr("Acero"), qsTr("Laca"), qsTr("Tela"), qsTr("Cerámica")]
    readonly property var iconVoices: ({
        "Material Symbols Rounded": qsTr("Redondeados"),
        "Material Symbols Sharp": qsTr("Rectos"),
        "Material Symbols Outlined": qsTr("De contorno")
    })

    function look(id: string): void {
        if (ThemeProfiles.has(id))
            chosenId = id;
    }
    function apply(): void {
        if (!shownActive && !CortetsuThemes.busy)
            CortetsuThemes.select(shown.id);
    }
    function tryOn(): void {
        if (!shownActive && !shownPreviewing && !CortetsuThemes.busy)
            CortetsuThemes.previewTheme(shown.id);
    }
    function move(from: int, delta: int): void {
        const next = tiles.itemAt(Math.max(0, Math.min(tiles.count - 1, from + delta)));
        if (!next || next === tiles.itemAt(from))
            return;
        look(next.modelData.id);
        next.forceActiveFocus(Qt.TabFocusReason);
    }

    title: qsTr("Tema")
    icon: "style"
    detail: qsTr("Material, letra, iconos, geometría y color de todo el escritorio")
    panel: false

    Component.onDestruction: CortetsuThemes.cancelPreview()

    CortetsuSurface {
        objectName: "themeDetail"
        Layout.fillWidth: true
        implicitHeight: detail.implicitHeight + CortetsuDesign.spacingStandard * 2
        radiusValue: CortetsuDesign.radiusLarge
        baseColor: Qt.alpha(CortetsuDesign.colorSurfaceGlass, 0.7)

        GridLayout {
            id: detail
            anchors.fill: parent
            anchors.margins: CortetsuDesign.spacingStandard
            columns: width >= 560 ? 2 : 1
            columnSpacing: CortetsuDesign.spacingComfortable
            rowSpacing: CortetsuDesign.spacingStandard

            ThemePreview {
                id: large
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                implicitHeight: 208
                themeId: root.shown.id
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: CortetsuDesign.spacingCompact

                RowLayout {
                    Layout.fillWidth: true
                    spacing: CortetsuDesign.spacingCompact

                    CortetsuText {
                        objectName: "themeName"
                        Layout.fillWidth: true
                        text: root.shown.name
                        textSize: CortetsuTypography.titleMediumPx
                        font.family: CortetsuDesign.fontHeading
                        font.weight: CortetsuDesign.headingWeight
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        visible: root.shownActive || root.shownPreviewing
                        implicitWidth: badge.implicitWidth + 14
                        implicitHeight: badge.implicitHeight + 6
                        radius: Math.min(height / 2, CortetsuDesign.radiusSmall)
                        color: CortetsuDesign.colorPrimaryContainer

                        CortetsuText {
                            id: badge
                            anchors.centerIn: parent
                            text: root.shownPreviewing ? qsTr("Vista previa") : qsTr("En uso")
                            textSize: CortetsuTypography.labelSmallPx
                            font.weight: Font.DemiBold
                            color: CortetsuDesign.colorOnPrimaryContainer
                        }
                    }
                }

                CortetsuText {
                    Layout.fillWidth: true
                    text: root.shown.line
                    textSize: CortetsuTypography.bodyPx
                    color: CortetsuDesign.colorOnSurfaceVariant
                    wrapMode: Text.WordWrap
                }

                Repeater {
                    model: [
                        { label: qsTr("Material"), value: root.materials[large.token("materialStyle")] },
                        { label: qsTr("Letra"), value: [...new Set([large.token("fontHeading"), large.token("fontUi")])].join(" · ") },
                        { label: qsTr("Iconos"), value: root.iconVoices[large.token("fontIcon")] }
                    ]

                    RowLayout {
                        id: fact
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: CortetsuDesign.spacingCompact
                        Accessible.role: Accessible.StaticText
                        Accessible.name: `${modelData.label}: ${modelData.value}`

                        CortetsuText {
                            Layout.preferredWidth: 64
                            text: fact.modelData.label
                            textSize: CortetsuTypography.bodySmallPx
                            color: CortetsuDesign.colorOnSurfaceVariant
                            Accessible.ignored: true
                        }
                        CortetsuText {
                            Layout.fillWidth: true
                            text: fact.modelData.value
                            textSize: CortetsuTypography.bodySmallPx
                            elide: Text.ElideRight
                            Accessible.ignored: true
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: CortetsuDesign.spacingCompact

                    CortetsuButton {
                        objectName: "themeTry"
                        Layout.fillWidth: true
                        icon: "visibility"
                        label: qsTr("Probar")
                        tooltipText: qsTr("Ver todo el escritorio con %1 sin guardarlo").arg(root.shown.name)
                        disabled: root.shownActive || root.shownPreviewing || CortetsuThemes.busy
                        onClicked: root.tryOn()
                    }

                    CortetsuButton {
                        objectName: "themeApply"
                        Layout.fillWidth: true
                        active: true
                        icon: root.shownActive ? "check" : "format_paint"
                        label: root.shownActive ? qsTr("En uso") : qsTr("Aplicar")
                        disabled: root.shownActive || CortetsuThemes.busy
                        onClicked: root.apply()
                    }
                }
            }
        }
    }

    // The preview is the whole shell, so it needs a way out that is always
    // in reach while it lasts.
    CortetsuSurface {
        objectName: "themePreviewBar"
        Layout.fillWidth: true
        visible: CortetsuThemes.previewId.length > 0
        implicitHeight: previewRow.implicitHeight + CortetsuDesign.spacingStandard * 2
        radiusValue: CortetsuDesign.radiusMedium
        baseColor: Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.8)
        outlined: true
        outlineColor: CortetsuDesign.colorIndicator

        RowLayout {
            id: previewRow
            readonly property string previewName: ThemeProfiles.nameOf(CortetsuThemes.previewId)
            anchors.fill: parent
            anchors.margins: CortetsuDesign.spacingStandard
            spacing: CortetsuDesign.spacingStandard

            CortetsuIcon {
                text: "visibility"
                fill: 1
                iconSize: CortetsuTypography.iconSmallPx
                color: CortetsuDesign.colorOnPrimaryContainer
            }

            CortetsuText {
                Layout.fillWidth: true
                text: qsTr("Vista previa de %1. No se ha guardado nada.").arg(previewRow.previewName)
                textSize: CortetsuTypography.bodyPx
                color: CortetsuDesign.colorOnPrimaryContainer
                wrapMode: Text.WordWrap
            }

            CortetsuButton {
                objectName: "themePreviewCancel"
                compact: true
                icon: "undo"
                label: qsTr("Volver al guardado")
                function request(): void { CortetsuThemes.cancelPreview(); }
                onClicked: request()
            }

            CortetsuButton {
                objectName: "themePreviewKeep"
                compact: true
                active: true
                icon: "check"
                label: qsTr("Aplicar %1").arg(previewRow.previewName)
                disabled: CortetsuThemes.busy
                onClicked: CortetsuThemes.select(CortetsuThemes.previewId)
            }
        }
    }

    SettingValueRow {
        objectName: "themeStatus"
        visible: CortetsuThemes.error.length > 0 || CortetsuThemes.busy
        title: qsTr("Estado del tema")
        value: ThemeProfiles.nameOf(CortetsuThemes.pending || CortetsuConfig.themeId)
        status: CortetsuThemes.busy ? "busy" : "error"
        statusText: CortetsuThemes.error || qsTr("Guardando tema y sincronizando aplicaciones")
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: CortetsuDesign.spacingStandard

        CortetsuText {
            objectName: "themeCount"
            Layout.fillWidth: true
            text: qsTr("%1 temas").arg(root.listed.length)
            textSize: CortetsuTypography.bodySmallPx
            color: CortetsuDesign.colorOnSurfaceVariant
            elide: Text.ElideRight
        }

        SettingSegmented {
            objectName: "themeTone"
            accessibleName: qsTr("Mostrar temas")
            options: [
                { value: "all", label: qsTr("Todos"), name: "themeToneAll" },
                { value: "dark", label: qsTr("Oscuros"), name: "themeToneDark" },
                { value: "light", label: qsTr("Claros"), name: "themeToneLight" }
            ]
            current: root.tone
            onChosen: value => root.tone = value
        }
    }

    // A radio group: one Tab stop, and the arrows move and choose.
    GridLayout {
        id: grid
        objectName: "themeGrid"
        Layout.fillWidth: true
        columns: Math.max(1, Math.min(5, Math.floor((width + columnSpacing) / (152 + columnSpacing))))
        columnSpacing: CortetsuDesign.spacingStandard
        rowSpacing: CortetsuDesign.spacingStandard
        Accessible.role: Accessible.Grouping
        Accessible.name: qsTr("Temas")

        Repeater {
            id: tiles
            model: root.listed

            CortetsuChoiceCard {
                id: tile
                required property var modelData
                required property int index
                readonly property bool inUse: CortetsuConfig.themeId === modelData.id
                // Without the chosen theme in the list, the first one takes Tab.
                readonly property bool tabStop: selected
                    || (index === 0 && !root.listed.some(theme => theme.id === root.shown.id))

                objectName: "theme-" + modelData.id
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                title: modelData.name
                subtitle: CortetsuThemes.previewId === modelData.id ? qsTr("Vista previa")
                    : inUse ? qsTr("En uso") : modelData.light ? qsTr("Claro") : qsTr("Oscuro")
                selected: root.shown.id === modelData.id
                activeFocusOnTab: tabStop || activeFocus
                onClicked: root.look(modelData.id)

                Keys.onLeftPressed: root.move(index, -1)
                Keys.onRightPressed: root.move(index, 1)
                Keys.onUpPressed: root.move(index, -grid.columns)
                Keys.onDownPressed: root.move(index, grid.columns)

                ThemeSwatch {
                    width: parent.width
                    themeId: tile.modelData.id
                }
            }
        }
    }
}
