.pragma library

// Which applications a text means, best first. Pure: the index is built once
// for each list of applications and a key only scores it.

function plain(text) {
    return String(text || "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "");
}

function wordsOf(text) {
    return plain(text).split(/[^a-z0-9\u00f1-\u1fff\u2c00-\uffff]+/).filter(function(word) { return word.length > 0; });
}

function index(entries) {
    return entries.map(function(entry) {
        var words = wordsOf(entry.name);
        return {
            entry: entry,
            id: entry.id,
            name: plain(entry.name),
            words: words,
            initials: words.map(function(word) { return word[0]; }).join(""),
            other: wordsOf([entry.genericName, Array.from(entry.keywords || []).join(" "), String(entry.id || "").replace(/\.desktop$/, "")].join(" ")),
            comment: wordsOf(entry.comment)
        };
    });
}

function starts(words, part) {
    return words.some(function(word) { return word.startsWith(part); });
}

// The letters in order with few holes: "frfox" is Firefox, "fx" could be anything.
function loose(name, part) {
    if (part.length < 3)
        return false;
    var at = name.indexOf(part[0]), first = at;
    for (var i = 1; i < part.length && at >= 0; ++i)
        at = name.indexOf(part[i], at + 1);
    return at >= 0 && (first === 0 || name[first - 1] === " ") && at - first + 1 <= part.length * 2;
}

function scoreWord(app, part, fuzzy) {
    if (app.name.startsWith(part)) return 90;
    if (starts(app.words, part)) return 75;
    if (part.length > 1 && app.initials.startsWith(part)) return 65;
    if (app.name.includes(part)) return 50;
    if (starts(app.other, part)) return 40;
    if (fuzzy && loose(app.name, part)) return 25;
    if (part.length > 2 && starts(app.comment, part)) return 15;
    return 0;
}

// Every word has to say something of the application.
function score(app, query, parts, fuzzy) {
    if (app.name === query) return 200;
    if (app.name.startsWith(query)) return 100;
    var total = 0;
    for (var i = 0; i < parts.length; ++i) {
        var one = scoreWord(app, parts[i], fuzzy);
        if (one === 0) return 0;
        total += one;
    }
    return total / parts.length;
}

// `recent`: ids, newest first. What was opened lately wins between two that
// match the same way: less than the 10 there are between two ways of matching.
function search(apps, text, fuzzy, recent) {
    var query = plain(text).trim();
    var parts = query.split(/\s+/).filter(function(part) { return part.length > 0; });
    if (parts.length === 0)
        return apps.map(function(app) { return app.entry; });
    var found = [];
    for (var i = 0; i < apps.length; ++i) {
        var value = score(apps[i], query, parts, fuzzy);
        if (value === 0) continue;
        var at = recent.indexOf(apps[i].id);
        found.push({ app: apps[i], value: value + (at < 0 ? 0 : Math.max(0, 9 - at)), order: i });
    }
    found.sort(function(a, b) { return b.value - a.value || a.app.name.length - b.app.name.length || a.order - b.order; });
    return found.map(function(row) { return row.app.entry; });
}
