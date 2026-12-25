//! `cortetsu-waiting`: which session of Claude Code or Codex waits for its user.
//!
//! Each program runs `hook` itself, at the few moments that change the answer:
//! nothing of this stays running. A session that waits is one small file in the
//! runtime folder, that `modules/AgentsWaiting.qml` watches; what was asked is
//! never kept, only who asks, in which project and in which window.
//!
//! `connect` adds those hooks to the program's own configuration, keeps a copy of
//! it as it was, and `disconnect` puts back that copy byte by byte, or, when it
//! has changed since, takes out only what is ours.
use crate::common::{self, Result, atomic, call, emit, installed, json_load, text};
use serde_json::{Map, Value, json};
use std::{
    env, fs,
    io::{self, Read},
    path::{Path, PathBuf},
};

/// In every command of ours, and in nobody else's.
const MARK: &str = "cortetsu-waiting";

struct Agent {
    id: &'static str,
    name: &'static str,
    file: fn() -> PathBuf,
    /// Event, matcher and whether the program goes on without waiting for it.
    events: &'static [(&'static str, &'static str, bool)],
}

const AGENTS: [Agent; 2] = [
    Agent {
        id: "claude",
        name: "Claude Code",
        file: || common::xdg("CLAUDE_CONFIG_DIR", ".claude").join("settings.json"),
        events: &[
            (
                "Notification",
                "permission_prompt|elicitation_dialog|elicitation_url_dialog",
                true,
            ),
            ("Stop", "", true),
            ("StopFailure", "", true),
            ("UserPromptSubmit", "", true),
            ("PostToolUse", "", true),
            ("PostToolUseFailure", "", true),
            ("Interrupt", "", false),
            ("SessionEnd", "", false),
        ],
    },
    Agent {
        id: "codex",
        name: "Codex",
        file: || common::xdg("CODEX_HOME", ".codex").join("hooks.json"),
        events: &[
            ("PermissionRequest", "", true),
            ("Stop", "", true),
            ("UserPromptSubmit", "", true),
            ("PostToolUse", "", true),
            ("Interrupt", "", false),
            ("SessionEnd", "", false),
        ],
    },
];

fn agent(id: Option<&str>) -> Result<&'static Agent> {
    AGENTS
        .iter()
        .find(|agent| Some(agent.id) == id)
        .ok_or_else(|| "agente desconocido: claude o codex".into())
}

// --- What a session is doing ----------------------------------------------

fn folder() -> PathBuf {
    env::var_os("XDG_RUNTIME_DIR")
        .map_or_else(env::temp_dir, PathBuf::from)
        .join("cortetsu/waiting")
}

/// The file of a session. Its id comes from outside: only what a name can hold.
fn entry(agent: &str, session: &str) -> Option<PathBuf> {
    let fits = !session.is_empty()
        && session.len() <= 128
        && session
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_');
    fits.then(|| folder().join(format!("{agent}.{session}.json")))
}

#[derive(Debug, PartialEq)]
enum Change {
    Asks,
    Ended,
    Goes,
    Nothing,
}

/// What an event says about its session.
fn change(event: &Value) -> Change {
    match text(&event["hook_event_name"]) {
        "Notification" | "PermissionRequest" => Change::Asks,
        // With one of these it goes on by itself. A command left in the
        // background (a server) does not count: it can run for ever.
        "Stop"
            if event["session_crons"]
                .as_array()
                .is_some_and(|c| !c.is_empty())
                || event["background_tasks"]
                    .as_array()
                    .into_iter()
                    .flatten()
                    .any(|task| !matches!(text(&task["type"]), "shell" | "monitor")) =>
        {
            Change::Goes
        }
        "Stop" | "StopFailure" => Change::Ended,
        // A subagent goes on by itself while another one asks.
        "PostToolUse" | "PostToolUseFailure" if !event["agent_id"].is_null() => Change::Nothing,
        "UserPromptSubmit" | "PostToolUse" | "PostToolUseFailure" | "Interrupt" | "SessionEnd" => {
            Change::Goes
        }
        _ => Change::Nothing,
    }
}

