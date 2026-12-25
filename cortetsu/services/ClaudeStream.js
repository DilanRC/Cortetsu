.pragma library

// What `claude -p --output-format stream-json` prints, one JSON per line,
// turned into what the panel shows. Unknown lines are skipped: the program
// adds kinds of them with its versions.
function read(line) {
    var row;
    try { row = JSON.parse(line); } catch (_) { return null; }
    if (!row || typeof row !== "object")
        return null;
    if (row.type === "stream_event" && row.event && row.event.type === "content_block_delta"
            && row.event.delta && row.event.delta.type === "text_delta")
        return { text: String(row.event.delta.text) };
    // Known from the first line: an answer cut short can be followed too.
    if (row.type === "system" && row.subtype === "init")
        return { session: String(row.session_id || "") };
    if (row.type === "result")
        return { done: true, failed: !!row.is_error, answer: String(row.result || (row.errors || []).join("\n") || "") };
    return null;
}

// The answer is drawn as Markdown, and Qt would fetch its pictures and obey its
// HTML: neither happens, in code either, because where code begins is for Qt to
// say and not for this. Copying takes the text as it came.
// Qt also paints the links of Markdown with its own blue, not legible on a dark
// panel, so the ones to the web are written here with the colour of the theme.
function shown(text, colour) {
    return String(text).replace(/!(?=\[)/g, "!\u200b").replace(/<(?=[a-zA-Z\/!?])/g, "<\u200b").split(/(```[\s\S]*?(?:```|$)|`[^`\n]*`)/).map(function(piece, at) {
        if (at % 2 === 1)
            return piece;
        return piece.replace(/\[([^\[\]\n]+)\]\((https?:\/\/[^\s()<>"]+)\)/gi, function(_, words, url) {
                return '<a href="' + url + '"><span style="color:' + colour + '; text-decoration:underline">' + words + "</span></a>";
            });
    }).join("");
}

function reason(answer, errors) {
    var said = String(answer || errors || "").trim();
    if (/login|authenticat|oauth|api key|401/i.test(said))
        return "login";
    if (/no conversation found/i.test(said))
        return "gone";
    if (/limit|quota|429/i.test(said))
        return "limit";
    return said.split("\n")[0].slice(0, 200);
}
