//! `calendar parse`: a date, a time and a kind out of everyday Spanish, on this
//! machine and nowhere else. What it does not understand stays in the title,
//! and it never makes up a date.
//!
//! - A bare hour from 1 to 12 ("a las 3") is read as daytime: 1-7 is the
//!   afternoon, 8-11 the morning, 12 is noon. "de la mañana/tarde/noche",
//!   am/pm, a leading zero ("03:00") or 13-23 say otherwise.
//! - A weekday alone or with "próximo" is the next one after today; "este"
//!   includes today.
//! - A date without year is its next occurrence, today included; d/m order.
use super::when::{MONTHS, local};
use chrono::{DateTime, Datelike, Days, NaiveDate, NaiveTime, TimeDelta, TimeZone};
use regex::{Captures, Regex};
use serde_json::{Value, json};
use std::ops::Range;

const DAYS: &str = "lunes|martes|miercoles|jueves|viernes|sabado|domingo";

/// The words of a phrase, as typed and folded, and which are already read.
struct Words<'a> {
    typed: Vec<&'a str>,
    folded: Vec<String>,
    used: Vec<bool>,
    understood: Vec<(usize, Value)>,
}
fn fold(word: &str) -> String {
    let folded: String = word
        .to_lowercase()
        .chars()
        .map(|c| match c {
            'á' => 'a',
            'é' => 'e',
            'í' => 'i',
            'ó' => 'o',
            'ú' | 'ü' => 'u',
            'ñ' => 'n',
            other => other,
        })
        .collect();
    let trimmed = folded.trim_matches(|c| ",.;!?¡¿()\"«»".contains(c));
    if trimmed.is_empty() {
        folded
    } else {
        trimmed.to_owned()
    }
}
impl<'a> Words<'a> {
    fn new(text: &'a str) -> Self {
        let typed: Vec<&str> = text.split_whitespace().collect();
        Words {
            folded: typed.iter().map(|w| fold(w)).collect(),
            used: vec![false; typed.len()],
            understood: Vec::new(),
            typed,
        }
    }
    /// The first match of `pattern` that covers whole unread words and that
    /// `accept` takes, with the words it covers.
    fn find<T>(
        &self,
        pattern: &str,
        mut accept: impl FnMut(&Captures, Option<&str>, &[String]) -> Option<T>,
    ) -> Option<(Range<usize>, T)> {
        let mut line = String::new();
        let mut bounds = Vec::new();
        for (word, used) in self.folded.iter().zip(&self.used) {
            if !line.is_empty() {
                line.push(' ');
            }
            let start = line.len();
            line.push_str(if *used { "\u{1}" } else { word });
            bounds.push((start, line.len()));
        }
        let regex = Regex::new(pattern).expect("a fixed pattern");
        let mut from = 0;
        while from < bounds.len() {
            let captures = regex.captures_at(&line, bounds[from].0)?;
            let found = captures.get(0)?;
            let first = bounds.iter().position(|b| b.0 == found.start());
            let last = bounds.iter().position(|b| b.1 == found.end());
            if let (Some(first), Some(last)) = (first, last) {
                let before = first.checked_sub(1).map(|n| self.folded[n].as_str());
                if let Some(value) = accept(&captures, before, &self.folded[last + 1..]) {
                    return Some((first..last + 1, value));
                }
            }
            // Try again from the next word.
            from = bounds.iter().position(|b| b.0 > found.start())?;
        }
        None
    }
    fn note(&mut self, words: &Range<usize>, what: &str) {
        let text = self.typed[words.clone()].join(" ");
        self.understood
            .push((words.start, json!({"text": text, "as": what})));
    }
    fn take(&mut self, words: Range<usize>, what: &str) {
        self.note(&words, what);
        words.for_each(|n| self.used[n] = true);
    }
}

