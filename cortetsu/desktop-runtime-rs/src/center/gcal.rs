//! The `calendar` section: session, range, create, delete and free slots.
use super::google::{self, CALENDAR, Need, Session, account_of, segment};
use super::{Args, Fail, Outcome, Prepared, Task, clean, digest, phrase, when};
use crate::{
    calendar::{oauth, timezone},
    common::{self, json_load, preferences_object},
};
use chrono::{DateTime, Days, Local, NaiveDate, TimeZone};
use serde_json::{Map, Value, json};

/// ponytail: events of one `range`; 42 days of a person stay far below.
const MOST: usize = 5000;
const SLOTS: usize = 5;
/// ponytail: how far ahead `slots` looks.
const AHEAD: u64 = 90;

fn signed_in(state: &Value) -> Result<bool, Fail> {
    let expired = state["expiredAt"]
        .as_f64()
        .is_some_and(|dead| dead > state["issuedAt"].as_f64().unwrap_or(0.0));
    let stored = oauth::secret_get().map_err(|e| google::oauth_fail(&e))?;
    Ok(stored.is_some() && !expired)
}

/// From what is stored; no network.
fn status() -> Outcome {
    let state = google::state();
    let signed = signed_in(&state)?;
    let scopes = google::granted(&state);
    let can = |need: Need| signed && need.met_by(&scopes);
    // A session from before the scopes were recorded says it through its cache.
    let tasks_seen = scopes.is_empty()
        && json_load(&common::cache().join("calendar-events.json"), json!({}))["tasksStatus"]
            == "ok";
    Ok(json!({
        "signedIn": signed,
        "account": if signed { state["account"].clone() } else { Value::Null },
        "canWrite": can(Need::Write),
        "canReadTasks": can(Need::TasksRead) || (signed && tasks_seen),
        "canWriteTasks": can(Need::TasksWrite),
    }))
}

/// The scopes to ask for: what reading needs, plus writing when asked, and
/// nothing of Tasks while that integration is off.
fn wanted(write: bool, tasks: bool) -> String {
    let mut names = vec!["calendar.events.readonly", "calendar.calendarlist.readonly"];
    if write {
        names.push("calendar.events.owned");
    }
    if tasks {
        names.push(if write { "tasks" } else { "tasks.readonly" });
    }
    names
        .iter()
        .map(|name| format!("https://www.googleapis.com/auth/{name}"))
        .collect::<Vec<_>>()
        .join(" ")
}

fn authorize(write: bool) -> Outcome {
    let action = if write {
        "authorize:write"
    } else {
        "authorize:read"
    };
    let again = |fail: Fail| fail.next("Volver a intentarlo", action);
    let client = google::client()?;
    let preferences =
        preferences_object(&common::config().join("cortetsu/preferences.json")).unwrap_or_default();
    let tasks = super::integration_enabled(&preferences, "INT-PROD-02");
    let previous = google::granted(&google::state());
    let grant = oauth::consent(&client, &wanted(write, tasks)).map_err(|e| {
        let fail = google::oauth_fail(&e);
        if matches!(e.code, "secret_service_unavailable") {
            fail
        } else {
            again(fail)
        }
    })?;
    // The old session is only replaced by one that can do at least as much.
    let granted = google::words(&grant.scopes);
    let lost = [Need::Write, Need::TasksRead, Need::TasksWrite]
        .iter()
        .any(|need| need.met_by(&previous) && !need.met_by(&granted));
    let alive = || {
        oauth::secret_get().ok().flatten().is_some_and(
            |old| !matches!(oauth::refresh(&client, &old), Err(e) if e.code == "auth_expired"),
        )
    };
    if !Need::List.met_by(&granted) || !Need::Read.met_by(&granted) || (lost && alive()) {
        return Err(again(Fail::new(
            "scope_missing",
            "No concediste todos los permisos necesarios; la sesión anterior sigue igual",
        )));
    }
    oauth::store(&grant).map_err(|e| google::oauth_fail(&e))?;
    google::forget_answers();
    // Who this is now; the next read says it if this one cannot.
    if let Ok(session) = google::session() {
        let _ = session.calendars();
    }
    status()
}

