import QtQuick

// The one slow clock of the lock's ambient motion (the sky, the rings round
// the mark, the waves of the usage cards). Each of them used to run its own
// animation, and every animation ticks at the panel's refresh rate (144 Hz,
// 60 on the HDMI): the shell spent 15 s of CPU a minute on a locked screen,
// for motion that crosses well under a pixel per tick at 20 Hz. Slow motion
// comes from one slow clock, and a tick repaints once for every consumer.
//
// `ms` is real elapsed time while `running`: it does not advance a pause
// (outputs off, reduced motion) and the motion resumes where it stopped. A gap
// longer than four ticks, such as a stalled event loop, is capped.
Timer {
    id: root

    property real ms: 0
    // Time of the previous tick, internal.
    property real last: 0

    interval: 50
    repeat: true
    onRunningChanged: if (running) last = Date.now()
    onTriggered: {
        const now = Date.now();
        ms += Math.max(0, Math.min(now - last, 4 * interval));
        last = now;
    }
}
