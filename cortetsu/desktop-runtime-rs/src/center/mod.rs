//! `cortetsu-center`: the data side of the Integrations Center
//! (docs/INTEGRATIONS_CENTER.md). One JSON envelope per call. GitHub and
//! Vercel go through the user's own CLI logins; Google through the session of
//! `cortetsu-calendar`. No token is ever printed or kept in an answer.
mod args;
mod aur;
mod cli;
mod climate;
mod gcal;
mod github;
mod github_branch;
mod google;
mod home;
mod log;
mod map;
mod news;
mod phrase;
mod search;
mod security;
mod sync;
mod tailscale;
mod tasks;
mod updates;
mod vercel;
mod warp;
mod weather;
mod web;
mod when;

use crate::common::{self, now, preferences_object};
use args::sanitize;
pub use args::{Args, branch_name, clean, deployment_id, number_id, project_name, repo_name};
pub use cli::{array, exec, helper, installed, iso, output, parse};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::{
    collections::BTreeMap,
    fs::{self, Permissions},
    os::unix::fs::PermissionsExt,
    path::PathBuf,
    sync::mpsc,
    time::{Duration, Instant},
};

/// How long a plan waits for the reason of what it repeats.
const WHY_WAIT: Duration = Duration::from_secs(6);
const USAGE: &str =
    "uso: cortetsu-center SECCIÓN VERBO [argumentos] [--json [--early]] [--apply TOKEN]
  github repos | repo R | items R --kind pr|issue [--state open|closed|all] [--search T] [--mine]
  github clones R [--in DIR]...
  github item R N | runs R [--branch B] [--status S] | run R ID | log R ID | attention
  github rerun R ID [--failed] | start R N --path DIR | start-undo R N --path DIR
  vercel projects | deployments [--project P] [--state S] [--target production|preview] [--branch B]
  vercel deployment ID | log ID | attention | redeploy ID
  calendar status | authorize [--write] | logout | range --from AAAA-MM-DD --days N
  calendar parse TEXTO [--now ISO] | slots --before ISO --minutes N [--from-hour H] [--to-hour H]
  calendar create --title T (--start ISO --end ISO | --date AAAA-MM-DD) [--location L]
    [--description D] [--calendar ID] | delete ID --calendar CID
  tasks lists | add --title T [--due AAAA-MM-DD] [--notes N] [--list ID]
  tasks done ID --list LID | undone ID --list LID | delete ID --list LID
  tailscale status | ping NOMBRE | connect | disconnect
  warp status | connect | disconnect | mode warp|doh|warp+doh|dot|warp+dot|proxy|tunnel_only
  aur search TEXTO [--by name|name-desc|maintainer] [--sort votes|popularity|name|modified]
  aur installed | info NOMBRE
  security list [--all] [--severity S] [--status S] | cve CVE-AAAA-N
  news list | updates risk
  sync files | diff PAQUETE | export RUTA | import PAQUETE | backups | restore ID
  weather forecast [--lat F --lon F] | map search TEXTO | map tiles Z X0 Y0 X1 Y1
  climate list | add CLAVE ARCHIVO | remove CLAVE NOMBRE
  home | search TEXTO";

#[derive(Debug)]
pub struct Fail {
    pub code: &'static str,
    pub message: String,
    label: String,
    action: String,
    /// An older answer a source still holds, for when there is no network and
    /// nothing was saved here: (when it was read, its data).
    kept: Option<Box<(u64, Value)>>,
}
impl Fail {
    pub fn new(code: &'static str, message: impl Into<String>) -> Self {
        let (label, action) = match code {
            "offline" | "bad_response" | "failed" | "rate_limited" => ("Reintentar", "retry"),
            "plan_stale" => ("Revisar el plan nuevo", "replan"),
            _ => ("Actualizar", "retry"),
        };
        Fail {
            code,
            message: message.into(),
            label: label.into(),
            action: action.into(),
            kept: None,
        }
    }
    pub fn keeping(mut self, fetched: u64, data: Value) -> Self {
        self.kept = Some(Box::new((fetched, data)));
        self
    }
    /// What the UI offers instead of the default retry.
    pub fn next(mut self, label: &str, action: impl Into<String>) -> Self {
        self.label = label.into();
        self.action = action.into();
        self
    }
    pub fn bad() -> Self {
        Fail::new(
            "bad_response",
            "La respuesta del servicio no tiene la forma esperada",
        )
    }
    fn value(&self) -> Value {
        json!({"code": self.code, "message": clean(&self.message, false),
               "next": {"label": self.label, "action": self.action}})
    }
}
pub type Outcome = Result<Value, Fail>;

