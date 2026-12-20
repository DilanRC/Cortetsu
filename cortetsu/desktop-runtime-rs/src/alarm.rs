//! Alarms at a local wall-clock time, with weekday repetition and snooze.
//!
//! The pure core (`parse_*`, `next_occurrence`, `advance`, `apply`) takes the
//! time zone and the clock as arguments, so DST and suspension are tested
//! without touching the machine. `main` adds the state file, the lock, the CLI
//! and the daemon. Every process settles the state (an alarm that is due moves
//! to `ringing`); only the daemon talks to the notification server.
//!
//! Decisions (documented in docs/CALENDAR.md):
//! - An alarm is a local wall-clock time. The next occurrence is recomputed
//!   from `armedAt` with the zone in force now, so a zone or DST rule change
//!   moves it instead of leaving a stale UTC instant.
//! - A time that does not exist (spring-forward gap) rings when the gap ends.
//!   A time that exists twice (fall-back) rings at its first occurrence only.
//! - If the machine was off or suspended at the time, an alarm up to
//!   `GRACE_SECONDS` late still rings on wake. A later one is recorded in
//!   `missed` and announced as lost, never as ringing.
//! - A clock set back never delays an alarm: `armedAt` is clamped to now.
use crate::common::*;
use chrono::{Datelike, Duration as Span, Local, NaiveDate, TimeZone};
use nix::{
    sys::signal::{Signal, kill},
    unistd::Pid,
};
use serde_json::{Value, json};
use std::{
    collections::{HashMap, HashSet},
    env,
    fs::{self, File},
    io::{Read, Seek, SeekFrom, Write},
    path::PathBuf,
    sync::{Arc, Mutex, mpsc},
    thread,
};

/// How late an alarm may be and still ring (suspend, short outage).
pub const GRACE_SECONDS: f64 = 600.0;
/// A ringing alarm that nobody answered stops showing as ringing after this.
const RING_EXPIRY_SECONDS: f64 = 3600.0;
pub const DEFAULT_SNOOZE_MINUTES: u32 = 9;
pub const MAX_SNOOZE_MINUTES: u32 = 120;
pub const MAX_ALARMS: usize = 32;
pub const LABEL_MAX: usize = 60;
const MISSED_KEPT: usize = 5;
const DAY_NAMES: [&str; 7] = ["lun", "mar", "mie", "jue", "vie", "sab", "dom"];
const USAGE: &str = "Uso: cortetsu-alarm add HH:MM [--days lun,mar,...|--once] [--label texto] | list | remove ID | enable ID | disable ID | snooze [min] | dismiss";

type Fail = String;
/// An announced entry: its alarm id and the bits of its `at` (an exact match).
type Key = (u32, u64);

#[derive(Clone, Debug, PartialEq)]
pub struct Alarm {
    pub id: u32,
    pub time: String,
    /// ISO weekdays, 1 = Monday .. 7 = Sunday. Empty: one single time.
    pub days: Vec<u8>,
    pub label: String,
    pub enabled: bool,
    pub armed_at: f64,
    /// Absolute instant a snooze rings at; 0 when none.
    pub snooze_until: f64,
    /// Derived: when it rings next; 0 when it will not.
    pub next_fire: f64,
}
#[derive(Clone, Debug, PartialEq)]
pub struct Ring {
    pub id: u32,
    pub time: String,
    pub label: String,
    pub at: f64,
    pub notified: bool,
}
#[derive(Clone, Debug, PartialEq, Default)]
pub struct State {
    pub next_id: u32,
    pub alarms: Vec<Alarm>,
    pub ringing: Vec<Ring>,
    pub missed: Vec<Ring>,
}

// ---------------------------------------------------------------- parsing

fn fold_accents(text: &str) -> String {
    text.trim()
        .to_lowercase()
        .chars()
        .map(|c| match c {
            'á' => 'a',
            'é' => 'e',
            'í' => 'i',
            'ó' => 'o',
            'ú' => 'u',
            c => c,
        })
        .collect()
}
/// `HH:MM` or `H:MM`, 00:00 to 23:59. Returns the normalized `HH:MM`.
pub fn parse_time(input: &str) -> std::result::Result<String, Fail> {
    let text = input.trim();
    let bad =
        || format!("«{text}» no es una hora válida. Usa HH:MM entre 00:00 y 23:59, p. ej. 07:30");
    let (h, m) = text.split_once(':').ok_or_else(bad)?;
    let digits = |s: &str, len: std::ops::RangeInclusive<usize>| {
        len.contains(&s.len()) && s.bytes().all(|b| b.is_ascii_digit())
    };
    if !digits(h, 1..=2) || !digits(m, 2..=2) {
        return Err(bad());
    }
    let (h, m): (u32, u32) = (h.parse().map_err(|_| bad())?, m.parse().map_err(|_| bad())?);
    if h > 23 || m > 59 {
        return Err(bad());
    }
    Ok(format!("{h:02}:{m:02}"))
}
fn split_time(time: &str) -> Option<(u32, u32)> {
    let (h, m) = time.split_once(':')?;
    Some((h.parse().ok()?, m.parse().ok()?))
}
fn day_number(name: &str) -> Option<u8> {
    let name = fold_accents(name);
    let index = match name.as_str() {
        "lunes" => 0,
        "martes" => 1,
        "miercoles" => 2,
        "jueves" => 3,
        "viernes" => 4,
        "sabado" => 5,
        "domingo" => 6,
        short => DAY_NAMES.iter().position(|d| *d == short)?,
    };
    Some(index as u8 + 1)
}
/// Weekday list: `lun,mar,vie`, or one of `diario`, `laborables`, `finde`.
/// Order does not matter; a repeated day is an error. Returns ISO days.
pub fn parse_days(input: &str) -> std::result::Result<Vec<u8>, Fail> {
    let help = "Usa días como lun,mar,mie,jue,vie,sab,dom, o diario, laborables, finde";
    let text = fold_accents(input);
    match text.as_str() {
        "diario" | "todos" => return Ok((1..=7).collect()),
        "laborables" => return Ok((1..=5).collect()),
        "finde" => return Ok(vec![6, 7]),
        _ => {}
    }
    if text.is_empty() {
        return Err(format!("Indica al menos un día. {help}"));
    }
    let mut days = Vec::new();
    for part in text.split(',') {
        let day = day_number(part)
            .ok_or_else(|| format!("«{}» no es un día válido. {help}", part.trim()))?;
        if days.contains(&day) {
            return Err(format!("El día «{}» está repetido", part.trim()));
        }
        days.push(day);
    }
    days.sort_unstable();
    Ok(days)
}
pub fn parse_label(input: &str) -> std::result::Result<String, Fail> {
    let label = input.trim();
    if label.chars().any(char::is_control) {
        return Err("La etiqueta no puede contener caracteres de control".to_owned());
    }
    if label.chars().count() > LABEL_MAX {
        return Err(format!(
            "La etiqueta admite como máximo {LABEL_MAX} caracteres"
        ));
    }
    Ok(label.to_owned())
}
pub fn parse_id(input: &str) -> std::result::Result<u32, Fail> {
    input
        .trim()
        .parse::<u32>()
        .ok()
        .filter(|id| *id > 0 && input.trim().bytes().all(|b| b.is_ascii_digit()))
        .ok_or_else(|| format!("«{}» no es un número de alarma válido", input.trim()))
}
pub fn parse_snooze(input: &str) -> std::result::Result<u32, Fail> {
    input
        .trim()
        .parse::<u32>()
        .ok()
        .filter(|m| {
            (1..=MAX_SNOOZE_MINUTES).contains(m) && input.trim().bytes().all(|b| b.is_ascii_digit())
        })
        .ok_or_else(|| {
            format!(
                "«{}» no es un tiempo válido: indica minutos de 1 a {MAX_SNOOZE_MINUTES}",
                input.trim()
            )
        })
}

