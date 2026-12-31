.pragma library

// Which images the rotation may use, and who chose the one on screen. Pure
// functions; CortetsuWallpapers owns the two files.
//
// Lists:  { schema, labels: { label: [path] }, excluded: [path] }
// Choice: { path, by, sky, at }  by: "person" | "rotation" | "weather"
//
// A list is "" (the whole folder), "folder:<name>" or "label:<name>".

const SCHEMA = 1;
const MAX_LABELS = 32;
const MAX_PATHS = 5000;

function paths(raw) {
    const seen = Object.create(null);
    return (Array.isArray(raw) ? raw : []).filter(path => {
        if (typeof path !== "string" || path[0] !== "/" || path.length > 4096 || seen[path])
            return false;
        seen[path] = true;
        return true;
    }).slice(0, MAX_PATHS);
}

function cleanLabel(value) {
    return typeof value === "string" ? value.replace(/[\u0000-\u001f\u007f,]/g, " ").trim().slice(0, 40) : "";
}

// { lists, state }: a file that cannot be read, or is newer, is not written over.
function parse(text) {
    const empty = { schema: SCHEMA, labels: {}, excluded: [] };
    if (!String(text ?? "").trim())
        return { lists: empty, state: "ok" };
    let data = null;
    try { data = JSON.parse(text); } catch (error) { return { lists: empty, state: "broken" }; }
    if (!data || typeof data !== "object" || data.schema !== SCHEMA)
        return { lists: empty, state: data && data.schema > SCHEMA ? "future" : "broken" };
    const labels = {};
    for (const name of Object.keys(data.labels && typeof data.labels === "object" ? data.labels : {}).slice(0, MAX_LABELS)) {
        const inside = paths(data.labels[name]);
        if (cleanLabel(name) === name && name && inside.length > 0)
            labels[name] = inside;
    }
    return { lists: { schema: SCHEMA, labels, excluded: paths(data.excluded) }, state: "ok" };
}

function labelsOf(lists, path) {
    return Object.keys(lists.labels).filter(name => lists.labels[name].includes(path)).sort();
}

// `names` replaces the labels of one image. A label nobody has disappears.
function withLabels(lists, path, names) {
    const wanted = names.map(cleanLabel).filter((name, index, all) => name && all.indexOf(name) === index);
    const labels = {};
    for (const name of Object.keys(lists.labels).concat(wanted)) {
        if (labels[name])
            continue;
        const others = (lists.labels[name] || []).filter(item => item !== path);
        const inside = wanted.includes(name) ? others.concat([path]) : others;
        if (inside.length > 0 && Object.keys(labels).length < MAX_LABELS)
            labels[name] = inside;
    }
    return { schema: SCHEMA, labels, excluded: lists.excluded };
}

function withExcluded(lists, path, on) {
    const others = lists.excluded.filter(item => item !== path);
    return { schema: SCHEMA, labels: lists.labels, excluded: on ? others.concat([path]) : others };
}

// The images of a list without the excluded ones.
function select(all, wallsdir, lists, id) {
    const keep = Object.create(null);
    const list = String(id ?? "");
    if (list.startsWith("label:"))
        for (const path of lists.labels[list.slice(6)] || [])
            keep[path] = true;
    const inside = list.startsWith("folder:") ? String(wallsdir).replace(/\/+$/, "") + "/" + list.slice(7) + "/" : "";
    const out = Object.create(null);
    for (const path of lists.excluded)
        out[path] = true;
    return all.filter(path => !out[path] && (!list || (inside ? path.startsWith(inside) : keep[path] === true)));
}

// What Settings offers: the whole folder, its first-level folders and the labels.
function options(all, wallsdir, lists) {
    const root = String(wallsdir).replace(/\/+$/, "") + "/";
    const folders = Object.create(null);
    for (const path of all) {
        const rest = path.startsWith(root) ? path.slice(root.length) : "";
        const slash = rest.indexOf("/");
        if (slash > 0 && rest.slice(0, slash) !== "clima")
            folders[rest.slice(0, slash)] = true;
    }
    return [""].concat(Object.keys(folders).sort().map(name => "folder:" + name), Object.keys(lists.labels).sort().map(name => "label:" + name));
}

function parseChoice(text) {
    let data = null;
    try { data = JSON.parse(text); } catch (error) { data = null; }
    if (!data || typeof data.path !== "string" || !["person", "rotation", "weather"].includes(data.by))
        return { path: "", by: "", sky: "", at: 0 };
    return { path: data.path, by: data.by, sky: typeof data.sky === "string" ? data.sky.slice(0, 40) : "", at: Number.isFinite(data.at) ? data.at : 0 };
}
