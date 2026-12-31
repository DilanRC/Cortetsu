//! `cortetsu-privacy`: what the clipboard history keeps and what the portal
//! was told to allow (docs/PRIVACY.md).
//!
//! `watch` stands where `clipse -listen` stood: the same two `wl-paste --watch`,
//! with `store` in between, which hands the copy to clipse or, during a pause,
//! drops it. A pause is a file of the session with its deadline: nothing has to
//! be alive for it to end, and logging out ends it too.
//!
//! clipse rewrites its whole history on every copy, and so does a sweep: `store`
//! holds `history.lock` until clipse has ended (it saves before it does) and
//! `sweep` and `expire` hold it too. Who calls clipse without this helper does
//! not know of that lock, so with one of those around a sweep waits.
//!
//! No answer of this helper carries copied text, only counts and times.
use crate::common::{self, Result, atomic, emit, installed, json_load, text};
use serde_json::{Map, Value, json};
use sha2::{Digest, Sha256};
use std::{
    env, fs, io,
    os::unix::{
        fs::{MetadataExt, OpenOptionsExt},
        process::{CommandExt, ExitStatusExt},
    },
    path::{Path, PathBuf},
    process::{Command, Stdio},
    thread,
    time::{Duration, Instant},
};

const USAGE: &str = "uso: cortetsu-privacy status | permissions | watch | store | pause [MINUTOS] | resume | expire CUÁNDO MINUTOS|off | sweep | forget CUÁNDO | pin CUÁNDO on|off | clear HASTA | exclude CLASE on|off";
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

/// The one that changes the history or its deadlines. Whoever copied is waiting
/// at the other end of a pipe, so nobody waits here for ever.
fn exclusive() -> Result<fs::File> {
    let path = common::state().join("clipboard/history.lock");
    let start = Instant::now();
    loop {
        match common::lock(&path, true) {
            Err(e)
                if e.raw_os_error() == Some(nix::libc::EWOULDBLOCK)
                    && start.elapsed() < Duration::from_secs(3) =>
            {
                thread::sleep(Duration::from_millis(5));
            }
            Err(e) if e.raw_os_error() == Some(nix::libc::EWOULDBLOCK) => {
                return Err("el historial está ocupado".into());
            }
            other => return Ok(other?),
        }
    }
}

fn minutes(value: Option<&String>) -> Result<f64> {
    value
        .and_then(|v| v.parse::<f64>().ok())
        .filter(|v| *v > 0.0 && *v <= LONGEST)
        .ok_or_else(|| "los minutos van de más de 0 a una semana".into())
}

// --- The watchers -----------------------------------------------------------

/// Whether a process keeps the same history as this one: another home, as the
/// one of a realm, has its own. One that cannot be asked counts.
fn same_history(process: &Path) -> bool {
    let Ok(all) = fs::read(process.join("environ")) else {
        return true;
    };
    let value = |name: &str| {
        all.split(|b| *b == 0)
            .filter_map(|pair| pair.strip_prefix(name.as_bytes())?.strip_prefix(b"="))
            .find(|value| !value.is_empty())
            .map(|value| PathBuf::from(String::from_utf8_lossy(value).into_owned()))
    };
    value("XDG_CONFIG_HOME")
        .or_else(|| value("HOME").map(|home| home.join(".config")))
        .is_none_or(|config| config == common::config())
}

const KINDS: [&str; 2] = ["text", "image/png"];