// ------------------------------------------------------------------ clock

/// The local instant for `h:m` on `date`: the first of two (fall-back), the
/// end of the gap when the time does not exist (spring-forward).
fn resolve<Tz: TimeZone>(tz: &Tz, date: NaiveDate, h: u32, m: u32) -> Option<f64> {
    let base = date.and_hms_opt(h, m, 0)?;
    for step in 0..=4 {
        // The gaps in use are 30 or 60 minutes; two hours is slack.
        let at = base + Span::minutes(30 * step);
        if let Some(t) = tz.from_local_datetime(&at).earliest() {
            return Some(t.timestamp() as f64);
        }
    }
    None
}
/// The first ring strictly after `after` (unix seconds) for a local time and
/// weekdays (empty: any day). `None` only for an impossible schedule.
pub fn next_occurrence<Tz: TimeZone>(tz: &Tz, time: &str, days: &[u8], after: f64) -> Option<f64> {
    let (h, m) = split_time(time)?;
    if !after.is_finite() {
        return None;
    }
    let start = tz
        .timestamp_opt(after.floor() as i64, 0)
        .single()?
        .date_naive();
    for offset in 0..=8 {
        let date = start + Span::days(offset);
        let weekday = date.weekday().number_from_monday() as u8;
        if !days.is_empty() && !days.contains(&weekday) {
            continue;
        }
        if let Some(t) = resolve(tz, date, h, m)
            && t > after
        {
            return Some(t);
        }
    }
    None
}

// ------------------------------------------------------------------ state