#[derive(Clone, Copy)]
enum Half {
    Am,
    Pm,
    Morning,
    Afternoon,
    Night,
}
fn half(text: &str) -> Option<Half> {
    Some(match text {
        t if t.ends_with("manana") => Half::Morning,
        t if t.ends_with("tarde") => Half::Afternoon,
        t if t.ends_with("noche") => Half::Night,
        t if t.starts_with('a') => Half::Am,
        t if t.starts_with('p') => Half::Pm,
        _ => return None,
    })
}
/// "3", "03", "15:30": the hour and minute on a 24 hour clock.
fn clock(digits: &str, when: Option<Half>) -> Option<NaiveTime> {
    let (hour, minute) = digits.split_once(':').unwrap_or((digits, "0"));
    let literal = hour.len() == 2 && hour.starts_with('0');
    let (h, m): (u32, u32) = (hour.parse().ok()?, minute.parse().ok()?);
    let h = match when {
        Some(Half::Am | Half::Pm) if h > 12 || h == 0 => return None,
        Some(Half::Am) => h % 12,
        Some(Half::Pm) => h % 12 + 12,
        _ if h > 12 || h == 0 || literal => h,
        Some(Half::Morning) => h,
        Some(Half::Afternoon) if h < 12 => h + 12,
        Some(Half::Night) if h == 12 => 0,
        Some(Half::Night) if h >= 6 => h + 12,
        None if h <= 7 => h + 12,
        _ => h,
    };
    NaiveTime::from_hms_opt(h, m, 0)
}

const HOUR: &str = r"(?:[01]?\d|2[0-3])(?::[0-5]\d)?";
const SUFFIX: &str = r"(?: ?(?:am|pm|a\.m|p\.m))";
const PART: &str = r"(?: (?:de|por) la (?:manana|tarde|noche))";

struct Times {
    start: NaiveTime,
    end: Option<NaiveTime>,
}

fn range_time(words: &mut Words, hint: Option<Half>) -> Option<Times> {
    let patterns = [
        format!(
            r"(?:de|desde) (?:las? )?(?P<a>{HOUR})h?(?P<as>{SUFFIX}|{PART})? (?:a|hasta) (?:las? )?(?P<b>{HOUR})h?(?P<bs>{SUFFIX})?(?P<part>{PART})?"
        ),
        format!(
            r"(?:(?:de|desde) )?(?P<a>{HOUR})(?P<ah>h)?(?P<as>{SUFFIX})?-(?P<b>{HOUR})(?P<bh>h)?(?P<bs>{SUFFIX})?(?P<part>{PART})?"
        ),
    ];
    for (dashed, pattern) in patterns.iter().enumerate() {
        let found = words.find(pattern, |c, _, after| {
            let get = |name| c.name(name).map(|m| m.as_str().trim());
            let (a, b) = (get("a")?, get("b")?);
            // "de 3 a 5 de enero" is two days, and "1-2" a score.
            let dated = after.first().is_some_and(|w| w == "de")
                && after.get(1).is_some_and(|w| MONTHS.contains(&w.as_str()));
            let marked = [a, b].iter().any(|t| t.contains(':'))
                || ["ah", "bh", "as", "bs", "part"]
                    .iter()
                    .any(|n| get(n).is_some());
            if dated || (dashed == 1 && !marked) {
                return None;
            }
            let part = get("part").and_then(half).or(hint);
            let own = get("as").and_then(half);
            let end = clock(b, get("bs").and_then(half).or(part))?;
            let mut start = clock(a, own.or(get("bs").and_then(half)).or(part))?;
            // "de 11 a 1 de la tarde": the afternoon is the end's.
            if start >= end && own.is_none() {
                start = clock(a, None)?;
            }
            let mut end = end;
            if end <= start && get("bs").is_none() && part.is_none() && !b.starts_with('0') {
                let later = end.overflowing_add_signed(TimeDelta::hours(12)).0;
                if later > start {
                    end = later;
                }
            }
            Some(Times {
                start,
                end: Some(end),
            })
        });
        if let Some((span, times)) = found {
            words.take(span, "range");
            return Some(times);
        }
    }
    None
}

fn single_time(words: &mut Words, hint: Option<Half>) -> Option<Times> {
    let said = format!(
        r"(?:a|sobre|a eso de) las? (?P<t>{HOUR})h?(?P<s>{SUFFIX})?(?P<extra> y media| y cuarto| menos cuarto)?(?P<part>{PART})?"
    );
    // Without "a las" only what can be nothing but a time.
    let bare = format!(
        r"(?:a )?(?:(?P<t>(?:[01]?\d|2[0-3]):[0-5]\d)h?(?P<s>{SUFFIX})?|(?P<t2>{HOUR})(?P<s2>{SUFFIX})|(?P<t3>1[3-9]|2[0-3])h)(?P<part>{PART})?"
    );
    for pattern in [said, bare] {
        let found = words.find(&pattern, |c, _, _| {
            let get = |name| c.name(name).map(|m| m.as_str().trim());
            let digits = get("t").or(get("t2")).or(get("t3"))?;
            let when = get("s")
                .or(get("s2"))
                .or(get("part"))
                .and_then(half)
                .or(hint);
            let minutes = match get("extra") {
                Some("y media") => 30,
                Some("y cuarto") => 15,
                Some(_) => -15,
                None => 0,
            };
            let start = clock(digits, when)?
                .overflowing_add_signed(TimeDelta::minutes(minutes))
                .0;
            Some(Times { start, end: None })
        });
        if let Some((span, times)) = found {
            words.take(span, "time");
            return Some(times);
        }
    }
    let (span, _) = words.find(r"(?:(?:al|a) )?mediodia", |_, _, _| Some(()))?;
    words.take(span, "time");
    Some(Times {
        start: NaiveTime::from_hms_opt(12, 0, 0)?,
        end: None,
    })
}