/// Name, parent and start of a process. The name goes in parentheses and can
/// have any of them inside.
fn process(pid: u32) -> Option<(String, u32, u64)> {
    let stat = fs::read_to_string(format!("/proc/{pid}/stat")).ok()?;
    let (head, tail) = stat.rsplit_once(')')?;
    let fields: Vec<&str> = tail.split_whitespace().collect();
    Some((
        head.split_once('(')?.1.to_owned(),
        fields.get(1)?.parse().ok()?,
        fields.get(19)?.parse().ok()?,
    ))
}

/// A process and those above it, nearest first.
pub fn ancestors(mut pid: u32) -> Vec<u32> {
    let mut all = vec![];
    while pid > 1 && all.len() < 64 {
        all.push(pid);
        match process(pid) {
            Some((_, parent, _)) => pid = parent,
            None => break,
        }
    }
    all
}

/// Who called the hook: the nearest above that is not a shell on the way.
fn owner(above: &[u32]) -> Option<(u32, u64)> {
    above.iter().skip(1).find_map(|&pid| {
        let (name, _, start) = process(pid)?;
        (!matches!(name.as_str(), "sh" | "bash" | "dash" | "zsh" | "fish")).then_some((pid, start))
    })
}

pub fn hyprland(what: &str) -> Value {
    call("hyprctl", &["-j", what], 2)
        .ok()
        .and_then(|output| serde_json::from_slice(&output.stdout).ok())
        .unwrap_or(Value::Null)
}

/// The window that holds the session. A program with several windows is one
/// process: `typed` is the one where its user last wrote to this session, and
/// without it the one used last.
fn window(above: &[u32], clients: &Value, typed: Option<&str>) -> Option<String> {
    let clients = clients.as_array()?;
    above.iter().find_map(|&pid| {
        clients
            .iter()
            .filter(|client| client["pid"].as_u64() == Some(pid.into()))
            .min_by_key(|client| {
                (
                    typed != client["address"].as_str(),
                    client["focusHistoryID"].as_i64().unwrap_or(i64::MAX),
                )
            })
            .map(|client| text(&client["address"]).to_owned())
    })
}

/// Where the window of each session is kept, out of the folder that is watched.
fn typed(entry: &Path) -> PathBuf {
    folder()
        .with_file_name("waiting-windows")
        .join(entry.file_name().unwrap_or_default())
}

/// Whoever writes to a session does it in its window, that is in front.
fn remember(entry: &Path) -> Result<()> {
    let above = ancestors(std::process::id());
    let active = hyprland("activewindow");
    if !above
        .iter()
        .any(|&pid| active["pid"].as_u64() == Some(pid.into()))
    {
        return Ok(());
    }
    let owner = owner(&above);
    let value = json!({ "window": active["address"], "pid": owner.map(|o| o.0), "start": owner.map(|o| o.1) });
    atomic(&typed(entry), &serde_json::to_vec(&value)?, 0o600)?;
    Ok(())
}

/// Whether the program that wrote a file still runs, and not another with its number.
fn alive(value: &Value) -> bool {
    value["pid"].as_u64().is_none_or(|pid| {
        process(pid as u32).is_some_and(|(_, _, start)| Some(start) == value["start"].as_u64())
    })
}

