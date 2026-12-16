import QtQuick
import QtQuick.Layouts
import "../theme"

// Previous, play or pause, next, for an MPRIS player (or null). `locked`
// takes every button out of use, as in the desktop widget editor.
RowLayout {
    id: root

    required property var player
    property bool locked: false
    // The play button is filled, where it is the main action of the view.
    property bool emphasised: false

    property bool compact: true
    property bool pill: false
    // False where the keyboard belongs to something else, as on the lock.
    property bool tabFocus: true
    // A button was used, after it has acted on the player.
    signal operated()

    spacing: CortetsuDesign.spacingCompact

    CortetsuButton {
        objectName: "mediaPrevious"
        compact: root.compact; pill: root.pill; activeFocusOnTab: root.tabFocus
        icon: "skip_previous"; label: ""
        tooltipText: qsTr("Pista anterior")
        disabled: root.locked || !root.player?.canGoPrevious
        onClicked: {
            root.player?.previous();
            root.operated();
        }
    }
    CortetsuMediaPlayButton {
        player: root.player
        locked: root.locked
        active: root.emphasised
        compact: root.compact
        pill: root.pill
        activeFocusOnTab: root.tabFocus
        onClicked: root.operated()
    }
    CortetsuButton {
        objectName: "mediaNext"
        compact: root.compact; pill: root.pill; activeFocusOnTab: root.tabFocus
        icon: "skip_next"; label: ""
        tooltipText: qsTr("Pista siguiente")
        disabled: root.locked || !root.player?.canGoNext
        onClicked: {
            root.player?.next();
            root.operated();
        }
    }
}
