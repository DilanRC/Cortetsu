//! What needs attention, from the sections that are on. Each one is read as
//! its own verb reads it (same cache), all at once and against one deadline: a
//! source that fails or is late never takes the others with it.
use super::{Args, Envelope, Fail, Outcome, Task, enabled_all, scope, section, when};
use chrono::{DateTime, Days, Local, NaiveDate};
use serde_json::{Value, json};
use std::{
    collections::BTreeMap,
    sync::mpsc,
    thread,
    time::{Duration, Instant},
};

const DEADLINE: Duration = Duration::from_secs(12);
/// A saved answer this recent is not asked again.
const FRESH: u64 = 120;
const MOST: usize = 40;
const DAYS: u64 = 7;
/// Past this many notifications they are counted by repository.
const GROUPED: usize = 5;
const DUE_WORDS: [&str; 5] = ["entrega", "examen", "parcial", "proyecto", "quiz"];
const STUDY: &str = "estudiar: ";

pub const URGENT: u8 = 0;
pub const TODAY: u8 = 1;
const INFO: u8 = 2;

/// Lowercase and without accents.
pub fn folded(text: &str) -> String {
    text.chars()
        .flat_map(char::to_lowercase)
        .filter(|c| !('\u{300}'..='\u{36f}').contains(c))
        .map(|c| match c {
            'á' | 'à' | 'ä' | 'â' | 'ã' | 'å' => 'a',
            'é' | 'è' | 'ë' | 'ê' => 'e',
            'í' | 'ì' | 'ï' | 'î' => 'i',
            'ó' | 'ò' | 'ö' | 'ô' | 'õ' => 'o',
            'ú' | 'ù' | 'ü' | 'û' => 'u',
            'ñ' => 'n',
            'ç' => 'c',
            other => other,
        })
        .collect()
}

fn text<'a>(value: &'a Value, key: &str) -> &'a str {
    value[key].as_str().unwrap_or("")
}
fn list<'a>(value: &'a Value, key: &str) -> impl Iterator<Item = &'a Value> {
    value[key].as_array().into_iter().flatten()
}
/// Seconds of a date or a time; a day counts from its start.
fn seconds(value: &Value) -> i64 {
    let Some(text) = value.as_str() else { return 0 };
    DateTime::parse_from_rfc3339(text)
        .map(|at| at.timestamp())
        .ok()
        .or_else(|| Some(when::day_start(&Local, when::date(text)?)?.timestamp()))
        .unwrap_or(0)
}

/// An item and where it goes: level, then rank, then order.
struct Card {
    place: (u8, u8, i64),
    value: Value,
}
#[derive(Default)]
struct Board(Vec<Card>);
impl Board {
    #[allow(clippy::too_many_arguments)]
    fn add(
        &mut self,
        place: (u8, u8, i64),
        id: String,
        section: &str,
        title: &str,
        detail: String,
        moment: Value,
        reference: Value,
        action: Value,
    ) -> &mut Value {
        let level = ["urgent", "today", "info"][place.0 as usize];
        self.0.push(Card {
            place,
            value: json!({"id": id, "section": section, "level": level, "title": title,
                          "detail": detail, "when": moment, "ref": reference, "action": action,
                          "kind": section}),
        });
        &mut self.0.last_mut().expect("just added").value
    }
    fn sorted(mut self) -> Vec<Value> {
        self.0.sort_by_key(|c| c.place);
        self.0.into_iter().take(MOST).map(|c| c.value).collect()
    }
}

fn run_ref(run: &Value) -> Value {
    json!({"section": "github", "view": "run", "repo": run["repo"], "run": run["id"]})
}
fn item_ref(item: &Value) -> Value {
    json!({"section": "github", "view": "item", "repo": item["repo"],
           "number": item["number"], "kind": item["kind"]})
}

/// The page of a notification inside the Center.
fn notification_ref(note: &Value) -> Value {
    let repo = text(note, "repo");
    let mut tail = text(note, "url").rsplit('/');
    let number = tail.next().and_then(|n| n.parse::<u64>().ok());
    let kind = match tail.next() {
        Some("pull") => Some("pr"),
        Some("issues") => Some("issue"),
        _ => None,
    };
    match (repo.is_empty(), number, kind) {
        (true, ..) => json!({"section": "github"}),
        (false, Some(number), Some(kind)) => {
            json!({"section": "github", "view": "item", "repo": repo, "number": number, "kind": kind})
        }
        _ => json!({"section": "github", "view": "repo", "repo": repo}),
    }
}

