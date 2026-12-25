//! World clock: the time of any IANA zone, from the system's own tz files.
//!
//! QML's JS engine only knows the machine's zone, so the zones the user picks
//! are resolved here, offline, by reading `/usr/share/zoneinfo` (TZif v1-v3,
//! including the POSIX rule of the footer that "slim" files rely on for every
//! date after their last listed change). No dependency beyond `chrono`'s
//! calendar arithmetic.
//!
//! - `search QUERY...`: zones by city, region, country or a Spanish name.
//! - `now [--at EPOCH] ZONE...`: each zone's wall time, difference with this
//!   machine's zone, relative day, and when its offset next changes.
//! - `convert [--at EPOCH] [--date YYYY-MM-DD] HH:MM ZONE...`: the same for a
//!   local wall time, so "14:00 here" shows its equivalent in every zone.
//! - `here`: the city of this machine's zone and where it is, or `null`.
//!
//! The shell asks once per zone change and again only after `nextChange`,
//! and adds the offset itself between asks, so nothing here is polled.

use crate::common::*;
use chrono::{DateTime, Datelike, NaiveDate, NaiveDateTime, NaiveTime, Timelike};
use serde_json::{Value, json};
use std::{fs, path::Path};

const MAX_ZONES: usize = 24;
const MAX_TZIF: u64 = 256 * 1024;
const MAX_RESULTS: usize = 8;
// A zone that changes offset less often than this reports no next change.
const LOOKAHEAD_DAYS: i64 = 800;

#[derive(Clone, Debug, PartialEq)]
pub struct Info {
    pub offset: i32,
    pub dst: bool,
    pub abbr: String,
}

#[derive(Debug)]
struct Kind {
    offset: i32,
    dst: bool,
    abbr: String,
}

#[derive(Debug)]
enum Day {
    /// Month, week (5 = last), weekday (0 = Sunday).
    Month(u32, u32, u32),
    /// 1..=365, February 29 never counted.
    Julian(u32),
    /// 0..=365, February 29 counted.
    Ordinal(u32),
}

#[derive(Debug)]
struct Rule {
    day: Day,
    seconds: i32,
}

#[derive(Debug)]
struct Posix {
    std: Kind,
    dst: Option<(Kind, Rule, Rule)>,
}

#[derive(Debug)]
pub struct Zone {
    times: Vec<i64>,
    indexes: Vec<u8>,
    kinds: Vec<Kind>,
    footer: Option<Posix>,
}

// ------------------------------------------------------------- POSIX rule

struct Cursor<'a> {
    bytes: &'a [u8],
    at: usize,
}

impl Cursor<'_> {
    fn peek(&self) -> Option<u8> {
        self.bytes.get(self.at).copied()
    }
    fn eat(&mut self, byte: u8) -> bool {
        let hit = self.peek() == Some(byte);
        if hit {
            self.at += 1;
        }
        hit
    }
    fn number(&mut self, max_digits: usize) -> Option<u32> {
        let start = self.at;
        while self.at - start < max_digits && self.peek().is_some_and(|b| b.is_ascii_digit()) {
            self.at += 1;
        }
        std::str::from_utf8(&self.bytes[start..self.at])
            .ok()?
            .parse()
            .ok()
    }
    fn name(&mut self) -> Option<String> {
        if self.eat(b'<') {
            let start = self.at;
            while self.peek()? != b'>' {
                self.at += 1;
            }
            let text = String::from_utf8_lossy(&self.bytes[start..self.at]).into_owned();
            self.at += 1;
            return Some(text);
        }
        let start = self.at;
        while self.peek().is_some_and(|b| b.is_ascii_alphabetic()) {
            self.at += 1;
        }
        (self.at - start >= 3).then(|| String::from_utf8_lossy(&self.bytes[start..self.at]).into())
    }
    /// `[+-]hh[:mm[:ss]]` in seconds; the sign is kept as written.
    fn clock(&mut self) -> Option<i32> {
        let sign = if self.eat(b'-') {
            -1
        } else {
            self.eat(b'+');
            1
        };
        let mut total = i32::try_from(self.number(3)?).ok()? * 3600;
        if self.eat(b':') {
            total += i32::try_from(self.number(2)?).ok()? * 60;
            if self.eat(b':') {
                total += i32::try_from(self.number(2)?).ok()?;
            }
        }
        Some(sign * total)
    }
    fn rule(&mut self) -> Option<Rule> {
        let day = if self.eat(b'M') {
            let month = self.number(2)?;
            if !self.eat(b'.') {
                return None;
            }
            let week = self.number(1)?;
            if !self.eat(b'.') {
                return None;
            }
            let weekday = self.number(1)?;
            if !(1..=12).contains(&month) || !(1..=5).contains(&week) || weekday > 6 {
                return None;
            }
            Day::Month(month, week, weekday)
        } else if self.eat(b'J') {
            Day::Julian(self.number(3).filter(|n| (1..=365).contains(n))?)
        } else {
            Day::Ordinal(self.number(3).filter(|n| *n <= 365)?)
        };
        let seconds = if self.eat(b'/') { self.clock()? } else { 7200 };
        Some(Rule { day, seconds })
    }
}

fn parse_posix(text: &str) -> Option<Posix> {
    let mut cursor = Cursor {
        bytes: text.as_bytes(),
        at: 0,
    };
    let abbr = cursor.name()?;
    // POSIX counts east of Greenwich as negative.
    let std = Kind {
        offset: -cursor.clock()?,
        dst: false,
        abbr,
    };
    if cursor.peek().is_none() {
        return Some(Posix { std, dst: None });
    }
    let abbr = cursor.name()?;
    let offset = if matches!(cursor.peek(), Some(b',') | None) {
        std.offset + 3600
    } else {
        -cursor.clock()?
    };
    let kind = Kind {
        offset,
        dst: true,
        abbr,
    };
    if !cursor.eat(b',') {
        return None;
    }
    let start = cursor.rule()?;
    if !cursor.eat(b',') {
        return None;
    }
    let end = cursor.rule()?;
    (cursor.peek().is_none()).then_some(Posix {
        std,
        dst: Some((kind, start, end)),
    })
}

