.pragma library

// The Hub's sizes in its two densities (SurfaceRegistry.js, components: bar;
// which one a screen uses is CortetsuConfig.hubCompactOn). Every segment reads its sizes
// here, so the two densities cannot drift apart island by island. Sizes the
// densities share (a 36 px workspace dot or state chip) stay where they are
// drawn.
//
//   standard  the islands as they always were, tied to the row height
//   compact   a thinner Hub: 36 px controls (the smallest click target the
//             design allows), a one-line clock and smaller glyphs

// The air between two neighbouring pills in the mode island and the App Rail.
// A pill is drawn `pillInset` inside its control and the controls stand
// `pillSpacing` apart, so what the eye reads is pillGap = 2 + 2 × 3 = 8;
// pillGap derives from the other two, and neither is a spacing token. The
// status island (7) and the tray (6) keep spacings of their own.
// `var`: QML does not see a library's `const`.
var pillSpacing = 2;
var pillInset = 3;
var pillGap = pillSpacing + 2 * pillInset;

const compactSizes = Object.freeze({
    hub: 46,            // what the Hub takes from its edge
    island: 40,         // an island's girth
    tray: 40,
    button: 36,         // launcher, bell, clock, session
    statusButton: 36,   // volume, network, Bluetooth, battery
    icon: 22,
    launcherIcon: 18,
    reading: 32,        // the height of a value beside its glyph
    appItem: 38,
    appItemLong: 38,
    appIcon: 24,
    appIconTop: 4,
    appIconTopIdle: 6,
    trayItem: 36,
    trayItemLong: 36,
    clockWidth: 56,
    clockDate: false,   // the date stays in the calendar the clock opens
    hairline: 16
});

const standardByRow = {};

// `rowHeight` is CortetsuDesign.rowHeight. Only the standard density follows
// it: a theme with taller rows never thickens the compact Hub.
function of(compact, rowHeight) {
    if (compact)
        return compactSizes;
    const row = rowHeight > 0 ? rowHeight : 52;
    return standardByRow[row] ?? (standardByRow[row] = Object.freeze({
        hub: Math.max(56, row + 8),
        island: Math.max(46, row - 2),
        tray: Math.max(48, row),
        button: 44,
        statusButton: 42,
        icon: 26,
        launcherIcon: 22,
        reading: 40,
        appItem: 46,
        appItemLong: 50,
        appIcon: 31,
        appIconTop: 6,
        appIconTopIdle: 8,
        trayItem: 34,
        trayItemLong: 40,
        clockWidth: 72,
        clockDate: true,
        hairline: 22
    }));
}

// What the panels standing clear of the Hub reserve on its edge:
// `standardReserve` (CortetsuDesign.bottomHubHeight, the standard Hub and
// its margin) less what the compact Hub saves.
function reserve(compact, rowHeight, standardReserve) {
    return standardReserve - (compact ? of(false, rowHeight).hub - compactSizes.hub : 0);
}
