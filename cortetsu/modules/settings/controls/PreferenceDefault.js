.pragma library

// Equality for preference values: numbers compare after the rounding a
// slider applies, arrays and objects by content.
function same(a, b) {
    if (typeof a === "number" && typeof b === "number")
        return Math.abs(a - b) < 1e-6;
    if (a !== null && b !== null && typeof a === "object" && typeof b === "object")
        return JSON.stringify(a) === JSON.stringify(b);
    return a === b;
}

function describe(value) {
    if (value === undefined || value === null)
        return "";
    if (typeof value === "boolean")
        return value ? qsTr("activado") : qsTr("desactivado");
    if (typeof value === "number")
        return String(Math.round(value * 100) / 100).replace(".", ",");
    if (typeof value === "string")
        return value;
    return "";
}
