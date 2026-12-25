.pragma library

// The shapes a spectrum can take. Pure functions: a level is 0 (silence) to 1.

var forms = ["bars", "mirror", "dots", "wave", "ring", "horizon"];

function valid(form) {
    return forms.indexOf(form) >= 0;
}

// `count` levels out of however many cava gives, each the loudest of its share
// so a beat is not averaged away.
function resample(values, count) {
    var out = [];
    var size = values.length;
    for (var i = 0; i < count; i++) {
        if (size === 0) {
            out.push(0);
            continue;
        }
        var from = Math.floor(i * size / count);
        var to = Math.max(from + 1, Math.floor((i + 1) * size / count));
        var top = 0;
        for (var j = from; j < to; j++)
            top = Math.max(top, values[j] || 0);
        out.push(top);
    }
    return out;
}

// Which sample the bar at `index` shows. "mirror" and "ring" are symmetrical:
// bass in the middle of one and at the foot of the other, treble at the ends.
function sampleFor(form, index, count) {
    if (form === "mirror") {
        var middle = (count - 1) / 2;
        return Math.min(count - 1, Math.round(Math.abs(index - middle) * 2));
    }
    if (form === "ring")
        return index * 2 < count ? index * 2 : Math.max(0, (count - 1 - index) * 2);
    return index;
}

// The outline of "wave", closed along the foot, as points [x, y]: each level
// is softened by its neighbours, and the way from one to the next is an eased
// curve in `steps` parts, so it never leaves the box.
function wave(values, width, height, steps) {
    var parts = steps || 6;
    var last = values.length - 1;
    var soft = [];
    for (var i = 0; i <= last; i++)
        soft.push(((values[Math.max(0, i - 1)] || 0) + 2 * (values[i] || 0) + (values[Math.min(last, i + 1)] || 0)) / 4);
    var points = [[0, height]];
    for (var k = 0; k < last; k++) {
        for (var s = 0; s < parts; s++) {
            var ease = (1 - Math.cos(Math.PI * s / parts)) / 2;
            points.push([(k + s / parts) * width / last, height * (1 - soft[k] - (soft[k + 1] - soft[k]) * ease)]);
        }
    }
    points.push([width, height * (1 - (soft[last] || 0))]);
    points.push([width, height]);
    return points;
}
