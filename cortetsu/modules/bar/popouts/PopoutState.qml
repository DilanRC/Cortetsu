import QtQuick

// Shared state of one monitor's Hub popouts: which one is open, on which
// screen, and whether the Hub is holding the keyboard for it.
QtObject {
    property string currentName
    property bool hasCurrent
    // Monitor whose Hub owns these popouts; the App Rail preview reads it.
    property var screen: null
    // True while keys typed on the popout's Hub icon drive the popout
    // (Wrapper.keyboardHeld), so the popout can show where they land.
    property bool keyboardHeld: false
    // Stays open when the pointer leaves (Wrapper.pin).
    property bool pinned: false

    signal detachRequested(mode: string)
    signal closeRequested()
    signal pinRequested()
    // Closes it even if it is pinned: what it showed is gone.
    signal releaseRequested(name: string)

    function close(): void {
        closeRequested();
    }
}