fn logout() -> Outcome {
    oauth::secret_clear().map_err(|_| {
        Fail::new(
            "failed",
            "El llavero no borró la sesión; sigues con la sesión iniciada",
        )
    })?;
    oauth::record_auth(json!({"scopes": [], "account": null}));
    google::forget_answers();
    status()
}

fn id_of(calendar: &Value) -> Result<&str, Fail> {
    calendar["id"].as_str().ok_or_else(Fail::bad)
}
/// Only calendars of one's own: `calendar.events.owned` reaches no other.
fn writable(calendar: &Value) -> bool {
    calendar["accessRole"] == "owner"
}
fn name_of(calendar: &Value) -> Value {
    ["summaryOverride", "summary", "id"]
        .iter()
        .map(|key| &calendar[*key])
        .find(|v| v.as_str().is_some_and(|s| !s.is_empty()))
        .cloned()
        .unwrap_or_default()
}
/// The calendars the calendar view shows.
fn chosen(calendars: &[Value]) -> Vec<bool> {
    let selection = json_load(
        &common::config().join("cortetsu/calendar-selection.json"),
        json!({}),
    );
    calendars
        .iter()
        .map(|c| match selection["enabled"].as_array() {
            Some(enabled) => enabled.contains(&c["id"]),
            None => c["selected"] == true || c["primary"] == true,
        })
        .collect()
}

fn bounds(raw: &Value) -> Option<(&str, &str, bool)> {
    let read = |key: &str| {
        let at = &raw[key];
        at["dateTime"].as_str().or_else(|| at["date"].as_str())
    };
    Some((
        read("start")?,
        read("end")?,
        raw["start"]["date"].is_string(),
    ))
}
fn event(raw: &Value, calendar: &Value) -> Option<Value> {
    let id = raw["id"].as_str()?;
    let (start, end, all_day) = bounds(raw)?;
    let text = |key: &str| raw[key].as_str().unwrap_or("");
    let title = Some(text("summary"))
        .filter(|t| !t.is_empty())
        .unwrap_or("(sin título)");
    Some(json!({
        "id": id, "calendarId": calendar["id"], "calendarName": name_of(calendar),
        "color": calendar["backgroundColor"].as_str().unwrap_or(""), "title": title,
        "start": start, "end": end, "allDay": all_day, "location": text("location"),
        "description": text("description"), "url": text("htmlLink"), "writable": writable(calendar),
        "ref": {"section": "calendar", "view": "event", "id": id, "calendarId": calendar["id"],
                "date": start.get(..10)},
    }))
}

fn events_url(calendar: &str) -> String {
    format!("{CALENDAR}/calendars/{}/events", segment(calendar))
}
/// The events of one calendar between two instants, as Google sends them.
fn raw_events(
    session: &Session,
    calendar: &str,
    from: &str,
    to: &str,
) -> Result<(Vec<Value>, bool), Fail> {
    let zone = timezone();
    let (mut items, cut) = session.pages(
        Need::Read,
        &events_url(calendar),
        &[
            ("singleEvents", "true"),
            ("showDeleted", "false"),
            ("orderBy", "startTime"),
            ("timeMin", from),
            ("timeMax", to),
            ("timeZone", &zone),
            ("maxResults", "2500"),
        ],
    )?;
    items.retain(|e| e["status"] != "cancelled");
    Ok((items, cut))
}