fn hook(agent: &Agent) -> Result<()> {
    let mut input = String::new();
    io::stdin()
        .take(16 * 1024 * 1024)
        .read_to_string(&mut input)?;
    let event: Value = serde_json::from_str(&input)?;
    let Some(path) = entry(agent.id, text(&event["session_id"])) else {
        return Ok(());
    };
    let kind = match change(&event) {
        Change::Nothing => return Ok(()),
        Change::Goes => {
            // Most of the calls: a tool ended and nobody was being waited for.
            let _ = fs::remove_file(&path);
            return match text(&event["hook_event_name"]) {
                "UserPromptSubmit" => remember(&path),
                "SessionEnd" => Ok(fs::remove_file(typed(&path))?),
                _ => Ok(()),
            };
        }
        Change::Asks => "asks",
        Change::Ended => "ended",
    };
    let above = ancestors(std::process::id());
    let last = json_load(&typed(&path), Value::Null);
    let window = window(&above, &hyprland("clients"), last["window"].as_str());
    // What is in front needs no sign in the Hub. A window with several sessions
    // (tabs, the desktop application) counts as one.
    if window.is_some() && window.as_deref() == hyprland("activewindow")["address"].as_str() {
        let _ = fs::remove_file(path);
        return Ok(());
    }
    let owner = owner(&above);
    let project = Path::new(text(&event["cwd"]))
        .file_name()
        .map(|name| name.to_string_lossy().chars().take(60).collect::<String>())
        .unwrap_or_default();
    let value = json!({
        "agent": agent.name, "project": project, "kind": kind, "since": common::now(),
        "window": window, "pid": owner.map(|o| o.0), "start": owner.map(|o| o.1),
    });
    atomic(&path, &serde_json::to_vec(&value)?, 0o600)?;
    Ok(())
}

/// The sessions that wait: first those that cannot go on, then the oldest. One
/// whose program is gone, killed perhaps, waits for nobody.
fn waiting() -> Result<Vec<Value>> {
    fs::create_dir_all(folder())?;
    let mut all = vec![];
    for file in fs::read_dir(folder())?.flatten() {
        let path = file.path();
        if path.extension().is_none_or(|e| e != "json") {
            continue;
        }
        let mut value = json_load(&path, Value::Null);
        if !value.is_object() || !alive(&value) {
            let _ = fs::remove_file(&path);
            continue;
        }
        value["id"] = json!(path.file_stem().unwrap_or_default().to_string_lossy());
        all.push(value);
    }
    for file in fs::read_dir(typed(Path::new("")))
        .into_iter()
        .flatten()
        .flatten()
    {
        if !alive(&json_load(&file.path(), Value::Null)) {
            let _ = fs::remove_file(file.path());
        }
    }
    all.sort_by(|a, b| {
        (a["kind"] != "asks")
            .cmp(&(b["kind"] != "asks"))
            .then(common::number(&a["since"]).total_cmp(&common::number(&b["since"])))
    });
    Ok(all)
}

/// Its window has been in front since: whoever saw it does not need telling.
fn seen(id: &str) -> Result<()> {
    let (agent, session) = id.split_once('.').ok_or("sesión desconocida")?;
    let path = entry(self::agent(Some(agent))?.id, session).ok_or("sesión desconocida")?;
    match fs::remove_file(path) {
        Err(error) if error.kind() != io::ErrorKind::NotFound => Err(error.into()),
        _ => Ok(()),
    }
}

// --- The configuration of each program --------------------------------------

/// Goes on in silence when Cortetsu, or a generation with this helper, is gone.
fn command(agent: &Agent) -> String {
    let helper = format!("\"$HOME/.local/bin/{MARK}\"");
    format!("test ! -x {helper} || {helper} hook {}", agent.id)
}

fn ours(handler: &Value) -> bool {
    text(&handler["command"]).contains(MARK)
}

/// The configuration without our hooks, nor what only they had left empty.
fn without(mut settings: Value) -> Value {
    let Some(hooks) = settings.get_mut("hooks").and_then(Value::as_object_mut) else {
        return settings;
    };
    let mut emptied = false;
    hooks.retain(|_, groups| {
        let Some(groups) = groups.as_array_mut() else {
            return true;
        };
        let before = groups.len();
        groups.retain_mut(|group| {
            let Some(handlers) = group.get_mut("hooks").and_then(Value::as_array_mut) else {
                return true;
            };
            let before = handlers.len();
            handlers.retain(|handler| !ours(handler));
            before == handlers.len() || !handlers.is_empty()
        });
        let gone = before != groups.len() && groups.is_empty();
        emptied |= gone;
        !gone
    });
    if emptied && hooks.is_empty() {
        settings
            .as_object_mut()
            .expect("it had hooks")
            .shift_remove("hooks");
    }
    settings
}

