.pragma library

// Layout audit for the open surfaces (QML Next, phase 2): finds the detail
// faults a screenshot diff misses because they look "almost right" — text
// wider than its box, content spilling past a painted container and content
// that sits off-centre in a pill or chip. CortetsuSurface registers the window
// it lives in; `qs ipc call cortetsu-shell layoutAudit` walks every registered
// window that is still visible. Import this file by this one path only: a
// second URL would make a second, empty registry.

const windows = [];
// Qt's enum values: Text.ElideNone is 3, not 0.
const ELIDE_NONE = 3;
const WRAP_NONE = 0;
const IMAGE_READY = 1;

// Tolerances, in logical pixels.
const LIMITS = Object.freeze({
    overflow: 1.5,      // text or image past its box: sub-pixel rounding is not a finding
    offCentre: 2,       // a 2 px shift is what the eye starts to catch in a 28 px pill
    pillMin: 16,        // below this a rounded rectangle is a track or a dot, not a pill
    pillMax: 48,        // above this it is a card with rounded corners
    hugSlack: 64,       // a pill this much wider than its content is a field, not a badge
    inkDepth: 4         // levels searched for the text and images a box holds
});
const ALIGN_RIGHT = 0x0002;
const ALIGN_HCENTER = 0x0004;
const ALIGN_BOTTOM = 0x0040;
const ALIGN_VCENTER = 0x0080;

function track(window) {
    if (!alive(window) || windows.indexOf(window) >= 0)
        return;
    // Windows come and go with their surfaces: drop the dead ones here so
    // the list stays as long as the live windows, audited or not.
    for (let i = windows.length - 1; i >= 0; --i) {
        if (!alive(windows[i]))
            windows.splice(i, 1);
    }
    windows.push(window);
}

function alive(item) {
    try {
        return !!item && (typeof item.width === "number" || typeof item.visible === "boolean");
    } catch (error) {
        return false;
    }
}

function shown(item) {
    return item.visible && item.opacity > 0.01 && item.width > 0 && item.height > 0;
}

