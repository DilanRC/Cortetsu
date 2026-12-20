.pragma library

// History policy of the launcher calculator: newest first, one entry per
// expression, bounded. Pure; Calc.qml owns the file.
var limit = 20;
var maxLength = 512;

function valid(entry) {
    return !!entry && typeof entry.expression === "string" && typeof entry.result === "string"
        && entry.expression.length > 0 && entry.expression.length <= maxLength
        && entry.result.length > 0 && entry.result.length <= maxLength
        && !failed(entry.result);
}

// qalc reports an error or a warning in the result text (the launcher paints
// it as a failure); that is not a calculation worth keeping.
function failed(result) {
    return result.indexOf("error: ") >= 0 || result.indexOf("warning: ") >= 0;
}

// `list` with the pair on top; a failed or empty pair changes nothing.
function remember(list, expression, result) {
    var clean = { expression: String(expression || "").trim(), result: String(result || "").trim() };
    if (!valid(clean))
        return list;
    // Already on top with the same result: nothing to move or rewrite.
    if (list.length && list[0].expression === clean.expression && list[0].result === clean.result)
        return list;
    return [clean].concat(list.filter(function (item) { return item.expression !== clean.expression; })).slice(0, limit);
}

// What a state file holds (newest first), or [] when it is damaged.
function parse(text) {
    try {
        var parsed = JSON.parse(text);
        if (!Array.isArray(parsed))
            return [];
        return parsed.filter(valid).reverse().reduce(function (list, entry) {
            return remember(list, entry.expression, entry.result);
        }, []);
    } catch (_) {
        return [];
    }
}
