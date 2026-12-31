import QtQuick

// Surfaces that are closed at start load by URL, so the desktop appears
// without waiting for them. Once it is up, this compiles them one at a time on
// Qt's loader thread and keeps the result: the first opening finds it ready.
// Nothing is created here, so no service or process starts.
Item {
    id: root

    // The most used first. The Center is left out: it is an opt-in guest and
    // its code is read only when it opens.
    property list<string> pending: [
        "bar/popouts/Content.qml", "dashboard/Dash.qml", "settings/Content.qml", "settings/pages/HomePage.qml",
        "calendar/Content.qml", "clipboard/Content.qml", "wallpaper/Content.qml", "hardware/Content.qml",
        "keyboards/Content.qml", "claude/Content.qml", "cheatsheet/Content.qml", "desktop/Editor.qml",
        "bar/popouts/CortetsuDetachedPopup.qml"
    ]
    property list<Component> ready: []
    property Component compiling: null

    function next(): void {
        if (pending.length === 0)
            return;
        const [file, ...rest] = pending;
        pending = rest;
        compiling = Qt.createComponent(Qt.resolvedUrl(file), Component.Asynchronous, root);
        // Already compiled: there will be no signal.
        keep();
    }

    function keep(): void {
        if (!compiling || compiling.status === Component.Loading)
            return;
        // An error is not hidden: the surface reports it when it opens.
        if (compiling.status === Component.Ready)
            ready.push(compiling);
        compiling = null;
        breath.restart();
    }

    Connections {
        target: root.compiling
        function onStatusChanged(): void { root.keep(); }
    }

    // The first wait leaves the start to the wallpaper and the Hub.
    Timer { id: breath; interval: 150; onTriggered: root.next() }
    Timer { interval: 2500; running: true; onTriggered: root.next() }
}
