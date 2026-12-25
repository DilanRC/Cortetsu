// The palette copied from Wallpaper Engine still has to be read: every pair of
// text and ground that the We*.qml components use, at 4.5:1.
const fs = require("fs");
const path = require("path");
const assert = require("assert");

const file = path.join(__dirname, "../modules/wallpaper/WeTheme.js");
const We = {};
for (const [, name, value] of fs.readFileSync(file, "utf8").matchAll(/^var (\w+) = "(#[0-9a-f]{6})";/gm)) We[name] = value;

function light(hex) {
    const [r, g, b] = [1, 3, 5].map(at => parseInt(hex.slice(at, at + 2), 16) / 255).map(c => c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
function ratio(a, b) {
    const [low, high] = [light(a), light(b)].sort((x, y) => x - y);
    return (high + 0.05) / (low + 0.05);
}
const grounds = ["bgTop", "bg", "panel"];
const pairs = [
    ...["accent", "accentHover", "dangerFill", "dangerFillHover", "pageActive"].map(ground => ["onFill", ground]),
    ...["accentSoft", "control", "controlHover", "popupBg", ...grounds].map(ground => ["text", ground]),
    ...["author", "danger", "filtered", "textSecondary"].flatMap(ink => grounds.map(ground => [ink, ground])),
    ["author", "control"], ["hint", "search"],
];
const low = pairs.map(([ink, ground]) => {
    assert(We[ink] && We[ground], `WeTheme.js has no ${ink} or ${ground}`);
    return [ink, ground, ratio(We[ink], We[ground]).toFixed(2)];
}).filter(([, , value]) => value < 4.5);
assert.deepStrictEqual(low, [], "text under 4.5:1");
console.log(`PASS: ${pairs.length} pairs of the Workshop palette read at 4.5:1`);