fn with(settings: Value, agent: &Agent) -> Result<Value> {
    let mut settings = without(settings);
    let hooks = settings
        .as_object_mut()
        .ok_or("no es un objeto JSON")?
        .entry("hooks")
        .or_insert_with(|| json!({}))
        .as_object_mut()
        .ok_or("sus «hooks» no son un objeto JSON")?;
    for (event, matcher, background) in agent.events {
        let mut handler = json!({ "type": "command", "command": command(agent), "timeout": if *background { 5 } else { 1 } });
        if *background {
            handler["async"] = json!(true);
        }
        let mut group = Map::new();
        if !matcher.is_empty() {
            group.insert("matcher".into(), json!(matcher));
        }
        group.insert("hooks".into(), json!([handler]));
        hooks
            .entry(*event)
            .or_insert_with(|| json!([]))
            .as_array_mut()
            .ok_or_else(|| format!("sus hooks de «{event}» no son una lista"))?
            .push(Value::Object(group));
    }
    Ok(settings)
}

fn written(settings: &Value) -> Result<Vec<u8>> {
    let mut bytes = serde_json::to_vec_pretty(settings)?;
    bytes.push(b'\n');
    Ok(bytes)
}

/// A configuration can be a link to where its owner keeps it. One that leads
/// nowhere (a disk to mount) is not a missing file: it would be replaced.
fn target(agent: &Agent) -> Result<PathBuf> {
    let path = (agent.file)();
    match fs::canonicalize(&path) {
        Ok(real) => Ok(real),
        Err(_) if fs::symlink_metadata(&path).is_ok() => Err(format!(
            "{} es un enlace que no lleva a ningún archivo",
            path.display()
        )
        .into()),
        Err(_) => Ok(path),
    }
}

/// `None` when there is no file yet.
fn read(path: &Path) -> Result<Option<Vec<u8>>> {
    match fs::read(path) {
        Ok(bytes) => Ok(Some(bytes)),
        Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(None),
        Err(error) => Err(error.into()),
    }
}

fn parsed(path: &Path, bytes: Option<&[u8]>) -> Result<Value> {
    let Some(bytes) = bytes else {
        return Ok(json!({}));
    };
    let value: Value = serde_json::from_slice(bytes)
        .map_err(|error| format!("{} no es JSON válido: {error}", path.display()))?;
    value
        .is_object()
        .then_some(value)
        .ok_or_else(|| format!("{} no es un objeto JSON", path.display()).into())
}

/// The program can write its configuration at any moment: the new one is ready
/// beside it before looking whether it is still what was read.
fn replace(path: &Path, read_before: Option<&[u8]>, data: &[u8]) -> Result<()> {
    use std::os::unix::fs::PermissionsExt;
    let mode = fs::metadata(path).map_or(0o600, |m| m.permissions().mode() & 0o777);
    let mut ready = path.as_os_str().to_owned();
    ready.push(".cortetsu");
    let ready = PathBuf::from(ready);
    atomic(&ready, data, mode)?;
    if read(path)?.as_deref() != read_before {
        fs::remove_file(ready)?;
        return Err(format!("{} acaba de cambiar; vuelve a intentarlo", path.display()).into());
    }
    Ok(fs::rename(ready, path)?)
}

fn backup(agent: &Agent) -> PathBuf {
    common::state().join(format!("waiting/{}.before", agent.id))
}