fn days_in_month(year: i32, month: u32) -> u32 {
    let (y, m) = if month == 12 {
        (year + 1, 1)
    } else {
        (year, month + 1)
    };
    NaiveDate::from_ymd_opt(y, m, 1)
        .and_then(|next| next.pred_opt())
        .map_or(30, |last| last.day())
}

impl Rule {
    /// The UTC instant of this rule in `year`, given the offset in force
    /// just before it happens.
    fn instant(&self, year: i32, offset_before: i32) -> Option<i64> {
        let date = match self.day {
            Day::Month(month, week, weekday) => {
                let first = NaiveDate::from_ymd_opt(year, month, 1)?;
                let skew = (weekday + 7 - first.weekday().num_days_from_sunday()) % 7;
                let mut day = 1 + skew + (week - 1) * 7;
                while day > days_in_month(year, month) {
                    day -= 7;
                }
                NaiveDate::from_ymd_opt(year, month, day)?
            }
            Day::Julian(n) => {
                let leap = NaiveDate::from_ymd_opt(year, 12, 31)?.ordinal() == 366;
                NaiveDate::from_yo_opt(year, n + u32::from(leap && n >= 60))?
            }
            Day::Ordinal(n) => NaiveDate::from_yo_opt(year, n + 1)?,
        };
        let midnight = date.and_hms_opt(0, 0, 0)?.and_utc().timestamp();
        Some(midnight + i64::from(self.seconds) - i64::from(offset_before))
    }
}

impl Posix {
    fn info_at(&self, t: i64) -> Info {
        let pick = |kind: &Kind| Info {
            offset: kind.offset,
            dst: kind.dst,
            abbr: kind.abbr.clone(),
        };
        let Some((dst, start, end)) = &self.dst else {
            return pick(&self.std);
        };
        let Some(year) = t
            .checked_add(i64::from(self.std.offset))
            .and_then(|local| DateTime::from_timestamp(local, 0))
            .map(|d| d.year())
        else {
            return pick(&self.std);
        };
        let (Some(on), Some(off)) = (
            start.instant(year, self.std.offset),
            end.instant(year, dst.offset),
        ) else {
            return pick(&self.std);
        };
        let in_dst = if on < off {
            t >= on && t < off
        } else {
            t < off || t >= on
        };
        pick(if in_dst { dst } else { &self.std })
    }
}

// -------------------------------------------------------------------- TZif

fn be32(data: &[u8], at: usize) -> Option<i32> {
    Some(i32::from_be_bytes(data.get(at..at + 4)?.try_into().ok()?))
}
fn be64(data: &[u8], at: usize) -> Option<i64> {
    Some(i64::from_be_bytes(data.get(at..at + 8)?.try_into().ok()?))
}

struct Counts {
    isut: usize,
    isstd: usize,
    leap: usize,
    time: usize,
    kind: usize,
    chars: usize,
}

fn counts(data: &[u8], at: usize) -> Option<Counts> {
    if data.get(at..at + 4)? != b"TZif" {
        return None;
    }
    let n = |i: usize| usize::try_from(be32(data, at + 20 + 4 * i)?).ok();
    Some(Counts {
        isut: n(0)?,
        isstd: n(1)?,
        leap: n(2)?,
        time: n(3)?,
        kind: n(4)?,
        chars: n(5)?,
    })
}

impl Counts {
    fn body(&self, width: usize) -> usize {
        self.time * width
            + self.time
            + self.kind * 6
            + self.chars
            + self.leap * (width + 4)
            + self.isstd
            + self.isut
    }
}

impl Zone {
    /// Fixed UTC, for a machine with no usable local zone.
    pub fn utc() -> Zone {
        Zone {
            times: vec![],
            indexes: vec![],
            kinds: vec![Kind {
                offset: 0,
                dst: false,
                abbr: "UTC".into(),
            }],
            footer: None,
        }
    }

    pub fn parse(data: &[u8]) -> Option<Zone> {
        let first = counts(data, 0)?;
        let (at, width, c) = if data[4] == 0 {
            (44, 4, first)
        } else {
            let second = 44 + first.body(4);
            (second + 44, 8, counts(data, second)?)
        };
        if c.kind == 0 || c.kind > 255 || c.time > 10_000 || c.chars > 4096 {
            return None;
        }
        let times_at = at;
        let indexes_at = times_at + c.time * width;
        let kinds_at = indexes_at + c.time;
        let chars_at = kinds_at + c.kind * 6;
        let end = at + c.body(width);
        data.get(..end)?;
        let times = (0..c.time)
            .map(|i| {
                if width == 8 {
                    be64(data, times_at + 8 * i)
                } else {
                    be32(data, times_at + 4 * i).map(i64::from)
                }
            })
            .collect::<Option<Vec<_>>>()?;
        let indexes = data.get(indexes_at..kinds_at)?.to_vec();
        let chars = data.get(chars_at..chars_at + c.chars)?;
        let kinds = (0..c.kind)
            .map(|i| {
                let at = kinds_at + 6 * i;
                let abbr_at = usize::from(*data.get(at + 5)?);
                let tail = chars.get(abbr_at..)?;
                let length = tail.iter().position(|b| *b == 0).unwrap_or(tail.len());
                Some(Kind {
                    offset: be32(data, at)?,
                    dst: *data.get(at + 4)? != 0,
                    abbr: String::from_utf8_lossy(&tail[..length]).into(),
                })
            })
            .collect::<Option<Vec<_>>>()?;
        if indexes.iter().any(|i| usize::from(*i) >= kinds.len()) {
            return None;
        }
        let footer = (width == 8)
            .then(|| data.get(end..))
            .flatten()
            .and_then(|rest| rest.strip_prefix(b"\n"))
            .and_then(|rest| rest.split(|b| *b == b'\n').next())
            .and_then(|text| std::str::from_utf8(text).ok())
            .filter(|text| !text.is_empty())
            .and_then(parse_posix);
        Some(Zone {
            times,
            indexes,
            kinds,
            footer,
        })
    }

