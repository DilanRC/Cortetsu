pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../theme"

// The groups of a page, in one column or, when there is room for two
// readable ones, in two. They keep their order: the first groups fill the
// left column and the rest the right one, split where both end closest, so
// reading order and Tab order stay the order they are declared in.
Item {
    id: root

    property real spacing: CortetsuDesign.spacingSpacious
    readonly property bool split: width >= 1000
    property bool complete: false
    readonly property var watched: []
    // How many groups the left column holds, and for which groups and width
    // that was decided. A group that grows (one unfolded) keeps its column.
    property int first: 0
    property var placed: []
    property real placedWidth: -1

    Layout.fillWidth: true

    function schedule(): void {
        if (root.complete)
            Qt.callLater(root.relayout);
    }

    function watch(): void {
        for (const child of root.children) {
            if (root.watched.includes(child))
                continue;
            root.watched.push(child);
            child.implicitHeightChanged.connect(root.schedule);
            child.visibleChanged.connect(root.schedule);
        }
        root.schedule();
    }

    function relayout(): void {
        // Repeaters and other helpers have no height and take no place.
        const items = Array.from(root.children).filter(child => child.visible && child.implicitHeight > 0);
        const two = root.split && items.length > 1;
        const column = two ? Math.floor((root.width - root.spacing) / 2) : root.width;
        for (const item of items) {
            item.width = column;
            item.height = Qt.binding(() => item.implicitHeight);
        }
        const same = root.placedWidth === root.width && items.length === root.placed.length
            && items.every((item, index) => item === root.placed[index]);
        let first = same ? root.first : items.length;
        if (two && !same) {
            const total = items.reduce((sum, item) => sum + item.implicitHeight + root.spacing, 0);
            let left = 0, best = Infinity;
            for (let i = 0; i < items.length - 1; ++i) {
                left += items[i].implicitHeight + root.spacing;
                const tallest = Math.max(left, total - left);
                if (tallest < best) {
                    best = tallest;
                    first = i + 1;
                }
            }
        }
        root.first = first;
        root.placed = items;
        root.placedWidth = root.width;
        let y = 0, tallest = 0;
        items.forEach((item, index) => {
            if (index === first)
                y = 0;
            item.x = index < first ? 0 : root.width - column;
            item.y = y;
            y += item.implicitHeight + root.spacing;
            tallest = Math.max(tallest, y - root.spacing);
        });
        root.implicitHeight = tallest;
    }

    onWidthChanged: root.schedule()
    onChildrenChanged: root.watch()
    onVisibleChanged: root.schedule()
    Component.onCompleted: {
        root.complete = true;
        root.watch();
        // The first frame is already laid out.
        root.relayout();
    }
}