fn range(from: NaiveDate, days: u64) -> Outcome {
    let session = google::session()?;
    session.require(Need::Read)?;
    let start = when::day_start(&Local, from).ok_or_else(Fail::bad)?;
    let end = from
        .checked_add_days(Days::new(days))
        .and_then(|day| when::day_start(&Local, day))
        .ok_or_else(Fail::bad)?;
    let calendars = session.calendars()?;
    let chosen = chosen(&calendars);
    let (mut events, mut skipped, mut truncated) = (Vec::new(), Vec::new(), false);
    for (calendar, _) in calendars.iter().zip(&chosen).filter(|(_, on)| **on) {
        match raw_events(
            &session,
            id_of(calendar)?,
            &start.to_rfc3339(),
            &end.to_rfc3339(),
        ) {
            Ok((raw, cut)) => {
                truncated |= cut;
                events.extend(raw.iter().filter_map(|e| event(e, calendar)));
            }
            // One calendar that is gone or closed does not hide the others. Any
            // other failure is the read's: never an empty week as if it were true.
            Err(fail) if fail.code == "not_found" || fail.message == google::FORBIDDEN => skipped
                .push(json!({"id": calendar["id"], "name": name_of(calendar), "code": fail.code})),
            Err(fail) => return Err(fail),
        }
    }
    let key =
        |e: &Value| ["start", "calendarId", "id"].map(|k| e[k].as_str().unwrap_or("").to_owned());
    events.sort_by_cached_key(key);
    truncated |= events.len() > MOST;
    events.truncate(MOST);
    let calendars: Vec<Value> = calendars
        .iter()
        .zip(&chosen)
        .map(|(c, on)| {
            json!({"id": c["id"], "name": name_of(c), "color": c["backgroundColor"].as_str().unwrap_or(""),
                   "primary": c["primary"] == true, "writable": writable(c), "selected": on})
        })
        .collect();
    Ok(
        json!({"calendars": calendars, "events": events, "skipped": skipped,
              "truncated": truncated}),
    )
}

/// Free stretches of `minutes` between `now` and `before`, inside the hours of
/// each day, starting on a quarter. One per gap; days take turns.
fn free<Z: TimeZone>(
    now: &DateTime<Z>,
    before: &DateTime<Z>,
    minutes: i64,
    hours: (u32, u32),
    busy: &mut [(i64, i64)],
) -> Vec<(DateTime<Z>, DateTime<Z>)> {
    busy.sort_unstable();
    let zone = now.timezone();
    let quarter = |t: i64| (t + 899).div_euclid(900) * 900;
    let length = minutes * 60;
    let mut days: Vec<Vec<i64>> = Vec::new();
    let mut date = now.date_naive();
    while date <= before.date_naive() {
        let at = |hour: u32| match date.and_hms_opt(hour, 0, 0) {
            Some(wall) => when::local(&zone, wall),
            None => date
                .succ_opt()
                .and_then(|next| when::day_start(&zone, next)),
        };
        if let (Some(open), Some(close)) = (at(hours.0), at(hours.1)) {
            let mut free_from = quarter(open.timestamp().max(now.timestamp()));
            let close = close.timestamp().min(before.timestamp());
            let mut found = Vec::new();
            for &(from, to) in busy.iter().chain([&(close, close)]) {
                if free_from + length <= from.min(close) {
                    found.push(free_from);
                }
                if from >= close {
                    break;
                }
                free_from = free_from.max(quarter(to));
            }
            days.push(found);
        }
        let Some(next) = date.succ_opt() else { break };
        date = next;
    }
    let mut picked: Vec<i64> = (0..days.iter().map(Vec::len).max().unwrap_or(0))
        .flat_map(|turn| days.iter().filter_map(move |day| day.get(turn)))
        .take(SLOTS)
        .copied()
        .collect();
    picked.sort_unstable();
    picked
        .into_iter()
        .filter_map(|start| {
            let at = |t| DateTime::from_timestamp(t, 0).map(|d| d.with_timezone(&zone));
            Some((at(start)?, at(start + length)?))
        })
        .collect()
}