/// The first date on or after `today` that is that day of that month.
fn coming(today: NaiveDate, day: u32, month: u32) -> Option<NaiveDate> {
    (today.year()..today.year() + 9)
        .filter_map(|year| NaiveDate::from_ymd_opt(year, month, day))
        .find(|date| *date >= today)
}

fn find_date(words: &mut Words, today: NaiveDate) -> Option<NaiveDate> {
    let lead = r"(?:(?:para|hasta) )?(?:el )?(?:dia )?";
    let weekday = format!("(?:(?:{DAYS}) )?");
    let months = format!("{}|setiembre", MONTHS.join("|"));
    let year = |text: &str| -> Option<i32> {
        let n: i32 = text.parse().ok()?;
        Some(if text.len() == 2 { 2000 + n } else { n })
    };
    let written = format!(
        r"{lead}{weekday}(?:el )?(?P<d>\d{{1,2}}) de (?P<m>{months})(?: (?:de |del )?(?P<y>20\d\d))?"
    );
    let slashed =
        format!(r"{lead}{weekday}(?P<d>\d{{1,2}})/(?P<m>\d{{1,2}})(?:/(?P<y>20\d\d|\d\d))?");
    for pattern in [written, slashed] {
        let found = words.find(&pattern, |c, _, _| {
            let day = c.name("d")?.as_str().parse().ok()?;
            let month = c.name("m")?.as_str();
            let month = match month.parse() {
                Ok(n) => n,
                Err(_) if month == "setiembre" => 9,
                Err(_) => MONTHS.iter().position(|m| *m == month)? as u32 + 1,
            };
            match c.name("y") {
                Some(y) => NaiveDate::from_ymd_opt(year(y.as_str())?, month, day),
                None => coming(today, day, month),
            }
        });
        if let Some((span, date)) = found {
            words.take(span, "date");
            return Some(date);
        }
    }
    let relative =
        r"(?:(?:para|hasta) )?(?:el )?(?P<w>pasado manana|manana|hoy|esta (?:manana|tarde|noche))";
    let found = words.find(relative, |c, before, _| {
        let word = c.name("w")?.as_str();
        // "por la mañana", "cada mañana": a part of the day, not tomorrow.
        if word == "manana" && matches!(before, Some("la" | "una" | "cada" | "toda")) {
            return None;
        }
        let ahead = match word {
            "pasado manana" => 2,
            "manana" => 1,
            _ => 0,
        };
        today.checked_add_days(Days::new(ahead))
    });
    if let Some((span, date)) = found {
        words.take(span, "date");
        return Some(date);
    }
    let named = format!(
        r"(?:(?:para|hasta) )?(?:(?P<this>este) |(?:el )?(?:proximo )?)?(?P<w>{DAYS})(?: que viene| proximo)?"
    );
    let found = words.find(&named, |c, before, _| {
        // "los lunes" repeats; it is no one day.
        if matches!(before, Some("los" | "cada" | "todos")) {
            return None;
        }
        let wanted = DAYS.split('|').position(|d| d == &c["w"])? as i64;
        let now = i64::from(today.weekday().num_days_from_monday());
        let mut ahead = (wanted - now).rem_euclid(7);
        if ahead == 0 && c.name("this").is_none() {
            ahead = 7;
        }
        today.checked_add_days(Days::new(ahead as u64))
    });
    let (span, date) = found?;
    words.take(span, "date");
    Some(date)
}

