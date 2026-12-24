.pragma library
.import "../calendar/CalendarModel.js" as Model

// Where each event goes in a day column. Pure; dates come in, minutes go out.

function mondayOf(day) {
    return Model.addDays(Model.dayStart(day), -((day.getDay() + 6) % 7));
}
function iso(day) {
    const two = value => String(value).padStart(2, "0");
    return `${day.getFullYear()}-${two(day.getMonth() + 1)}-${two(day.getDate())}`;
}
function parse(text, fallback) {
    return /^\d{4}-\d{2}-\d{2}$/.test(text ?? "") ? Model.parseDate(text) : fallback;
}
// The 42 days a month sheet shows: one reading serves month, week and day.
function sheetStart(day) { return mondayOf(new Date(day.getFullYear(), day.getMonth(), 1)); }

function days(mode, day) {
    if (mode === "day") return [Model.dayStart(day)];
    const first = mondayOf(day);
    return [0, 1, 2, 3, 4, 5, 6].map(offset => Model.addDays(first, offset));
}

function allDay(events, day) { return Model.eventsOn(events, day).filter(event => event.allDay); }

// Events with an hour: minutes from midnight, cut at the day's edges, and those
// that overlap side by side. A short event still gets room for its title.
function timed(events, day) {
    // By the clock and not by elapsed time: the day the hour changes has 23 or 25.
    const start = Model.dayStart(day);
    const next = Model.addDays(start, 1);
    const minute = at => at < start ? 0 : at >= next ? 1440 : at.getHours() * 60 + at.getMinutes();
    const boxes = Model.eventsOn(events, day).filter(event => !event.allDay).map(event => {
        const from = minute(Model.eventStart(event));
        const to = minute(new Date(event.end));
        return { event, from, to: Math.max(to, from + 25), column: 0, columns: 1 };
    }).sort((a, b) => a.from - b.from || b.to - a.to);
    let group = [];
    let end = -1;
    const close = () => { const columns = Math.max(1, ...group.map(box => box.column + 1)); for (const box of group) box.columns = columns; };
    for (const box of boxes) {
        if (box.from >= end) { close(); group = []; end = -1; }
        const taken = group.filter(other => other.to > box.from).map(other => other.column);
        while (taken.includes(box.column)) box.column++;
        group.push(box);
        end = Math.max(end, box.to);
    }
    close();
    return boxes;
}

// Days from `day` on that have something, each with its events, for the agenda.
function agenda(events, day, count) {
    const out = [];
    for (let offset = 0; offset < count; offset++) {
        const one = Model.addDays(Model.dayStart(day), offset);
        const found = Model.eventsOn(events, one);
        if (found.length > 0) out.push({ day: one, events: found });
    }
    return out;
}
