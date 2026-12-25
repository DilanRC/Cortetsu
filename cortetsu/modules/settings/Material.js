.pragma library

// Opacity of the two translucent layers text sits on in Settings, by
// how light the ground is: paper needs a denser panel to stay readable.
// The contrast gate reads these, so it always tests what is drawn.
function panelAlpha(lightGround) {
    return lightGround ? 0.92 : 0.6;
}

function groupAlpha(lightGround) {
    return lightGround ? 0.6 : 0.72;
}

// The Fluent card radius, the same in every theme. Hover grounds and focus
// rings drawn over a card take it from here too.
var cardRadius = 6