fn connected(settings: &Value) -> bool {
    settings["hooks"].as_object().is_some_and(|hooks| {
        hooks
            .values()
            .filter_map(Value::as_array)
            .flatten()
            .filter_map(|group| group["hooks"].as_array())
            .flatten()
            .any(ours)
    })
}

fn connect(agent: &Agent) -> Result<()> {
    let path = target(agent)?;
    let before = read(&path)?;
    let settings = parsed(&path, before.as_deref())?;
    if connected(&settings) {
        return Ok(());
    }
    let after = with(settings, agent)?;
    // Without a file before, an empty copy: no JSON is empty.
    atomic(&backup(agent), before.as_deref().unwrap_or_default(), 0o600)?;
    replace(&path, before.as_deref(), &written(&after)?)
}

fn disconnect(agent: &Agent) -> Result<()> {
    let path = target(agent)?;
    let Some(now) = read(&path)? else {
        return Ok(());
    };
    let settings = parsed(&path, Some(&now))?;
    if !connected(&settings) {
        return Ok(());
    }
    let copy = read(&backup(agent))?;
    let untouched = copy.as_deref().is_some_and(|copy| {
        parsed(&path, (!copy.is_empty()).then_some(copy))
            .and_then(|before| written(&with(before, agent)?))
            .is_ok_and(|after| after == now)
    });
    match copy {
        Some(copy) if untouched && copy.is_empty() => fs::remove_file(&path)?,
        Some(copy) if untouched => replace(&path, Some(&now), &copy)?,
        _ => replace(&path, Some(&now), &written(&without(settings))?)?,
    }
    for file in [folder(), typed(Path::new(""))]
        .iter()
        .flat_map(fs::read_dir)
        .flatten()
        .flatten()
    {
        if file
            .file_name()
            .to_string_lossy()
            .starts_with(&format!("{}.", agent.id))
        {
            let _ = fs::remove_file(file.path());
        }
    }
    let _ = fs::remove_file(backup(agent));
    Ok(())
}

/// What Settings shows before touching anything: where, and exactly what.
fn status(agent: &Agent) -> Value {
    let settings = target(agent).and_then(|path| parsed(&path, read(&path)?.as_deref()));
    json!({
        "id": agent.id, "name": agent.name, "installed": installed(agent.id).is_some(),
        "path": (agent.file)().display().to_string().replacen(&common::home().display().to_string(), "~", 1),
        "connected": settings.as_ref().is_ok_and(connected),
        "error": settings.as_ref().err().map(ToString::to_string),
        "command": command(agent),
        "events": agent.events.iter().map(|event| event.0).collect::<Vec<_>>(),
    })
}

fn statuses() -> Value {
    json!(AGENTS.iter().map(status).collect::<Vec<_>>())
}

