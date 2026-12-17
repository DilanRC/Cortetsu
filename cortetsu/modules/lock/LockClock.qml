import QtQuick

// The one slow clock of the lock's ambient motion (the sky, the rings round
// the mark, the waves of the usage cards). Each of them used to run its own
// animation, and every animation ticks at the panel's refresh rate (144 Hz,
// 60 on the HDMI): the shell spent 15 s of CPU a minute on a locked screen.
// Their motion crosses well under a pixel per tick at `tickMs`, so one timer
// drives all of it, and a tick repaints once for every consumer.
//
// `ms` is real elapsed time while `running`: it does not advance a pause
// (outputs off, reduced motion) and the motion resumes where it stopped. A gap
// longer than four ticks, such as a stalled event loop, is capped.
Item {
    id: root

    property bool running: false
    readonly property int tickMs: 50
    property real ms: 0

    visible: false

    Timer {
        interval: root.tickMs
        repeat: true
        running: root.running
        property real last: 0
        onRunningChanged: if (running) last = Date.now()
        onTriggered: {
            const now = Date.now();
            root.ms += Math.max(0, Math.min(now - last, 4 * root.tickMs));
            last = now;
        }
    }
}
