.pragma library

// What can be drawn over a capture. Pure: shapes are plain objects in image
// pixels and draw() paints one on a 2D context, so the editor, the saved file
// and the tests see the same thing.

// The colours belong to the drawing, not to the theme: they must be seen over
// any capture and mean the same in the file somebody else opens.
var COLOURS = ["#e5383b", "#f7b801", "#2a9d5c", "#2f7fe0", "#ffffff", "#101418"];
// Stroke in hundredths of the unit.
var WIDTHS = [60, 100, 180];

// `drag`: from here to there; `path`: follows the pointer; `click`: one point.
var TOOLS = {
    arrow: { icon: "north_east", gesture: "drag" },
    line: { icon: "horizontal_rule", gesture: "drag" },
    rect: { icon: "rectangle", gesture: "drag" },
    ellipse: { icon: "circle", gesture: "drag" },
    pen: { icon: "draw", gesture: "path" },
    marker: { icon: "ink_highlighter", gesture: "path" },
    text: { icon: "title", gesture: "click" },
    number: { icon: "counter_1", gesture: "click" },
    pixelate: { icon: "blur_on", gesture: "drag" },
    cover: { icon: "visibility_off", gesture: "drag" }
};
var ORDER = ["arrow", "line", "rect", "ellipse", "pen", "marker", "text", "number", "pixelate", "cover"];

// A stroke that looks the same on a small area and on a whole 4K screen.
function unit(imageWidth, imageHeight) {
    return Math.max(2.5, Math.min(12, Math.sqrt(imageWidth * imageHeight) / 280));
}

function begin(tool, x, y, colour, stroke) {
    var shape = { tool: tool, colour: colour, stroke: stroke, x: x, y: y, x2: x, y2: y };
    if (TOOLS[tool].gesture === "path")
        shape.points = [[x, y]];
    return shape;
}

// A new object each time: QML sees the change. `straight` (Shift) keeps lines
// at 45 degrees and boxes square.
function extend(shape, x, y, straight) {
    var next = Object.assign({}, shape);
    if (shape.points) {
        var last = shape.points[shape.points.length - 1];
        // Every pixel of a slow stroke adds nothing to see.
        if (Math.abs(last[0] - x) + Math.abs(last[1] - y) < 2)
            return shape;
        next.points = shape.points.concat([[x, y]]);
    } else if (straight) {
        var dx = x - shape.x, dy = y - shape.y;
        if (shape.tool === "arrow" || shape.tool === "line") {
            var length = Math.sqrt(dx * dx + dy * dy);
            var angle = Math.round(Math.atan2(dy, dx) / (Math.PI / 4)) * Math.PI / 4;
            x = shape.x + length * Math.cos(angle);
            y = shape.y + length * Math.sin(angle);
        } else {
            var side = Math.max(Math.abs(dx), Math.abs(dy));
            x = shape.x + (dx < 0 ? -side : side);
            y = shape.y + (dy < 0 ? -side : side);
        }
    }
    next.x2 = x;
    next.y2 = y;
    return next;
}

// A click with a drag tool draws nothing.
function worth(shape) {
    if (!shape)
        return false;
    if (shape.tool === "text")
        return shape.text.trim().length > 0;
    if (shape.tool === "number")
        return true;
    if (shape.points)
        return shape.points.length > 1;
    return Math.abs(shape.x2 - shape.x) + Math.abs(shape.y2 - shape.y) > 4;
}

function nextNumber(shapes) {
    return shapes.filter(function(shape) { return shape.tool === "number"; }).length + 1;
}

// What must not be read: these go under the drawing, on whole pixels.
function hides(shape) {
    return shape.tool === "pixelate" || shape.tool === "cover";
}

function box(shape) {
    if (hides(shape)) {
        // Outwards: half a pixel of cover lets the one below be worked out.
        var left = Math.floor(Math.min(shape.x, shape.x2)), top = Math.floor(Math.min(shape.y, shape.y2));
        return {
            x: left, y: top,
            width: Math.ceil(Math.max(shape.x, shape.x2)) - left, height: Math.ceil(Math.max(shape.y, shape.y2)) - top
        };
    }
    return {
        x: Math.min(shape.x, shape.x2), y: Math.min(shape.y, shape.y2),
        width: Math.abs(shape.x2 - shape.x), height: Math.abs(shape.y2 - shape.y)
    };
}