/// A write, described before it happens. `state` is the remote (or local)
/// state the plan was made from: if it moves, the token no longer matches.
pub struct Prepared {
    pub title: String,
    pub account: String,
    pub target: String,
    pub steps: Vec<String>,
    pub undo: Value,
    pub state: Value,
    pub apply: Box<dyn FnOnce() -> Outcome>,
}

type Why = Box<dyn FnOnce() -> Option<String> + Send>;

pub enum Task {
    /// `cache`: keep the answer to show it when there is no network.
    Read {
        cache: bool,
        run: Box<dyn FnOnce() -> Outcome>,
    },
    /// The state of a local service: saved for the search, never served as an answer.
    Live(Box<dyn FnOnce() -> Outcome>),
    Write {
        prepare: Box<dyn FnOnce() -> Result<Prepared, Fail>>,
        /// What went wrong, for a plan that repeats something: only words, so
        /// it is no part of the token and is not read again to apply it.
        why: Option<Why>,
    },
    /// A saved answer younger than `seconds` is served without asking.
    Fresh {
        seconds: u64,
        run: Box<dyn FnOnce() -> Outcome>,
    },
}
impl Task {
    pub fn read(run: impl FnOnce() -> Outcome + 'static) -> Self {
        Task::Read {
            cache: true,
            run: Box::new(run),
        }
    }
    pub fn write(prepare: impl FnOnce() -> Result<Prepared, Fail> + 'static) -> Self {
        Task::Write {
            prepare: Box::new(prepare),
            why: None,
        }
    }
}

/// JSON with every object's keys sorted: the same facts, the same digest.
fn canonical(value: &Value) -> String {
    match value {
        Value::Object(map) => {
            let sorted: BTreeMap<_, _> = map.iter().collect();
            let fields: Vec<_> = sorted
                .iter()
                .map(|(k, v)| format!("{}:{}", json!(k), canonical(v)))
                .collect();
            format!("{{{}}}", fields.join(","))
        }
        Value::Array(items) => {
            let items: Vec<_> = items.iter().map(canonical).collect();
            format!("[{}]", items.join(","))
        }
        other => other.to_string(),
    }
}
pub fn digest(value: &Value) -> String {
    Sha256::digest(canonical(value).as_bytes())
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect()
}

/// The same rule as CortetsuConfig.qml (load, integrationParents): a file
/// without `integrationsRevision` predates the switches and keeps the once
/// switchless integrations on; a child is off while its parent is.
fn integration_enabled(preferences: &Value, id: &str) -> bool {
    const FORMERLY_NATIVE: [&str; 7] = [
        "INT-PROD-01",
        "INT-DEV-05",
        "INT-DEV-06",
        "INT-DEV-07",
        "INT-PERS-02",
        "INT-INFO-01",
        "INT-INFO-02",
    ];
    let mut enabled: Vec<&str> = preferences["enabledIntegrations"]
        .as_array()
        .map(|list| list.iter().filter_map(Value::as_str).collect())
        .unwrap_or_default();
    let revision = preferences["integrationsRevision"].as_f64();
    if !revision.is_some_and(|r| r.fract() == 0.0) {
        enabled.extend(FORMERLY_NATIVE);
        for provider in preferences["vpn"]["providers"]
            .as_array()
            .into_iter()
            .flatten()
        {
            match provider.as_str().or_else(|| provider["name"].as_str()) {
                Some("warp") => enabled.push("INT-DEV-03"),
                Some("tailscale") => enabled.push("INT-DISP-05"),
                _ => {}
            }
        }
    }
    let parent = match id {
        "INT-PROD-02" => Some("INT-PROD-01"),
        "INT-DEV-06" => Some("INT-DEV-07"),
        "INT-PERS-03" | "INT-INFO-02" => Some("INT-INFO-01"),
        _ => None,
    };
    enabled.contains(&id) && parent.is_none_or(|parent| enabled.contains(&parent))
}