/// Who passes on each of KINDS: "cortetsu", "clipse" (straight to it, or by
/// itself with -listen) or "none"; and whether clipse is open on its own, which
/// writes the history too.
fn listeners() -> ([&'static str; 2], bool) {
    let me = nix::unistd::geteuid().as_raw();
    let mut found = ["none"; 2];
    let mut alone = false;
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
            .filter(|a| !a.is_empty())
            .collect();
        let is = |arg: &str, name: &str| arg.rsplit('/').next() == Some(name);
        if args.first().is_some_and(|a| is(a, "clipse")) {
            if !same_history(&entry.path()) {
                continue;
            }
            // What `store` started, or an order that only reads, is no listener.
            let word = args.get(1).map(|a| a.trim_start_matches('-'));
            alone |= word.is_none();
            if matches!(word, Some("listen" | "listen-shell")) {
                found = ["clipse"; 2];
            }
            continue;
        }
        if !args.iter().take(2).any(|a| is(a, "wl-paste")) {
            continue;
        }
        let Some(watch) = args.iter().position(|a| a == "--watch" || a == "-w") else {
            continue;
        };
        if !same_history(&entry.path()) {
            continue;
        }
        let owner = if args[watch..].iter().any(|a| is(a, "cortetsu-privacy")) {
            "cortetsu"
        } else if args[watch..].iter().any(|a| is(a, "clipse")) {
            "clipse"
        } else {
            continue;
        };
        // Without a type it passes on both.
        let kind = args[..watch]
            .iter()
            .position(|a| a == "--type" || a == "-t")
            .and_then(|at| args.get(at + 1));
        for (slot, name) in found.iter_mut().zip(KINDS) {
            // The one that does not know the lock is the one that counts.
            if kind.is_none_or(|k| k.split('/').next() == name.split('/').next())
                && *slot != "clipse"
            {
                *slot = owner;
            }
        }
    }
    (found, alone)
}

