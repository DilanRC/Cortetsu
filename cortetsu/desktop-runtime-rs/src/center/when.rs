//! Local wall time, and how a plan writes a date in Spanish.
use chrono::{
    DateTime, Datelike, Days, LocalResult, NaiveDate, NaiveDateTime, TimeDelta, TimeZone, Timelike,
};

pub const MONTHS: [&str; 12] = [
    "enero",
    "febrero",
    "marzo",
    "abril",
    "mayo",
    "junio",
    "julio",
    "agosto",
    "septiembre",
    "octubre",
    "noviembre",
    "diciembre",
];
const WEEKDAYS: [&str; 7] = [
    "lunes",
    "martes",
    "miércoles",
    "jueves",
    "viernes",
    "sábado",
    "domingo",
];

/// The instant a wall clock shows. A time the clocks skip in spring moves one
/// hour on; one they repeat in autumn is the first of the two.
pub fn local<Z: TimeZone>(zone: &Z, wall: NaiveDateTime) -> Option<DateTime<Z>> {
    // chrono's `Local` may hand the two readings over latest first.
    let first = |wall| match zone.from_local_datetime(&wall) {
        LocalResult::Single(at) => Some(at),
        LocalResult::Ambiguous(a, b) => Some(a.min(b)),
        LocalResult::None => None,
    };
    first(wall).or_else(|| first(wall + TimeDelta::hours(1)))
}
pub fn day_start<Z: TimeZone>(zone: &Z, date: NaiveDate) -> Option<DateTime<Z>> {
    local(zone, date.and_hms_opt(0, 0, 0)?)
}
/// RFC 3339, or "AAAA-MM-DDTHH:MM[:SS]" as local time.
pub fn instant<Z: TimeZone>(zone: &Z, text: &str) -> Option<DateTime<Z>> {
    if let Ok(at) = DateTime::parse_from_rfc3339(text) {
        return Some(at.with_timezone(zone));
    }
    let wall = NaiveDateTime::parse_from_str(text, "%Y-%m-%dT%H:%M:%S")
        .or_else(|_| NaiveDateTime::parse_from_str(text, "%Y-%m-%dT%H:%M"));
    local(zone, wall.ok()?)
}
pub fn date(text: &str) -> Option<NaiveDate> {
    // chrono also takes "2027-1-5"; the APIs do not.
    NaiveDate::parse_from_str(text, "%Y-%m-%d")
        .ok()
        .filter(|_| text.len() == 10)
}

/// "viernes 2 de enero de 2027"
pub fn long_date(date: NaiveDate) -> String {
    format!(
        "{} {} de {} de {}",
        WEEKDAYS[date.weekday().num_days_from_monday() as usize],
        date.day(),
        MONTHS[date.month0() as usize],
        date.year()
    )
}
fn clock(at: NaiveDateTime) -> String {
    format!("{:02}:{:02}", at.hour(), at.minute())
}
/// When an event happens, from Google's `start` and `end` strings (the end of
/// an all-day event is the day after its last one).
pub fn span(start: &str, end: &str) -> String {
    if let (Some(first), Some(after)) = (date(start), date(end)) {
        let last = after.checked_sub_days(Days::new(1)).unwrap_or(after);
        return if last <= first {
            format!("{}, todo el día", long_date(first))
        } else {
            format!(
                "del {} al {}, todo el día",
                long_date(first),
                long_date(last)
            )
        };
    }
    let wall = |text: &str| {
        DateTime::parse_from_rfc3339(text)
            .ok()
            .map(|at| at.naive_local())
    };
    match (wall(start), wall(end)) {
        (Some(from), Some(to)) if from.date() == to.date() => format!(
            "{}, de {} a {}",
            long_date(from.date()),
            clock(from),
            clock(to)
        ),
        (Some(from), Some(to)) => format!(
            "del {} a las {} al {} a las {}",
            long_date(from.date()),
            clock(from),
            long_date(to.date()),
            clock(to)
        ),
        _ => format!("{start} – {end}"),
    }
}