/// Whether a source that needs `id` may be read, for the verbs that combine
/// several and skip the ones that are off.
pub fn enabled(id: &str) -> bool {
    preferences_object(&common::config().join("cortetsu/preferences.json"))
        .is_ok_and(|preferences| integration_enabled(&preferences, id))
}
fn enabled_all(gates: &[(&str, &str)]) -> bool {
    gates.iter().all(|(id, _)| enabled(id))
}

fn gate(id: &str, name: &str) -> Result<(), Fail> {
    let path = common::config().join("cortetsu/preferences.json");
    let off = |message: String| {
        Err(Fail::new("disabled", message).next("Activar la integración", format!("enable:{id}")))
    };
    match preferences_object(&path) {
        Ok(preferences) if integration_enabled(&preferences, id) => Ok(()),
        Ok(_) => off(format!("La integración de {name} está apagada")),
        Err(_) => off(format!(
            "No se puede leer preferences.json; {name} queda apagada"
        )),
    }
}

fn cache_file(key: &Value) -> PathBuf {
    // Google's answers live apart: signing in or out removes them.
    let folder = match key["section"].as_str() {
        Some("calendar" | "tasks") => google::cache_dir(),
        _ => common::cache().join("center"),
    };
    folder.join(format!("{}.json", digest(key)))
}
fn cache_save(key: &Value, fetched: u64, data: &Value) {
    let path = cache_file(key);
    let Some(dir) = path.parent() else { return };
    // A cache that cannot be written only costs the offline copy.
    if fs::create_dir_all(dir).is_ok()
        && fs::set_permissions(dir, Permissions::from_mode(0o700)).is_ok()
    {
        let entry = json!({"fetchedAt": fetched, "data": data});
        let _ = common::atomic(&path, entry.to_string().as_bytes(), 0o600);
    }
}
fn cache_load(key: &Value) -> Option<(u64, Value)> {
    let mut entry: Value = serde_json::from_slice(&fs::read(cache_file(key)).ok()?).ok()?;
    let fetched = entry["fetchedAt"].as_u64()?;
    Some((fetched, entry["data"].take()))
}

/// The saved answer, if it is younger than `seconds`.
fn recent(key: &Value, seconds: u64) -> Option<(u64, Value)> {
    let now = now() as u64;
    cache_load(key)
        .filter(|(fetched, _)| now.checked_sub(*fetched).is_some_and(|age| age < seconds))
}

/// Marks the last applied write: what was read before it may no longer be so.
fn written_file() -> PathBuf {
    common::cache().join("center/.written")
}
fn written_at() -> u64 {
    fs::metadata(written_file())
        .and_then(|m| m.modified())
        .ok()
        .and_then(|at| at.duration_since(std::time::UNIX_EPOCH).ok())
        .map_or(0, |at| at.as_secs())
}

/// What, besides its arguments, the saved answer of a verb depends on.
fn scope(key: &mut Value) {
    match key["section"].as_str() {
        // Another sign-in never reads this one's saved answers.
        Some("calendar" | "tasks") => key["session"] = google::state()["issuedAt"].clone(),
        Some("weather") => key["place"] = weather::key(),
        _ => {}
    }
}

/// "SECCIÓN VERBO …" as the command line reads it.
fn section(words: &[String]) -> Result<Parsed, String> {
    match words {
        [name] if name == "home" => task(name, "", &[]),
        [name, text @ ..] if name == "search" && !text.is_empty() => task(name, "", text),
        [name, verb, args @ ..] => task(name, verb, args),
        _ => Err("faltan la sección y el verbo".into()),
    }
}

/// What a read already saved says, however old.
fn cached(words: &[&str]) -> Option<Value> {
    let words: Vec<String> = words.iter().map(|w| w.to_string()).collect();
    let (_, _, mut key) = section(&words).ok()?;
    scope(&mut key);
    Some(cache_load(&key)?.1)
}

