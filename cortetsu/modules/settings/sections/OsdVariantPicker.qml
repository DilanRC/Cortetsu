pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../../components"
import "../../../theme"
import "../../osd" as Osd
import "../controls"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../SurfaceRegistry.js" as SurfaceRegistry

// How the volume and brightness indicator is drawn (SurfaceRegistry.js,
// components: miniOsd). Each option is a small screen with the real variant
// on it, at half size, where it would appear: choosing one saves it, and the
// other choice or the reset mark undoes it. «Probar» shows the real one on
// the focused screen without changing any level.
ColumnLayout {
    id: root

    readonly property string component: "miniOsd"
    readonly property string current: CortetsuConfig.variantFor(root.component)
    readonly property string fallback: SurfaceRegistry.fallbackOf(root.component)
    readonly property var options: [
        { value: "capsule", label: qsTr("Cápsula"), detail: qsTr("Arriba, en el centro, con el nombre de lo que cambia") },
        { value: "floating", label: qsTr("Flotante"), detail: qsTr("Vertical, en el borde derecho, solo el nivel") }
    ].filter(option => SurfaceRegistry.isVariant(root.component, option.value))
    // Half the real size: big enough to read the variant, small enough for
    // both on one row of the narrowest settings page.
    readonly property real previewScale: 0.5

    function choose(value: string): void {
        CortetsuConfig.setVariant(root.component, value);
    }

    // A radio group: the arrows move and choose, and only the chosen tile
    // is a Tab stop.
    function move(from: int, delta: int): void {
        const next = tiles.itemAt(Math.max(0, Math.min(tiles.count - 1, from + delta)));
        if (!next || next === tiles.itemAt(from))
            return;
        root.choose(next.modelData.value);
        next.forceActiveFocus(Qt.TabFocusReason);
    }

    Layout.fillWidth: true
    Layout.margins: CortetsuDesign.spacingStandard
    spacing: CortetsuDesign.spacingCompact

    RowLayout {
        Layout.fillWidth: true
        Layout.minimumHeight: resetButton.implicitHeight
        spacing: CortetsuDesign.spacingStandard

        CortetsuText {
            Layout.fillWidth: true
            text: qsTr("Estilo del indicador")
            textSize: CortetsuTypography.bodyLargePx
            elide: Text.ElideRight
        }

        ResetButton {
            id: resetButton
            defaultValue: root.fallback
            currentValue: root.current
            settingTitle: qsTr("Estilo del indicador")
            defaultText: root.options.find(option => option.value === root.fallback)?.label ?? ""
            onReset: value => root.choose(value)
        }

        CortetsuButton {
            objectName: "osdVariantTry"
            compact: true
            icon: "visibility"
            label: qsTr("Probar")
            tooltipText: qsTr("Mostrar el indicador de volumen ahora")
            onClicked: CortetsuShellState.previewMiniOsd("volume")
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: CortetsuDesign.spacingStandard

        Repeater {
            id: tiles
            model: root.options

            // ponytail: CortetsuChoiceCard is the scheme card, 116 px with
            // colour squares and no room for a preview; this tile repeats its
            // radio role, keys and surface. Give the card a preview slot and
            // use it here when a second picker needs one.
            Item {
                id: tile
                required property var modelData
                required property int index
                readonly property bool selected: root.current === modelData.value
                objectName: `osdVariant-${modelData.value}`

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: tileColumn.implicitHeight + CortetsuDesign.spacingStandard * 2
                activeFocusOnTab: tile.selected || activeFocus

                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData.label
                Accessible.description: modelData.detail
                Accessible.checkable: true
                Accessible.checked: tile.selected
                Accessible.onPressAction: root.choose(modelData.value)

                Keys.onLeftPressed: root.move(index, -1)
                Keys.onRightPressed: root.move(index, 1)
                Keys.onSpacePressed: root.choose(modelData.value)
                Keys.onReturnPressed: root.choose(modelData.value)
                Keys.onEnterPressed: root.choose(modelData.value)

                CortetsuSurface {
                    anchors.fill: parent
                    radiusValue: CortetsuDesign.radiusMedium
                    active: tile.selected
                    focused: tile.activeFocus
                    hovered: mouse.containsMouse
                    pressed: mouse.pressed
                    baseColor: Qt.alpha(CortetsuDesign.colorSurfaceGlassStrong, 0.8)
                    activeColor: CortetsuDesign.colorPrimaryContainer
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        tile.forceActiveFocus(Qt.MouseFocusReason);
                        root.choose(tile.modelData.value);
                    }
                }

                ColumnLayout {
                    id: tileColumn
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: CortetsuDesign.spacingStandard
                    spacing: CortetsuDesign.spacingCompact

                    // A small screen, with the variant where it shows.
                    Rectangle {
                        objectName: "osdVariantScreen"
                        Layout.fillWidth: true
                        Layout.preferredHeight: width * 9 / 16
                        radius: CortetsuDesign.radiusSmall
                        color: Qt.alpha(CortetsuDesign.colorSurfaceHigh, 0.7)
                        border.width: 1
                        border.color: Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.6)
                        clip: true

                        Loader {
                            readonly property bool floating: tile.modelData.value === "floating"
                            sourceComponent: ({ capsule: capsulePreview, floating: floatingPreview })[tile.modelData.value]
                            scale: root.previewScale
                            // Scaled about its own top-left corner; the
                            // anchors below place what is drawn.
                            transformOrigin: Item.TopLeft
                            x: floating
                                ? parent.width - width * root.previewScale - CortetsuDesign.spacingCompact
                                : (parent.width - width * root.previewScale) / 2
                            y: floating
                                ? (parent.height - height * root.previewScale) / 2
                                : CortetsuDesign.spacingCompact
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: CortetsuDesign.spacingCompact

                        CortetsuIcon {
                            text: tile.selected ? "radio_button_checked" : "radio_button_unchecked"
                            iconSize: CortetsuTypography.iconSmallPx
                            color: tile.selected ? CortetsuDesign.colorPrimary : CortetsuDesign.colorOnSurfaceVariant
                        }
                        CortetsuText {
                            Layout.fillWidth: true
                            text: tile.modelData.label
                            Accessible.ignored: true
                            textSize: CortetsuTypography.bodyPx
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                    }

                    CortetsuText {
                        Layout.fillWidth: true
                        text: tile.modelData.detail
                        Accessible.ignored: true
                        textSize: CortetsuTypography.bodySmallPx
                        color: CortetsuDesign.colorOnSurfaceVariant
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }
    }

    // A sample reading, the same for both, so only the drawing differs.
    Component {
        id: capsulePreview
        Osd.MiniSlider {
            kind: "volume"
            value: 0.62
            maximum: 1
            available: true
            muted: false
            Accessible.ignored: true
        }
    }
    Component {
        id: floatingPreview
        Osd.MiniFloating {
            kind: "volume"
            value: 0.62
            maximum: 1
            available: true
            muted: false
            Accessible.ignored: true
        }
    }
}
