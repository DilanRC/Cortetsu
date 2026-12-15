.pragma library

// Where the mini OSD sits on its screen (drawers/Panels.qml). Pure geometry,
// so every variant, position and Hub edge is testable without a compositor.
//
// `osd.position` (ScreenPrefs.OSD_POSITIONS, per screen) names an edge and, for the
// minimal pill, a corner:
//   top, bottom                                     centred on that edge
//   top-left, top-right, bottom-left, bottom-right  in that corner
// The capsule is wide, so it keeps to the centre of the edge a corner names.
// The floating slab ignores the position: it keeps to the middle of the right
// edge, the one place clear of the top-centre surfaces and of the Hub's
// centre on every edge.

function edgeOf(position) {
    return typeof position === "string" && position.indexOf("bottom") === 0 ? "bottom" : "top";
}

// "left", "right" or "centre" along the edge, for this variant.
function sideOf(variant, position) {
    if (variant === "floating")
        return "right";
    if (variant !== "minimal" || typeof position !== "string")
        return "centre";
    if (position.endsWith("-left"))
        return "left";
    if (position.endsWith("-right"))
        return "right";
    return "centre";
}

// The direction a reading on `edge` leaves towards when it hides.
var hideTowards = {
    top: { x: 0, y: -1 },
    bottom: { x: 0, y: 1 },
    right: { x: 1, y: 0 }
};

// Only a reading on the top edge pushes the panels docked under it down
// (Panels.miniClearance). The others step aside instead, and never both:
// the panels' place would depend on the reading's and the reading's on
// theirs, a binding loop.
function pushesPanels(edge) {
    return edge === "top";
}

// { x, y, edge, side, hide }: the top-left corner of a `size` reading
// inside `area` ({ width, height }), clear of what the Hub takes from each
// edge (`reserved`, HubAnchor.reserved) by `gap`. `edge` is "top", "bottom"
// or "right", and `hide` the direction it leaves towards when it hides.
function place(variant, position, area, size, reserved, gap) {
    const r = reserved ?? { top: 0, bottom: 0, left: 0, right: 0 };
    const side = sideOf(variant, position);
    if (variant === "floating") {
        const room = area.height - r.top - r.bottom;
        return {
            x: area.width - size.width - r.right - gap,
            y: r.top + (room - size.height) / 2,
            edge: "right",
            side,
            hide: hideTowards.right
        };
    }
    const edge = edgeOf(position);
    const x = side === "left" ? r.left + gap
        : side === "right" ? area.width - size.width - r.right - gap
        : (area.width - size.width) / 2;
    const y = edge === "bottom" ? area.height - size.height - r.bottom - gap : r.top + gap;
    return { x, y, edge, side, hide: hideTowards[edge] };
}

// Whether two { x, y, width, height } rectangles share any area.
function overlaps(a, b) {
    return !!a && !!b && a.width > 0 && a.height > 0 && b.width > 0 && b.height > 0
        && a.x < b.x + b.width && b.x < a.x + a.width
        && a.y < b.y + b.height && b.y < a.y + a.height;
}

// Whether `rect` keeps out of the band the Hub takes from each edge.
function clearOfHub(rect, area, reserved) {
    return rect.x >= reserved.left && rect.y >= reserved.top
        && rect.x + rect.width <= area.width - reserved.right
        && rect.y + rect.height <= area.height - reserved.bottom;
}

// Whether `rect` sits at the top centre of `area`: the place the OSD 2.0
// default must not take (the top third, across the middle).
function atTopCentre(rect, area) {
    const middle = rect.x + rect.width / 2;
    return rect.y + rect.height / 2 < area.height / 3
        && Math.abs(middle - area.width / 2) < area.width / 6;
}