/// Another section's read, with its own cache: one younger than `fresh` and
/// read after `after` is not asked again.
fn read_source(words: &[String], after: u64, fresh: u64) -> Envelope {
    let (task, key) = match section(words) {
        Ok((_, task, mut key)) => {
            scope(&mut key);
            (task, key)
        }
        Err(message) => return Envelope::failed(Fail::new("failed", message)),
    };
    match recent(&key, fresh).filter(|(fetched, _)| *fetched > after) {
        Some((fetched, data)) => Envelope {
            fetched,
            ..Envelope::fresh(data)
        },
        None => execute(task, key, None),
    }
}

/// What the last visit read, to show while it is asked again. Not what was read
/// before a write: that is known to be old. Nor the state of a local service,
/// that is quick to ask and wrong to guess.
fn remembered(task: &Task, key: &Value) -> Option<Envelope> {
    let (fetched, data) = match task {
        Task::Read { cache: true, .. } => cache_load(key)?,
        Task::Fresh { seconds, .. } if recent(key, *seconds).is_none() => cache_load(key)?,
        _ if key["section"] == "home" => home::remembered()?,
        _ => return None,
    };
    (fetched > written_at()).then(|| Envelope {
        fetched,
        ..Envelope::fresh(data)
    })
}

/// The answer of a source that did not arrive: the saved one, if any.
fn late(key: &Value, error: Fail) -> Envelope {
    match cache_load(key) {
        Some((fetched, data)) => Envelope {
            fetched,
            stale: true,
            data,
            error: Some(error),
        },
        None => Envelope::failed(error),
    }
}

struct Envelope {
    fetched: u64,
    stale: bool,
    data: Value,
    error: Option<Fail>,
}
impl Envelope {
    fn fresh(data: Value) -> Self {
        Envelope {
            fetched: now() as u64,
            stale: false,
            data,
            error: None,
        }
    }
    fn failed(error: Fail) -> Self {
        Envelope {
            error: Some(error),
            ..Envelope::fresh(json!({}))
        }
    }
    fn ok(&self) -> bool {
        self.error.is_none() || self.stale
    }
    fn exit(&self) -> i32 {
        match &self.error {
            _ if self.ok() => 0,
            Some(error) if error.code == "disabled" => 4,
            _ => 1,
        }
    }
    fn value(&self) -> Value {
        json!({"schema": 1, "ok": self.ok(), "fetchedAt": self.fetched, "stale": self.stale,
               "data": self.data, "error": self.error.as_ref().map(Fail::value)})
    }
}

fn execute(task: Task, key: Value, apply: Option<&str>) -> Envelope {
    match task {
        Task::Fresh { seconds, run } => match recent(&key, seconds) {
            Some((fetched, data)) => Envelope {
                fetched,
                ..Envelope::fresh(data)
            },
            None => execute(Task::Read { cache: true, run }, key, None),
        },
        Task::Live(run) => match run() {
            Ok(mut data) => {
                sanitize(&mut data, "");
                let envelope = Envelope::fresh(data);
                cache_save(&key, envelope.fetched, &envelope.data);
                envelope
            }
            Err(error) => Envelope::failed(error),
        },
        Task::Read { cache, run } => match run() {
            Ok(mut data) => {
                sanitize(&mut data, "");
                let envelope = Envelope::fresh(data);
                if cache {
                    cache_save(&key, envelope.fetched, &envelope.data);
                }
                envelope
            }
            Err(error) if error.code == "auth_required" => {
                // Without its session, not even the next visit shows it.
                let _ = fs::remove_file(cache_file(&key));
                Envelope::failed(error)
            }
            Err(mut error) => match cache_load(&key)
                .filter(|_| cache && error.code == "offline")
                .or_else(|| {
                    let (fetched, mut data) = *error.kept.take()?;
                    sanitize(&mut data, "");
                    Some((fetched, data))
                }) {
                Some((fetched, data)) => Envelope {
                    fetched,
                    stale: true,
                    data,
                    error: Some(error),
                },
                None => Envelope::failed(error),
            },
        },
        Task::Write { prepare, why } => {
            // Beside the plan, not after it.
            let asked = Instant::now();
            let why = why.filter(|_| apply.is_none()).map(|why| {
                let (tell, told) = mpsc::channel();
                std::thread::spawn(move || tell.send(why()));
                told
            });
            let prepared = match prepare() {
                Ok(prepared) => prepared,
                Err(error) => return Envelope::failed(error),
            };
            let token = digest(&json!({"command": key, "account": prepared.account,
                "target": prepared.target, "state": prepared.state}));
            let mut plan = json!({"title": prepared.title, "account": prepared.account,
                "target": prepared.target, "steps": prepared.steps, "undo": prepared.undo,
                "token": token});
            // The plan is worth more on time than with its reason.
            let left = WHY_WAIT.saturating_sub(asked.elapsed());
            if let Some(why) = why.and_then(|told| told.recv_timeout(left).ok()).flatten() {
                plan["why"] = json!(why);
            }
            sanitize(&mut plan, "");
            match apply {
                None => Envelope::fresh(json!({"plan": plan})),
                Some(given) if given != token => Envelope {
                    data: json!({"plan": plan}),
                    ..Envelope::failed(Fail::new(
                        "plan_stale",
                        "Algo cambió desde que viste el plan; revisa el nuevo antes de aplicar",
                    ))
                },
                Some(_) => match (prepared.apply)() {
                    Ok(mut result) => {
                        sanitize(&mut result, "");
                        let mark = written_file();
                        let _ = common::atomic(&mark, b"", 0o600);
                        // An id the service chose is only known now.
                        if let Some(undo) = result.as_object_mut().and_then(|r| r.remove("undo")) {
                            plan["undo"] = undo;
                        }
                        Envelope::fresh(json!({"applied": true, "plan": plan, "result": result}))
                    }
                    Err(error) => Envelope {
                        data: json!({"plan": plan}),
                        ..Envelope::failed(error)
                    },
                },
            }
        }
    }
}

