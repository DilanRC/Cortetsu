.pragma library

// Shared contract of the opt-in integration helpers (today cortetsu-arch-news):
// stdout is JSON {<key>: [...], error: "", ...}. Returns the list and error,
// or null when the answer is malformed; the caller shows its own message.
function parse(text, key) {
    try {
        const data = JSON.parse(text);
        if (!Array.isArray(data?.[key]) || typeof data.error !== "string")
            return null;
        return data;
    } catch (failure) {
        return null;
    }
}
