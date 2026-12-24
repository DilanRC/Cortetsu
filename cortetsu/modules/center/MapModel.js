.pragma library

// Web Mercator, as OpenStreetMap cuts its tiles: 256 px, 2^z a side. Pure.
const TILE = 256;
const MIN = 2;
const MAX = 17;
const EDGE = 85.0511;

function clampZoom(zoom) { return Math.max(MIN, Math.min(MAX, Math.round(zoom))); }
function wrap(lon) { return ((lon + 180) % 360 + 360) % 360 - 180; }

// Pixels of the whole world at that zoom.
function project(lat, lon, zoom) {
    const side = TILE * Math.pow(2, zoom);
    const angle = Math.max(-EDGE, Math.min(EDGE, lat)) * Math.PI / 180;
    return { x: (lon + 180) / 360 * side, y: (1 - Math.log(Math.tan(angle) + 1 / Math.cos(angle)) / Math.PI) / 2 * side };
}
function unproject(x, y, zoom) {
    const side = TILE * Math.pow(2, zoom);
    const rest = Math.PI * (1 - 2 * Math.max(0, Math.min(side, y)) / side);
    return { lat: Math.atan(Math.sinh(rest)) * 180 / Math.PI, lon: wrap(x / side * 360 - 180) };
}

// The tiles a view needs: { x0, y0, x1, y1 } for the order (inside the world)
// and where each goes. At most 30, the limit of one order: the outer ones go.
function cover(lat, lon, zoom, width, height) {
    const count = Math.pow(2, zoom);
    const center = project(lat, lon, zoom);
    const left = center.x - width / 2;
    const top = center.y - height / 2;
    let x0 = Math.max(0, Math.floor(left / TILE)), x1 = Math.min(count - 1, Math.floor((left + width - 1) / TILE));
    let y0 = Math.max(0, Math.floor(top / TILE)), y1 = Math.min(count - 1, Math.floor((top + height - 1) / TILE));
    while ((x1 - x0 + 1) * (y1 - y0 + 1) > 30) {
        if (x1 - x0 >= y1 - y0) { if ((x0 + x1 + 1) / 2 * TILE < center.x) x0++; else x1--; }
        else if ((y0 + y1 + 1) / 2 * TILE < center.y) y0++; else y1--;
    }
    return { x0, y0, x1, y1, left, top };
}