fn clean_label(text: &str) -> String {
    text.chars()
        .filter(|c| !c.is_control())
        .take(LABEL_MAX)
        .collect::<String>()
        .trim()
        .to_owned()
}
fn read_ring(v: &Value) -> Option<Ring> {
    let id = u32::try_from(integer(&v["id"], 0))
        .ok()
        .filter(|id| *id > 0)?;
    Some(Ring {
        id,
        time: parse_time(text(&v["time"])).ok()?,
        label: clean_label(text(&v["label"])),
        at: number(&v["at"]).max(0.0),
        notified: v["notified"].as_bool().unwrap_or(false),
    })
}
fn read_alarm(v: &Value, now: f64) -> Option<Alarm> {
    let id = u32::try_from(integer(&v["id"], 0))
        .ok()
        .filter(|id| *id > 0)?;
    let mut days: Vec<u8> = v["days"]
        .as_array()
        .map(|a| {
            a.iter()
                .filter_map(|d| u8::try_from(integer(d, 0)).ok())
                .filter(|d| (1..=7).contains(d))
                .collect()
        })
        .unwrap_or_default();
    days.sort_unstable();
    days.dedup();
    let finite = |v: &Value, fallback: f64| {
        let n = number(v);
        if n.is_finite() && n > 0.0 {
            n
        } else {
            fallback
        }
    };
    Some(Alarm {
        id,
        time: parse_time(text(&v["time"])).ok()?,
        days,
        label: clean_label(text(&v["label"])),
        enabled: v["enabled"].as_bool().unwrap_or(true),
        armed_at: finite(&v["armedAt"], now),
        snooze_until: finite(&v["snoozeUntil"], 0.0),
        next_fire: 0.0,
    })
}
/// Reads whatever is in the file. Unknown shapes become an empty state and an
/// alarm that cannot be understood is dropped; the rest survive.
pub fn normalize(raw: &Value, now: f64) -> State {
    let mut state = State::default();
    let mut seen = HashSet::new();
    for v in raw["alarms"].as_array().into_iter().flatten() {
        if let Some(alarm) = read_alarm(v, now)
            && seen.insert(alarm.id)
            && state.alarms.len() < MAX_ALARMS
        {
            state.alarms.push(alarm);
        }
    }
    state
        .alarms
        .sort_by(|a, b| a.time.cmp(&b.time).then(a.id.cmp(&b.id)));
    let top = state.alarms.iter().map(|a| a.id).max().unwrap_or(0) + 1;
    state.next_id = u32::try_from(integer(&raw["nextId"], 0))
        .unwrap_or(0)
        .max(top);
    state.ringing = raw["ringing"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(read_ring)
        .collect();
    state.missed = raw["missed"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(read_ring)
        .take(MISSED_KEPT)
        .collect();
    state
}
fn ring_json(r: &Ring) -> Value {
    json!({"id":r.id,"time":r.time,"label":r.label,"at":r.at,"notified":r.notified})
}
pub fn to_value(s: &State) -> Value {
    let alarms: Vec<Value> = s
        .alarms
        .iter()
        .map(|a| {
            json!({"id":a.id,"time":a.time,"days":a.days,"label":a.label,"enabled":a.enabled,
                "armedAt":a.armed_at,"snoozeUntil":a.snooze_until,"nextFire":a.next_fire})
        })
        .collect();
    json!({"schema":1,"nextId":s.next_id,"alarms":alarms,
        "ringing":s.ringing.iter().map(ring_json).collect::<Vec<_>>(),
        "missed":s.missed.iter().map(ring_json).collect::<Vec<_>>()})
}

/// An alarm waits for a time when it is on, or when a snooze is pending (a
/// one-time alarm that already rang is off but may be snoozed).
fn waiting(a: &Alarm) -> bool {
    a.enabled || a.snooze_until > 0.0
}
fn schedule<Tz: TimeZone>(tz: &Tz, a: &Alarm) -> f64 {
    if !waiting(a) {
        0.0
    } else if a.snooze_until > 0.0 {
        a.snooze_until
    } else {
        next_occurrence(tz, &a.time, &a.days, a.armed_at).unwrap_or(0.0)
    }
}
/// Fires what is due at `now` and refreshes every `next_fire`.
pub fn advance<Tz: TimeZone>(mut s: State, now: f64, tz: &Tz) -> State {
    for r in s.ringing.iter_mut().chain(s.missed.iter_mut()) {
        r.at = r.at.min(now);
    }
    s.ringing.retain(|r| now - r.at < RING_EXPIRY_SECONDS);
    let known: HashSet<u32> = s.alarms.iter().map(|a| a.id).collect();
    s.ringing.retain(|r| known.contains(&r.id));
    let mut ringing = std::mem::take(&mut s.ringing);
    let mut missed = std::mem::take(&mut s.missed);
    for a in &mut s.alarms {
        // A clock set back must not push the alarm into the future.
        a.armed_at = a.armed_at.min(now);
        if a.snooze_until > now + f64::from(MAX_SNOOZE_MINUTES) * 60.0 {
            a.snooze_until = 0.0;
        }
        let due = schedule(tz, a);
        if due > 0.0 && now >= due {
            let entry = Ring {
                id: a.id,
                time: a.time.clone(),
                label: a.label.clone(),
                at: now,
                notified: false,
            };
            if now - due <= GRACE_SECONDS {
                ringing.retain(|r| r.id != a.id);
                ringing.push(entry);
            } else {
                missed.retain(|r| r.id != a.id);
                missed.insert(0, entry);
            }
            a.snooze_until = 0.0;
            a.armed_at = now;
            if a.days.is_empty() {
                a.enabled = false;
            }
        }
        a.next_fire = schedule(tz, a);
    }
    missed.truncate(MISSED_KEPT);
    s.ringing = ringing;
    s.missed = missed;
    s
}

// --------------------------------------------------------------- commands

pub fn add(
    mut s: State,
    time: &str,
    days: Vec<u8>,
    label: &str,
    now: f64,
) -> std::result::Result<(State, u32), Fail> {
    if s.alarms.len() >= MAX_ALARMS {
        return Err(format!(
            "Hay demasiadas alarmas (máximo {MAX_ALARMS}); elimina alguna"
        ));
    }
    let id = s.next_id.max(1);
    s.next_id = id + 1;
    s.alarms.push(Alarm {
        id,
        time: parse_time(time)?,
        days,
        label: parse_label(label)?,
        enabled: true,
        armed_at: now,
        snooze_until: 0.0,
        next_fire: 0.0,
    });
    s.alarms
        .sort_by(|a, b| a.time.cmp(&b.time).then(a.id.cmp(&b.id)));
    Ok((s, id))
}
fn missing(id: u32) -> Fail {
    format!("No existe la alarma {id}. Usa «cortetsu-alarm list»")
}
pub fn remove(mut s: State, id: u32) -> std::result::Result<State, Fail> {
    let before = s.alarms.len();
    s.alarms.retain(|a| a.id != id);
    if s.alarms.len() == before {
        return Err(missing(id));
    }
    s.ringing.retain(|r| r.id != id);
    s.missed.retain(|r| r.id != id);
    Ok(s)
}
pub fn set_enabled(mut s: State, id: u32, on: bool, now: f64) -> std::result::Result<State, Fail> {
    let alarm = s
        .alarms
        .iter_mut()
        .find(|a| a.id == id)
        .ok_or_else(|| missing(id))?;
    alarm.enabled = on;
    alarm.snooze_until = 0.0;
    if on {
        // From now on: an hour already past today does not ring late.
        alarm.armed_at = now;
    } else {
        s.ringing.retain(|r| r.id != id);
    }
    Ok(s)
}
pub fn snooze(mut s: State, minutes: u32, now: f64) -> std::result::Result<State, Fail> {
    if s.ringing.is_empty() {
        return Err("No hay ninguna alarma sonando".to_owned());
    }
    let until = now + f64::from(minutes) * 60.0;
    for r in std::mem::take(&mut s.ringing) {
        if let Some(a) = s.alarms.iter_mut().find(|a| a.id == r.id) {
            a.snooze_until = until;
        }
    }
    Ok(s)
}
/// Stops what rings and forgets the lost ones. Always succeeds: the
/// notification button and the command can race.
pub fn dismiss(mut s: State) -> State {
    s.ringing.clear();
    s.missed.clear();
    s
}

// ------------------------------------------------------------ persistence

fn path() -> PathBuf {
    env::var("CORTETSU_ALARM_STATE")
        .ok()
        .filter(|s| !s.is_empty())
        .map(|s| expand(&s))
        .unwrap_or_else(|| state().join("alarms.json"))
}
fn sibling(name: &str) -> PathBuf {
    path().with_file_name(name)
}
/// Loads the file. One that is not JSON is set aside (`.corrupt`) instead of
/// being overwritten: alarms are the user's data.
fn load(now: f64) -> State {
    let file = path();
    match fs::read(&file) {
        Ok(bytes) => match serde_json::from_slice::<Value>(&bytes) {
            Ok(v) if v.is_object() => normalize(&v, now),
            _ => {
                let _ = fs::rename(&file, file.with_extension("json.corrupt"));
                State::default()
            }
        },
        Err(_) => State::default(),
    }
}
fn settle(now: f64) -> Result<State> {
    let old = load(now);
    let new = advance(old, now, &Local);
    let value = to_value(&new);
    // Also rewrites a file in an older or partial shape, once.
    if json_load(&path(), Value::Null) != value {
        json_save(&path(), &value)?;
    }
    Ok(new)
}
fn wake() {
    if let Ok(mut f) = File::open(sibling("alarm-daemon.lock")) {
        if fs2::FileExt::try_lock_shared(&f).is_ok() {
            return;
        }
        let mut s = String::new();
        if f.read_to_string(&mut s).is_ok()
            && let Ok(pid) = s.trim().parse::<i32>()
            && pid > 1
        {
            let _ = kill(Pid::from_raw(pid), Signal::SIGUSR1);
        }
    }
}
/// Runs one change under the state lock: settle, apply, save, wake the daemon.
/// The outer error is an I/O failure; the inner one is the user's mistake.
fn mutate<F>(change: F) -> Result<std::result::Result<State, Fail>>
where
    F: FnOnce(State, f64) -> std::result::Result<State, Fail>,
{
    let next = {
        let _l = lock(&sibling("alarm-state.lock"), false)?;
        let time = now();
        let current = settle(time)?;
        match change(current, time) {
            Ok(next) => {
                let next = advance(next, time, &Local);
                json_save(&path(), &to_value(&next))?;
                next
            }
            Err(message) => return Ok(Err(message)),
        }
    };
    wake();
    Ok(Ok(next))
}

// --------------------------------------------------------------- notifier

fn escape_markup(text: &str) -> String {
    text.replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
}

const NOTIFICATIONS: &str = "org.freedesktop.Notifications";
const NOTIFICATIONS_PATH: &str = "/org/freedesktop/Notifications";

/// The session's notification server (Quickshell's, with action buttons).
/// Connects on first use, remembers the notifications it opened and calls
/// `on_action` for a button pressed on one of them.
struct Notifier {
    connection: Option<zbus::blocking::Connection>,
    ours: Arc<Mutex<HashSet<u32>>>,
    on_action: Arc<dyn Fn(&str) + Send + Sync>,
    tries: HashMap<(u32, u64), u32>,
}
impl Notifier {
    fn new(on_action: Arc<dyn Fn(&str) + Send + Sync>) -> Self {
        Notifier {
            connection: None,
            ours: Arc::default(),
            on_action,
            tries: HashMap::new(),
        }
    }
    fn connect(&mut self) -> Option<zbus::blocking::Connection> {
        if self.connection.is_none() {
            let connection = zbus::blocking::Connection::session().ok()?;
            let rule = zbus::MatchRule::builder()
                .msg_type(zbus::message::Type::Signal)
                .interface(NOTIFICATIONS)
                .ok()?
                .member("ActionInvoked")
                .ok()?
                .build();
            let signals =
                zbus::blocking::MessageIterator::for_match_rule(rule, &connection, None).ok()?;
            let ours = self.ours.clone();
            let on_action = self.on_action.clone();
            thread::spawn(move || {
                for message in signals.flatten() {
                    if let Ok((id, key)) = message.body().deserialize::<(u32, String)>()
                        && ours.lock().is_ok_and(|mut ids| ids.remove(&id))
                    {
                        on_action(&key);
                    }
                }
            });
            self.connection = Some(connection);
        }
        self.connection.clone()
    }
    fn call(&mut self, summary: &str, body: &str, ring: bool, minutes: u32) -> Option<u32> {
        let connection = self.connect()?;
        let snooze_text = format!("Posponer {minutes} min");
        let actions: Vec<&str> = if ring {
            vec!["snooze", &snooze_text, "dismiss", "Descartar"]
        } else {
            Vec::new()
        };
        let mut hints: HashMap<&str, zbus::zvariant::Value> = HashMap::new();
        // Critical keeps the card on screen with its buttons until answered.
        hints.insert(
            "urgency",
            zbus::zvariant::Value::U8(if ring { 2 } else { 1 }),
        );
        hints.insert("category", "alarm".into());
        hints.insert("desktop-entry", "cortetsu".into());
        let reply = connection
            .call_method(
                Some(NOTIFICATIONS),
                NOTIFICATIONS_PATH,
                Some(NOTIFICATIONS),
                "Notify",
                &(
                    "Cortetsu",
                    0u32,
                    "alarm-symbolic",
                    summary,
                    body,
                    actions,
                    hints,
                    if ring { 0i32 } else { -1i32 },
                ),
            )
            .ok()?;
        reply.body().deserialize::<u32>().ok()
    }
    /// Announces what has not been announced; returns the entries done.
    fn announce(&mut self, state: &State) -> (Vec<Key>, Vec<Key>) {
        let (mut rang, mut lost) = (Vec::new(), Vec::new());
        for (entries, ring, done) in [
            (&state.ringing, true, &mut rang),
            (&state.missed, false, &mut lost),
        ] {
            for r in entries.iter().filter(|r| !r.notified) {
                let key = (r.id, r.at as u64);
                let tried = self.tries.entry(key).or_insert(0);
                if *tried >= 3 {
                    // No server answered three times: stop asking, keep it in the card.
                    done.push((r.id, r.at.to_bits()));
                    continue;
                }
                *tried += 1;
                let summary = if ring {
                    format!("Alarma {}", r.time)
                } else {
                    format!("Alarma perdida {}", r.time)
                };
                // The server renders markup: a label is text, never tags.
                let label = escape_markup(&r.label);
                let body = match (label.is_empty(), ring) {
                    (false, true) => label,
                    (true, true) => "Es la hora".to_owned(),
                    (false, false) => format!("{label}: el equipo estaba apagado o suspendido"),
                    (true, false) => "El equipo estaba apagado o suspendido".to_owned(),
                };
                if let Some(id) = self.call(&summary, &body, ring, DEFAULT_SNOOZE_MINUTES) {
                    if ring && let Ok(mut ids) = self.ours.lock() {
                        ids.insert(id);
                    }
                    done.push((r.id, r.at.to_bits()));
                }
            }
        }
        (rang, lost)
    }
    /// Closes the cards of what no longer rings (answered from the shell or the CLI).
    fn close_all(&mut self) {
        let ids: Vec<u32> = self
            .ours
            .lock()
            .map(|mut ids| ids.drain().collect())
            .unwrap_or_default();
        if let Some(connection) = self.connection.clone() {
            for id in ids {
                let _ = connection.call_method(
                    Some(NOTIFICATIONS),
                    NOTIFICATIONS_PATH,
                    Some(NOTIFICATIONS),
                    "CloseNotification",
                    &(id,),
                );
            }
        }
    }
    fn open(&self) -> bool {
        self.ours.lock().is_ok_and(|ids| !ids.is_empty())
    }
}

// ----------------------------------------------------------------- daemon

fn installed_helper() -> PathBuf {
    PathBuf::from(env::var_os("HOME").unwrap_or_default()).join(".local/bin/cortetsu-alarm")
}
fn answer(key: &str) {
    let key = key.to_owned();
    let _ = mutate(move |s, time| match key.as_str() {
        "snooze" => snooze(s.clone(), DEFAULT_SNOOZE_MINUTES, time).or(Ok(s)),
        _ => Ok(dismiss(s)),
    });
}
/// Seconds until the daemon has to look again: the next alarm, at most 30 s
/// away (a wall clock that jumps, a resume from suspend) and never a busy loop.
fn sleep_for(state: &State, now: f64) -> f64 {
    let next = state
        .alarms
        .iter()
        .map(|a| a.next_fire)
        .filter(|t| *t > 0.0)
        .fold(f64::INFINITY, f64::min);
    (next - now).clamp(0.25, 30.0)
}
fn daemon() -> Result<i32> {
    let mut guard = match lock(&sibling("alarm-daemon.lock"), true) {
        Ok(v) => v,
        Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => return Ok(0),
        Err(e) => return Err(e.into()),
    };
    let mut signals = signal_hook::iterator::Signals::new([signal_hook::consts::SIGUSR1])?;
    let (tx, rx) = mpsc::channel();
    let signal_tx = tx.clone();
    thread::spawn(move || {
        for _ in signals.forever() {
            if signal_tx.send(()).is_err() {
                break;
            }
        }
    });
    guard.seek(SeekFrom::Start(0))?;
    guard.set_len(0)?;
    writeln!(guard, "{}", std::process::id())?;
    guard.flush()?;
    let action_tx = tx.clone();
    let mut notifier = Notifier::new(Arc::new(move |key| {
        answer(key);
        let _ = action_tx.send(());
    }));
    loop {
        let current = {
            let _l = lock(&sibling("alarm-state.lock"), false)?;
            settle(now())?
        };
        // Outside the lock: a slow notification server must not hold the CLI.
        let (rang, lost) = notifier.announce(&current);
        let current = if rang.is_empty() && lost.is_empty() {
            current
        } else {
            let _l = lock(&sibling("alarm-state.lock"), false)?;
            let mut latest = settle(now())?;
            for r in latest.ringing.iter_mut() {
                r.notified |= rang.contains(&(r.id, r.at.to_bits()));
            }
            for r in latest.missed.iter_mut() {
                r.notified |= lost.contains(&(r.id, r.at.to_bits()));
            }
            json_save(&path(), &to_value(&latest))?;
            latest
        };
        if current.ringing.is_empty() && notifier.open() {
            notifier.close_all();
        }
        // The shared tick keeps counting while the machine is suspended.
        crate::pomodoro::boottime_tick(tx.clone(), sleep_for(&current, now()));
        if rx.recv().is_err() {
            break;
        }
        // Adopt a newly installed helper without a shell reload; same PID.
        let installed = installed_helper();
        if let Ok(running) = env::current_exe()
            && crate::pomodoro::replaced(&running, &installed)
        {
            use std::os::unix::process::CommandExt;
            drop(guard);
            let error = std::process::Command::new(&installed).arg("daemon").exec();
            return Err(error.into());
        }
    }
    Ok(0)
}

// -------------------------------------------------------------------- CLI

struct AddArgs {
    time: String,
    days: Vec<u8>,
    label: String,
}
fn parse_add(args: &[String]) -> std::result::Result<AddArgs, Fail> {
    let (mut time, mut days, mut once, mut label) = (None, None, false, None);
    let mut it = args.iter();
    while let Some(arg) = it.next() {
        let (flag, inline) = match arg.split_once('=') {
            Some((f, v)) if f.starts_with("--") => (f, Some(v.to_owned())),
            _ => (arg.as_str(), None),
        };
        match flag {
            "--once" if inline.is_none() => {
                if once {
                    return Err("«--once» está repetido".to_owned());
                }
                once = true;
            }
            "--days" | "--label" => {
                let value = inline
                    .or_else(|| it.next().cloned())
                    .ok_or_else(|| format!("«{flag}» necesita un valor"))?;
                let slot = if flag == "--days" {
                    &mut days
                } else {
                    &mut label
                };
                if slot.replace(value).is_some() {
                    return Err(format!("«{flag}» está repetido"));
                }
            }
            f if f.starts_with("--") => return Err(format!("Opción desconocida «{f}». {USAGE}")),
            _ if time.is_none() => time = Some(arg.clone()),
            _ => return Err(format!("Sobra «{arg}». {USAGE}")),
        }
    }
    if once && days.is_some() {
        return Err("«--once» y «--days» no se pueden combinar".to_owned());
    }
    let time = time.ok_or_else(|| format!("Falta la hora. {USAGE}"))?;
    Ok(AddArgs {
        time: parse_time(&time)?,
        // Neither option: every day.
        days: match (once, days) {
            (true, _) => Vec::new(),
            (false, Some(d)) => parse_days(&d)?,
            (false, None) => (1..=7).collect(),
        },
        label: parse_label(&label.unwrap_or_default())?,
    })
}
fn one_id(args: &[String]) -> std::result::Result<u32, Fail> {
    match args {
        [id] => parse_id(id),
        _ => Err(format!("Indica el número de la alarma. {USAGE}")),
    }
}
fn fail(message: &str) -> Result<i32> {
    eprintln!("{message}");
    Ok(2)
}
pub fn main(args: &[String]) -> Result<i32> {
    let command = args.first().map(String::as_str).unwrap_or("list");
    let rest = args.get(1..).unwrap_or_default();
    match command {
        "daemon" => return daemon(),
        "wake" => {
            wake();
            return Ok(0);
        }
        "list" if rest.is_empty() => {
            let _l = lock(&sibling("alarm-state.lock"), false)?;
            emit(&to_value(&settle(now())?))?;
            return Ok(0);
        }
        "list" => return fail(&format!("«list» no admite argumentos. {USAGE}")),
        _ => {}
    }
    match run(command, rest)? {
        Err(message) => fail(&message),
        Ok((state, added)) => {
            let mut out = to_value(&state);
            if let Some(id) = added {
                out["added"] = json!(id);
            }
            emit(&out)?;
            Ok(0)
        }
    }
}
/// The state-changing commands. The inner error is a validation message.
fn run(command: &str, rest: &[String]) -> Result<std::result::Result<(State, Option<u32>), Fail>> {
    let plain = |r: Result<std::result::Result<State, Fail>>| r.map(|r| r.map(|s| (s, None)));
    Ok(match command {
        "add" => match parse_add(rest) {
            Ok(a) => {
                let mut added = 0;
                let state = mutate(|s, time| {
                    let (s, id) = add(s, &a.time, a.days.clone(), &a.label, time)?;
                    added = id;
                    Ok(s)
                })?;
                state.map(|s| (s, Some(added)))
            }
            Err(e) => Err(e),
        },
        "remove" | "enable" | "disable" => match one_id(rest) {
            Ok(id) => plain(mutate(move |s, time| match command {
                "remove" => remove(s, id),
                "enable" => set_enabled(s, id, true, time),
                _ => set_enabled(s, id, false, time),
            }))?,
            Err(e) => Err(e),
        },
        "snooze" => match match rest {
            [] => Ok(DEFAULT_SNOOZE_MINUTES),
            [m] => parse_snooze(m),
            _ => Err(format!("Sobran argumentos. {USAGE}")),
        } {
            Ok(minutes) => plain(mutate(move |s, time| snooze(s, minutes, time)))?,
            Err(e) => Err(e),
        },
        "dismiss" if rest.is_empty() => plain(mutate(|s, _| Ok(dismiss(s))))?,
        "dismiss" => Err(format!("«dismiss» no admite argumentos. {USAGE}")),
        _ => Err(format!("Orden desconocida «{command}». {USAGE}")),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use chrono::{DateTime, FixedOffset, LocalResult, NaiveDateTime, Timelike, Utc};

    /// A zone with an explicit list of offset changes, so the DST cases need
    /// no tz database: (UTC instant of the change, offset in seconds after it).
    #[derive(Clone, Debug)]
    struct Zone(Vec<(i64, i32)>);
    impl Zone {
        fn offset_at(&self, utc: i64) -> i32 {
            self.0
                .iter()
                .rev()
                .find(|(t, _)| *t <= utc)
                .map_or(self.0[0].1, |(_, o)| *o)
        }
    }
    impl TimeZone for Zone {
        type Offset = FixedOffset;
        fn from_offset(offset: &FixedOffset) -> Self {
            Zone(vec![(i64::MIN, offset.local_minus_utc())])
        }
        fn offset_from_local_date(&self, local: &NaiveDate) -> LocalResult<FixedOffset> {
            self.offset_from_local_datetime(&local.and_hms_opt(12, 0, 0).unwrap())
        }
        fn offset_from_local_datetime(&self, local: &NaiveDateTime) -> LocalResult<FixedOffset> {
            let wall = local.and_utc().timestamp();
            let mut offsets: Vec<i32> = self.0.iter().map(|(_, o)| *o).collect();
            offsets.sort_unstable();
            offsets.dedup();
            let mut valid: Vec<i32> = offsets
                .into_iter()
                .filter(|o| self.offset_at(wall - i64::from(*o)) == *o)
                .collect();
            // Earliest instant first = the largest offset.
            valid.sort_unstable_by(|a, b| b.cmp(a));
            let fixed = |o: i32| FixedOffset::east_opt(o).unwrap();
            match valid[..] {
                [] => LocalResult::None,
                [one] => LocalResult::Single(fixed(one)),
                [a, b, ..] => LocalResult::Ambiguous(fixed(a), fixed(b)),
            }
        }
        fn offset_from_utc_date(&self, utc: &NaiveDate) -> FixedOffset {
            self.offset_from_utc_datetime(&utc.and_hms_opt(12, 0, 0).unwrap())
        }
        fn offset_from_utc_datetime(&self, utc: &NaiveDateTime) -> FixedOffset {
            FixedOffset::east_opt(self.offset_at(utc.and_utc().timestamp())).unwrap()
        }
    }
    fn at(y: i32, mo: u32, d: u32, h: u32, mi: u32) -> f64 {
        Utc.with_ymd_and_hms(y, mo, d, h, mi, 0)
            .unwrap()
            .timestamp() as f64
    }
    fn utc() -> Zone {
        Zone(vec![(i64::MIN, 0)])
    }
    /// New York 2026: -5 h, -4 h from 2026-03-08 07:00Z, -5 h from 2026-11-01 06:00Z.
    fn new_york() -> Zone {
        Zone(vec![
            (i64::MIN, -5 * 3600),
            (at(2026, 3, 8, 7, 0) as i64, -4 * 3600),
            (at(2026, 11, 1, 6, 0) as i64, -5 * 3600),
        ])
    }
    fn local(tz: &Zone, t: f64) -> DateTime<FixedOffset> {
        tz.timestamp_opt(t as i64, 0).unwrap().fixed_offset()
    }
    fn state_with(alarms: Vec<Alarm>) -> State {
        State {
            next_id: 100,
            alarms,
            ..State::default()
        }
    }
    fn alarm(id: u32, time: &str, days: &[u8], armed: f64) -> Alarm {
        Alarm {
            id,
            time: time.to_owned(),
            days: days.to_vec(),
            label: String::new(),
            enabled: true,
            armed_at: armed,
            snooze_until: 0.0,
            next_fire: 0.0,
        }
    }

    #[test]
    fn time_parser_is_strict() {
        assert_eq!(parse_time("07:30").unwrap(), "07:30");
        assert_eq!(parse_time(" 7:05 ").unwrap(), "07:05");
        assert_eq!(parse_time("00:00").unwrap(), "00:00");
        assert_eq!(parse_time("23:59").unwrap(), "23:59");
        for bad in [
            "", "7", "730", "24:00", "07:60", "7:5", "07:5", "007:30", "ab:cd", "07:30:00",
            "-1:30", "07.30", " : ", "7 :30",
        ] {
            let e = parse_time(bad).expect_err(bad);
            assert!(e.contains("HH:MM"), "{bad}: {e}");
        }
    }
    #[test]
    fn days_parser_takes_names_groups_and_accents() {
        assert_eq!(parse_days("lun,mie,vie").unwrap(), vec![1, 3, 5]);
        assert_eq!(parse_days("Dom, Sáb").unwrap(), vec![6, 7]);
        assert_eq!(parse_days("miércoles").unwrap(), vec![3]);
        assert_eq!(parse_days("laborables").unwrap(), vec![1, 2, 3, 4, 5]);
        assert_eq!(parse_days("finde").unwrap(), vec![6, 7]);
        assert_eq!(parse_days("diario").unwrap().len(), 7);
        for bad in [
            "",
            "lun,lun",
            "xyz",
            "lun,,mar",
            "lun,",
            "8",
            "laborables,finde",
        ] {
            assert!(parse_days(bad).is_err(), "{bad}");
        }
        assert!(parse_days("lun,lun").unwrap_err().contains("repetido"));
    }
    #[test]
    fn small_parsers_reject_nonsense() {
        assert_eq!(parse_id("3").unwrap(), 3);
        for bad in ["0", "-1", "a", "", "1.5", "+2"] {
            assert!(parse_id(bad).is_err(), "{bad}");
        }
        assert_eq!(parse_snooze("9").unwrap(), 9);
        assert_eq!(parse_snooze("120").unwrap(), 120);
        for bad in ["0", "121", "-3", "x", "", "1.5"] {
            assert!(parse_snooze(bad).is_err(), "{bad}");
        }
        assert!(parse_label(&"x".repeat(61)).is_err());
        assert!(parse_label("a\nb").is_err());
        assert_eq!(parse_label("  Despertar ").unwrap(), "Despertar");
    }

    #[test]
    fn next_occurrence_follows_weekdays() {
        let tz = utc();
        // Friday 2026-12-18 22:00 UTC.
        let friday = at(2026, 12, 18, 22, 0);
        // Mon/Wed/Fri 07:30: the next is Monday the 21st.
        let t = next_occurrence(&tz, "07:30", &[1, 3, 5], friday).unwrap();
        assert_eq!(t, at(2026, 12, 21, 7, 30));
        // Later the same day when the time is still ahead.
        let t = next_occurrence(&tz, "23:00", &[5], friday).unwrap();
        assert_eq!(t, at(2026, 12, 18, 23, 0));
        // Exactly now is not "after": the same weekday next week.
        let t = next_occurrence(&tz, "22:00", &[5], friday).unwrap();
        assert_eq!(t, at(2026, 12, 25, 22, 0));
        // No weekday filter: tomorrow, then today if still ahead.
        assert_eq!(
            next_occurrence(&tz, "07:00", &[], friday).unwrap(),
            at(2026, 12, 19, 7, 0)
        );
        // A single weekday seven days on, and across the year.
        assert_eq!(
            next_occurrence(&tz, "00:00", &[4], at(2026, 12, 31, 0, 0)).unwrap(),
            at(2027, 1, 7, 0, 0)
        );
        assert_eq!(next_occurrence(&tz, "bad", &[], 0.0), None);
        assert_eq!(next_occurrence(&tz, "07:00", &[], f64::NAN), None);
    }
    #[test]
    fn local_time_is_wall_time_in_the_zone() {
        // 07:30 in New York is 12:30Z in winter and 11:30Z in summer.
        let tz = new_york();
        let winter = next_occurrence(&tz, "07:30", &[], at(2026, 1, 10, 0, 0)).unwrap();
        assert_eq!(winter, at(2026, 1, 10, 12, 30));
        let summer = next_occurrence(&tz, "07:30", &[], at(2026, 7, 10, 0, 0)).unwrap();
        assert_eq!(summer, at(2026, 7, 10, 11, 30));
        // The wall time holds across the change: Sat 06:30 -> Mon 07:30 local.
        let sat = at(2026, 3, 7, 12, 0);
        let mon = next_occurrence(&tz, "07:30", &[1], sat).unwrap();
        assert_eq!(local(&tz, mon).format("%a %H:%M").to_string(), "Mon 07:30");
    }
    #[test]
    fn dst_gap_rings_when_the_gap_ends() {
        // 2026-03-08 02:30 does not exist in New York (02:00 jumps to 03:00).
        let tz = new_york();
        let before = at(2026, 3, 8, 5, 0); // 00:00 local, EST
        let t = next_occurrence(&tz, "02:30", &[], before).unwrap();
        assert_eq!(
            local(&tz, t).format("%Y-%m-%d %H:%M").to_string(),
            "2026-03-08 03:00"
        );
        // The very first instant after the gap, not a day late.
        assert_eq!(t, at(2026, 3, 8, 7, 0));
        // An alarm at 03:15 on that day is unaffected.
        let t = next_occurrence(&tz, "03:15", &[], before).unwrap();
        assert_eq!(t, at(2026, 3, 8, 7, 15));
    }
    #[test]
    fn dst_fold_rings_once() {
        // 2026-11-01 01:30 happens twice (05:30Z EDT, 06:30Z EST).
        let tz = new_york();
        let before = at(2026, 11, 1, 3, 0); // 23:00 local the day before
        let first = next_occurrence(&tz, "01:30", &[], before).unwrap();
        assert_eq!(first, at(2026, 11, 1, 5, 30));
        // Armed at the first ring (as `advance` does): the next one is tomorrow,
        // not the repeated 01:30 an hour later.
        let again = next_occurrence(&tz, "01:30", &[], first).unwrap();
        assert_eq!(again, at(2026, 11, 2, 6, 30));
    }
    #[test]
    fn zone_change_moves_the_alarm() {
        let armed = at(2026, 6, 1, 0, 0);
        let mut s = state_with(vec![alarm(1, "07:00", &[], armed)]);
        s = advance(s, armed, &utc());
        assert_eq!(s.alarms[0].next_fire, at(2026, 6, 1, 7, 0));
        // The machine moves five hours west: the same stored alarm is 07:00 there.
        let west = Zone(vec![(i64::MIN, -5 * 3600)]);
        s = advance(s, armed, &west);
        assert_eq!(s.alarms[0].next_fire, at(2026, 6, 1, 12, 0));
    }

    #[test]
    fn due_alarm_rings_once_and_one_time_alarms_turn_off() {
        let tz = utc();
        let armed = at(2026, 12, 18, 6, 0);
        let mut s = state_with(vec![
            alarm(1, "07:00", &[], armed),
            alarm(2, "07:00", &[1, 2, 3, 4, 5, 6, 7], armed),
        ]);
        s.alarms[0].label = "Despertar".to_owned();
        let early = advance(s.clone(), at(2026, 12, 18, 6, 59), &tz);
        assert!(early.ringing.is_empty());
        let rung = advance(s, at(2026, 12, 18, 7, 0), &tz);
        assert_eq!(rung.ringing.len(), 2);
        assert_eq!(rung.ringing[0].label, "Despertar");
        assert!(!rung.ringing[0].notified);
        let (one, daily) = (&rung.alarms[0], &rung.alarms[1]);
        assert!(!one.enabled && one.next_fire == 0.0, "one-time turns off");
        assert!(daily.enabled && daily.next_fire == at(2026, 12, 19, 7, 0));
        // Settling again changes nothing: it rings once.
        assert_eq!(advance(rung.clone(), at(2026, 12, 18, 7, 1), &tz), rung);
    }
    #[test]
    fn suspension_rings_within_grace_and_marks_the_rest_missed() {
        let tz = utc();
        let armed = at(2026, 12, 18, 6, 0);
        let s = state_with(vec![alarm(1, "07:00", &[1, 2, 3, 4, 5, 6, 7], armed)]);
        // Woke 9 minutes 59 s late: rings.
        let woke = advance(s.clone(), at(2026, 12, 18, 7, 9) + 59.0, &tz);
        assert_eq!((woke.ringing.len(), woke.missed.len()), (1, 0));
        // Woke 10 minutes 1 s late: lost, and it is still armed for tomorrow.
        let late = advance(s.clone(), at(2026, 12, 18, 7, 10) + 1.0, &tz);
        assert_eq!((late.ringing.len(), late.missed.len()), (0, 1));
        assert_eq!(late.missed[0].time, "07:00");
        assert_eq!(late.alarms[0].next_fire, at(2026, 12, 19, 7, 0));
        // Three days asleep: one missed entry, not three.
        let days = advance(s, at(2026, 12, 21, 12, 0), &tz);
        assert_eq!(days.missed.len(), 1);
        assert_eq!(days.alarms[0].next_fire, at(2026, 12, 22, 7, 0));
        // A one-time alarm that was missed turns off too.
        let once = advance(
            state_with(vec![alarm(1, "07:00", &[], armed)]),
            at(2026, 12, 18, 12, 0),
            &tz,
        );
        assert!(!once.alarms[0].enabled && once.missed.len() == 1);
    }
    #[test]
    fn clock_set_back_does_not_delay_alarms() {
        let tz = utc();
        // armedAt is in the future of a clock that was corrected back a day.
        let s = state_with(vec![alarm(
            1,
            "07:00",
            &[1, 2, 3, 4, 5, 6, 7],
            at(2026, 12, 20, 0, 0),
        )]);
        let s = advance(s, at(2026, 12, 18, 12, 0), &tz);
        assert_eq!(s.alarms[0].armed_at, at(2026, 12, 18, 12, 0));
        assert_eq!(s.alarms[0].next_fire, at(2026, 12, 19, 7, 0));
    }

    #[test]
    fn snooze_rings_again_and_survives_a_one_time_alarm() {
        let tz = utc();
        let armed = at(2026, 12, 18, 6, 0);
        let s = advance(
            state_with(vec![alarm(1, "07:00", &[], armed)]),
            at(2026, 12, 18, 7, 0),
            &tz,
        );
        assert_eq!(s.ringing.len(), 1);
        let t0 = at(2026, 12, 18, 7, 0) + 5.0;
        let s = snooze(s, 9, t0).unwrap();
        assert!(s.ringing.is_empty());
        assert_eq!(s.alarms[0].snooze_until, t0 + 540.0);
        let s = advance(s, t0 + 1.0, &tz);
        assert_eq!(
            s.alarms[0].next_fire,
            t0 + 540.0,
            "off but waiting for the snooze"
        );
        assert!(s.ringing.is_empty());
        let s = advance(s, t0 + 540.0, &tz);
        assert_eq!(s.ringing.len(), 1);
        assert_eq!(s.alarms[0].snooze_until, 0.0);
        assert!(!s.alarms[0].enabled);
        // Nothing rings: snooze is an error, dismiss is not.
        let quiet = dismiss(s);
        assert!(
            snooze(quiet.clone(), 9, t0)
                .unwrap_err()
                .contains("ninguna alarma")
        );
        assert_eq!(dismiss(quiet.clone()), quiet);
    }
    #[test]
    fn snooze_past_the_grace_is_missed_and_a_stale_snooze_is_dropped() {
        let tz = utc();
        let mut s = state_with(vec![alarm(
            1,
            "07:00",
            &[1, 2, 3, 4, 5, 6, 7],
            at(2026, 12, 18, 7, 1),
        )]);
        s.alarms[0].snooze_until = at(2026, 12, 18, 7, 10);
        let late = advance(s.clone(), at(2026, 12, 18, 9, 0), &tz);
        assert_eq!((late.ringing.len(), late.missed.len()), (0, 1));
        // The clock jumped back a day: a snooze set far ahead is cancelled.
        let back = advance(s, at(2026, 12, 17, 0, 0), &tz);
        assert_eq!(back.alarms[0].snooze_until, 0.0);
    }
    #[test]
    fn disable_enable_remove_and_limits() {
        let tz = utc();
        let armed = at(2026, 12, 18, 6, 0);
        let s = advance(
            state_with(vec![alarm(1, "07:00", &[1, 2, 3, 4, 5, 6, 7], armed)]),
            at(2026, 12, 18, 7, 0),
            &tz,
        );
        // Disabling stops the ring and the schedule.
        let off = advance(
            set_enabled(s.clone(), 1, false, at(2026, 12, 18, 7, 1)).unwrap(),
            at(2026, 12, 18, 7, 1),
            &tz,
        );
        assert!(off.ringing.is_empty() && off.alarms[0].next_fire == 0.0);
        // Enabling after the hour does not ring late for today.
        let on = advance(
            set_enabled(off, 1, true, at(2026, 12, 18, 9, 0)).unwrap(),
            at(2026, 12, 18, 9, 0),
            &tz,
        );
        assert!(on.ringing.is_empty());
        assert_eq!(on.alarms[0].next_fire, at(2026, 12, 19, 7, 0));
        assert!(
            set_enabled(on.clone(), 9, true, 0.0)
                .unwrap_err()
                .contains("No existe")
        );
        assert!(remove(on.clone(), 9).is_err());
        let gone = remove(s, 1).unwrap();
        assert!(gone.alarms.is_empty() && gone.ringing.is_empty());
        // Adding: ids never repeat after a removal, the list is capped.
        let (a, id1) = add(gone, "08:00", vec![], "x", 0.0).unwrap();
        let (a, id2) = add(a, "06:00", vec![1], "", 0.0).unwrap();
        assert_eq!((id1, id2), (100, 101));
        assert_eq!(a.alarms[0].time, "06:00", "sorted by time");
        let mut full = a;
        for _ in 0..MAX_ALARMS - 2 {
            full = add(full, "09:00", vec![], "", 0.0).unwrap().0;
        }
        assert!(
            add(full, "09:00", vec![], "", 0.0)
                .unwrap_err()
                .contains("demasiadas")
        );
    }

    #[test]
    fn old_and_damaged_state_loads() {
        // A file with only the essentials: no armedAt, nextId, label or ring lists.
        let old = json!({"alarms":[{"id":2,"time":"6:05","days":[5,1,1,9]}]});
        let s = normalize(&old, 1000.0);
        assert_eq!(s.alarms.len(), 1);
        assert_eq!(
            (s.alarms[0].time.as_str(), s.alarms[0].days.clone()),
            ("06:05", vec![1, 5])
        );
        assert!(s.alarms[0].enabled);
        assert_eq!(s.alarms[0].armed_at, 1000.0);
        assert_eq!(s.next_id, 3);
        // Garbage in every field degrades one alarm at a time.
        let damaged = json!({
        "nextId": "x", "ringing": 5, "missed": [{"id":-1}, "str"],
        "alarms": [
            {"id":1,"time":"99:99"}, {"id":0,"time":"07:00"}, "x", null,
            {"id":3,"time":"07:00","enabled":"yes","armedAt":"never","snoozeUntil":-4,"label":"a\nb","days":"lun"},
            {"id":3,"time":"08:00"},
            {"id":4,"time":"09:00","label":"y".repeat(500)}
        ]});
        let s = normalize(&damaged, 50.0);
        let ids: Vec<u32> = s.alarms.iter().map(|a| a.id).collect();
        assert_eq!(ids, vec![3, 4], "bad and duplicate ids are dropped");
        assert_eq!(s.alarms[0].label, "ab");
        assert!(s.alarms[0].days.is_empty() && s.alarms[0].enabled);
        assert_eq!(
            (s.alarms[0].armed_at, s.alarms[0].snooze_until),
            (50.0, 0.0)
        );
        assert_eq!(s.alarms[1].label.chars().count(), LABEL_MAX);
        assert!(s.ringing.is_empty() && s.missed.is_empty());
        assert_eq!(
            normalize(&json!([1, 2]), 0.0),
            State {
                next_id: 1,
                ..State::default()
            }
        );
        // A round trip keeps everything.
        let tz = utc();
        let s = advance(state_with(vec![alarm(7, "07:00", &[2], 5.0)]), 6.0, &tz);
        // `nextFire` is derived, so it is recomputed rather than read.
        assert_eq!(
            to_value(&advance(normalize(&to_value(&s), 6.0), 6.0, &tz)),
            to_value(&s)
        );
    }
    #[test]
    fn answered_ringing_is_cleaned() {
        let tz = utc();
        let armed = at(2026, 12, 18, 6, 0);
        let s = advance(
            state_with(vec![alarm(1, "07:00", &[1, 2, 3, 4, 5, 6, 7], armed)]),
            at(2026, 12, 18, 7, 0),
            &tz,
        );
        // Never answered: it stops being "ringing" after an hour.
        assert!(
            advance(s.clone(), at(2026, 12, 18, 7, 59), &tz)
                .ringing
                .len()
                == 1
        );
        assert!(
            advance(s.clone(), at(2026, 12, 18, 8, 1), &tz)
                .ringing
                .is_empty()
        );
        // A ring whose alarm was deleted by hand in the file goes with it.
        let mut orphan = s;
        orphan.alarms.clear();
        assert!(
            advance(orphan, at(2026, 12, 18, 7, 1), &tz)
                .ringing
                .is_empty()
        );
    }
    #[test]
    fn add_arguments() {
        let v = |a: &[&str]| parse_add(&a.iter().map(|s| (*s).to_owned()).collect::<Vec<_>>());
        let a = v(&["7:30"]).unwrap();
        assert_eq!(
            (a.time.as_str(), a.days.len(), a.label.as_str()),
            ("07:30", 7, "")
        );
        let a = v(&["07:30", "--days", "lun,vie", "--label", "Gimnasio"]).unwrap();
        assert_eq!((a.days, a.label.as_str()), (vec![1, 5], "Gimnasio"));
        let a = v(&["--label=Té", "08:00", "--once"]).unwrap();
        assert!(a.days.is_empty() && a.label == "Té");
        for bad in [
            &[][..],
            &["--once"],
            &["07:30", "--once", "--days", "lun"],
            &["07:30", "--days"],
            &["07:30", "--days", "x"],
            &["07:30", "--days", "lun", "--days", "mar"],
            &["07:30", "--once", "--once"],
            &["07:30", "08:00"],
            &["07:30", "--zzz"],
            &["25:00"],
            &["07:30", "--label", &"x".repeat(61)],
        ] {
            assert!(v(bad).is_err(), "{bad:?}");
        }
    }
    #[test]
    fn labels_cannot_inject_markup() {
        assert_eq!(
            escape_markup("<b>a</b> & <img src=x>"),
            "&lt;b&gt;a&lt;/b&gt; &amp; &lt;img src=x&gt;"
        );
        assert_eq!(escape_markup("plain"), "plain");
    }
    #[test]
    fn sleep_is_bounded() {
        let tz = utc();
        let s = advance(
            state_with(vec![alarm(1, "07:00", &[], at(2026, 12, 18, 6, 0))]),
            at(2026, 12, 18, 6, 0),
            &tz,
        );
        assert_eq!(sleep_for(&s, at(2026, 12, 18, 6, 0)), 30.0);
        assert_eq!(sleep_for(&s, at(2026, 12, 18, 6, 59) + 50.0), 10.0);
        assert_eq!(sleep_for(&s, at(2026, 12, 18, 7, 0)), 0.25);
        assert_eq!(sleep_for(&State::default(), 0.0), 30.0);
    }
    #[test]
    fn real_local_zone_agrees_with_the_model() {
        // `Local` follows the machine's zone; whatever it is, the result is a
        // future instant on the requested wall time.
        let now = now();
        let t = next_occurrence(&Local, "07:30", &[], now).unwrap();
        assert!(t > now && t <= now + 25.0 * 3600.0 + 1.0);
        let wall = Local.timestamp_opt(t as i64, 0).unwrap();
        assert_eq!((wall.hour(), wall.minute()), (7, 30));
    }
}
