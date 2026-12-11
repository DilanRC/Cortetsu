.pragma library

// Pure helpers of the file chooser (FileChooserDialog.qml): paths, filters,
// places and sizes. No QML types, so every function is testable on its own.
// Paths are absolute strings without trailing slash (except "/").

function normalize(path) {
    const parts = [];
    for (const part of String(path).split("/")) {
        if (part === "" || part === ".")
            continue;
        if (part === "..")
            parts.pop();
        else
            parts.push(part);
    }
    return "/" + parts.join("/");
}

function parentOf(path) {
    const p = normalize(path);
    return p === "/" ? "/" : normalize(p.slice(0, p.lastIndexOf("/")));
}

function baseName(path) {
    const p = normalize(path);
    return p === "/" ? "/" : p.slice(p.lastIndexOf("/") + 1);
}

function joinPath(folder, name) {
    return normalize(`${folder}/${name}`);
}

function toUrl(path) {
    const p = normalize(path);
    return p === "/" ? "file:///" : "file://" + p.split("/").map(encodeURIComponent).join("/");
}

// What the user typed in the location field: "~" and "~/x" are the home,
// a relative text is relative to the folder being shown.
function resolveInput(text, home, folder) {
    const t = String(text).trim();
    if (t === "~" || t.startsWith("~/"))
        return normalize(home + t.slice(1));
    return t.startsWith("/") ? normalize(t) : normalize(`${folder}/${t}`);
}

// A name the portal can save: one component, not "." or "..", at most 255 bytes.
function validName(name) {
    const n = String(name);
    return n.length > 0 && n !== "." && n !== ".." && !n.includes("/") && !n.includes("\0")
        && unescape(encodeURIComponent(n)).length <= 255;
}

// Where the name selection ends, so typing replaces the stem and keeps ".txt".
function stemEnd(name) {
    const n = String(name);
    const tar = n.search(/\.tar\.[A-Za-z0-9]+$/);
    if (tar > 0)
        return tar;
    const dot = n.lastIndexOf(".");
    return dot > 0 ? dot : n.length;
}

function humanSize(bytes) {
    const b = Number(bytes);
    if (!(b >= 0))
        return "";
    if (b < 1024)
        return `${b} B`;
    const units = ["KiB", "MiB", "GiB", "TiB"];
    let value = b / 1024;
    let unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
        value /= 1024;
        unit++;
    }
    return `${value.toFixed(value >= 10 ? 0 : 1)} ${units[unit]}`;
}

const IMAGE = /\.(png|jpe?g|webp|gif|bmp|svg|avif|tiff?)$/i;
function isImage(name) {
    return IMAGE.test(String(name));
}

// --- filters ---------------------------------------------------------------

// Index of the "]" closing the class opened at text[open], or -1 (then "[" is a
// literal). A "]" right after "[" or "[!" belongs to the class, as in fnmatch.
function classEnd(text, open) {
    let from = open + 1;
    if (text[from] === "!" || text[from] === "^")
        from++;
    return text.indexOf("]", from + 1);
}

function globToRegExp(glob) {
    // Portals send fnmatch globs: "*", "?" and "[...]" classes ("*.[zZ][iI][pP]"). An unclosed "[" is a literal, as in fnmatch.
    const text = String(glob);
    let out = "";
    for (let i = 0; i < text.length; i++) {
        const c = text[i];
        if (c === "*") {
            out += ".*";
        } else if (c === "?") {
            out += ".";
        } else if (c === "[" && classEnd(text, i) > 0) {
            const close = classEnd(text, i);
            const negate = text[i + 1] === "!" || text[i + 1] === "^";
            const body = text.slice(negate ? i + 2 : i + 1, close);
            out += `[${negate ? "^" : ""}${body.replace(/[\\\]^]/g, "\\$&")}]`;
            i = close;
        } else {
            out += c.replace(/[\\^$.*+?()[\]{}|]/g, "\\$&");
        }
    }
    try {
        return new RegExp(`^${out}$`, "i");
    } catch (e) {
        return /(?!)/; // a class JS rejects ("[z-a]") matches nothing, as in fnmatch
    }
}

// shared-mime-info's globs2: "weight:type:glob[:flags]" -> { type: [glob] }.
function parseMimeGlobs(text) {
    const map = {};
    for (const line of String(text).split("\n")) {
        if (line.startsWith("#") || line.length === 0)
            continue;
        const parts = line.split(":");
        if (parts.length < 3 || parts[3] === "cs")
            continue;
        (map[parts[1]] = map[parts[1]] || []).push(parts[2]);
    }
    return map;
}

