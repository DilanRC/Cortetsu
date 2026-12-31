//! `cortetsu-privacy`: what the clipboard history keeps and what the portal
//! was told to allow (docs/PRIVACY.md).
//!
//! `watch` stands where `clipse -listen` stood: the same two `wl-paste --watch`,
//! with `store` in between, which hands the copy to clipse or, during a pause,
//! drops it. A pause is a file of the session with its deadline: nothing has to
//! be alive for it to end, and logging out ends it too.
//!
//! No answer of this helper carries copied text, only counts and times.
use crate::common::{self, Result, atomic, emit, installed, json_load, text};
use serde_json::{Map, Value, json};
use sha2::{Digest, Sha256};
use std::{
    env, fs, io,
    os::unix::{fs::MetadataExt, process::CommandExt},
    path::{Path, PathBuf},
    process::{Command, Stdio},
};

const USAGE: &str = "uso: cortetsu-privacy status | permissions | watch | store | pause [MINUTOS] | resume | expire CUÁNDO MINUTOS|off | sweep | exclude CLASE on|off";
/// A pause or an expiry longer than this is a mistake.
const LONGEST: f64 = 7.0 * 24.0 * 60.0;

fn clipse() -> PathBuf {
    common::config().join("clipse")
}
fn history_path() -> PathBuf {
    clipse().join("clipboard_history.json")
}
fn pause_path() -> PathBuf {
    env::var_os("XDG_RUNTIME_DIR")
        .map_or_else(env::temp_dir, PathBuf::from)
        .join("cortetsu/clipboard-pause.json")
}
fn expiry_path() -> PathBuf {
    common::state().join("clipboard/expiry.json")
}

fn minutes(value: Option<&String>) -> Result<f64> {
    value
        .and_then(|v| v.parse::<f64>().ok())
        .filter(|v| *v > 0.0 && *v <= LONGEST)
        .ok_or_else(|| "los minutos van de más de 0 a una semana".into())
}

// --- The watchers -----------------------------------------------------------

/// Who passes on what is copied: "cortetsu", which can pause, "clipse", which
/// cannot, or "none".
fn watcher() -> &'static str {
    let me = nix::unistd::geteuid().as_raw();
    let mut found = "none";
    for entry in fs::read_dir("/proc").into_iter().flatten().flatten() {
        if !entry
            .file_name()
            .to_string_lossy()
            .bytes()
            .all(|b| b.is_ascii_digit())
            || entry.metadata().map(|m| m.uid()).ok() != Some(me)
        {
            continue;
        }
        let line = fs::read(entry.path().join("cmdline")).unwrap_or_default();
        let args: Vec<_> = line
            .split(|b| *b == 0)
            .map(String::from_utf8_lossy)
            .collect();
        if !args.iter().take(2).any(|a| a.ends_with("wl-paste"))
            || !args.iter().any(|a| a == "--watch")
        {
            continue;
        }
        if args.iter().any(|a| a.ends_with("cortetsu-privacy")) {
            return "cortetsu";
        }
        if args.iter().any(|a| a.ends_with("clipse")) {
            found = "clipse";
        }
    }
    found
}

fn watch() -> Result<i32> {
    if watcher() != "none" {
        eprintln!("cortetsu-privacy: el portapapeles ya tiene quien lo vigile");
        return Ok(0);
    }
    // By name, so that a later generation is the one that runs.
    let paste = |kind: &str| {
        let mut command = Command::new("wl-paste");
        command
            .args(["--type", kind, "--watch", "cortetsu-privacy", "store"])
            .stdin(Stdio::null());
        command
    };
    paste("text").spawn()?;
    Err(paste("image/png").exec().into())
}

/// Until when, or None. `until` 0 is «until I say so».
fn paused() -> Option<f64> {
    let until = json_load(&pause_path(), Value::Null)["until"].as_f64()?;
    (until == 0.0 || until > common::now()).then_some(until)
}

fn store() -> Result<i32> {
    if paused().is_some() {
        // Read to the end: whoever copies must not find a closed pipe.
        io::copy(&mut io::stdin().lock(), &mut io::sink())?;
        return Ok(0);
    }
    Err(Command::new("clipse").arg("-wl-store").exec().into())
}

