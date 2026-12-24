import QtQuick
import ".."

// The filter of a list. Escape empties it before it does anything else; Down
// goes to the list.
CortetsuSearchBar {
    id: root
    signal down()
    signal cleared()
    compact: true
    Accessible.name: placeholderText
    Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape && root.text.length > 0
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape && root.text.length > 0) { root.clear(); root.cleared(); event.accepted = true; }
        else if (event.key === Qt.Key_Down) { root.down(); event.accepted = true; }
    }
}
