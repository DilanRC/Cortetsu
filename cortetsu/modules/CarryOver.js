.pragma library
// Coming back from an older generation. It writes only what it knows, so what
// is newer than it is missing from its file, while what it does know may have
// been changed there on purpose. This version always writes every key: one
// that is missing was not understood, and comes from the copy kept before
// (KeptCopy.qml). One that is there is what somebody chose last, and stays.

// What came with a key, inside something an older generation does write.
// `wallpaperByScreen` says nothing else: only that its writer knew the path.
var WITH = { wallpaperList: ["bottomHub.order", "bottomHub.hidden"], wallpaperByScreen: ["wallpaper.list"] };

function has(object, key) { return !!object && typeof object === "object" && Object.prototype.hasOwnProperty.call(object, key); }
function plain(value) { return !!value && typeof value === "object" && !Array.isArray(value); }

// Whether `value` is what this version keeps under that key. `sample` is the
// default; one that is null says nothing of its type.
function fits(value, sample) {
    return sample === null || sample === undefined || typeof value === typeof sample && value !== null && Array.isArray(value) === Array.isArray(sample);
}

// known: what this version writes, with its defaults.
function missing(data, known) { return Object.keys(known).filter(function (key) { return !has(data, key); }); }

// Of those, the ones nobody has chosen since: `was` is what each started as.
function untouched(absent, was, now) {
    return absent.filter(function (key) { return JSON.stringify(now[key]) === JSON.stringify(was[key]); });
}

// What the copy has for what is missing and cannot be used: it is of no kind
// this version writes. The default stands and it is said (KeptCopy.doubt).
function unusable(data, kept, known) {
    return missing(data, known).filter(function (key) { return has(kept, key) && !fits(kept[key], known[key]); });
}

function preferences(data, kept, known) {
    var absent = missing(data, known).filter(function (key) { return has(kept, key) && fits(kept[key], known[key]); });
    if (!absent.length)
        return data;
    var out = Object.assign({}, data);
    absent.forEach(function (key) { out[key] = kept[key]; });
    absent.forEach(function (key) {
        if (!WITH[key] || !plain(kept.screens))
            return;
        // Something else where the screens go is not ours to put right.
        if (has(out, "screens") && !plain(out.screens))
            return;
        var screens = Object.assign({}, out.screens);
        Object.keys(kept.screens).forEach(function (name) {
            var before = kept.screens[name], now = has(screens, name) ? screens[name] : undefined;
            if (name === "__proto__" || !plain(before) || !plain(before.overrides) || now !== undefined && !plain(now))
                return;
            var lost = WITH[key].filter(function (path) { return typeof before.overrides[path] === "string" && !has(now && now.overrides, path); });
            if (!lost.length)
                return;
            // It had something the older one does know and would have kept:
            // the screen is gone because somebody took it away there.
            if (!now && Object.keys(before.overrides).some(function (path) { return !foreign(path); }))
                return;
            var overrides = Object.assign({}, now && now.overrides);
            lost.forEach(function (path) { overrides[path] = before.overrides[path]; });
            screens[name] = Object.assign({}, now || before, { overrides: overrides });
        });
        out.screens = screens;
    });
    return out;

    // One that some of the missing keys came with.
    function foreign(path) { return absent.some(function (key) { return !!WITH[key] && WITH[key].indexOf(path) >= 0; }); }
}

// contexts.json. `leftover`: what a context had changed and the older
// generation let go of without knowing it, to be asked about.
function contexts(data, kept) {
    if (!plain(data) || has(data, "scene") || !plain(kept))
        return data;
    var out = Object.assign({}, data);
    out.custom = (Array.isArray(data.custom) ? data.custom : []).map(function (item) {
        var before = (Array.isArray(kept.custom) ? kept.custom : []).find(function (other) { return plain(other) && plain(item) && other.id === item.id; });
        if (!before)
            return item;
        var whole = Object.assign({}, item);
        ["scene", "output"].forEach(function (key) {
            if (!has(item, key) && typeof before[key] === "string")
                whole[key] = before[key];
        });
        return whole;
    });
    if (!kept.active)
        return out;
    var applied = plain(data.applied) ? data.applied : {}, restore = plain(data.restore) ? data.restore : {};
    var lost = Object.keys(plain(kept.applied) ? kept.applied : {}).filter(function (key) {
        return !has(applied, key) && has(kept.restore, key) && typeof kept.applied[key] === typeof kept.restore[key];
    });
    // The same activation, still on: it is told again what it had changed.
    if (data.active === kept.active && data.wallpaperRevision === kept.wallpaperRevision) {
        out.applied = Object.assign({}, applied);
        out.restore = Object.assign({}, restore);
        lost.forEach(function (key) {
            out.applied[key] = kept.applied[key];
            out.restore[key] = kept.restore[key];
        });
        out.scene = kept.scene;
        out.output = kept.output;
    } else if (lost.length) {
        out.leftover = { id: kept.active, applied: {}, restore: {} };
        lost.forEach(function (key) {
            out.leftover.applied[key] = kept.applied[key];
            out.leftover.restore[key] = kept.restore[key];
        });
    }
    return out;
}
