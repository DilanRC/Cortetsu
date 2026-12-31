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

// known: every key this version writes.
function missing(data, known) { return known.filter(function (key) { return !has(data, key); }); }

function preferences(data, kept, known) {
    var absent = missing(data, known).filter(function (key) { return has(kept, key); });
    if (!absent.length)
        return data;
    var out = Object.assign({}, data);
    absent.forEach(function (key) { out[key] = kept[key]; });
    absent.forEach(function (key) {
        if (!WITH[key] || !plain(kept.screens))
            return;
        var screens = Object.assign({}, plain(out.screens) ? out.screens : {});
        Object.keys(kept.screens).forEach(function (name) {
            var before = kept.screens[name], now = screens[name];
            var lost = WITH[key].filter(function (path) { return has(before.overrides, path) && !has(now && now.overrides, path); });
            if (!lost.length)
                return;
            var overrides = Object.assign({}, now && now.overrides);
            lost.forEach(function (path) { overrides[path] = before.overrides[path]; });
            screens[name] = Object.assign({}, now || before, { overrides: overrides });
        });
        out.screens = screens;
    });
    return out;
}

// contexts.json. `leftover`: what a context had changed and the older
// generation let go of without knowing it, to be asked about.
function contexts(data, kept) {
    if (has(data, "scene") || !plain(kept))
        return data;
    var out = Object.assign({}, data);
    out.custom = (Array.isArray(data.custom) ? data.custom : []).map(function (item) {
        var before = (Array.isArray(kept.custom) ? kept.custom : []).find(function (other) { return plain(other) && plain(item) && other.id === item.id; });
        if (!before)
            return item;
        var whole = Object.assign({}, item);
        ["scene", "output"].forEach(function (key) {
            if (!has(item, key) && has(before, key))
                whole[key] = before[key];
        });
        return whole;
    });
    if (!kept.active)
        return out;
    var applied = plain(data.applied) ? data.applied : {}, restore = plain(data.restore) ? data.restore : {};
    var lost = Object.keys(plain(kept.applied) ? kept.applied : {}).filter(function (key) { return !has(applied, key) && has(kept.restore, key); });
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