/// "cortetsu" and "clipse" when both kinds are theirs, "none" when nobody
/// listens, "partial" when only one kind has this helper and the other nobody,
/// "mixed" for the rest.
fn watcher(found: [&'static str; 2]) -> &'static str {
    match found {
        [a, b] if a == b => a,
        ["cortetsu", "none"] | ["none", "cortetsu"] => "partial",
        _ => "mixed",
    }
}

/// Why the history cannot be rewritten safely now, or "".
fn uncoordinated() -> &'static str {
    let (found, alone) = listeners();
    if found.contains(&"clipse") {
        "listener"
    } else if alone {
        "open"
    } else {
        ""
    }
}

fn watch() -> Result<i32> {
    let (found, _) = listeners();
    // By name, so that a later generation is the one that runs.
    let mut missing: Vec<Command> = KINDS
        .iter()
        .zip(found)
        .filter(|(_, owner)| *owner == "none")
        .map(|(kind, _)| {
            let mut command = Command::new("wl-paste");
            command
                .args(["--type", kind, "--watch", "cortetsu-privacy", "store"])
                .stdin(Stdio::null());
            command
        })
        .collect();
    let Some(mut last) = missing.pop() else {
        eprintln!("cortetsu-privacy: el portapapeles ya tiene quien lo vigile");
        return Ok(0);
    };
    for mut command in missing {
        command.spawn()?;
    }
    Err(last.exec().into())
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
    // Held until clipse ends, which is after it has saved. Without the lock in
    // three seconds the copy goes in all the same: dropping it is worse.
    let held = exclusive();
    if let Err(error) = &held {
        eprintln!("cortetsu-privacy: {error}");
    }
    let status = Command::new("clipse").arg("-wl-store").status()?;
    Ok(status
        .code()
        .unwrap_or_else(|| 128 + status.signal().unwrap_or(0)))
}

fn pause(length: Option<&String>) -> Result<()> {
    if listeners().0.contains(&"clipse") {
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

/// The bytes of an image of clipse's. A link is not one: it may lead anywhere.
fn picture(path: &Path) -> io::Result<Vec<u8>> {
    let mut data = Vec::new();
    let mut file = fs::OpenOptions::new()
        .read(true)
        .custom_flags(nix::libc::O_NOFOLLOW | nix::libc::O_NONBLOCK)
        .open(path)?;
    if !file.metadata()?.is_file() {
        return Err(io::ErrorKind::InvalidInput.into());
    }
    io::Read::read_to_end(&mut file, &mut data)?;
    Ok(data)
}

fn mark(kind: &str, data: &[u8]) -> String {
    let hash: String = Sha256::digest(data)
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect();
    format!("{kind}:{hash}")
}

/// What an entry holds, not when it was copied: pasting it again records it
/// anew, and it must expire all the same.
fn key(entry: &Value) -> Option<String> {
    match image(entry) {
        Some(path) => Some(mark("i", &picture(&path).ok()?)),
        None => Some(mark("t", entry["value"].as_str()?.as_bytes())),
    }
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
    let _held = exclusive()?;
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

/// One change asked for from the panel, on what the file holds now and not on
/// what the panel last read. `keep` says which entries stay; the images of the
/// rest go once the history without them is saved.
fn edit(keep: impl Fn(&mut Value) -> bool) -> Result<usize> {
    let _held = exclusive()?;
    let path = history_path();
    let mut history = common::json_object(&path)?;
    let (mut alive, mut gone) = (Vec::new(), Vec::new());
    for entry in entries(&history) {
        let mut entry = entry.clone();
        if keep(&mut entry) {
            alive.push(entry);
        } else {
            gone.push(entry);
        }
    }
    let used: Vec<PathBuf> = alive.iter().filter_map(image).collect();
    let mode = fs::metadata(&path)?.mode() & 0o777;
    history["clipboardHistory"] = Value::Array(alive);
    atomic(&path, &serde_json::to_vec_pretty(&history)?, mode)?;
    for file in gone.iter().filter_map(image).filter(|f| !used.contains(f)) {
        remove(&file)?;
    }
    Ok(gone.len())
}

fn pin(recorded: &str, on: bool) -> Result<()> {
    let found = std::cell::Cell::new(false);
    edit(|entry| {
        if text(&entry["recorded"]) == recorded {
            entry["pinned"] = json!(on);
            found.set(true);
        }
        true
    })?;
    found
        .get()
        .then_some(())
        .ok_or_else(|| "ese elemento ya no está en el historial".into())
}

/// Takes out of the history what is due, with its images, and forgets the
/// deadlines of what is gone. The deadlines go last: cut short at any point,
/// the next one finishes, images included. Does nothing while somebody who
/// does not know the lock may write.
fn sweep() -> Result<()> {
    if deadlines().is_empty() {
        return Ok(());
    }
    let _held = exclusive()?;
    if !uncoordinated().is_empty() {
        return Ok(());
    }
    let mut map = deadlines();
    let path = history_path();
    let mut history = common::json_object(&path)?;
    let now = common::now();
    let due = |map: &Map<String, Value>, key: &String| {
        map.get(key)
            .is_some_and(|at| at.as_f64().is_none_or(|at| at <= now))
    };
    let mut alive = Vec::new();
    let mut seen = Vec::new();
    let mut gone = false;
    for entry in entries(&history) {
        let key = key(entry);
        if key.as_ref().is_some_and(|key| due(&map, key)) {
            gone = true;
        } else {
            seen.extend(key);
            alive.push(entry.clone());
        }
    }
    let used: Vec<PathBuf> = alive.iter().filter_map(image).collect();
    if gone {
        let mode = fs::metadata(&path)?.mode() & 0o777;
        history["clipboardHistory"] = Value::Array(alive);
        atomic(&path, &serde_json::to_vec_pretty(&history)?, mode)?;
    }
    if map
        .keys()
        .any(|key| key.starts_with("i:") && due(&map, key))
    {
        for entry in fs::read_dir(clipse().join("tmp_files"))
            .into_iter()
            .flatten()
            .flatten()
        {
            let file = entry.path();
            if !used.contains(&file)
                && picture(&file).is_ok_and(|data| due(&map, &mark("i", &data)))
            {
                remove(&file)?;
            }
        }
    }
    map.retain(|key, at| seen.contains(key) && at.as_f64().is_some_and(|at| at > now));
    save_deadlines(map)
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
    let (found, _) = listeners();
    let mut expiring = Map::new();
    let mut overdue = 0;
    if !map.is_empty() {
        for entry in list {
            if let Some(at) = key(entry).and_then(|key| map.get(&key).cloned()) {
                overdue += usize::from(at.as_f64().is_none_or(|at| at <= common::now()));
                expiring.insert(text(&entry["recorded"]).to_string(), at);
            }
        }
    }
    Ok(json!({
        "installed": installed("clipse").is_some(),
        "watcher": watcher(found),
        "overdue": overdue,
        // Why what is due stays for now: "listener", "open" or "".
        "waiting": if overdue > 0 { uncoordinated() } else { "" },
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
        ["forget", recorded] => {
            edit(|entry| text(&entry["recorded"]) != *recorded)?;
        }
        ["pin", recorded, "on"] => pin(recorded, true)?,
        ["pin", recorded, "off"] => pin(recorded, false)?,
        // Up to the newest one that was on screen: a later copy stays.
        ["clear", newest] => {
            edit(|entry| entry["pinned"] == true || text(&entry["recorded"]) > *newest)?;
        }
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