/// Whether an event takes the time: all-day ones, those marked free, the
/// working location and what was declined do not.
fn busy(raw: &Value) -> Option<(i64, i64)> {
    let declined = raw["attendees"]
        .as_array()
        .into_iter()
        .flatten()
        .any(|a| a["self"] == true && a["responseStatus"] == "declined");
    if declined || raw["transparency"] == "transparent" || raw["eventType"] == "workingLocation" {
        return None;
    }
    let at = |key: &str| DateTime::parse_from_rfc3339(raw[key]["dateTime"].as_str()?).ok();
    Some((at("start")?.timestamp(), at("end")?.timestamp()))
}

fn slots(before: DateTime<Local>, minutes: i64, hours: (u32, u32)) -> Outcome {
    let session = google::session()?;
    session.require(Need::Read)?;
    let now = Local::now();
    let horizon = now
        .checked_add_days(Days::new(AHEAD))
        .ok_or_else(Fail::bad)?;
    let truncated = before > horizon;
    let before = before.min(horizon);
    let mut taken = Vec::new();
    if before > now {
        let calendars = session.calendars()?;
        for (calendar, _) in calendars
            .iter()
            .zip(chosen(&calendars))
            .filter(|(_, on)| *on)
        {
            // A calendar that cannot be read would make busy time look free.
            let (raw, cut) = raw_events(
                &session,
                id_of(calendar)?,
                &now.to_rfc3339(),
                &before.to_rfc3339(),
            )?;
            if cut {
                return Err(Fail::new(
                    "failed",
                    "Hay demasiados eventos para buscar huecos; acorta el plazo",
                ));
            }
            taken.extend(raw.iter().filter_map(busy));
        }
    }
    let slots: Vec<Value> = free(&now, &before, minutes, hours, &mut taken)
        .iter()
        .map(|(start, end)| json!({"start": start.to_rfc3339(), "end": end.to_rfc3339()}))
        .collect();
    Ok(json!({"slots": slots, "truncated": truncated}))
}

struct Draft {
    title: String,
    /// Google's own `start` and `end` objects.
    start: Value,
    end: Value,
    location: String,
    description: String,
}
impl Draft {
    fn matches(&self, raw: &Value) -> bool {
        let same = |a: &Value, b: &Value| {
            let at = |v: &Value| DateTime::parse_from_rfc3339(v["dateTime"].as_str()?).ok();
            a["date"] == b["date"] && at(a) == at(b)
        };
        raw["summary"].as_str() == Some(&self.title)
            && same(&raw["start"], &self.start)
            && same(&raw["end"], &self.end)
            && raw["location"].as_str().unwrap_or("") == self.location
            && raw["description"].as_str().unwrap_or("") == self.description
    }
    fn when(&self) -> String {
        let text = |v: &Value| {
            v["dateTime"]
                .as_str()
                .or(v["date"].as_str())
                .unwrap_or("")
                .to_owned()
        };
        when::span(&text(&self.start), &text(&self.end))
    }
}

/// The calendar of `--calendar`, or the primary one.
fn target<'a>(calendars: &'a [Value], id: Option<&str>) -> Result<&'a Value, Fail> {
    let found = calendars
        .iter()
        .find(|c| match id {
            Some("primary") | None => c["primary"] == true,
            Some(id) => c["id"] == id,
        })
        .ok_or_else(|| Fail::new("not_found", "No existe ese calendario en tu cuenta"))?;
    if writable(found) {
        Ok(found)
    } else {
        Err(Fail::new(
            "failed",
            "Ese calendario no es tuyo; Cortetsu solo escribe en los propios",
        ))
    }
}

/// An event by id: `None` if the id is free, `cancelled` if it was deleted.
fn lookup(session: &Session, url: &str) -> Result<Option<Value>, Fail> {
    match session.request(Need::Read, "GET", url, None, None) {
        Ok(found) if found["id"].is_string() => Ok(Some(found)),
        Ok(_) => Err(Fail::bad()),
        Err((404, _)) => Ok(None),
        Err((410, _)) => Ok(Some(json!({"status": "cancelled"}))),
        Err((_, fail)) => Err(fail),
    }
}