fn rerun(repo: &str, run: &Value) -> Value {
    json!({"label": "Reintentar", "ref": null,
           "args": ["github", "rerun", repo, run.to_string(), "--failed", "--why"]})
}

/// What failed so long ago that GitHub no longer repeats it is not for now.
const OLD: i64 = 30 * 24 * 3600;

fn github(board: &mut Board, data: &Value, now: i64) {
    // The runs of one commit are one thing to look at.
    let mut commits: Vec<Vec<&Value>> = Vec::new();
    for run in list(data, "failingRuns") {
        match commits
            .iter_mut()
            .find(|c| c[0]["repo"] == run["repo"] && c[0]["sha"] == run["sha"])
        {
            Some(commit) => commit.push(run),
            None => commits.push(vec![run]),
        }
    }
    for mut runs in commits {
        // Beside one that can be repeated, the older ones only hide it.
        let live = runs.iter().any(|r| r["rerunnable"] == true);
        if live {
            runs.retain(|r| r["rerunnable"] == true);
        }
        let run = runs[0];
        let (repo, id) = (text(run, "repo"), &run["id"]);
        let names: Vec<&str> = runs.iter().map(|r| text(r, "workflow")).collect();
        let (fell, reference, action) = match runs.as_slice() {
            [_] => {
                let action = if live { rerun(repo, id) } else { Value::Null };
                ("Falló", run_ref(run), action)
            }
            _ => (
                "Fallaron",
                json!({"section": "github", "view": "repo", "repo": repo, "tab": "actions"}),
                Value::Null,
            ),
        };
        board.add(
            (
                if live { URGENT } else { INFO },
                2,
                -seconds(&run["updatedAt"]),
            ),
            format!("github-run-{repo}-{id}"),
            "github",
            text(run, "title"),
            format!(
                "{fell} {} en {} · {repo}",
                names.join(", "),
                text(run, "branch")
            ),
            run["updatedAt"].clone(),
            reference,
            action,
        )["kind"] = json!("run");
    }
    for pull in list(data, "failingPulls") {
        let (repo, number) = (text(pull, "repo"), &pull["number"]);
        let live = now - seconds(&pull["updatedAt"]) < OLD;
        board.add(
            (
                if live { URGENT } else { INFO },
                3,
                -seconds(&pull["updatedAt"]),
            ),
            format!("github-pr-{repo}-{number}"),
            "github",
            text(pull, "title"),
            format!("Tu PR tiene el CI en rojo · {repo} #{number}"),
            pull["updatedAt"].clone(),
            item_ref(pull),
            match &pull["retryRun"] {
                Value::Null => Value::Null,
                run => rerun(repo, run),
            },
        )["kind"] = json!("pull");
    }
    for pull in list(data, "reviewRequests") {
        let (repo, number) = (text(pull, "repo"), &pull["number"]);
        board.add(
            (TODAY, 1, -seconds(&pull["updatedAt"])),
            format!("github-review-{repo}-{number}"),
            "github",
            text(pull, "title"),
            format!("Espera tu revisión · {repo} #{number}"),
            pull["updatedAt"].clone(),
            item_ref(pull),
            Value::Null,
        )["kind"] = json!("review");
    }
    let notes: Vec<&Value> = list(data, "notifications").collect();
    let mut repos: BTreeMap<&str, Vec<&Value>> = BTreeMap::new();
    for note in &notes {
        repos.entry(text(note, "repo")).or_default().push(note);
    }
    for (repo, found) in repos {
        if notes.len() > GROUPED && found.len() > 1 {
            let newest = found
                .iter()
                .map(|n| &n["updatedAt"])
                .max_by_key(|v| seconds(v))
                .cloned()
                .unwrap_or_default();
            board.add(
                (INFO, 2, -seconds(&newest)),
                format!("github-notifications-{repo}"),
                "github",
                &format!("{} notificaciones sin leer", found.len()),
                repo.to_owned(),
                newest,
                json!({"section": "github", "view": "repo", "repo": repo}),
                Value::Null,
            )["kind"] = json!("notification");
            continue;
        }
        for note in found {
            board.add(
                (INFO, 2, -seconds(&note["updatedAt"])),
                format!("github-notification-{}", text(note, "id")),
                "github",
                text(note, "title"),
                format!("Notificación sin leer · {repo}"),
                note["updatedAt"].clone(),
                notification_ref(note),
                Value::Null,
            )["kind"] = json!("notification");
        }
    }
}

