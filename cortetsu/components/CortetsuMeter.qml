import QtQuick
import "../theme"
import "../modules/CortetsuTypography.js" as CortetsuTypography

// One reading from 0 to 1, drawn as a ring (desktop widgets) or as an ensō in
// ink (dashboard). A negative or non-finite value is "no reading": an empty
// dial that says so, never a 0 % that would pass for a measurement.
Item {
    id: root

    property string look: "ring"
    property real value: -1
    property string label: ""
    // What the centre of the dial says while there is no reading.
    property string pending: root.look === "ink" ? qsTr("Sin lectura") : "…"
    readonly property bool hasReading: Number.isFinite(value) && value >= 0

    implicitWidth: 76
    implicitHeight: 76

    Accessible.role: Accessible.Indicator
    Accessible.name: root.label
    // Without a label the card around it names the reading.
    Accessible.ignored: root.label.length === 0
    Accessible.description: root.hasReading ? `${Math.round(root.value * 100)} %` : root.pending

    Loader {
        anchors.fill: parent
        sourceComponent: root.look === "ink" ? ink : ring
    }

    Component {
        id: ring
        CortetsuRingGauge {
            value: root.hasReading ? root.value : -1
            label: root.label
            pending: root.pending
        }
    }

    // The caption of an ink meter belongs to its caller: only the dial and
    // its figure are drawn here.
    Component {
        id: ink
        Item {
            CortetsuEnso {
                id: enso
                anchors.fill: parent
                value: root.hasReading ? root.value : 0
                opacity: root.hasReading ? 1 : 0.4
                ink: root.value > 0.85 ? CortetsuDesign.colorVermillion : CortetsuDesign.colorIndicator
            }
            CortetsuText {
                anchors.centerIn: enso
                visible: !root.hasReading
                text: root.pending
                color: CortetsuDesign.colorOnSurfaceVariant
                textSize: CortetsuTypography.bodySmallPx
            }
            Row {
                anchors.centerIn: enso
                visible: root.hasReading
                CortetsuText {
                    id: figure
                    text: Math.round(enso.shown * 100)
                    font.family: CortetsuDesign.fontInk
                    font.weight: Font.Light
                    textSize: CortetsuTypography.inkTitlePx
                }
                CortetsuText {
                    anchors.baseline: figure.baseline
                    text: "%"
                    color: CortetsuDesign.colorOnSurfaceVariant
                    textSize: CortetsuTypography.bodySmallPx
                }
            }
        }
    }
}
