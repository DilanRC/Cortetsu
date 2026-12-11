import QtQuick

// Retries a state file that may not exist yet: a fresh install has none until
// the first notification or «Limpiar». A fixed 1 s retry woke the shell every
// second for as long as the file was missing. This one backs off to 1, 2, 4 and
// then 8 s, and starts again at 1 s. It stops at 8 s because the file may
// appear from something the user did, and that must show soon.
Timer {
    id: root

    property int attempts: 0
    // 2^3 s = 8 s. The count restarts whenever the timer starts again.
    readonly property int maxDoublings: 3
    signal retry()

    interval: 1000 * Math.pow(2, Math.min(root.attempts, root.maxDoublings))
    repeat: true
    onRunningChanged: if (running) root.attempts = 0
    onTriggered: {
        root.attempts += 1;
        root.retry();
    }
}