fn create(draft: Draft, calendar: Option<String>) -> Result<Prepared, Fail> {
    let guard = google::write_lock()?;
    let session = google::session()?;
    session.require(Need::Write)?;
    let calendars = session.calendars()?;
    let account = account_of(&calendars)?;
    let calendar = target(&calendars, calendar.as_deref())?.clone();
    let calendar_id = id_of(&calendar)?.to_owned();
    // The id comes from what is asked, so asking twice finds the first one.
    // Google never frees the id of a deleted event: the next one is tried.
    let base = digest(&json!([
        account,
        calendar_id,
        draft.title,
        draft.start,
        draft.end,
        draft.location,
        draft.description
    ]));
    let mut pick = None;
    for n in 0..20 {
        let id = if n == 0 {
            base.clone()
        } else {
            format!("{base}{n}")
        };
        match lookup(&session, &format!("{}/{id}", events_url(&calendar_id)))? {
            None => pick = Some((id, None)),
            Some(found) if found["status"] != "cancelled" && draft.matches(&found) => {
                pick = Some((id, Some(found)))
            }
            Some(_) => continue,
        }
        break;
    }
    let (id, existing) = pick.ok_or_else(|| {
        Fail::new(
            "failed",
            "Ese evento se ha borrado y creado demasiadas veces; cambia el título",
        )
    })?;
    let mut steps = vec![
        format!("Cuándo: {}", draft.when()),
        format!("Calendario: {}", name_of(&calendar).as_str().unwrap_or("")),
    ];
    if !draft.location.is_empty() {
        steps.push(format!("Lugar: {}", draft.location));
    }
    if !draft.description.is_empty() {
        steps.push("Con la descripción escrita".into());
    }
    steps.push(match existing {
        Some(_) => "Ese evento ya existe: no se creará otro".into(),
        None => "Se creará el evento, sin invitados; podrás borrarlo".into(),
    });
    let undo = match existing {
        Some(_) => Value::Null,
        None => json!({"label": "Borrar el evento creado",
                       "args": ["calendar", "delete", id, "--calendar", calendar_id]}),
    };
    Ok(Prepared {
        title: format!("Crear «{}»", draft.title),
        account,
        target: name_of(&calendar).as_str().unwrap_or("").to_owned(),
        steps,
        undo,
        state: json!({"calendar": calendar_id, "exists": existing.is_some(), "id": id}),
        apply: Box::new(move || {
            let _guard = guard;
            if let Some(found) = existing {
                return event(&found, &calendar).ok_or_else(Fail::bad);
            }
            let mut body = Map::from_iter([
                ("id".to_owned(), json!(id)),
                ("summary".to_owned(), json!(draft.title)),
                ("start".to_owned(), draft.start.clone()),
                ("end".to_owned(), draft.end.clone()),
            ]);
            for (key, text) in [
                ("location", &draft.location),
                ("description", &draft.description),
            ] {
                if !text.is_empty() {
                    body.insert(key.to_owned(), json!(text));
                }
            }
            let url = events_url(&calendar_id);
            let made = match session.request(
                Need::Write,
                "POST",
                &url,
                Some(&Value::Object(body)),
                None,
            ) {
                Ok(made) => made,
                // Someone else made this very event meanwhile.
                Err((409, _)) => session.get(Need::Read, &format!("{url}/{id}"))?,
                Err((_, fail)) => return Err(fail),
            };
            event(&made, &calendar).ok_or_else(Fail::bad)
        }),
    })
}