fn duration(words: &Words) -> Option<(Range<usize>, TimeDelta)> {
    let pattern = r"durante (?:(?P<n>\d{1,3}|una?|dos|tres|cuatro) (?P<u>horas?|h|minutos?|min)(?P<half> y media)?|(?P<long>hora y media)|(?P<short>media hora))";
    words.find(pattern, |c, _, _| {
        let minutes = if c.name("long").is_some() {
            90
        } else if c.name("short").is_some() {
            30
        } else {
            let n: i64 = match &c["n"] {
                "un" | "una" => 1,
                "dos" => 2,
                "tres" => 3,
                "cuatro" => 4,
                digits => digits.parse().ok()?,
            };
            let unit = if c["u"].starts_with('m') { 1 } else { 60 };
            n * unit + if c.name("half").is_some() { 30 } else { 0 }
        };
        (minutes > 0).then(|| TimeDelta::minutes(minutes))
    })
}

pub fn parse<Z: TimeZone>(text: &str, now: &DateTime<Z>) -> Value
where
    Z::Offset: std::fmt::Display,
{
    // "tarea:informe" is the prefix and a word.
    let spaced = match text.trim_start().split_at_checked(6) {
        Some((head, rest)) if head.eq_ignore_ascii_case("tarea:") => format!("{head} {rest}"),
        _ => text.to_owned(),
    };
    let mut words = Words::new(&spaced);
    let mut kind = "event";
    if let Some((span, _)) = words.find(r"^(?:tarea:|recordar|recuerdame(?: que)?)", |_, _, _| {
        Some(())
    }) {
        kind = "task";
        words.take(span, "kind");
    } else if let Some((span, _)) = words.find(r"^(?:entregar|entrega)", |_, _, _| Some(())) {
        // The word says what has to be done: it stays in the title.
        kind = "task";
        words.note(&span, "kind");
    }
    let all_day = words
        .find(r"(?:durante )?todo el dia", |_, _, _| Some(()))
        .map(|(span, _)| words.take(span, "allDay"))
        .is_some();
    let part = words.find(r"(?:por la|esta) (?P<p>manana|tarde|noche)", |c, _, _| {
        half(&c["p"])
    });
    let hint = part.as_ref().map(|(_, half)| *half);
    let times = if all_day {
        None
    } else {
        range_time(&mut words, hint).or_else(|| single_time(&mut words, hint))
    };
    let today = now.date_naive();
    let date = find_date(&mut words, today);
    // "por la tarde" only says something when it settled an hour.
    if let Some((span, _)) = part
        && times.is_some()
        && span.clone().all(|n| !words.used[n])
    {
        words.take(span, "time");
    }
    let mut length = None;
    if times.as_ref().is_some_and(|t| t.end.is_none())
        && let Some((span, found)) = duration(&words)
    {
        words.take(span, "duration");
        length = Some(found);
    }
    let zone = now.timezone();
    let (mut start, mut end) = (Value::Null, Value::Null);
    let (mut time, mut end_time) = (Value::Null, Value::Null);
    if let Some(times) = &times {
        let length = length.unwrap_or(TimeDelta::hours(1));
        let hhmm = |t: NaiveTime| json!(t.format("%H:%M").to_string());
        time = hhmm(times.start);
        end_time = hhmm(
            times
                .end
                .unwrap_or_else(|| times.start.overflowing_add_signed(length).0),
        );
        if let Some(date) = date
            && let Some(from) = local(&zone, date.and_time(times.start))
        {
            let to = match times.end {
                Some(last) => {
                    let day = if last > times.start {
                        Some(date)
                    } else {
                        date.succ_opt()
                    };
                    day.and_then(|day| local(&zone, day.and_time(last)))
                }
                None => from.clone().checked_add_signed(length),
            };
            start = json!(from.to_rfc3339());
            end = json!(to.map(|to| to.to_rfc3339()));
        }
    }
    let title = (0..words.typed.len())
        .filter(|n| !words.used[*n])
        .map(|n| words.typed[n])
        .collect::<Vec<_>>()
        .join(" ");
    words.understood.sort_by_key(|(at, _)| *at);
    json!({
        "kind": kind,
        "title": title.trim_matches(|c: char| c.is_whitespace() || ",;:-–".contains(c)),
        "date": date.map(|d| d.to_string()),
        "start": start, "end": end, "time": time, "endTime": end_time,
        "allDay": all_day || (date.is_some() && times.is_none()),
        "understood": words.understood.into_iter().map(|(_, v)| v).collect::<Vec<_>>(),
    })
}

#[cfg(test)]
mod tests;