    pub fn info_at(&self, t: i64) -> Info {
        let of = |kind: &Kind| Info {
            offset: kind.offset,
            dst: kind.dst,
            abbr: kind.abbr.clone(),
        };
        let Some(last) = self.times.last() else {
            return match &self.footer {
                Some(rule) => rule.info_at(t),
                None => of(&self.kinds[0]),
            };
        };
        if t < self.times[0] {
            return of(&self.kinds[0]);
        }
        if t >= *last
            && let Some(rule) = &self.footer
        {
            return rule.info_at(t);
        }
        let at = self.times.partition_point(|x| *x <= t) - 1;
        of(&self.kinds[usize::from(self.indexes[at])])
    }

    /// The first instant after `t` at which the offset or its name changes.
    pub fn next_change(&self, t: i64) -> Option<i64> {
        let now = self.info_at(t);
        let mut low = t;
        for _ in 0..LOOKAHEAD_DAYS {
            let high = low + 86_400;
            if self.info_at(high) != now {
                // One change inside the day: the first instant that differs.
                let (mut a, mut b) = (low, high);
                while b - a > 1 {
                    let mid = a + (b - a) / 2;
                    if self.info_at(mid) == now {
                        a = mid;
                    } else {
                        b = mid;
                    }
                }
                return Some(b);
            }
            low = high;
        }
        None
    }

    /// The instant of a wall time in this zone. An hour that happens twice
    /// gives its first occurrence; one that does not exist moves forward.
    pub fn resolve_local(&self, wall: NaiveDateTime) -> i64 {
        let w = wall.and_utc().timestamp();
        let before = self.info_at(w - 86_400).offset;
        let after = self.info_at(w + 86_400).offset;
        let mut valid: Vec<i64> = [before, after]
            .into_iter()
            .filter(|o| self.info_at(w - i64::from(*o)).offset == *o)
            .map(|o| w - i64::from(o))
            .collect();
        valid.sort_unstable();
        valid.first().copied().unwrap_or(w - i64::from(before))
    }
}

// ------------------------------------------------------------ zone lookup

pub fn zoneinfo_dir() -> String {
    env_text("CORTETSU_ZONEINFO").unwrap_or_else(|| "/usr/share/zoneinfo".into())
}

fn env_text(name: &str) -> Option<String> {
    std::env::var(name).ok().filter(|v| !v.is_empty())
}

/// `Area/City` made of letters, digits and `_+-`; never a path out of the tree.
pub fn valid_name(name: &str) -> bool {
    // `posix/` and `right/` repeat the whole tree (the latter with leap
    // seconds, which would shift every time): never a user's zone.
    !name.is_empty()
        && name.len() <= 64
        && !matches!(name.split('/').next(), Some("posix" | "right"))
        && name.split('/').all(|part| {
            !part.is_empty()
                && part != "."
                && part != ".."
                && part
                    .bytes()
                    .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'_' | b'+' | b'-'))
        })
}

fn read_zone(path: &Path) -> Option<Zone> {
    let meta = fs::metadata(path).ok()?;
    if !meta.is_file() || meta.len() > MAX_TZIF {
        return None;
    }
    Zone::parse(&fs::read(path).ok()?)
}

pub fn load(dir: &str, name: &str) -> Option<Zone> {
    if !valid_name(name) {
        return None;
    }
    read_zone(&Path::new(dir).join(name))
}

/// This machine's zone and, when it can be named, its IANA name.
fn local_zone(dir: &str) -> (Option<String>, Zone) {
    if let Some(path) = env_text("CORTETSU_LOCALTIME") {
        return (None, read_zone(Path::new(&path)).unwrap_or_else(Zone::utc));
    }
    if let Some(zone) = env_text("TZ") {
        let name = zone.trim_start_matches(':').to_string();
        if let Some(found) = load(dir, &name) {
            return (Some(name), found);
        }
    }
    let name = fs::read_link("/etc/localtime").ok().and_then(|target| {
        let text = target.to_string_lossy().into_owned();
        text.split_once("zoneinfo/")
            .map(|(_, rest)| rest.to_string())
    });
    match read_zone(Path::new("/etc/localtime")) {
        Some(zone) => (name, zone),
        None => (None, Zone::utc()),
    }
}

// ------------------------------------------------------------------ output

fn city_of(name: &str) -> String {
    name.rsplit('/').next().unwrap_or(name).replace('_', " ")
}

fn wall(epoch: i64, offset: i32) -> Option<NaiveDateTime> {
    DateTime::from_timestamp(epoch.checked_add(i64::from(offset))?, 0).map(|d| d.naive_utc())
}

// 1900 to 2200: far wider than any use, far inside every integer limit.
const MIN_EPOCH: i64 = -2_208_988_800;
const MAX_EPOCH: i64 = 7_258_118_400;
const MIN_YEAR: i32 = 1900;
const MAX_YEAR: i32 = 2200;

fn describe(name: &str, zone: &Zone, epoch: i64, local: Option<(&Zone, i64)>) -> Value {
    let info = zone.info_at(epoch);
    let Some(time) = wall(epoch, info.offset) else {
        return json!({"zone": name, "error": "fuera de rango"});
    };
    let mut out = json!({
        "zone": name,
        "city": city_of(name),
        "offset": info.offset,
        "abbr": info.abbr,
        "dst": info.dst,
        "year": time.year(), "month": time.month(), "day": time.day(),
        "hour": time.hour(), "minute": time.minute(), "second": time.second(),
        "weekday": time.weekday().number_from_monday(),
        "nextChange": zone.next_change(epoch),
    });
    if let Some((local_zone, _)) = local {
        let here = local_zone.info_at(epoch);
        if let Some(here_time) = wall(epoch, here.offset) {
            out["diffMinutes"] = json!((info.offset - here.offset) / 60);
            out["dayDelta"] = json!((time.date() - here_time.date()).num_days());
        }
    }
    out
}

fn report(dir: &str, epoch: i64, names: &[String]) -> Value {
    let (local_name, local) = local_zone(dir);
    let mut here = describe(local_name.as_deref().unwrap_or(""), &local, epoch, None);
    here["zone"] = local_name.map_or(Value::Null, Value::from);
    let zones: Vec<Value> = names
        .iter()
        .map(|name| match load(dir, name) {
            Some(zone) => describe(name, &zone, epoch, Some((&local, epoch))),
            None => json!({"zone": name, "error": "zona desconocida"}),
        })
        .collect();
    json!({"epoch": epoch, "local": here, "zones": zones})
}