fn pause(length: Option<&String>) -> Result<()> {
    if watcher() == "clipse" {
        return Err("a esta sesión la vigila clipse, que no sabe parar: la pausa funciona desde el próximo inicio de sesión".into());
    }
    let until = match length {
        Some(_) => common::now() + minutes(length)? * 60.0,
        None => 0.0,
    };
    common::json_save(&pause_path(), &json!({ "until": until }))
}

fn remove(path: &Path) -> Result<()> {
    match fs::remove_file(path) {
        Err(e) if e.kind() != io::ErrorKind::NotFound => Err(e.into()),
        _ => Ok(()),
    }
}

// --- Entries that expire ----------------------------------------------------

/// clipse's own copy of an image, or None: the path comes from a file that
/// anyone can edit.
fn image(entry: &Value) -> Option<PathBuf> {
    let path = PathBuf::from(entry["filePath"].as_str()?);
    (path.parent() == Some(&clipse().join("tmp_files")) && path.file_name().is_some())
        .then_some(path)
}

/// What an entry holds, not when it was copied: pasting it again records it
/// anew, and it must expire all the same.
fn key(entry: &Value) -> Option<String> {
    let (kind, data) = match image(entry) {
        Some(path) => ("i", fs::read(path).ok()?),
        None => ("t", entry["value"].as_str()?.as_bytes().to_vec()),
    };
    let hash: String = Sha256::digest(&data)
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect();
    Some(format!("{kind}:{hash}"))
}

fn entries(history: &Value) -> &[Value] {
    history["clipboardHistory"]
        .as_array()
        .map_or(&[], Vec::as_slice)
}

fn deadlines() -> Map<String, Value> {
    match json_load(&expiry_path(), Value::Null) {
        Value::Object(map) => map,
        _ => Map::new(),
    }
}

fn save_deadlines(map: Map<String, Value>) -> Result<()> {
    if map.is_empty() {
        return remove(&expiry_path());
    }
    common::json_save(&expiry_path(), &Value::Object(map))
}

fn expire(recorded: &str, length: &str) -> Result<()> {
    let history = common::json_object(&history_path())?;
    let key = entries(&history)
        .iter()
        .find(|entry| text(&entry["recorded"]) == recorded)
        .and_then(key)
        .ok_or("ese elemento ya no está en el historial")?;
    let mut map = deadlines();
    if length == "off" {
        map.shift_remove(&key);
    } else {
        let length = minutes(Some(&length.to_string()))?;
        map.insert(key, json!(common::now() + length * 60.0));
    }
    save_deadlines(map)
}

/// Takes out of the history what is due, with its images, and forgets the
/// deadlines of what is gone. Says how many went.
fn sweep() -> Result<usize> {
    let mut map = deadlines();
    if map.is_empty() {
        return Ok(0);
    }
    let path = history_path();
    let mut history = common::json_object(&path)?;
    let now = common::now();
    let mut alive = Vec::new();
    let mut seen = Vec::new();
    let mut files = Vec::new();
    let mut gone = 0;
    for entry in entries(&history) {
        let key = key(entry).filter(|key| map.contains_key(key));
        let due = key
            .as_ref()
            .is_some_and(|key| map[key].as_f64().is_none_or(|at| at <= now));
        seen.extend(key);
        if due {
            gone += 1;
            files.extend(image(entry));
        } else {
            alive.push(entry.clone());
        }
    }
    if gone > 0 {
        let mode = fs::metadata(&path)?.mode() & 0o777;
        files.retain(|file| {
            !alive
                .iter()
                .any(|entry| image(entry).as_ref() == Some(file))
        });
        history["clipboardHistory"] = Value::Array(alive);
        atomic(&path, &serde_json::to_vec_pretty(&history)?, mode)?;
        for file in files {
            remove(&file)?;
        }
    }
    map.retain(|key, at| seen.contains(key) && at.as_f64().is_some_and(|at| at > now));
    save_deadlines(map)?;
    Ok(gone)
}

// --- Applications it does not listen to -------------------------------------

/// clipse compares each one with the class of the window in front when
/// something is copied: a piece of it is enough, in any case.
fn exclude(class: &str, on: bool) -> Result<()> {
    if class.trim().len() < 2 || class.len() > 200 || class.chars().any(char::is_control) {
        return Err("esa clase de ventana no vale".into());
    }
    let path = clipse().join("config.json");
    if !path.exists() {
        return Err("clipse todavía no ha creado su configuración".into());
    }
    let mut config = common::json_object(&path)?;
    let mut list: Vec<Value> = config["excludedApps"]
        .as_array()
        .cloned()
        .unwrap_or_default();
    list.retain(|app| !text(app).eq_ignore_ascii_case(class));
    if on {
        list.push(json!(class));
    }
    config["excludedApps"] = Value::Array(list);
    let mode = fs::metadata(&path)?.mode() & 0o777;
    // Its folder may hold a link to a file kept elsewhere: write the real one.
    atomic(
        &fs::canonicalize(&path)?,
        &serde_json::to_vec_pretty(&config)?,
        mode,
    )?;
    Ok(())
}