fn vercel(board: &mut Board, data: &Value, now: i64) {
    let mut seen = Vec::new();
    // Newest first: one per project.
    for d in list(data, "deployments") {
        let project = d["project"].as_str().unwrap_or_else(|| text(d, "name"));
        if seen.contains(&project) {
            continue;
        }
        seen.push(project);
        let production = d["target"] == "production";
        let kind = if production {
            "producción"
        } else {
            "vista previa"
        };
        let message = text(d, "commitMessage").lines().next().unwrap_or("");
        board.add(
            (
                if now - seconds(&d["createdAt"]) < OLD {
                    URGENT
                } else {
                    INFO
                },
                if production { 1 } else { 6 },
                -seconds(&d["createdAt"]),
            ),
            format!("vercel-{project}"),
            "vercel",
            &format!("{project} no se desplegó"),
            [kind, text(d, "branch"), message]
                .into_iter()
                .filter(|t| !t.is_empty())
                .collect::<Vec<_>>()
                .join(" · "),
            d["createdAt"].clone(),
            json!({"section": "vercel", "view": "deployment", "project": project, "id": d["id"]}),
            // A blocked one waits for access: repeating it changes nothing.
            if d["state"] == "ERROR" && d["id"].is_string() {
                json!({"label": "Repetir", "ref": null, "danger": production, "args": ["vercel", "redeploy", d["id"], "--why"]})
            } else {
                Value::Null
            },
        );
    }
}

fn reserve(reference: &Value) -> Value {
    json!({"label": "Reservar tiempo", "args": null, "ref": reference})
}
/// Whether there is a block to study `title` still ahead.
fn has_time(events: &Value, title: &str, now: i64) -> bool {
    let wanted = format!("{STUDY}{}", folded(title));
    list(events, "events").any(|e| folded(text(e, "title")) == wanted && seconds(&e["start"]) > now)
}

fn agenda(board: &mut Board, events: &Value, tasks: &Value, at: DateTime<Local>) {
    let (now, today) = (at.timestamp(), at.date_naive());
    let last = today.checked_add_days(Days::new(DAYS)).unwrap_or(today);
    for event in list(events, "events") {
        let title = text(event, "title");
        let folded_title = folded(title);
        let (start, end) = (&event["start"], &event["end"]);
        // All day: `end` is the day after the last one.
        let on_today = if event["allDay"] == true {
            when::date(text(event, "start")).is_some_and(|d| d <= today)
                && when::date(text(event, "end")).is_some_and(|d| d > today)
        } else {
            seconds(end) > now
                && DateTime::parse_from_rfc3339(text(event, "start"))
                    .is_ok_and(|s| s.with_timezone(&Local).date_naive() <= today)
        };
        let day = DateTime::parse_from_rfc3339(text(event, "start"))
            .map(|s| s.with_timezone(&Local).date_naive())
            .ok()
            .or_else(|| when::date(text(event, "start")));
        let delivery = !folded_title.starts_with(STUDY)
            && DUE_WORDS.iter().any(|w| folded_title.contains(w))
            && day.is_some_and(|d| d > today && d <= last)
            && !has_time(events, title, now);
        if !on_today && !delivery {
            continue;
        }
        let mut detail = when::span(text(event, "start"), text(event, "end"));
        if delivery {
            detail.push_str(" · sin tiempo reservado");
        }
        let reference = event["ref"].clone();
        let action = if delivery {
            reserve(&reference)
        } else {
            Value::Null
        };
        board.add(
            (TODAY, 0, seconds(start)),
            format!(
                "calendar-{}-{}",
                text(event, "calendarId"),
                text(event, "id")
            ),
            "calendar",
            title,
            detail,
            start.clone(),
            reference,
            action,
        );
    }
    for one in list(tasks, "lists") {
        for task in list(one, "tasks").filter(|t| t["done"] != true) {
            let Some(due) = when::date(text(task, "due")) else {
                continue;
            };
            if due > last {
                continue;
            }
            let title = text(task, "title");
            let reference = task["ref"].clone();
            // Due: finish it. Later: it only matters while no time is set aside.
            if due > today && has_time(events, title, now) {
                continue;
            }
            let complete = json!({"label": "Completar", "ref": null,
                "args": ["tasks", "done", task["id"], "--list", task["listId"]]});
            let (level, rank, detail, action) = if due < today {
                let detail = format!("Venció el {}", when::long_date(due));
                (URGENT, 4, detail, complete)
            } else if due == today {
                (TODAY, 0, "Vence hoy".to_owned(), complete)
            } else {
                let detail = format!("Vence el {} · sin tiempo reservado", when::long_date(due));
                (TODAY, 0, detail, reserve(&reference))
            };
            board.add(
                (level, rank, day_end(due)),
                format!("task-{}-{}", text(task, "listId"), text(task, "id")),
                "tasks",
                title,
                detail,
                task["due"].clone(),
                reference,
                action,
            );
        }
    }
}
/// A day's deadline sorts after what has an hour that day.
fn day_end(day: NaiveDate) -> i64 {
    day.succ_opt()
        .and_then(|next| when::day_start(&Local, next))
        .map_or(0, |at| at.timestamp() - 1)
}