fn delete(id: String, calendar: String) -> Result<Prepared, Fail> {
    let guard = google::write_lock()?;
    let session = google::session()?;
    session.require(Need::Write)?;
    let calendars = session.calendars()?;
    let account = account_of(&calendars)?;
    let calendar = target(&calendars, Some(&calendar))?;
    let url = format!("{}/{}", events_url(id_of(calendar)?), segment(&id));
    let found = lookup(&session, &url)?
        .filter(|e| e["status"] != "cancelled")
        .ok_or_else(|| Fail::new("not_found", "Ese evento no existe o ya está borrado"))?;
    let title = found["summary"].as_str().unwrap_or("(sin título)");
    let (start, end, _) = bounds(&found).ok_or_else(Fail::bad)?;
    let name = name_of(calendar).as_str().unwrap_or("").to_owned();
    let mut steps = vec![
        format!("Cuándo: {}", when::span(start, end)),
        format!("Calendario: {name}"),
    ];
    if found["recurringEventId"].is_string() {
        steps.push("Se repite: solo se borra esta vez".into());
    } else if found["recurrence"].is_array() {
        steps.push("Se repite: se borra la serie entera".into());
    }
    if found["attendees"].is_array() {
        steps.push("Tiene invitados: no se les avisa".into());
    }
    steps.push("No se puede deshacer".into());
    let etag = found["etag"].as_str().unwrap_or("").to_owned();
    Ok(Prepared {
        title: format!("Borrar «{title}»"),
        account,
        target: name,
        steps,
        undo: Value::Null,
        state: json!({"etag": etag, "updated": found["updated"], "title": title,
                      "start": start, "end": end}),
        apply: Box::new(move || {
            let _guard = guard;
            match session.request(Need::Write, "DELETE", &url, None, Some(&etag)) {
                Ok(_) => Ok(json!({"deleted": true})),
                Err((412, _)) => Err(Fail::new(
                    "failed",
                    "El evento cambió mientras se borraba; vuelve a pedir el plan",
                )),
                Err((_, fail)) => Err(fail),
            }
        }),
    })
}

/// A value that must be given, not be blank and fit in `most` characters.
pub fn words_of(args: &Args, name: &str, most: usize) -> Result<Option<String>, String> {
    match args.get(name) {
        Some(text) if text.trim().is_empty() || text.chars().count() > most => Err(format!(
            "--{name} no puede estar en blanco ni pasar de {most} caracteres"
        )),
        // What is shown in the plan is what gets written.
        text => Ok(text.map(|t| clean(t.trim(), name == "description" || name == "notes"))),
    }
}
pub fn day_of(args: &Args, name: &str) -> Result<Option<NaiveDate>, String> {
    args.get(name)
        .map(|text| when::date(text).ok_or_else(|| format!("--{name} es una fecha AAAA-MM-DD")))
        .transpose()
}
fn number(args: &Args, name: &str, low: u32, high: u32) -> Result<Option<u32>, String> {
    args.get(name)
        .map(|text| {
            text.parse()
                .ok()
                .filter(|n| (low..=high).contains(n))
                .ok_or_else(|| format!("--{name} admite de {low} a {high}"))
        })
        .transpose()
}
fn moment(args: &Args, name: &str) -> Result<Option<DateTime<Local>>, String> {
    args.get(name)
        .map(|text| {
            when::instant(&Local, text)
                .ok_or_else(|| format!("--{name} es una fecha y hora AAAA-MM-DDTHH:MM"))
        })
        .transpose()
}

fn draft(args: &Args) -> Result<Draft, String> {
    let title = words_of(args, "title", 1024)?.ok_or("falta --title")?;
    let (start, end) = match (
        moment(args, "start")?,
        moment(args, "end")?,
        day_of(args, "date")?,
    ) {
        (Some(start), Some(end), None) if end > start => (
            json!({"dateTime": start.to_rfc3339()}),
            json!({"dateTime": end.to_rfc3339()}),
        ),
        (None, None, Some(date)) => {
            let next = date.succ_opt().ok_or("fecha fuera de rango")?;
            (
                json!({"date": date.to_string()}),
                json!({"date": next.to_string()}),
            )
        }
        _ => return Err("hace falta --date, o --start y un --end posterior".into()),
    };
    Ok(Draft {
        title,
        start,
        end,
        location: words_of(args, "location", 1024)?.unwrap_or_default(),
        description: words_of(args, "description", 8000)?.unwrap_or_default(),
    })
}