// ------------------------------------------------------------------ search

// Spanish names the tz database does not carry, as (name, zone).
const ALIASES: &[(&str, &str)] = &[
    ("nueva york", "America/New_York"),
    ("londres", "Europe/London"),
    ("tokio", "Asia/Tokyo"),
    ("pekin", "Asia/Shanghai"),
    ("moscu", "Europe/Moscow"),
    ("el cairo", "Africa/Cairo"),
    ("ciudad de mexico", "America/Mexico_City"),
    ("mexico", "America/Mexico_City"),
    ("san jose", "America/Costa_Rica"),
    ("lisboa", "Europe/Lisbon"),
    ("roma", "Europe/Rome"),
    ("viena", "Europe/Vienna"),
    ("estambul", "Europe/Istanbul"),
    ("atenas", "Europe/Athens"),
    ("nueva delhi", "Asia/Kolkata"),
    ("bombay", "Asia/Kolkata"),
    ("calcuta", "Asia/Kolkata"),
    ("seul", "Asia/Seoul"),
    ("sidney", "Australia/Sydney"),
    ("estocolmo", "Europe/Stockholm"),
    ("copenhague", "Europe/Copenhagen"),
    ("praga", "Europe/Prague"),
    ("varsovia", "Europe/Warsaw"),
    ("bruselas", "Europe/Brussels"),
    ("la habana", "America/Havana"),
    ("brasilia", "America/Sao_Paulo"),
    ("espana", "Europe/Madrid"),
    ("canarias", "Atlantic/Canary"),
    ("tel aviv", "Asia/Jerusalem"),
    ("nueva zelanda", "Pacific/Auckland"),
];

pub fn normalise(text: &str) -> String {
    text.to_lowercase()
        .chars()
        .map(|c| match c {
            'á' | 'à' | 'ä' => 'a',
            'é' | 'è' | 'ë' => 'e',
            'í' | 'ì' | 'ï' => 'i',
            'ó' | 'ò' | 'ö' => 'o',
            'ú' | 'ù' | 'ü' => 'u',
            'ñ' => 'n',
            '_' | '/' | '-' | ',' => ' ',
            other => other,
        })
        .collect::<String>()
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
}

/// `+0956-08405` or `+404251-0740023`, as zone.tab writes it: degrees.
fn coordinates(text: &str) -> Option<(f64, f64)> {
    let split = text.rfind(['+', '-']).filter(|&at| at > 0)?;
    let read = |part: &str, whole: usize| {
        let (sign, digits) = part.split_at_checked(1)?;
        let number = |from: usize, to: usize| digits.get(from..to)?.parse::<f64>().ok();
        let seconds = match digits.len() - whole.min(digits.len()) {
            2 => 0.0,
            4 => number(whole + 2, whole + 4)?,
            _ => return None,
        };
        let value = number(0, whole)? + number(whole, whole + 2)? / 60.0 + seconds / 3600.0;
        Some((if sign == "-" { -value } else { value } * 1e4).round() / 1e4)
    };
    Some((read(&text[..split], 2)?, read(&text[split..], 3)?))
}

/// The city of a zone and where it is. An old name (`Asia/Calcutta`) is looked
/// up by the one it stands for; UTC and the like are nowhere.
fn place(dir: &str, name: &str) -> Option<(String, f64, f64)> {
    let base = Path::new(dir);
    let table = fs::read_to_string(base.join("zone.tab")).ok()?;
    let find = |name: &str| {
        table.lines().find_map(|line| {
            let mut cols = line.split('\t').skip(1);
            let at = cols.next()?;
            (cols.next()? == name).then(|| coordinates(at))?
        })
    };
    let (lat, lon) = find(name).or_else(|| {
        fs::read_to_string(base.join("tzdata.zi"))
            .ok()?
            .lines()
            .find_map(|line| {
                let mut words = line.strip_prefix("L ")?.split(' ');
                let real = words.next()?;
                (words.next()? == name).then(|| find(real))?
            })
    })?;
    Some((city_of(name), lat, lon))
}

/// Where this machine is, as its time zone tells it: nobody is asked.
pub fn here() -> Option<(String, f64, f64)> {
    let dir = zoneinfo_dir();
    place(&dir, &local_zone(&dir).0?)
}

struct Entry {
    zone: String,
    city: String,
    region: String,
    country: String,
    comment: String,
}

fn catalogue(dir: &str) -> Vec<Entry> {
    let base = Path::new(dir);
    let countries: std::collections::HashMap<String, String> =
        fs::read_to_string(base.join("iso3166.tab"))
            .unwrap_or_default()
            .lines()
            .filter(|l| !l.starts_with('#'))
            .filter_map(|l| l.split_once('\t'))
            .map(|(code, name)| (code.to_string(), name.to_string()))
            .collect();
    let mut out: Vec<Entry> = fs::read_to_string(base.join("zone.tab"))
        .unwrap_or_default()
        .lines()
        .filter(|l| !l.starts_with('#'))
        .filter_map(|line| {
            let mut cols = line.split('\t');
            let code = cols.next()?;
            let _coordinates = cols.next()?;
            let zone = cols.next()?.to_string();
            valid_name(&zone).then(|| Entry {
                city: city_of(&zone),
                region: zone.split('/').next().unwrap_or("").replace('_', " "),
                country: countries.get(code).cloned().unwrap_or_default(),
                comment: cols.next().unwrap_or("").to_string(),
                zone,
            })
        })
        .collect();
    if !out.iter().any(|e| e.zone == "UTC") {
        out.push(Entry {
            zone: "UTC".into(),
            city: "UTC".into(),
            region: "UTC".into(),
            country: String::new(),
            comment: "Tiempo universal coordinado".into(),
        });
    }
    out
}