// The side of a pixelated block. Never fewer than eight pixels, and at most
// eight blocks across the short side: small blocks over text can be undone.
function block(shape) {
    var area = box(shape);
    return Math.max(8, Math.ceil(Math.min(area.width, area.height) / 8));
}

// Blocks across and down, never smaller than block() says.
function blocks(shape) {
    var area = box(shape), side = block(shape);
    return { across: Math.max(1, Math.floor(area.width / side)), down: Math.max(1, Math.floor(area.height / side)) };
}

function contrast(colour) {
    var channel = function(at) { return parseInt(colour.substr(at, 2), 16) / 255; };
    return 0.299 * channel(1) + 0.587 * channel(3) + 0.114 * channel(5) > 0.6 ? "#101418" : "#ffffff";
}

function textSize(shape) {
    return Math.round(shape.stroke * 8);
}

function draw(ctx, shape, family) {
    var s = shape.stroke;
    ctx.save();
    ctx.strokeStyle = shape.colour;
    ctx.fillStyle = shape.colour;
    ctx.lineWidth = s;
    ctx.lineCap = "round";
    ctx.lineJoin = "round";
    var area = box(shape);
    ctx.beginPath();
    switch (shape.tool) {
    case "line":
        ctx.moveTo(shape.x, shape.y);
        ctx.lineTo(shape.x2, shape.y2);
        ctx.stroke();
        break;
    case "arrow":
        var angle = Math.atan2(shape.y2 - shape.y, shape.x2 - shape.x);
        var length = Math.sqrt(area.width * area.width + area.height * area.height);
        var head = Math.min(s * 5, length * 0.6);
        // The shaft ends inside the head: its round cap would blunt the point.
        ctx.moveTo(shape.x, shape.y);
        ctx.lineTo(shape.x2 - Math.cos(angle) * head * 0.7, shape.y2 - Math.sin(angle) * head * 0.7);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(shape.x2, shape.y2);
        ctx.lineTo(shape.x2 - Math.cos(angle - 0.45) * head, shape.y2 - Math.sin(angle - 0.45) * head);
        ctx.lineTo(shape.x2 - Math.cos(angle + 0.45) * head, shape.y2 - Math.sin(angle + 0.45) * head);
        ctx.closePath();
        ctx.fill();
        break;
    case "rect":
        ctx.strokeRect(area.x, area.y, area.width, area.height);
        break;
    case "ellipse":
        ctx.ellipse(area.x, area.y, area.width, area.height);
        ctx.stroke();
        break;
    case "marker":
        ctx.globalAlpha = 0.4;
        ctx.lineWidth = s * 5;
        // falls through
    case "pen":
        ctx.moveTo(shape.points[0][0], shape.points[0][1]);
        // Through the middle of each pair: a hand's stroke without corners.
        for (var i = 1; i < shape.points.length - 1; ++i)
            ctx.quadraticCurveTo(shape.points[i][0], shape.points[i][1],
                (shape.points[i][0] + shape.points[i + 1][0]) / 2, (shape.points[i][1] + shape.points[i + 1][1]) / 2);
        var end = shape.points[shape.points.length - 1];
        ctx.lineTo(end[0], end[1]);
        ctx.stroke();
        break;
    case "text":
        var size = textSize(shape);
        ctx.font = "bold " + size + "px \"" + family + "\"";
        ctx.textBaseline = "top";
        ctx.strokeStyle = contrast(shape.colour);
        ctx.lineWidth = Math.max(2, size / 9);
        ctx.strokeText(shape.text, shape.x, shape.y);
        ctx.fillText(shape.text, shape.x, shape.y);
        break;
    case "number":
        var radius = s * 4;
        ctx.ellipse(shape.x - radius, shape.y - radius, radius * 2, radius * 2);
        ctx.fill();
        ctx.fillStyle = contrast(shape.colour);
        ctx.font = "bold " + Math.round(radius * 1.2) + "px \"" + family + "\"";
        ctx.textAlign = "center";
        ctx.textBaseline = "middle";
        ctx.fillText(String(shape.number), shape.x, shape.y);
        break;
    }
    ctx.restore();
}