fn security(board: &mut Board, data: &Value) {
    for a in list(data, "advisories").filter(|a| a["fixable"] == true && a["affects"] != false) {
        let (level, rank, severity) = match a["severity"].as_str() {
            Some("Critical") => (URGENT, 0, "crítica"),
            Some("High") => (URGENT, 5, "alta"),
            Some("Medium") => (INFO, 0, "media"),
            _ => continue,
        };
        let packages: Vec<&str> = list(a, "packages").filter_map(Value::as_str).collect();
        let id = text(a, "id");
        board.add(
            (level, rank, 0),
            format!("security-{id}"),
            "security",
            &format!("{} tiene un arreglo", packages.join(", ")),
            format!("{id} · gravedad {severity}"),
            Value::Null,
            a["ref"].clone(),
            Value::Null,
        );
    }
}

fn news(board: &mut Board, data: &Value) {
    for item in list(data, "items").filter(|i| i["recent"] == true) {
        let packages: Vec<&str> = list(item, "packages").filter_map(Value::as_str).collect();
        if packages.is_empty() {
            continue;
        }
        board.add(
            (INFO, 1, -seconds(&item["published"])),
            format!("news-{}-{}", text(item, "url"), text(item, "title")),
            "news",
            text(item, "title"),
            format!("Nombra {}", packages.join(", ")),
            item["published"].clone(),
            item["ref"].clone(),
            Value::Null,
        );
    }
}

/// `data` is what each section that answered said.
fn compose(data: &BTreeMap<&str, Value>, at: DateTime<Local>) -> Vec<Value> {
    let mut board = Board::default();
    let of = |name: &str| data.get(name).unwrap_or(&Value::Null);
    github(&mut board, of("github"), at.timestamp());
    vercel(&mut board, of("vercel"), at.timestamp());
    agenda(&mut board, of("calendar"), of("tasks"), at);
    security(&mut board, of("security"));
    news(&mut board, of("news"));
    board.sorted()
}

fn words(list: &[&str]) -> Vec<String> {
    list.iter().map(|w| w.to_string()).collect()
}

/// What each source that is on is asked, and where its answer is saved.
fn sources(at: DateTime<Local>) -> Vec<(Vec<String>, Value)> {
    let today = at.date_naive().to_string();
    let days = (DAYS + 1).to_string();
    [
        words(&["github", "attention"]),
        words(&["vercel", "attention"]),
        words(&["calendar", "range", "--from", &today, "--days", &days]),
        words(&["tasks", "lists"]),
        words(&["security", "list"]),
        words(&["news", "list"]),
    ]
    .into_iter()
    .filter_map(|source| {
        let (gates, _, mut key) = section(&source).ok()?;
        enabled_all(gates).then(|| {
            scope(&mut key);
            (source, key)
        })
    })
    .collect()
}