fn label(key: &str) -> &str {
    match key {
        "repos" => "Repositorios",
        "items" => "Elementos",
        "runs" => "Ejecuciones",
        "jobs" => "Trabajos",
        "steps" => "Pasos",
        "lines" => "Registro",
        "checks" => "Comprobaciones",
        "projects" => "Proyectos",
        "deployments" => "Despliegues",
        "notifications" => "Notificaciones",
        "reviewRequests" => "Esperan tu revisión",
        "failingPulls" => "Tus PR en rojo",
        "failingRuns" => "Ramas principales en rojo",
        "events" => "Eventos",
        "calendars" => "Calendarios",
        "lists" => "Listas",
        "tasks" => "Tareas",
        "slots" => "Huecos libres",
        "understood" => "Entendido",
        "clones" => "Copias locales",
        "machines" => "Máquinas",
        "results" => "Paquetes",
        "advisories" => "Avisos",
        "updates" => "Actualizaciones",
        "files" => "Archivos",
        "excluded" => "No viajan",
        "backups" => "Copias",
        "places" => "Lugares",
        "tiles" => "Azulejos",
        "conditions" => "Cielos",
        "hourly" => "Por horas",
        "daily" => "Por días",
        "sources" => "Fuentes",
        other => other,
    }
}
fn cell(value: &Value) -> Option<String> {
    match value {
        Value::String(s) if !s.is_empty() => Some(clean(s, false)),
        Value::Number(n) => Some(n.to_string()),
        Value::Bool(b) => Some(if *b { "sí" } else { "no" }.into()),
        _ => None,
    }
}
/// The short table of a terminal: one line per row, the columns that say most.
fn render(value: &Value, indent: &str, out: &mut Vec<String>) {
    const COLUMNS: [&str; 24] = [
        "number",
        "id",
        "fullName",
        "repo",
        "name",
        "project",
        "workflow",
        "title",
        "state",
        "status",
        "conclusion",
        "target",
        "branch",
        "start",
        "end",
        "due",
        "text",
        "path",
        "version",
        "next",
        "level",
        "severity",
        "online",
        "url",
    ];
    let Some(map) = value.as_object() else { return };
    for (key, value) in map {
        match value {
            Value::Array(items) => {
                out.push(format!("{indent}{} ({})", label(key), items.len()));
                for item in items {
                    let row = if item.get("source").is_some() && item.get("text").is_some() {
                        format!(
                            "{}: {}",
                            item["source"].as_str().unwrap_or(""),
                            item["text"].as_str().unwrap_or("")
                        )
                    } else if item.is_object() {
                        COLUMNS
                            .iter()
                            .filter_map(|column| cell(&item[*column]))
                            .collect::<Vec<_>>()
                            .join("  ")
                    } else {
                        cell(item).unwrap_or_default()
                    };
                    out.push(format!(
                        "{indent}  {}",
                        clean(&row, false).chars().take(200).collect::<String>()
                    ));
                    // The tasks of a list.
                    if let Some(tasks) = item.get("tasks") {
                        render(&json!({"tasks": tasks}), &format!("{indent}    "), out);
                    }
                }
            }
            Value::Object(_) => {
                out.push(format!("{indent}{}:", label(key)));
                render(value, &format!("{indent}  "), out);
            }
            _ => {
                if let Some(text) = cell(value) {
                    out.push(format!(
                        "{indent}{}: {}",
                        label(key),
                        text.chars().take(200).collect::<String>()
                    ));
                }
            }
        }
    }
}
fn table(envelope: &Envelope) -> (Vec<String>, Vec<String>) {
    let (mut out, mut err) = (Vec::new(), Vec::new());
    if let Some(plan) = envelope
        .data
        .get("plan")
        .filter(|_| envelope.data.get("applied").is_none())
    {
        let field = |name: &str| plan[name].as_str().unwrap_or("").to_owned();
        out.push(field("title"));
        out.push(format!(
            "Cuenta: {} · Destino: {}",
            field("account"),
            field("target")
        ));
        for (n, step) in plan["steps"].as_array().into_iter().flatten().enumerate() {
            out.push(format!("  {}. {}", n + 1, step.as_str().unwrap_or("")));
        }
        out.push(format!(
            "Para aplicarlo repite la orden con --apply {}",
            field("token")
        ));
    } else if envelope.ok() {
        render(&envelope.data, "", &mut out);
    }
    if let Some(error) = &envelope.error {
        let stale = if envelope.stale {
            " (se muestra la última lectura guardada)"
        } else {
            ""
        };
        err.push(format!(
            "{}{stale}. {}",
            clean(&error.message, false),
            error.label
        ));
    }
    (out, err)
}