/// `parse TEXTO [--now ISO]`: the text may be empty or start with a dash, so
/// it is not read as the other verbs' arguments are.
pub fn parse_task(raw: &[String]) -> Result<Task, String> {
    let (mut text, mut now) = (Vec::new(), None);
    let mut words = raw.iter();
    while let Some(word) = words.next() {
        if word == "--now" {
            let given = words
                .next()
                .and_then(|value| when::instant(&Local, value))
                .ok_or("--now es una fecha y hora AAAA-MM-DDTHH:MM")?;
            now = Some(given);
        } else {
            text.push(word.as_str());
        }
    }
    let text = clean(&text.join(" "), false);
    if text.chars().count() > 500 {
        return Err("el texto pasa de 500 caracteres".into());
    }
    Ok(Task::Read {
        cache: false,
        run: Box::new(move || Ok(phrase::parse(&text, &now.unwrap_or_else(Local::now)))),
    })
}

fn uncached(run: impl FnOnce() -> Outcome + 'static) -> Task {
    Task::Read {
        cache: false,
        run: Box::new(run),
    }
}

pub fn task(verb: &str, args: &Args) -> Result<Task, String> {
    let none = || args.positional::<0>().map(drop);
    Ok(match verb {
        "status" => {
            none()?;
            uncached(status)
        }
        "authorize" => {
            none()?;
            let write = args.has("write");
            uncached(move || authorize(write))
        }
        "logout" => {
            none()?;
            uncached(logout)
        }
        "range" => {
            none()?;
            let from = day_of(args, "from")?.ok_or("falta --from AAAA-MM-DD")?;
            let days = number(args, "days", 1, 42)?.ok_or("falta --days")?;
            Task::read(move || range(from, u64::from(days)))
        }
        "slots" => {
            none()?;
            let before = moment(args, "before")?.ok_or("falta --before")?;
            let minutes = number(args, "minutes", 1, 1440)?.ok_or("falta --minutes")?;
            let from = number(args, "from-hour", 0, 23)?.unwrap_or(8);
            let to = number(args, "to-hour", 1, 24)?.unwrap_or(22);
            if from >= to {
                return Err("--from-hour debe ser anterior a --to-hour".into());
            }
            uncached(move || slots(before, i64::from(minutes), (from, to)))
        }
        "create" => {
            none()?;
            let draft = draft(args)?;
            let calendar = args.get("calendar").map(google::opaque_id).transpose()?;
            Task::write(move || create(draft, calendar))
        }
        "delete" => {
            let id = google::opaque_id(args.positional::<1>()?[0])?;
            let calendar = google::opaque_id(args.get("calendar").ok_or("falta --calendar")?)?;
            Task::write(move || delete(id, calendar))
        }
        _ => {
            return Err(format!(
                "verbo de calendar desconocido: «{}»",
                clean(verb, false)
            ));
        }
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use chrono::FixedOffset;

    fn at(text: &str) -> DateTime<FixedOffset> {
        DateTime::parse_from_rfc3339(&format!("{text}:00-06:00")).unwrap()
    }
    fn span(from: &str, to: &str) -> (i64, i64) {
        (at(from).timestamp(), at(to).timestamp())
    }
    fn starts(now: &str, before: &str, minutes: i64, busy: &mut [(i64, i64)]) -> Vec<String> {
        free(&at(now), &at(before), minutes, (8, 22), busy)
            .iter()
            .map(|(start, end)| {
                assert_eq!((*end - *start).num_minutes(), minutes);
                start.format("%d %H:%M").to_string()
            })
            .collect()
    }

    #[test]
    fn slots_are_real_gaps_on_quarters_inside_the_hours() {
        let mut taken = [
            // Overlapping and out of order.
            span("2026-12-24T11:00", "2026-12-24T12:10"),
            span("2026-12-24T10:00", "2026-12-24T11:30"),
            span("2026-12-24T13:00", "2026-12-24T21:30"),
        ];
        assert_eq!(
            starts("2026-12-24T09:07", "2026-12-24T23:00", 45, &mut taken),
            ["24 09:15", "24 12:15"]
        );
        // 30 minutes is what is left after 21:30.
        assert_eq!(
            starts("2026-12-24T21:31", "2026-12-24T23:00", 30, &mut taken),
            Vec::<String>::new()
        );
        assert!(starts("2026-12-24T12:00", "2026-12-24T11:00", 30, &mut []).is_empty());
        assert_eq!(
            starts("2026-12-24T07:00", "2026-12-24T09:00", 60, &mut []),
            ["24 08:00"]
        );
        assert!(starts("2026-12-24T07:00", "2026-12-24T08:59", 60, &mut []).is_empty());
    }

    #[test]
    fn slots_take_turns_across_days_and_stop_at_five() {
        let gaps = |day: u32| {
            [
                span(
                    &format!("2026-12-{day}T09:00"),
                    &format!("2026-12-{day}T10:00"),
                ),
                span(
                    &format!("2026-12-{day}T11:00"),
                    &format!("2026-12-{day}T12:00"),
                ),
            ]
        };
        let mut taken = [gaps(24), gaps(25), gaps(26)].concat();
        assert_eq!(
            starts("2026-12-24T07:00", "2026-12-26T23:00", 60, &mut taken),
            ["24 08:00", "24 10:00", "25 08:00", "25 10:00", "26 08:00"]
        );
    }

    #[test]
    fn only_timed_events_that_are_attended_take_time() {
        let timed = json!({"start": {"dateTime": "2026-12-24T09:00:00Z"}, "end": {"dateTime": "2026-12-24T10:00:00Z"}});
        assert!(busy(&timed).is_some());
        for (key, value) in [
            ("transparency", json!("transparent")),
            ("eventType", json!("workingLocation")),
            (
                "attendees",
                json!([{"self": true, "responseStatus": "declined"}]),
            ),
        ] {
            let mut other = timed.clone();
            other[key] = value;
            assert!(busy(&other).is_none(), "{key}");
        }
        assert!(
            busy(&json!({"start": {"date": "2026-12-24"}, "end": {"date": "2026-12-25"}}))
                .is_none()
        );
    }

    #[test]
    fn writing_is_asked_only_with_write_and_tasks_only_when_on() {
        let read = google::words(&wanted(false, false));
        assert_eq!(read.len(), 2);
        assert!(Need::List.met_by(&read));
        assert!(Need::Read.met_by(&read) && !Need::Write.met_by(&read));
        assert!(!Need::TasksRead.met_by(&read));
        assert!(Need::TasksRead.met_by(&google::words(&wanted(false, true))));
        assert!(!Need::TasksWrite.met_by(&google::words(&wanted(false, true))));
        let write = google::words(&wanted(true, true));
        assert!(Need::Write.met_by(&write) && Need::TasksWrite.met_by(&write));
        assert!(!Need::TasksRead.met_by(&google::words(&wanted(true, false))));
    }

    #[test]
    fn a_plan_writes_dates_in_spanish() {
        assert_eq!(
            when::span("2027-01-02T15:00:00-06:00", "2027-01-02T16:00:00-06:00"),
            "sábado 2 de enero de 2027, de 15:00 a 16:00"
        );
        assert_eq!(
            when::span("2026-12-31", "2027-01-01"),
            "jueves 31 de diciembre de 2026, todo el día"
        );
    }
}