pub fn main(args: &[String]) -> Result<i32> {
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    match args[..] {
        // Whatever happens here is no reason to disturb the program.
        ["hook", id] => {
            let _ = agent(Some(id)).and_then(hook);
        }
        ["list"] => emit(&json!(waiting()?))?,
        ["seen", id] => seen(id)?,
        ["status"] => emit(&statuses())?,
        // Both answer how it was left, that is what Settings shows next.
        ["connect", id] => {
            connect(agent(Some(id))?)?;
            emit(&statuses())?;
        }
        ["disconnect", id] => {
            disconnect(agent(Some(id))?)?;
            emit(&statuses())?;
        }
        _ => {
            eprintln!(
                "uso: cortetsu-waiting status | list | connect AGENTE | disconnect AGENTE | seen SESIÓN"
            );
            return Ok(2);
        }
    }
    Ok(0)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn events(settings: &Value) -> Vec<&String> {
        settings["hooks"].as_object().unwrap().keys().collect()
    }

    #[test]
    fn our_hooks_go_in_beside_the_others_and_out_alone() {
        let mine = json!({"model": "x", "hooks": {
            "Stop": [{"hooks": [{"type": "command", "command": "nota.py"}]}],
            "PreToolUse": []
        }, "z": 1});
        for agent in &AGENTS {
            let after = with(mine.clone(), agent).unwrap();
            assert!(connected(&after) && !connected(&mine));
            assert_eq!(after["hooks"]["Stop"][0], mine["hooks"]["Stop"][0]);
            assert_eq!(after["hooks"]["Stop"].as_array().unwrap().len(), 2);
            assert_eq!(events(&after).len(), agent.events.len() + 1);
            // Twice is once, and out it is as it was, order included.
            assert_eq!(with(after.clone(), agent).unwrap(), after);
            assert_eq!(without(after).to_string(), mine.to_string());
            assert_eq!(
                without(with(json!({}), agent).unwrap()).to_string(),
                "{}",
                "what we created goes with us"
            );
        }
        for wrong in [json!({"hooks": []}), json!({"hooks": {"Stop": {}}})] {
            assert!(with(wrong, &AGENTS[0]).is_err());
        }
    }

    #[test]
    fn a_handler_of_somebody_else_in_our_group_stays() {
        let mut shared = with(json!({}), &AGENTS[0]).unwrap();
        shared["hooks"]["Stop"][0]["hooks"]
            .as_array_mut()
            .unwrap()
            .push(json!({"type": "command", "command": "otro"}));
        assert_eq!(
            without(shared),
            json!({"hooks": {"Stop": [{"hooks": [{"type": "command", "command": "otro"}]}]}})
        );
    }

    #[test]
    fn it_waits_when_it_asks_or_ends_unless_it_goes_on_alone() {
        let event = |name: &str, extra: Value| {
            let mut event = extra;
            event["hook_event_name"] = json!(name);
            change(&event)
        };
        assert_eq!(event("Notification", json!({})), Change::Asks);
        assert_eq!(event("PermissionRequest", json!({})), Change::Asks);
        assert_eq!(event("Stop", json!({})), Change::Ended);
        assert_eq!(
            event("Stop", json!({"session_crons": [{"id": "a"}]})),
            Change::Goes
        );
        assert_eq!(
            event("Stop", json!({"background_tasks": [{"type": "subagent"}]})),
            Change::Goes
        );
        assert_eq!(
            event("Stop", json!({"background_tasks": [{"type": "shell"}]})),
            Change::Ended
        );
        assert_eq!(event("UserPromptSubmit", json!({})), Change::Goes);
        assert_eq!(event("PostToolUse", json!({})), Change::Goes);
        assert_eq!(
            event("PostToolUse", json!({"agent_id": "a"})),
            Change::Nothing,
            "a subagent does not answer for the others"
        );
        assert_eq!(event("Otro", json!({})), Change::Nothing);
    }

    #[test]
    fn a_session_is_a_name_and_nothing_else() {
        assert!(entry("claude", "00893aaf-19fa").is_some());
        for wrong in ["", "../../x", "a/b", "a.b", &"a".repeat(129)] {
            assert!(entry("claude", wrong).is_none(), "{wrong}");
        }
    }

    #[test]
    fn the_nearest_window_and_of_those_the_last_used() {
        let clients = json!([
            {"pid": 9, "address": "0x1", "focusHistoryID": 0},
            {"pid": 5, "address": "0x2", "focusHistoryID": 4},
            {"pid": 5, "address": "0x3", "focusHistoryID": 2}
        ]);
        let of = |above: &[u32], typed| window(above, &clients, typed);
        assert_eq!(of(&[2, 5, 9], None).as_deref(), Some("0x3"));
        assert_eq!(of(&[2, 5, 9], Some("0x2")).as_deref(), Some("0x2"));
        // Closed since, or somebody else's by now.
        assert_eq!(of(&[2, 5, 9], Some("0x1")).as_deref(), Some("0x3"));
        assert_eq!(of(&[2, 3], None), None);
        assert_eq!(window(&[2], &Value::Null, None), None);
    }
}
