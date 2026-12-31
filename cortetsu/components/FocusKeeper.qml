import QtQuick

// Keeps the keyboard inside `area` when the control that had it goes away: a
// scene is deleted, a volume leaves, a row stops applying. The nearest control
// left takes it. A focus moved on purpose is never touched.
Item {
    id: root

    required property Item area

    readonly property Item current: Window.activeFocusItem
    property Item last: null
    // Where the last one was, and everything that held it: Qt drops the focus
    // on one of those, or nowhere.
    property point spot
    property var holders: []

    function inside(item: Item): bool {
        for (let at = item; at; at = at.parent)
            if (at === root.area)
                return true;
        return false;
    }

    function note(): void {
        const item = root.current;
        if (item && root.area && item !== root.area && item.activeFocusOnTab && root.inside(item)) {
            root.last = item;
            root.spot = item.mapToItem(root.area, item.width / 2, item.height / 2);
            const holders = [];
            for (let at = item.parent; at; at = at.parent)
                holders.push(at);
            root.holders = holders;
        } else if (root.holders.length > 0) {
            settle.restart();
        }
    }

    function recover(): void {
        const item = root.current;
        if (!root.area?.visible || !root.Window.active || root.holders.length === 0)
            return;
        if (item && item !== root.last && (item.activeFocusOnTab || !root.holders.includes(item)))
            return;
        // Still there: it gave the focus away by itself.
        if (root.last?.visible && root.last.enabled)
            return;
        root.holders = [];
        let best = null, distance = Infinity;
        const first = root.area.nextItemInFocusChain(true);
        // ponytail: 400 stops; no page has a tenth of that.
        for (let at = first, seen = 0; at && root.inside(at) && seen < 400; ++seen) {
            const center = at.mapToItem(root.area, at.width / 2, at.height / 2);
            const far = Math.abs(center.y - root.spot.y) * 4 + Math.abs(center.x - root.spot.x);
            // On a tie the later one: it is about to move up to that place.
            if (at !== root.area && far <= distance) {
                distance = far;
                best = at;
            }
            at = at.nextItemInFocusChain(true);
            if (at === first)
                break;
        }
        best?.forceActiveFocus(Qt.OtherFocusReason);
    }

    // The rows left close up first: the neighbour is the one near then, and
    // who scrolls to it finds it in place.
    // ponytail: a fixed wait for the layout; revisit if a list ever animates it.
    Timer {
        id: settle
        interval: 50
        onTriggered: root.recover()
    }

    onCurrentChanged: note()
    // Qt leaves the keyboard on a control that is hidden.
    Connections {
        target: root.last
        function onVisibleChanged(): void { settle.restart(); }
    }
    onAreaChanged: {
        root.last = null;
        root.holders = [];
    }
}
