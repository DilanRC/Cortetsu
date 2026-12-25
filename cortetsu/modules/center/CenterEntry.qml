import QtQuick

// Tab enters a list, a calendar or a map by its beginning. Qt goes back to the
// button inside that had the keyboard last, and what is before it is skipped.
QtObject {
    id: root

    required property Item scope
    readonly property Item now: scope.Window.activeFocusItem
    property Item last: null

    onNowChanged: {
        if (scope.activeFocus) {
            last = now;
        } else {
            if (last && last !== scope && scope.Window.active) last.focus = false;
            last = null;
        }
    }
}