/// What the sources said the last time, as old as the oldest. One that never
/// answered could be the one with something urgent: then nothing is said.
pub fn remembered() -> Option<(u64, Value)> {
    let at = Local::now();
    let mut answers = BTreeMap::new();
    for (source, key) in sources(at) {
        let (fetched, data) = super::cache_load(&key)?;
        let envelope = Envelope {
            fetched,
            ..Envelope::fresh(data)
        };
        answers.insert(source[0].clone(), envelope);
    }
    let oldest = answers.values().map(|envelope| envelope.fetched).min()?;
    Some((oldest, board(answers, at)))
}

fn gather() -> Outcome {
    let at = Local::now();
    // After a write, what was read before it says nothing.
    let written = super::written_at();
    let (send, receive) = mpsc::channel();
    let mut waiting = BTreeMap::new();
    for (source, key) in sources(at) {
        let name = source[0].clone();
        waiting.insert(name.clone(), key);
        let send = send.clone();
        thread::spawn(move || {
            let _ = send.send((name, super::read_source(&source, written, FRESH)));
        });
    }
    drop(send);
    let deadline = Instant::now() + DEADLINE;
    let mut answers: BTreeMap<String, Envelope> = BTreeMap::new();
    while answers.len() < waiting.len() {
        let left = deadline.saturating_duration_since(Instant::now());
        let Ok((name, envelope)) = receive.recv_timeout(left) else {
            break;
        };
        answers.insert(name, envelope);
    }
    // What is late is answered from what was saved; its thread dies with us.
    for (name, key) in &waiting {
        answers
            .entry(name.clone())
            .or_insert_with(|| super::late(key, Fail::new("offline", "No respondió a tiempo")));
    }
    Ok(board(answers, at))
}

fn board(mut answers: BTreeMap<String, Envelope>, at: DateTime<Local>) -> Value {
    let mut data = BTreeMap::new();
    let mut said = Vec::new();
    for name in ["github", "vercel", "calendar", "tasks", "security", "news"] {
        let Some(envelope) = answers.remove(name) else {
            continue;
        };
        let error = envelope.error.as_ref().map(Fail::value);
        said.push(
            json!({"section": name, "ok": envelope.ok(), "stale": envelope.stale,
                         "code": error.as_ref().map(|e| &e["code"]),
                         "message": error.as_ref().map(|e| &e["message"])}),
        );
        if envelope.ok() {
            data.insert(name, envelope.data);
        }
    }
    json!({"items": compose(&data, at), "sources": said})
}

