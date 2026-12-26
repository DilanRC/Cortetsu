import "../components"

// Keeps something open: Claude becomes a window of its own, a Hub popout stays
// where it is. The owner says which and does it.
CortetsuButton {
    property bool pinned: false
    property string pinText: qsTr("Dejar abierta en su propia ventana")
    property string unpinText: qsTr("Devolver a su sitio")

    compact: true
    icon: pinned ? "keep_off" : "keep"
    label: ""
    active: pinned
    tooltipText: pinned ? unpinText : pinText
}