/// Zones for a free-form query, best first: city prefix, city contains,
/// then region, country, comment or the whole name.
pub fn search(dir: &str, query: &str) -> Vec<Value> {
    let q = normalise(query);
    if q.is_empty() {
        return vec![];
    }
    let words: Vec<&str> = q.split(' ').collect();
    let mut hits: Vec<(u8, String, Value)> = vec![];
    let mut seen = std::collections::HashSet::new();
    let mut push = |score: u8, entry: &Entry| {
        if seen.insert(entry.zone.clone()) {
            hits.push((
                score,
                entry.city.clone(),
                json!({"zone": entry.zone, "city": entry.city,
                       "region": entry.region, "country": entry.country,
                       "detail": entry.comment}),
            ));
        }
    };
    let entries = catalogue(dir);
    for (alias, zone) in ALIASES {
        if alias.starts_with(&q)
            && let Some(entry) = entries.iter().find(|e| e.zone == *zone)
        {
            push(0, entry);
        }
    }
    for entry in &entries {
        let city = normalise(&entry.city);
        let everything = normalise(&format!(
            "{} {} {} {} {}",
            entry.zone, entry.city, entry.region, entry.country, entry.comment
        ));
        let score = if city.starts_with(&q) {
            0
        } else if city.contains(&q) {
            1
        } else if words.iter().all(|w| everything.contains(w)) {
            2
        } else {
            continue;
        };
        push(score, entry);
    }
    hits.sort_by(|a, b| (a.0, &a.1).cmp(&(b.0, &b.1)));
    hits.into_iter()
        .take(MAX_RESULTS)
        .map(|(_, _, value)| value)
        .collect()
}

// --------------------------------------------------------------------- CLI

fn parse_clock(text: &str) -> Option<NaiveTime> {
    let (hour, minute) = text.split_once(':')?;
    let ok = |s: &str, len: std::ops::RangeInclusive<usize>| {
        len.contains(&s.len()) && s.bytes().all(|b| b.is_ascii_digit())
    };
    if !ok(hour, 1..=2) || !ok(minute, 2..=2) {
        return None;
    }
    NaiveTime::from_hms_opt(hour.parse().ok()?, minute.parse().ok()?, 0)
}

struct Options {
    at: Option<i64>,
    date: Option<NaiveDate>,
    rest: Vec<String>,
}

fn options(args: &[&str]) -> std::result::Result<Options, String> {
    let mut out = Options {
        at: None,
        date: None,
        rest: vec![],
    };
    let mut it = args.iter();
    while let Some(arg) = it.next() {
        match *arg {
            "--at" => {
                let value = it.next().ok_or("--at necesita una época")?;
                let epoch: i64 = value.parse().map_err(|_| "--at: época no válida")?;
                if !(MIN_EPOCH..=MAX_EPOCH).contains(&epoch) {
                    return Err("--at: fuera del rango 1900-2200".into());
                }
                out.at = Some(epoch);
            }
            "--date" => {
                let value = it.next().ok_or("--date necesita AAAA-MM-DD")?;
                let date = NaiveDate::parse_from_str(value, "%Y-%m-%d")
                    .map_err(|_| "--date: usa AAAA-MM-DD")?;
                if !(MIN_YEAR..=MAX_YEAR).contains(&date.year()) {
                    return Err("--date: fuera del rango 1900-2200".into());
                }
                out.date = Some(date);
            }
            other => out.rest.push(other.to_string()),
        }
    }
    Ok(out)
}

fn zone_names(rest: &[String]) -> std::result::Result<Vec<String>, String> {
    if rest.len() > MAX_ZONES {
        return Err(format!("como máximo {MAX_ZONES} zonas"));
    }
    Ok(rest.to_vec())
}

