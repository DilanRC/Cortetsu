import QtQml

// Holds one `consumers` count on a sampling service (Cpu, Memory, Gpu,
// Storage, NetworkUsage) while `active` is true. The service samples while
// anyone holds a count, so a desktop widget covered by windows releases
// its count and the probe stops.
QtObject {
    id: root

    required property var target
    property bool active: false
    property bool counted: false
    // Count only once complete: an asynchronously incubated object can see
    // `active` change early, and if the incubation is cut short Qt destroys
    // it without Component.onDestruction, so the count would never come back.
    property bool completed: false

    function sync(): void {
        if (!root.completed)
            return;
        const wanted = root.active && !!root.target;
        if (wanted === root.counted)
            return;
        root.target.consumers += wanted ? 1 : -1;
        root.counted = wanted;
    }

    onActiveChanged: sync()
    Component.onCompleted: {
        root.completed = true;
        sync();
    }
    Component.onDestruction: if (root.counted && root.target) root.target.consumers -= 1
}
