.pragma library

// Text-case transforms of the launcher's `>caso texto` mode. Pure: the QML
// side only copies the chosen value.

function lower(ch) { return ch.toLowerCase(); }
function upper(ch) { return ch.toUpperCase(); }
function isDigit(ch) { return ch >= "0" && ch <= "9"; }
function isUpper(ch) { return ch !== lower(ch) && ch === upper(ch); }
function isLower(ch) { return ch !== upper(ch) && ch === lower(ch); }
// A combining mark (decomposed accent) belongs to the letter before it.
function isMark(ch) { return ch >= "̀" && ch <= "ͯ"; }
function isWordChar(ch) { return isDigit(ch) || isMark(ch) || lower(ch) !== upper(ch); }

// Words of a text: any run of letters and digits (accents and ñ included).
// Separators, symbols and underscores split; so does a lower→Upper change
// (fooBar) and the end of an acronym (XMLHttp → XML, Http).
function words(text) {
    var chars = Array.from((text || "").normalize ? text.normalize("NFC") : (text || ""));
    var result = [];
    var current = [];
    function flush() {
        if (current.length)
            result.push(current.join(""));
        current = [];
    }
    for (var i = 0; i < chars.length; i++) {
        var ch = chars[i];
        if (!isWordChar(ch)) {
            flush();
            continue;
        }
        var previous = current.length ? current[current.length - 1] : "";
        var next = i + 1 < chars.length ? chars[i + 1] : "";
        if (previous && isUpper(ch) && (isLower(previous) || isDigit(previous)))
            flush();
        else if (previous && isUpper(ch) && isUpper(previous) && isLower(next))
            flush();
        current.push(ch);
    }
    flush();
    return result;
}

function capitalized(word) {
    var chars = Array.from(word);
    return upper(chars[0]) + lower(chars.slice(1).join(""));
}

// [{ id, label, value }] for the rows worth showing: the empty text, and the
// identifier cases of a text without words, have none.
// Texts over maxText give no rows: eight copies of a huge text would stall the
// list and go past the argument limit of a process.
var maxText = 8192;
function tooLong(text) { return (text || "").trim().length > maxText; }

function variants(text) {
    var source = (text || "").trim();
    if (!source || source.length > maxText)
        return [];
    var list = words(source);
    var low = list.map(lower);
    var rows = [
        { id: "upper", label: "MAYÚSCULAS", value: source.toUpperCase() },
        { id: "lower", label: "minúsculas", value: source.toLowerCase() },
        { id: "title", label: "Título", value: list.map(capitalized).join(" ") },
        { id: "camel", label: "camelCase", value: low.map(function (word, index) { return index ? capitalized(word) : word; }).join("") },
        { id: "pascal", label: "PascalCase", value: list.map(capitalized).join("") },
        { id: "snake", label: "snake_case", value: low.join("_") },
        { id: "kebab", label: "kebab-case", value: low.join("-") },
        { id: "constant", label: "CONSTANT_CASE", value: low.join("_").toUpperCase() }
    ];
    return rows.filter(function (row) { return row.value.length > 0; });
}