fn status() -> Result<Value> {
    let history = json_load(&history_path(), Value::Null);
    let list = entries(&history);
    let map = deadlines();
    let config = json_load(&clipse().join("config.json"), Value::Null);
    let mut expiring = Map::new();
    if !map.is_empty() {
        for entry in list {
            if let Some(at) = key(entry).and_then(|key| map.get(&key).cloned()) {
                expiring.insert(text(&entry["recorded"]).to_string(), at);
            }
        }
    }
    Ok(json!({
        "installed": installed("clipse").is_some(),
        "watcher": watcher(),
        "paused": paused().is_some(),
        "until": paused().unwrap_or(0.0),
        "known": history.is_object(),
        "count": list.len(),
        "pinned": list.iter().filter(|e| e["pinned"] == true).count(),
        "images": list.iter().filter(|e| image(e).is_some()).count(),
        "limit": config["maxHistory"],
        "deleteAfter": config["deleteAfter"],
        "excluded": config["excludedApps"],
        "expiring": expiring,
    }))
}

// --- What the portal remembers ----------------------------------------------

/// The tables xdg-desktop-portal keeps. `devices` and `location` name what they
/// are about; the ids of the others are tokens, which are not repeated.
const TABLES: [&str; 7] = [
    "devices",
    "location",
    "screencast",
    "remote-desktop",
    "screenshot",
    "background",
    "notifications",
];

fn permissions() -> Value {
    const NAME: &str = "org.freedesktop.impl.portal.PermissionStore";
    let read = || -> zbus::Result<Vec<Value>> {
        let connection = zbus::blocking::Connection::session()?;
        let proxy = zbus::blocking::Proxy::new(
            &connection,
            NAME,
            "/org/freedesktop/impl/portal/PermissionStore",
            NAME,
        )?;
        let mut grants = Vec::new();
        for table in TABLES {
            let ids: Vec<String> = proxy.call("List", &(table,))?;
            for id in ids {
                type Found = (
                    std::collections::HashMap<String, Vec<String>>,
                    zbus::zvariant::OwnedValue,
                );
                // Taken back between one call and the next: no longer there.
                let Ok((apps, _)) = proxy.call::<_, _, Found>("Lookup", &(table, id.as_str()))
                else {
                    continue;
                };
                let mut apps: Vec<_> = apps.into_iter().collect();
                apps.sort();
                for (app, values) in apps {
                    let first = values.first().map_or("", String::as_str);
                    grants.push(json!({
                        "table": table,
                        "what": if table == "devices" { id.as_str() } else { "" },
                        "app": app,
                        "state": match first.to_ascii_lowercase().as_str() {
                            "no" | "none" => "denied",
                            "ask" | "" => "asks",
                            _ => "allowed",
                        },
                    }));
                }
            }
        }
        Ok(grants)
    };
    match read() {
        Ok(grants) => json!({ "known": true, "grants": grants }),
        Err(error) => {
            eprintln!("cortetsu-privacy: {error}");
            json!({ "known": false, "grants": [] })
        }
    }
}

pub fn main(args: &[String]) -> Result<i32> {
    let words: Vec<&str> = args.iter().map(String::as_str).collect();
    match words.as_slice() {
        ["watch"] => return watch(),
        ["store"] => return store(),
        ["status"] => {}
        ["permissions"] => {
            emit(&permissions())?;
            return Ok(0);
        }
        ["pause"] | ["pause", _] => pause(args.get(1))?,
        ["resume"] => remove(&pause_path())?,
        ["expire", recorded, length] => expire(recorded, length)?,
        ["sweep"] => {
            sweep()?;
        }
        ["exclude", class, "on"] => exclude(class, true)?,
        ["exclude", class, "off"] => exclude(class, false)?,
        _ => {
            eprintln!("{USAGE}");
            return Ok(2);
        }
    }
    emit(&status()?)?;
    Ok(0)
}