/// The integrations that must be on, the work and the key of its answer.
type Parsed = (&'static [(&'static str, &'static str)], Task, Value);

fn task(section: &str, verb: &str, raw: &[String]) -> Result<Parsed, String> {
    let (gates, values, switches): (&[_], &[&str], &[&str]) = match section {
        "github" => (
            &[("INT-DEV-01", "GitHub")],
            &["kind", "state", "search", "branch", "status", "path", "in"],
            &["mine", "failed", "why"],
        ),
        "vercel" => (
            &[("INT-DEV-02", "Vercel")],
            &["project", "state", "target", "branch"],
            &["why"],
        ),
        "calendar" => (
            &[("INT-PROD-01", "Calendario")],
            &[
                "from",
                "days",
                "title",
                "start",
                "end",
                "date",
                "location",
                "description",
                "calendar",
                "before",
                "minutes",
                "from-hour",
                "to-hour",
            ],
            &["write"],
        ),
        "tasks" => (
            &[("INT-PROD-01", "Calendario"), ("INT-PROD-02", "Tareas")],
            &["title", "due", "notes", "list"],
            &[],
        ),
        "tailscale" => (&[("INT-DISP-05", "Tailscale")], &[], &[]),
        "warp" => (&[("INT-DEV-03", "Cloudflare WARP")], &[], &[]),
        "aur" => (&[("INT-DEV-05", "AUR")], &["by", "sort"], &[]),
        // OSV is its own switch: asking it says which CVE interests you.
        "security" if verb == "cve" => (
            &[
                ("INT-DEV-07", "Avisos de seguridad"),
                ("INT-DEV-06", "Detalle OSV"),
            ],
            &[],
            &[],
        ),
        "security" => (
            &[("INT-DEV-07", "Avisos de seguridad")],
            &["severity", "status"],
            &["all"],
        ),
        "news" => (&[("INT-DEV-04", "Noticias de Arch")], &[], &[]),
        // No switch of its own: each source that is off is skipped.
        "updates" => (&[], &[], &[]),
        "sync" => (&[("INT-PERS-04", "Sincronización")], &[], &[]),
        "weather" => (&[("INT-INFO-01", "Tiempo")], &["lat", "lon"], &[]),
        "map" => (
            &[("INT-INFO-01", "Tiempo"), ("INT-INFO-02", "Mapa")],
            &[],
            &[],
        ),
        "climate" => (
            &[
                ("INT-INFO-01", "Tiempo"),
                ("INT-PERS-03", "Fondos por clima"),
            ],
            &[],
            &[],
        ),
        // Only what each section that is on allows.
        "home" | "search" => (&[], &[], &[]),
        _ => return Err(format!("sección desconocida: «{}»", clean(section, false))),
    };
    // A search is free text, not options.
    if section == "search" {
        let task = search::task(raw)?;
        return Ok((&[], task, json!({"section": section})));
    }
    // Reading a phrase needs no account, so it has no switch either.
    if section == "calendar" && verb == "parse" {
        return Ok((&[], gcal::parse_task(raw)?, Value::Null));
    }
    let args = Args::parse(raw, values, switches)?;
    let task = match section {
        "github" => github::task(verb, &args)?,
        "vercel" => vercel::task(verb, &args)?,
        "calendar" => gcal::task(verb, &args)?,
        "tasks" => tasks::task(verb, &args)?,
        "tailscale" => tailscale::task(verb, &args)?,
        "warp" => warp::task(verb, &args)?,
        "aur" => aur::task(verb, &args)?,
        "security" => security::task(verb, &args)?,
        "news" => news::task(verb, &args)?,
        "sync" => sync::task(verb, &args)?,
        "weather" => weather::task(verb, &args)?,
        "map" => map::task(verb, &args)?,
        "climate" => climate::task(verb, &args)?,
        "home" => home::task(&args)?,
        _ => updates::task(verb, &args)?,
    };
    Ok((
        gates,
        task,
        json!({"section": section, "verb": verb, "args": args.fingerprint()}),
    ))
}

pub fn main(raw: &[String]) -> common::Result<i32> {
    let mut rest = Vec::new();
    let (mut as_json, mut early, mut apply) = (false, false, None);
    let mut words = raw.iter();
    while let Some(word) = words.next() {
        match word.as_str() {
            "--json" | "-j" => as_json = true,
            "--early" => early = true,
            "--apply" => apply = Some(words.next().cloned().unwrap_or_default()),
            "-h" | "--help" | "help" if rest.is_empty() => {
                println!("{USAGE}");
                return Ok(0);
            }
            _ => rest.push(word.clone()),
        }
    }
    let parsed = section(&rest).and_then(|parsed| {
        if apply.is_some() && !matches!(parsed.1, Task::Write { .. }) {
            Err("--apply solo vale en un verbo que escribe".into())
        } else {
            Ok(parsed)
        }
    });
    let (envelope, code) = match parsed {
        Ok((gates, task, mut key)) => {
            let envelope = match gates.iter().try_for_each(|(id, name)| gate(id, name)) {
                Ok(()) => {
                    // Only now: an integration that is off reads nothing.
                    scope(&mut key);
                    if as_json
                        && early
                        && let Some(envelope) = remembered(&task, &key)
                    {
                        let mut line = envelope.value();
                        line["early"] = json!(true);
                        common::emit(&line)?;
                    }
                    execute(task, key, apply.as_deref())
                }
                Err(error) => Envelope::failed(error),
            };
            let code = envelope.exit();
            (envelope, code)
        }
        Err(message) => {
            if !as_json {
                eprintln!("cortetsu-center: {message}\n{USAGE}");
                return Ok(2);
            }
            (Envelope::failed(Fail::new("failed", message)), 2)
        }
    };
    if as_json {
        common::emit(&envelope.value())?;
    } else {
        use std::io::Write;
        let (out, err) = table(&envelope);
        let mut stdout = std::io::stdout().lock();
        for line in out {
            writeln!(stdout, "{line}")?;
        }
        for line in err {
            eprintln!("{line}");
        }
    }
    Ok(code)
}

#[cfg(test)]
mod tests;
