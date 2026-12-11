pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../../components"
import "../../../theme"
import "."
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../SurfaceRegistry.js" as SurfaceRegistry

// How a component with visual variants is drawn (SurfaceRegistry.js,
// components). Each option is a card with the variant on a small screen (the
// real one, or a drawing where building it would take the keyboard),
// at the place it appears: choosing one saves it, and another choice or the
// reset mark undoes it. The cards are a radio group: the arrows move and
// choose, and only the chosen card is a Tab stop. «Probar», when `tryIt` is
// given, shows the real one; when it cannot show, the line under the cards
// says why.
ColumnLayout {
    id: root

    // The registry's name for the component (`miniOsd`, `switcher`).
    required property string component
    required property string title
    // [{ value, label, detail, placement }], placement: "top", "bottom", "right",
    // "topRight" or "centre" on the small screen. Only the variants the registry knows show.
    required property var options
    // value → Component drawing that variant with sample data.
    required property var previews
    // Prefix of the cards' object names: `${prefix}-${value}`.
    property string objectPrefix: root.component
    // Shows the real variant now; returns false when it cannot.
    // «Probar»: the three go together, or none.
    property var tryIt: null
    property string tryTooltip: ""
    property string cannotTry: ""
    // A preview drawn at this fraction of its real size.
    property real previewScale: 0.5

    readonly property string current: CortetsuConfig.variantFor(root.component)
    readonly property string fallback: SurfaceRegistry.fallbackOf(root.component)
    readonly property var shownOptions: root.options.filter(option => SurfaceRegistry.isVariant(root.component, option.value))
    property bool tryFailed: false

    function choose(value: string): void {
        CortetsuConfig.setVariant(root.component, value);
    }

    function move(from: int, delta: int): void {
        const next = cards.itemAt(Math.max(0, Math.min(cards.count - 1, from + delta)));
        if (!next || next === cards.itemAt(from))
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
            text: root.title
            textSize: CortetsuTypography.bodyLargePx
            elide: Text.ElideRight
        }

        ResetButton {
            id: resetButton
            defaultValue: root.fallback
            currentValue: root.current
            settingTitle: root.title
            defaultText: root.options.find(option => option.value === root.fallback)?.label ?? ""
            onReset: value => root.choose(value)
        }

        CortetsuButton {
            objectName: `${root.objectPrefix}Try`
            visible: root.tryIt !== null
            compact: true
            icon: "visibility"
            label: qsTr("Probar")
            tooltipText: root.tryTooltip
            onClicked: {
                // A second failed try counts its six seconds again.
                root.tryFailed = false;
                root.tryFailed = !root.tryIt();
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: CortetsuDesign.spacingStandard
        Accessible.role: Accessible.Grouping
        Accessible.name: root.title

        Repeater {
            id: cards
            model: root.shownOptions

            CortetsuChoiceCard {
                id: card
                required property var modelData
                required property int index

                objectName: `${root.objectPrefix}-${modelData.value}`
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                title: modelData.label
                subtitle: modelData.detail
                subtitleWraps: true
                selected: root.current === modelData.value
                activeFocusOnTab: card.selected || card.activeFocus
                onClicked: root.choose(card.modelData.value)

                Keys.onLeftPressed: root.move(card.index, -1)
                Keys.onRightPressed: root.move(card.index, 1)

                // A small screen, with the variant where it shows.
                Rectangle {
                    objectName: `${root.objectPrefix}Screen`
                    // Sample content: the card's name and detail say it.
                    Accessible.ignored: true
                    width: parent.width
                    height: width * 9 / 16
                    radius: CortetsuDesign.radiusSmall
                    color: Qt.alpha(CortetsuDesign.colorSurfaceHigh, 0.7)
                    border.width: 1
                    border.color: Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.6)
                    clip: true

                    Loader {
                        readonly property string placement: card.modelData.placement ?? "centre"
                        // The chosen scale, smaller when the screen is too
                        // small for it (more cards in the row, a tall slab);
                        // never 0 or below, which would hide or mirror it.
                        readonly property real fit: width > 0 && height > 0
                            ? Math.max(0.05, Math.min(root.previewScale,
                                (parent.width - 2 * CortetsuDesign.spacingCompact) / width,
                                (parent.height - 2 * CortetsuDesign.spacingCompact) / height))
                            : root.previewScale
                        sourceComponent: root.previews[card.modelData.value] ?? null
                        // A sample, not a control: a click goes to the card.
                        enabled: false
                        scale: fit
                        // Scaled about its own top-left corner; x and y place
                        // what is drawn.
                        transformOrigin: Item.TopLeft
                        x: placement === "right" || placement === "topRight"
                            ? parent.width - width * fit - CortetsuDesign.spacingCompact
                            : (parent.width - width * fit) / 2
                        y: placement === "top" || placement === "topRight"
                            ? CortetsuDesign.spacingCompact
                            : placement === "bottom"
                                ? parent.height - height * fit - CortetsuDesign.spacingCompact
                                : (parent.height - height * fit) / 2
                    }
                }
            }
        }
    }

    CortetsuText {
        objectName: `${root.objectPrefix}TryFailed`
        Layout.fillWidth: true
        visible: root.tryFailed
        text: root.cannotTry
        textSize: CortetsuTypography.bodySmallPx
        color: CortetsuDesign.colorOnSurfaceVariant
        wrapMode: Text.WordWrap
        Accessible.role: Accessible.AlertMessage
        Accessible.name: root.cannotTry
    }

    Timer {
        running: root.tryFailed
        interval: 6000
        onTriggered: root.tryFailed = false
    }
}