pub fn task(args: &Args) -> Result<Task, String> {
    args.positional::<0>()?;
    Ok(Task::Read {
        cache: false,
        run: Box::new(gather),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use chrono::TimeZone;

    #[test]
    fn what_is_urgent_today_and_to_know_from_each_source() {
        let at = Local.with_ymd_and_hms(2026, 12, 10, 12, 0, 0).unwrap();
        let time = |day: u32, hour: u32| {
            Local
                .with_ymd_and_hms(2026, 12, day, hour, 0, 0)
                .unwrap()
                .to_rfc3339()
        };
        let event = |id: &str, title: &str, day: u32, hour: u32| {
            json!({"id": id, "calendarId": "c", "title": title, "start": time(day, hour),
                   "end": time(day, hour + 1), "allDay": false, "ref": {"section": "calendar"}})
        };
        let task = |id: &str, title: &str, due: &str| {
            json!({"id": id, "listId": "l", "title": title, "due": due, "done": false,
                   "ref": {"section": "tasks"}})
        };
        let data = BTreeMap::from([
            (
                "calendar",
                json!({"events": [event("gone", "Clase", 10, 8), event("soon", "Tutoría", 10, 15),
                    event("exam", "Exámen de redes", 14, 9), event("ready", "Parcial", 15, 9),
                    event("block", "Estudiar: PARCIAL", 11, 9), event("far", "Quiz", 19, 9)]}),
            ),
            (
                "tasks",
                json!({"lists": [{"tasks": [task("late", "Informe", "2026-12-09"),
                    task("now", "Ensayo", "2026-12-10"), task("booked", "Parcial", "2026-12-16"),
                    task("far", "Otra", "2026-12-18")]}]}),
            ),
            (
                "security",
                json!({"advisories": [
                    {"id": "A", "severity": "High", "fixable": true, "packages": ["x"]},
                    {"id": "B", "severity": "Critical", "fixable": false, "packages": ["y"]},
                    {"id": "C", "severity": "Medium", "fixable": true, "packages": ["z"]}]}),
            ),
        ]);
        let items = compose(&data, at);
        let ids: Vec<&str> = items.iter().filter_map(|i| i["id"].as_str()).collect();
        assert_eq!(
            ids,
            [
                "task-l-late",
                "security-A",
                "calendar-c-soon",
                "task-l-now",
                "calendar-c-exam",
                "security-C"
            ]
        );
        assert_eq!(items[4]["action"]["label"], "Reservar tiempo");
        for n in [0, 3] {
            assert_eq!(items[n]["action"]["label"], "Completar");
        }
        assert_eq!(
            items[3]["action"]["args"],
            json!(["tasks", "done", "now", "--list", "l"])
        );
        assert!(items[2]["action"].is_null());
    }

    #[test]
    fn a_failure_is_told_once_and_only_while_it_can_be_acted_on() {
        let now = Local::now();
        let ago = |days: i64| (now - chrono::Duration::days(days)).to_rfc3339();
        let run = |id: u32, repo: &str, sha: &str, workflow: &str, days: i64| {
            json!({"id": id, "repo": repo, "sha": sha, "workflow": workflow, "title": "t",
                   "branch": "main", "updatedAt": ago(days), "rerunnable": days < 30})
        };
        let github = json!({
            "failingRuns": [run(1, "o/a", "x", "CI", 2), run(2, "o/a", "x", "Deploy", 2),
                            run(3, "o/a", "y", "Nightly", 3), run(5, "o/a", "y", "Old", 60), run(4, "o/b", "x", "CI", 50)],
            "failingPulls": [{"repo": "o/c", "number": 1, "title": "p", "updatedAt": ago(3)},
                             {"repo": "o/c", "number": 2, "title": "p", "updatedAt": ago(80)}]});
        let vercel = json!({"deployments": [
            {"id": "dpl_1", "project": "web", "state": "ERROR", "target": "production", "createdAt": ago(1)},
            {"id": "dpl_2", "project": "old", "state": "BLOCKED", "createdAt": ago(90)}]});
        let items = compose(
            &BTreeMap::from([("github", github), ("vercel", vercel)]),
            now,
        );
        let of = |level: &str| -> Vec<&str> {
            let at = items.iter().filter(|i| i["level"] == level);
            at.map(|i| i["id"].as_str().unwrap()).collect()
        };
        assert_eq!(
            of("urgent"),
            [
                "vercel-web",
                "github-run-o/a-1",
                "github-run-o/a-3",
                "github-pr-o/c-1"
            ]
        );
        assert_eq!(
            of("info"),
            ["github-run-o/b-4", "github-pr-o/c-2", "vercel-old"]
        );
        assert_eq!(
            items[0]["action"]["args"],
            json!(["vercel", "redeploy", "dpl_1", "--why"])
        );
        assert!(items[6]["action"].is_null(), "blocked is not repeated");
        let both = &items[1];
        assert_eq!(both["detail"], "Fallaron CI, Deploy en main · o/a");
        assert_eq!(both["ref"]["tab"], "actions");
        assert!(both["action"].is_null());
        assert_eq!(items[2]["detail"], "Falló Nightly en main · o/a");
        assert_eq!(items[2]["action"]["args"][3], "3");
    }

    #[test]
    fn many_notifications_are_counted_by_repository_and_the_list_is_bounded() {
        let note = |n: u32, repo: &str| {
            json!({"id": n.to_string(), "repo": repo, "title": "t",
                   "url": format!("https://github.com/{repo}/pull/{n}")})
        };
        let mut notes: Vec<Value> = (0..6).map(|n| note(n, "o/a")).collect();
        notes.push(note(9, "o/b"));
        let data = BTreeMap::from([("github", json!({"notifications": notes}))]);
        let items = compose(&data, Local::now());
        assert_eq!(items.len(), 2);
        assert_eq!(items[0]["title"], "6 notificaciones sin leer");
        assert_eq!(items[1]["ref"]["kind"], "pr");
        let many: Vec<Value> = (0..60).map(|n| note(n, &format!("o/r{n}"))).collect();
        let data = BTreeMap::from([("github", json!({"notifications": many}))]);
        assert_eq!(compose(&data, Local::now()).len(), MOST);
    }
}