pub fn main(args: &[String]) -> Result<i32> {
    let a: Vec<&str> = args.iter().map(String::as_str).collect();
    let usage = || {
        eprintln!(
            "uso: cortetsu-worldclock search CONSULTA...\n     cortetsu-worldclock now [--at ÉPOCA] ZONA...\n     cortetsu-worldclock convert [--at ÉPOCA] [--date AAAA-MM-DD] HH:MM ZONA...\n     cortetsu-worldclock here"
        );
        Ok(2)
    };
    let Some((&command, rest)) = a.split_first() else {
        return usage();
    };
    let dir = zoneinfo_dir();
    let epoch_now = |at: Option<i64>| at.unwrap_or(now() as i64);
    let fail = |message: String| {
        eprintln!("cortetsu-worldclock: {message}");
        Ok(2)
    };
    match command {
        "here" => {
            let place =
                here().map(|(city, lat, lon)| json!({"city": city, "lat": lat, "lon": lon}));
            println!("{}", json!(place));
            Ok(0)
        }
        "search" => {
            // The query comes back with its answer, so a caller can tell a
            // late answer to an older query from the one it waits for.
            let query = rest.join(" ");
            println!(
                "{}",
                json!({"query": query, "results": search(&dir, &query)})
            );
            Ok(0)
        }
        "now" => {
            let opts = match options(rest) {
                Ok(o) => o,
                Err(m) => return fail(m),
            };
            let names = match zone_names(&opts.rest) {
                Ok(n) => n,
                Err(m) => return fail(m),
            };
            println!("{}", report(&dir, epoch_now(opts.at), &names));
            Ok(0)
        }
        "convert" => {
            let opts = match options(rest) {
                Ok(o) => o,
                Err(m) => return fail(m),
            };
            let Some((clock, zones)) = opts.rest.split_first() else {
                return usage();
            };
            let Some(time) = parse_clock(clock) else {
                return fail(format!("hora no válida «{clock}»: usa HH:MM"));
            };
            let names = match zone_names(zones) {
                Ok(n) => n,
                Err(m) => return fail(m),
            };
            let (_, local) = local_zone(&dir);
            let today = opts.date.or_else(|| {
                let t = epoch_now(opts.at);
                wall(t, local.info_at(t).offset).map(|w| w.date())
            });
            let Some(date) = today else {
                return fail("fecha fuera de rango".into());
            };
            let epoch = local.resolve_local(date.and_time(time));
            println!("{}", report(&dir, epoch, &names));
            Ok(0)
        }
        _ => usage(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use chrono::{TimeZone, Utc};

    /// A v2 TZif file: `changes` are (UTC instant, index into `kinds`).
    fn tzif(changes: &[(i64, u8)], kinds: &[(i32, bool, &str)], footer: &str) -> Vec<u8> {
        let mut chars = vec![];
        let mut starts = vec![];
        for (_, _, abbr) in kinds {
            starts.push(chars.len() as u8);
            chars.extend(abbr.bytes());
            chars.push(0);
        }
        let header = |times: usize| {
            let mut h = b"TZif2".to_vec();
            h.extend([0; 15]);
            for n in [0, 0, 0, times, kinds.len(), chars.len()] {
                h.extend((n as u32).to_be_bytes());
            }
            h
        };
        let kind_table = |out: &mut Vec<u8>| {
            for (i, (offset, dst, _)) in kinds.iter().enumerate() {
                out.extend(offset.to_be_bytes());
                out.push(u8::from(*dst));
                out.push(starts[i]);
            }
            out.extend(&chars);
        };
        let mut data = header(0);
        kind_table(&mut data);
        data.extend(header(changes.len()));
        for (t, _) in changes {
            data.extend(t.to_be_bytes());
        }
        data.extend(changes.iter().map(|(_, i)| *i));
        kind_table(&mut data);
        data.extend(format!("\n{footer}\n").bytes());
        data
    }

    fn zone(kinds: &[(i32, bool, &str)], footer: &str) -> Zone {
        Zone::parse(&tzif(&[], kinds, footer)).unwrap()
    }
    fn at(y: i32, mo: u32, d: u32, h: u32, mi: u32, s: u32) -> i64 {
        Utc.with_ymd_and_hms(y, mo, d, h, mi, s)
            .unwrap()
            .timestamp()
    }
    fn madrid() -> Zone {
        zone(
            &[(3600, false, "CET"), (7200, true, "CEST")],
            "CET-1CEST,M3.5.0,M10.5.0/3",
        )
    }

    #[test]
    fn the_place_of_a_zone_comes_from_the_system_tables() {
        assert_eq!(coordinates("+0956-08405"), Some((9.9333, -84.0833)));
        assert_eq!(coordinates("-333130+1511319"), Some((-33.525, 151.2219)));
        for bad in [
            "",
            "+",
            "+0956",
            "0956-08405",
            "+0956-8405",
            "+09x6-08405",
            "+0956-0840é",
        ] {
            assert_eq!(coordinates(bad), None, "{bad}");
        }
        let dir = std::env::temp_dir().join(format!("cortetsu-places-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        fs::write(
            dir.join("zone.tab"),
            "# comment\nIN\t+2232+08822\tAsia/Kolkata\nCR\t+0956-08405\tAmerica/Costa_Rica\n",
        )
        .unwrap();
        fs::write(
            dir.join("tzdata.zi"),
            "Z Asia/Kolkata 5\nL Asia/Kolkata Asia/Calcutta\nL Etc/UTC UTC\n",
        )
        .unwrap();
        let find = |name| place(dir.to_str().unwrap(), name);
        assert_eq!(
            find("America/Costa_Rica"),
            Some(("Costa Rica".into(), 9.9333, -84.0833))
        );
        assert_eq!(
            find("Asia/Calcutta"),
            Some(("Calcutta".into(), 22.5333, 88.3667))
        );
        assert_eq!(find("UTC"), None);
        assert_eq!(find("Nowhere/At_All"), None);
        fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn costa_rica_has_no_dst() {
        let z = zone(&[(-21600, false, "CST")], "CST6");
        for t in [at(2026, 1, 1, 0, 0, 0), at(2026, 7, 1, 0, 0, 0)] {
            assert_eq!(z.info_at(t).offset, -21600);
        }
        assert_eq!(z.next_change(at(2026, 1, 1, 0, 0, 0)), None);
    }

    #[test]
    fn madrid_changes_on_the_last_sunday_of_march_and_october() {
        let z = madrid();
        assert_eq!(z.info_at(at(2026, 3, 29, 0, 59, 59)).offset, 3600);
        assert_eq!(z.info_at(at(2026, 3, 29, 1, 0, 0)).offset, 7200);
        assert_eq!(z.info_at(at(2026, 10, 25, 0, 59, 59)).offset, 7200);
        assert_eq!(z.info_at(at(2026, 10, 25, 1, 0, 0)).offset, 3600);
        assert_eq!(z.info_at(at(2026, 7, 1, 0, 0, 0)).abbr, "CEST");
        assert!(z.info_at(at(2026, 7, 1, 0, 0, 0)).dst);
        assert_eq!(
            z.next_change(at(2026, 1, 1, 0, 0, 0)),
            Some(at(2026, 3, 29, 1, 0, 0))
        );
        assert_eq!(
            z.next_change(at(2026, 3, 29, 1, 0, 0)),
            Some(at(2026, 10, 25, 1, 0, 0))
        );
    }

    #[test]
    fn kolkata_is_five_thirty() {
        let z = zone(&[(19800, false, "IST")], "IST-5:30");
        assert_eq!(z.info_at(at(2026, 6, 1, 0, 0, 0)).offset, 19800);
    }

    #[test]
    fn chatham_is_forty_five_minutes_off_and_flips_in_the_south() {
        let z = zone(
            &[(45900, false, "+1245"), (49500, true, "+1345")],
            "<+1245>-12:45<+1345>,M9.5.0/2:45,M4.1.0/3:45",
        );
        assert_eq!(z.info_at(at(2026, 1, 15, 0, 0, 0)).offset, 49500);
        assert_eq!(z.info_at(at(2026, 6, 15, 0, 0, 0)).offset, 45900);
        assert_eq!(z.info_at(at(2026, 6, 15, 0, 0, 0)).abbr, "+1245");
        // Last Sunday of September 2026 is the 27th, 02:45 local (+12:45).
        assert_eq!(z.info_at(at(2026, 9, 26, 13, 59, 59)).offset, 45900);
        assert_eq!(z.info_at(at(2026, 9, 26, 14, 0, 0)).offset, 49500);
        // First Sunday of April 2027 is the 4th, 03:45 local (+13:45).
        assert_eq!(z.info_at(at(2027, 4, 3, 13, 59, 59)).offset, 49500);
        assert_eq!(z.info_at(at(2027, 4, 3, 14, 0, 0)).offset, 45900);
    }

    #[test]
    fn listed_changes_rule_until_the_last_and_the_footer_after() {
        let data = tzif(
            &[(at(2000, 1, 1, 0, 0, 0), 1), (at(2010, 1, 1, 0, 0, 0), 0)],
            &[(-18000, false, "EST"), (-14400, false, "EDT")],
            "EST5",
        );
        let z = Zone::parse(&data).unwrap();
        assert_eq!(z.info_at(at(1990, 1, 1, 0, 0, 0)).offset, -18000);
        assert_eq!(z.info_at(at(2005, 1, 1, 0, 0, 0)).offset, -14400);
        assert_eq!(z.info_at(at(2030, 1, 1, 0, 0, 0)).offset, -18000);
    }

    #[test]
    fn rule_forms_julian_ordinal_and_negative_time() {
        // J60 is always March 1; zero-based 60 is March 1 only in a leap year.
        let z = zone(
            &[(0, false, "AAA"), (3600, true, "BBB")],
            "AAA0BBB,J60/0,J305/0",
        );
        assert_eq!(z.info_at(at(2027, 3, 1, 0, 0, 0)).offset, 3600);
        assert_eq!(z.info_at(at(2027, 2, 28, 23, 59, 59)).offset, 0);
        assert_eq!(z.info_at(at(2028, 3, 1, 0, 0, 0)).offset, 3600);
        assert_eq!(z.info_at(at(2028, 2, 29, 23, 59, 59)).offset, 0);
        let leap = zone(
            &[(0, false, "AAA"), (3600, true, "BBB")],
            "AAA0BBB,60/0,305/0",
        );
        assert_eq!(leap.info_at(at(2028, 2, 29, 23, 59, 59)).offset, 0);
        assert_eq!(leap.info_at(at(2028, 3, 1, 0, 0, 0)).offset, 3600);
        assert_eq!(leap.info_at(at(2027, 3, 1, 0, 0, 0)).offset, 0);
        assert_eq!(leap.info_at(at(2027, 3, 2, 0, 0, 0)).offset, 3600);
        // A negative time: the last Sunday of March "-1" is Saturday 23:00 (std).
        let g = zone(
            &[(-7200, false, "-02"), (-3600, true, "-01")],
            "<-02>2<-01>,M3.5.0/-1,M10.5.0/0",
        );
        assert_eq!(g.info_at(at(2026, 3, 29, 0, 59, 59)).offset, -7200);
        assert_eq!(g.info_at(at(2026, 3, 29, 1, 0, 0)).offset, -3600);
    }

    #[test]
    fn bad_footers_and_truncated_files_never_panic() {
        for footer in [
            "",
            "XX",
            "CET-1CEST",
            "CET-1CEST,M13.1.0,M10.5.0",
            "CET-1CEST,M3.5.0",
            "A-1B,M3.5.0,M10.5.0",
        ] {
            let data = tzif(&[], &[(3600, false, "CET")], footer);
            let z = Zone::parse(&data).expect("the table itself is fine");
            assert_eq!(z.info_at(0).offset, 3600, "{footer}");
        }
        let data = tzif(&[(0, 0)], &[(3600, false, "CET")], "CET-1");
        for length in 0..data.len() {
            let _ = Zone::parse(&data[..length]);
        }
        assert!(Zone::parse(b"not a zone file at all, nope nope nope nope nope").is_none());
        // An index past the table is refused.
        assert!(Zone::parse(&tzif(&[(0, 5)], &[(0, false, "UTC")], "UTC0")).is_none());
    }

    #[test]
    fn local_times_in_a_gap_and_a_repeat() {
        let z = madrid();
        let day = NaiveDate::from_ymd_opt(2026, 3, 29).unwrap();
        // 02:30 does not exist: it lands on 03:30 CEST = 01:30Z.
        assert_eq!(
            z.resolve_local(day.and_hms_opt(2, 30, 0).unwrap()),
            at(2026, 3, 29, 1, 30, 0)
        );
        let day = NaiveDate::from_ymd_opt(2026, 10, 25).unwrap();
        // 02:30 happens twice: the first one, in CEST (+2) = 00:30Z.
        assert_eq!(
            z.resolve_local(day.and_hms_opt(2, 30, 0).unwrap()),
            at(2026, 10, 25, 0, 30, 0)
        );
        let day = NaiveDate::from_ymd_opt(2026, 7, 1).unwrap();
        assert_eq!(
            z.resolve_local(day.and_hms_opt(9, 0, 0).unwrap()),
            at(2026, 7, 1, 7, 0, 0)
        );
    }

    #[test]
    fn describe_gives_difference_and_relative_day() {
        let costa_rica = zone(&[(-21600, false, "CST")], "CST6");
        let here = &costa_rica;
        // 23:00 in Costa Rica is 07:00 the next day in Madrid (summer).
        let t = at(2026, 7, 2, 5, 0, 0);
        let m = describe("Europe/Madrid", &madrid(), t, Some((here, t)));
        assert_eq!(m["hour"], 7);
        assert_eq!(m["diffMinutes"], 480);
        assert_eq!(m["dayDelta"], 1);
        let kolkata = zone(&[(19800, false, "IST")], "IST-5:30");
        let k = describe("Asia/Kolkata", &kolkata, t, Some((here, t)));
        assert_eq!(
            (k["hour"].as_i64(), k["minute"].as_i64()),
            (Some(10), Some(30))
        );
        assert_eq!(k["diffMinutes"], 690);
        // Behind: -12 h against +14 h reaches two days.
        let baker = zone(&[(-43200, false, "-12")], "<-12>12");
        let kiritimati = zone(&[(50400, false, "+14")], "<+14>-14");
        let t = at(2026, 7, 2, 11, 0, 0);
        let d = describe("Etc/GMT+12", &baker, t, Some((&kiritimati, t)));
        assert_eq!(d["dayDelta"], -2);
        assert_eq!(d["diffMinutes"], -26 * 60);
    }

    #[test]
    fn names_cannot_leave_the_zone_tree() {
        for bad in [
            "posix/Europe/Madrid",
            "right/UTC",
            "posix",
            "",
            "..",
            "../etc/passwd",
            "/etc/passwd",
            "America//X",
            "A/./B",
            "a b",
            "América/X",
        ] {
            assert!(!valid_name(bad), "{bad}");
        }
        for good in [
            "UTC",
            "America/Costa_Rica",
            "America/Argentina/Buenos_Aires",
            "Etc/GMT+12",
        ] {
            assert!(valid_name(good), "{good}");
        }
    }

    #[test]
    fn search_ranks_cities_and_understands_spanish() {
        let dir = tempfile::tempdir().unwrap();
        fs::write(
            dir.path().join("zone.tab"),
            "# comment\nCR\t+0956-08405\tAmerica/Costa_Rica\t\nES\t+4024-00341\tEurope/Madrid\tSpain (mainland)\nUS\t+404251-0740023\tAmerica/New_York\tEastern (most areas)\nIN\t+2232+08822\tAsia/Kolkata\t\nNZ\t-4357-17633\tPacific/Chatham\tChatham Islands\n",
        )
        .unwrap();
        fs::write(
            dir.path().join("iso3166.tab"),
            "# c\nCR\tCosta Rica\nES\tSpain\nUS\tUnited States\nIN\tIndia\nNZ\tNew Zealand\n",
        )
        .unwrap();
        let d = dir.path().to_str().unwrap();
        let zones = |q: &str| -> Vec<String> {
            search(d, q)
                .iter()
                .map(|v| v["zone"].as_str().unwrap().into())
                .collect()
        };
        assert_eq!(zones("madr"), ["Europe/Madrid"]);
        assert_eq!(zones("MADRID"), ["Europe/Madrid"]);
        assert_eq!(zones("costa rica"), ["America/Costa_Rica"]);
        assert_eq!(zones("nueva york"), ["America/New_York"]);
        assert_eq!(zones("Bombay"), ["Asia/Kolkata"]);
        assert_eq!(zones("spain"), ["Europe/Madrid"]);
        assert_eq!(zones("new"), ["America/New_York", "Pacific/Chatham"]);
        assert_eq!(zones("utc"), ["UTC"]);
        assert!(zones("").is_empty());
        assert!(zones("zzzz").is_empty());
    }

    /// The real tz files of this machine agree with the rules above (a slim
    /// file has nothing after its last listed year but the footer).
    #[test]
    fn system_files_agree_when_present() {
        let dir = zoneinfo_dir();
        let Some(chatham) = load(&dir, "Pacific/Chatham") else {
            eprintln!("sin tzdata: se omite");
            return;
        };
        let offset = |name: &str, t: i64| load(&dir, name).unwrap().info_at(t).offset;
        let (jan, jul) = (at(2031, 1, 15, 0, 0, 0), at(2031, 7, 15, 0, 0, 0));
        assert_eq!(
            (
                offset("America/Costa_Rica", jan),
                offset("America/Costa_Rica", jul)
            ),
            (-21600, -21600)
        );
        assert_eq!(
            (offset("Europe/Madrid", jan), offset("Europe/Madrid", jul)),
            (3600, 7200)
        );
        assert_eq!(
            (offset("Asia/Kolkata", jan), offset("Asia/Kolkata", jul)),
            (19800, 19800)
        );
        assert_eq!(
            (chatham.info_at(jan).offset, chatham.info_at(jul).offset),
            (49500, 45900)
        );
        assert_eq!(load(&dir, "UTC").unwrap().info_at(jan).offset, 0);
    }

    /// Every TZif v2+ file with a footer on this machine parses, footer
    /// included: a rule the parser cannot read would silently fall back to
    /// the last listed change.
    #[test]
    fn every_system_zone_with_a_footer_parses() {
        fn walk(dir: &Path, seen: &mut (usize, usize)) {
            let Ok(entries) = fs::read_dir(dir) else {
                return;
            };
            for entry in entries.flatten() {
                let path = entry.path();
                if path.is_dir() {
                    walk(&path, seen);
                    continue;
                }
                let Ok(data) = fs::read(&path) else { continue };
                if data.len() < 5 || &data[..4] != b"TZif" || data[4] < b'2' {
                    continue;
                }
                let body = data.strip_suffix(b"\n").unwrap_or(&data);
                let footer = body.rsplit(|b| *b == b'\n').next().unwrap_or(&[]);
                let zone = Zone::parse(&data).unwrap_or_else(|| panic!("{}", path.display()));
                seen.0 += 1;
                if !footer.is_empty() {
                    seen.1 += 1;
                    assert!(
                        zone.footer.is_some(),
                        "{}: footer {:?}",
                        path.display(),
                        String::from_utf8_lossy(footer)
                    );
                }
            }
        }
        let dir = zoneinfo_dir();
        if !Path::new(&dir).join("Europe/Madrid").exists() {
            eprintln!("sin tzdata: se omite");
            return;
        }
        let mut seen = (0, 0);
        walk(Path::new(&dir), &mut seen);
        assert!(seen.0 > 100 && seen.1 > 100, "{seen:?}");
    }

    #[test]
    fn instants_and_dates_are_bounded() {
        let run = |args: &[&str]| options(args).map(|o| o.at.is_some() || o.date.is_some());
        assert!(run(&["--at", "1782950400"]).unwrap());
        assert!(run(&["--at", "9223372036854775807"]).is_err());
        assert!(run(&["--at", "-9223372036854775808"]).is_err());
        assert!(run(&["--date", "2026-07-01"]).unwrap());
        assert!(run(&["--date", "+262000-01-01"]).is_err());
        assert!(run(&["--date", "1800-01-01"]).is_err());
        // An extreme instant that slips through is still handled, not a panic.
        assert!(wall(i64::MAX, 3600).is_none());
        assert_eq!(madrid().info_at(i64::MAX).offset, 3600);
    }

    #[test]
    fn clock_text_is_strict() {
        assert!(parse_clock("7:05").is_some());
        assert!(parse_clock("23:59").is_some());
        for bad in ["24:00", "7:5", "0705", "12:60", "a:bc", "", "123:00"] {
            assert!(parse_clock(bad).is_none(), "{bad}");
        }
    }
}