// The globs of a request filter, with each mime pattern replaced by the
// extensions the mime database knows ("image/*" is every image/ type). A mime
// type the database does not list matches nothing; magic bytes are not read.
function filterGlobs(filter, mimeMap) {
    const out = [];
    for (const pattern of filter?.patterns ?? []) {
        if (pattern.kind === "glob") {
            out.push(pattern.value);
            continue;
        }
        const wanted = pattern.value;
        for (const type of Object.keys(mimeMap ?? {})) {
            if (type === wanted || (wanted.endsWith("/*") && type.startsWith(wanted.slice(0, -1))))
                out.push(...mimeMap[type]);
        }
    }
    return out;
}

function matchesGlobs(name, globs) {
    return globs.some(g => globToRegExp(g).test(name));
}

// --- places ----------------------------------------------------------------

const USER_DIRS = [
    ["XDG_DESKTOP_DIR", "Escritorio", "desktop_windows"],
    ["XDG_DOCUMENTS_DIR", "Documentos", "description"],
    ["XDG_DOWNLOAD_DIR", "Descargas", "download"],
    ["XDG_PICTURES_DIR", "Imágenes", "image"],
    ["XDG_MUSIC_DIR", "Música", "music_note"],
    ["XDG_VIDEOS_DIR", "Vídeos", "movie"]
];

// user-dirs.dirs -> places; a missing or unreadable file falls back to the
// English folder names under the home, kept only if the shell lists them.
function userPlaces(text, home) {
    const found = {};
    for (const line of String(text).split("\n")) {
        const m = line.match(/^\s*(XDG_[A-Z]+_DIR)="([^"]*)"/);
        if (m)
            found[m[1]] = m[2].replace(/^\$HOME/, home);
    }
    const places = [{ label: "Inicio", icon: "home", path: normalize(home) }];
    for (const [key, label, icon] of USER_DIRS) {
        const path = found[key];
        if (path && normalize(path) !== normalize(home))
            places.push({ label, icon, path: normalize(path) });
    }
    return places;
}

function unescapeMount(text) {
    return text.replace(/\\([0-7]{3})/g, (_, o) => String.fromCharCode(parseInt(o, 8)));
}

// /proc/self/mounts -> removable media and /mnt entries.
function mountPlaces(text) {
    const out = [];
    for (const line of String(text).split("\n")) {
        const fields = line.split(" ");
        if (fields.length < 3)
            continue;
        const path = normalize(unescapeMount(fields[1]));
        if (/^\/(run\/media\/[^/]+|media|mnt)\/[^/]+$/.test(path) && !out.some(p => p.path === path))
            out.push({ label: baseName(path), icon: "hard_drive", path });
    }
    return out;
}

function decodeHref(href) {
    try {
        return normalize(decodeURIComponent(href.replace(/^file:\/\//, "")));
    } catch (e) {
        return "";
    }
}

// recently-used.xbel -> the newest `limit` files, newest first.
function parseRecent(xml, limit) {
    const items = [];
    const re = /<bookmark\s+([^>]*)>/g;
    let m;
    while ((m = re.exec(String(xml))) !== null) {
        const href = m[1].match(/href="([^"]*)"/);
        const modified = m[1].match(/modified="([^"]*)"/);
        if (!href || !href[1].startsWith("file://"))
            continue;
        const path = decodeHref(href[1].replace(/&amp;/g, "&").replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&lt;/g, "<").replace(/&gt;/g, ">"));
        if (path.length > 1)
            items.push({ path, modified: modified ? modified[1] : "" });
    }
    items.sort((a, b) => (a.modified < b.modified ? 1 : a.modified > b.modified ? -1 : 0));
    const seen = {};
    return items.filter(i => !seen[i.path] && (seen[i.path] = true)).slice(0, limit);
}

// --- keyboard --------------------------------------------------------------

// Index of the next name starting with `prefix`, searching after `from`.
function typeAhead(names, prefix, from) {
    const p = String(prefix).toLowerCase();
    for (let step = 0; step < names.length; step++) {
        const i = (from + step) % names.length;
        if (names[i].toLowerCase().startsWith(p))
            return i;
    }
    return -1;
}
