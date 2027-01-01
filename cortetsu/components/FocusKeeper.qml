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
    // While it hands the keyboard over: nobody asked for that move.
    property bool moving: false
    // A control that is only disabled may be busy with what it was asked. It
    // has a second to come back, so that the next key is not for its
    // neighbour, and later it still gets back what was only lent.
    property bool waited: false
    property Item lender: null
    property Item borrower: null
    // Times it looked and found nothing to take the keyboard.
    property int empty: 0

    function give(item: Item): void {
        root.moving = true;
        item?.forceActiveFocus(Qt.OtherFocusReason);
        root.moving = false;
    }
    function answered(): void {
        const item = root.lender;
        if (!item?.enabled || !item.visible)
            return;
        root.lender = null;
        if (root.current === root.borrower)
            root.give(item);
    }

    function inside(item: Item): bool {
        for (let at = item; at; at = at.parent)
            if (at === root.area)
                return true;
        return false;
    }

    function note(): void {
        const item = root.current;
        if (!root.moving)
            root.lender = null;
        root.waited = false;
        if (item && root.area && item !== root.area && item.activeFocusOnTab && root.inside(item)) {
            root.empty = 0;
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
        const busy = !!root.last?.visible;
        if (busy && !root.waited) {
            root.waited = true;
            patience.restart();
            return;
        }
        const lost = root.last;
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
        // Nothing yet: a list still loading brings its rows later, and nothing
        // announces them. Until then the keyboard stays on what is gone.
        // ponytail: one minute of looking; who loads longer starts with Tab.
        if (!best && !busy && root.empty < 240) {
            root.empty += 1;
            later.restart();
            return;
        }
        root.holders = [];
        root.give(best);
        root.borrower = best;
        root.lender = busy ? lost : null;
    }

    // The rows left close up first: the neighbour is the one near then, and
    // who scrolls to it finds it in place.
    // ponytail: a fixed wait for the layout; revisit if a list ever animates it.
    Timer {
        id: settle
        interval: 50
        onTriggered: root.recover()
    }

    Timer {
        id: later
        interval: 250
        onTriggered: root.recover()
    }

    Timer {
        id: patience
        interval: 1000
        onTriggered: root.recover()
    }

    onCurrentChanged: note()
    Connections {
        target: root.lender
        function onEnabledChanged(): void { root.answered(); }
    }
    // Qt leaves the keyboard on a control that is hidden.
    Connections {
        target: root.last
        function onVisibleChanged(): void { settle.restart(); }
    }
    onAreaChanged: {
        root.last = null;
        root.lender = null;
        root.holders = [];
    }
}