function typeName(item) {
    return String(item).replace(/[_(].*$/, "");
}

function label(item) {
    const name = item.objectName ? `#${item.objectName}` : "";
    const text = typeof item.text === "string" && item.text.length > 0
        ? ` "${item.text.slice(0, 32)}"` : "";
    return `${typeName(item)}${name}${text}`;
}

// A painted container: a rectangle that shows a fill or an edge. Plain Items
// lay things out but draw nothing, so spilling past them is invisible.
function painted(item) {
    if (item.color === undefined || item.radius === undefined || item.border === undefined)
        return false;
    return item.color.a > 0.02 || (item.border.width > 0 && item.border.color.a > 0.02);
}

function isText(item) {
    return item.contentWidth !== undefined && typeof item.text === "string" && item.text.length > 0
        && item.elide !== undefined;
}

// Inside a Flickable content is meant to scroll; the audit only judges what
// sits in a fixed box.
function scrolled(item, stop) {
    for (let node = item.parent; node && node !== stop; node = node.parent) {
        if (node.contentY !== undefined && node.flickableDirection !== undefined)
            return true;
    }
    return false;
}

// `item`'s box (or the part of it given in its own coordinates) in
// `ancestor`'s coordinates; a scaled item maps to its drawn size.
function rectIn(item, ancestor, x, y, w, h) {
    const r = item.mapToItem(ancestor, x ?? 0, y ?? 0, w ?? item.width, h ?? item.height);
    return { x: r.x, y: r.y, w: r.width, h: r.height };
}

// Union of the shown descendants that draw something (text, icons, images).
function inkBox(item, box, depth, texts) {
    let union = null;
    for (const child of item.children) {
        if (!shown(child))
            continue;
        let part = null;
        if (isText(child)) {
            const contentH = Math.min(child.height, child.contentHeight);
            const top = child.verticalAlignment === ALIGN_VCENTER ? (child.height - contentH) / 2
                : child.verticalAlignment === ALIGN_BOTTOM ? child.height - contentH : 0;
            const contentW = Math.min(child.width, child.contentWidth);
            const left = child.horizontalAlignment === ALIGN_HCENTER ? (child.width - contentW) / 2
                : child.horizontalAlignment === ALIGN_RIGHT ? child.width - contentW : 0;
            part = rectIn(child, box, left, top, contentW, contentH);
            if (texts)
                texts.push(part);
        } else if (isLoadedImage(child)) {
            part = rectIn(child, box);
        } else if (child.children.length === 0 && painted(child)) {
            part = clipped(rectIn(child, box), box);
        } else if (depth < LIMITS.inkDepth) {
            part = inkBox(child, box, depth + 1, texts);
        }
        if (!part)
            continue;
        union = union === null ? part : {
            x: Math.min(union.x, part.x),
            y: Math.min(union.y, part.y),
            w: Math.max(union.x + union.w, part.x + part.w) - Math.min(union.x, part.x),
            h: Math.max(union.y + union.h, part.y + part.h) - Math.min(union.y, part.y)
        };
    }
    return union;
}

// A painted leaf counts only inside the box: Washi's shadow falls below its
// pill and is not content sitting low.
function clipped(r, box) {
    const x = Math.max(0, r.x), y = Math.max(0, r.y);
    const w = Math.min(box.width, r.x + r.w) - x, h = Math.min(box.height, r.y + r.h) - y;
    return w > 0 && h > 0 ? { x, y, w, h } : null;
}

// Image.Ready is 1; an image still loading (or with no source) draws nothing.
function isLoadedImage(item) {
    return item.sourceSize !== undefined && item.status === IMAGE_READY;
}

// A painted, fully rounded box wider than tall: a badge, chip or pill button.
function isPill(item) {
    return painted(item) && item.height >= LIMITS.pillMin && item.height <= LIMITS.pillMax
        && item.radius >= item.height / 2 - 1 && item.width > item.height;
}

function hasImage(item, depth) {
    for (const child of item.children) {
        if (shown(child) && (isLoadedImage(child) || (depth < LIMITS.inkDepth && hasImage(child, depth + 1))))
            return true;
    }
    return false;
}

function walk(item, root, findings, box, stats) {
    if (!shown(item))
        return;
    stats.items += 1;
    if (isText(item))
        stats.texts += 1;
    const r = rectIn(item, root);
    if (isText(item) && item.elide === ELIDE_NONE && item.wrapMode === WRAP_NONE && item.contentWidth > item.width + LIMITS.overflow
        && !scrolled(item, root))
        findings.push({ rule: "text-wider-than-box", item: label(item), at: r,
            detail: `${Math.round(item.contentWidth)} > ${Math.round(item.width)}` });
    if (box && box !== item && !scrolled(item, box) && (isText(item) || isLoadedImage(item))) {
        const b = rectIn(item, box);
        const over = Math.max(-b.x, -b.y, b.x + b.w - box.width, b.y + b.h - box.height);
        if (over > LIMITS.overflow)
            findings.push({ rule: "spills-out-of-container", item: label(item), at: r,
                detail: `${Math.round(over)} px past ${label(box)}` });
    }
    // A pill or chip (round ends, control-sized) must hold its content centred.
    // Tracks and bars (a fill inside a thin rounded rail) are not pills.
    if (isPill(item)) {
        stats.pills += 1;
        const texts = [];
        const ink = inkBox(item, item, 0, texts);
        if (ink && (texts.length > 0 || hasImage(item, 0))) {
            // Only a pill that hugs its content (a badge, a chip) is judged
            // across: a search field keeps its text at the left on purpose.
            const hugs = item.width - ink.w <= LIMITS.hugSlack;
            const dx = hugs ? Math.abs(ink.x + ink.w / 2 - item.width / 2) : 0;
            // Text side by side is judged item by item: a label riding high
            // next to a full-height icon keeps the union centred and still
            // looks wrong. Stacked lines (title over detail) are one block.
            const stacked = texts.some(a => texts.some(b => a !== b && (a.y + a.h <= b.y + 0.5 || b.y + b.h <= a.y + 0.5)));
            const lines = stacked ? [] : texts;
            const dy = Math.max(Math.abs(ink.y + ink.h / 2 - item.height / 2),
                ...lines.map(line => Math.abs(line.y + line.h / 2 - item.height / 2)));
            if (dx > LIMITS.offCentre || dy > LIMITS.offCentre)
                findings.push({ rule: "off-centre-in-pill", item: label(item), at: r,
                    detail: `content off by ${dx.toFixed(1)}, ${dy.toFixed(1)} px` });
        }
    }
    // A horizontal strip that scrolls must not rest with an item cut in half
    // at its edge: it reads as a layout fault, not as "there is more".
    if (item.contentX !== undefined && item.contentItem && item.contentWidth > item.width + 1
        && item.contentHeight <= item.height + 1) {
        for (const strip of item.contentItem.children) {
            // A Row (or another positioner) holds the cells; a ListView's
            // content item holds its delegates directly.
            const cells = strip.spacing !== undefined && strip.contentItem === undefined ? strip.children : [strip];
            for (const cell of cells) {
                if (!shown(cell))
                    continue;
                const c = rectIn(cell, item);
                const cutLeft = c.x < -1 && c.x + c.w > 1;
                const cutRight = c.x < item.width - 1 && c.x + c.w > item.width + 1;
                if (cutLeft || cutRight)
                    findings.push({ rule: "cut-at-strip-edge", item: label(cell), at: rectIn(cell, root),
                        detail: `${Math.round(cutRight ? c.x + c.w - item.width : -c.x)} px hidden at the ${cutRight ? "right" : "left"} of ${Math.round(item.width)} px` });
            }
        }
    }
    const nextBox = painted(item) ? item : box;
    for (const child of item.children)
        walk(child, root, findings, nextBox, stats);
}

// One tree, for tests and fixtures.
function auditItem(root) {
    const findings = [];
    walk(root, root, findings, null, { items: 0, texts: 0, pills: 0 });
    return findings;
}

function audit() {
    const findings = [];
    const stats = { items: 0, texts: 0, pills: 0 };
    let scanned = 0;
    for (let i = windows.length - 1; i >= 0; --i) {
        const window = windows[i];
        const root = alive(window) ? window.contentItem : null;
        if (!root || !alive(root)) {
            windows.splice(i, 1);
            continue;
        }
        if (!window.visible || !shown(root))
            continue;
        scanned += 1;
        walk(root, root, findings, null, stats);
    }
    return { windows: scanned, items: stats.items, texts: stats.texts, pills: stats.pills, findings };
}
