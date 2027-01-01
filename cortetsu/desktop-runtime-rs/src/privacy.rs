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
//! not know of that lock, so with one of those around a sweep waits. A copy
//! that gets no turn in time is not written: `status` says so, without saying
//! what it was, and the copy stays where it can still be pasted from.
//!
//! No answer of this helper carries copied text, only counts and times.
use crate::common::{self, Result, atomic, emit, installed, json_load, text};
use serde_json::{Map, Value, json};
use sha2::{Digest, Sha256};
use std::{
    env, fs, io,
    os::unix::{
        fs::{MetadataExt, OpenOptionsExt},
        io::AsFd,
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
fn lock_path() -> PathBuf {
    common::state().join("clipboard/history.lock")
}
/// What happened to the last copies that could not be kept, by kind.
fn lost_path() -> PathBuf {
    pause_path().with_file_name("clipboard-store.json")
}

/// How long a turn is waited for. Apart from it is what clipse takes.
const TURN: Duration = Duration::from_secs(5);
const STEP: Duration = Duration::from_millis(5);

fn is_busy(error: &io::Error) -> bool {
    error.raw_os_error() == Some(nix::libc::EWOULDBLOCK)
}

/// The one that changes the history or its deadlines. Whoever copied is waiting
/// at the other end of a pipe, so nobody waits here for ever.
fn exclusive() -> Result<fs::File> {
    let start = Instant::now();
    loop {
        match common::lock(&lock_path(), true) {
            Err(e) if is_busy(&e) && start.elapsed() < TURN => thread::sleep(STEP),
            Err(e) if is_busy(&e) => return Err("el historial está ocupado".into()),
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

/// The right to listen to one kind, or None when somebody has it. Two that
/// start at once both find nobody in /proc, so the one that gets this lock
/// starts, and its `wl-paste` holds it for as long as it lives. One that is
/// starting does not show in /proc yet: that is waited for.
fn listening(at: usize) -> Option<Option<fs::File>> {
    let name = KINDS[at].split('/').next().unwrap_or_default();
    let path = pause_path().with_file_name(format!("clipboard-watch-{name}.lock"));
    let start = Instant::now();
    loop {
        let held = common::lock(&path, true);
        if listeners().0[at] != "none" {
            return None;
        }
        match held {
            Ok(file) => return Some(Some(file)),
            Err(e) if is_busy(&e) && start.elapsed() < TURN + Duration::from_secs(1) => {
                thread::sleep(STEP * 10);
            }
            Err(e) if is_busy(&e) => return None,
            // Without a place for the lock, listening twice is better than not.
            Err(e) => {
                eprintln!("cortetsu-privacy: {}: {e}", path.display());
                return Some(None);
            }
        }
    }
}

fn watch() -> Result<i32> {
    let mut missing = Vec::new();
    for (at, kind) in KINDS.iter().enumerate() {
        let Some(held) = listening(at) else { continue };
        // By name, so that a later generation is the one that runs. The kind
        // goes apart: an earlier one does not know a word after `store`.
        let mut command = Command::new("wl-paste");
        command
            .args(["--type", kind, "--watch", "cortetsu-privacy", "store"])
            .env("CORTETSU_CLIPBOARD_KIND", kind)
            // It reads nothing from there, and so the lock lasts as long as it
            // does: what it starts has an input of its own.
            .stdin(held.map_or_else(Stdio::null, Stdio::from));
        missing.push(command);
    }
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

/// Read to the end: whoever copies must not find a closed pipe.
fn drain() -> io::Result<()> {
    io::copy(&mut io::stdin().lock(), &mut io::sink()).map(drop)
}

/// The most that is kept in memory while a turn is waited for. Past it nothing
/// is cut: the rest waits in the pipe, and whoever copies with it.
const WAITING: usize = 64 << 20;

enum Turn {
    /// The lock, and what was read meanwhile.
    Mine(fs::File, Vec<u8>),
    Paused,
    /// "busy", or "lock" when it cannot even be asked for.
    Refused(&'static str),
}

/// Waits for the turn while it reads, so that an image bigger than a pipe does
/// not stop the application that copied it.
fn turn() -> Result<Turn> {
    let (start, mut early, mut ended) = (Instant::now(), Vec::new(), false);
    let input = io::stdin();
    loop {
        let held = common::lock(&lock_path(), true);
        // After it too: the pause may have come while this waited.
        if paused().is_some() {
            return Ok(Turn::Paused);
        }
        match held {
            Ok(file) => return Ok(Turn::Mine(file, early)),
            Err(e) if !is_busy(&e) => {
                eprintln!("cortetsu-privacy: {e}");
                return Ok(Turn::Refused("lock"));
            }
            Err(_) if start.elapsed() >= TURN => return Ok(Turn::Refused("busy")),
            Err(_) => {}
        }
        if ended || early.len() >= WAITING {
            thread::sleep(STEP);
            continue;
        }
        let mut ready = [nix::poll::PollFd::new(
            input.as_fd(),
            nix::poll::PollFlags::POLLIN,
        )];
        if nix::poll::poll(&mut ready, 5u8)? > 0 {
            // Straight from the descriptor: what a buffer held, clipse would not get.
            let mut piece = [0; 1 << 16];
            let count = nix::unistd::read(&input, &mut piece)?;
            early.extend_from_slice(&piece[..count]);
            ended = count == 0;
        }
    }
}

/// Runs clipse on the copy. What was read while waiting goes first.
fn hand_over(early: &[u8]) -> io::Result<std::process::ExitStatus> {
    let mut clipse = Command::new("clipse");
    clipse.arg("-wl-store");
    if early.is_empty() {
        return clipse.status();
    }
    let mut child = clipse.stdin(Stdio::piped()).spawn()?;
    if let Some(mut pipe) = child.stdin.take() {
        // One that leaves early, as with an excluded window, closes the pipe.
        let sent = io::Write::write_all(&mut pipe, early)
            .and_then(|()| io::copy(&mut io::stdin().lock(), &mut pipe).map(drop));
        if sent.is_err() {
            drain()?;
        }
    }
    child.wait()
}

/// Writes down that a copy of this kind was not kept, or that the next one was.
fn outcome(reason: Option<&str>) -> Result<()> {
    let path = lost_path();
    if reason.is_none() && !path.exists() {
        return Ok(());
    }
    let kind = match env::var("CORTETSU_CLIPBOARD_KIND").as_deref() {
        Ok("text") => "text",
        Ok("image/png") => "image",
        _ => "copy",
    };
    let _held = common::lock(&path.with_extension("lock"), false)?;
    let mut all = match json_load(&path, Value::Null) {
        Value::Object(map) => map,
        _ => Map::new(),
    };
    match reason {
        Some(reason) => {
            let count = all
                .get(kind)
                .and_then(|last| last["count"].as_u64())
                .unwrap_or(0);
            all.insert(
                kind.into(),
                json!({ "reason": reason, "at": common::now(), "count": count + 1 }),
            );
        }
        None if all.shift_remove(kind).is_none() => return Ok(()),
        None => {}
    }
    common::json_save(&path, &Value::Object(all))
}

fn store() -> Result<i32> {
    if paused().is_some() {
        drain()?;
        return Ok(0);
    }
    // The history is never written without the turn: whoever has it would
    // write back an older one, and both copies would be lost.
    let (_held, early) = match turn()? {
        Turn::Mine(file, early) => (file, early),
        Turn::Paused => {
            drain()?;
            return Ok(0);
        }
        Turn::Refused(reason) => {
            let noted = outcome(Some(reason));
            drain()?;
            noted?;
            return Ok(1);
        }
    };
    let path = history_path();
    let before = fs::read(&path).unwrap_or_default();
    // Held until clipse ends, which is after it has saved.
    let status = match hand_over(&early) {
        Ok(status) => status,
        Err(error) => {
            eprintln!("cortetsu-privacy: clipse: {error}");
            let noted = outcome(Some("clipse"));
            drain()?;
            noted?;
            return Ok(1);
        }
    };
    if status.success() {
        outcome(None)?;
        return Ok(0);
    }
    // It may have saved before it failed. What the file holds says it, and the
    // copy is never sent twice. One cut in the middle goes back to what it was.
    let after = fs::read(&path).unwrap_or_default();
    let reads = |bytes: &[u8]| serde_json::from_slice::<Value>(bytes).is_ok_and(|v| v.is_object());
    if after != before && reads(&after) {
        outcome(None)?;
    } else {
        if reads(&before) && !reads(&after) {
            let mode = fs::metadata(&path).map_or(0o600, |m| m.mode() & 0o777);
            atomic(&path, &before, mode)?;
        }
        outcome(Some("clipse"))?;
    }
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
    common::json_save(&pause_path(), &json!({ "until": until }))?;
    // Once this answers nothing else enters: one being stored now ends first.
    exclusive().map_err(
        |_| "la pausa está puesta, pero una copia que ya se estaba guardando aún puede entrar",
    )?;
    Ok(())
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

enum Key {
    Known(String),
    /// Its image is there and cannot be read now: what it holds is not known.
    Unreadable,
    /// It has none and will not: its image is gone, or is not one of clipse's.
    Nothing,
}

/// Whether an image that could not be read may be readable later.
fn may_come_back(error: &io::Error) -> bool {
    match error.kind() {
        io::ErrorKind::NotFound => !clipse().join("tmp_files").is_dir(),
        io::ErrorKind::InvalidInput => false,
        _ => error.raw_os_error() != Some(nix::libc::ELOOP),
    }
}

/// What an entry holds, not when it was copied: pasting it again records it
/// anew, and it must expire all the same.
fn key(entry: &Value) -> Key {
    match image(entry) {
        Some(path) => match picture(&path) {
            Ok(data) => Key::Known(mark("i", &data)),
            Err(error) if may_come_back(&error) => Key::Unreadable,
            Err(_) => Key::Nothing,
        },
        None => entry["value"].as_str().map_or(Key::Nothing, |value| {
            Key::Known(mark("t", value.as_bytes()))
        }),
    }
}

fn entries(history: &Value) -> &[Value] {
    history["clipboardHistory"]
        .as_array()
        .map_or(&[], Vec::as_slice)
}

/// A file that cannot be read is not one without deadlines: what had to expire
/// would stay for ever, and nobody would know.
fn deadlines() -> Result<Map<String, Value>> {
    let data = match fs::read(expiry_path()) {
        Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok(Map::new()),
        other => other?,
    };
    serde_json::from_slice(&data).map_err(|_| DAMAGED.into())
}
const DAMAGED: &str = "la lista de caducidades está dañada";

/// The same for who is going to add one: the damaged file is set aside.
fn deadlines_to_edit() -> Result<Map<String, Value>> {
    deadlines().or_else(|error| {
        if error.to_string() != DAMAGED {
            return Err(error);
        }
        fs::rename(expiry_path(), expiry_path().with_extension("json.damaged"))?;
        Ok(Map::new())
    })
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
    let found = entries(&history)
        .iter()
        .find(|entry| text(&entry["recorded"]) == recorded)
        .map_or(Key::Nothing, key);
    let key = match found {
        Key::Known(key) => key,
        Key::Unreadable => return Err("esa imagen no se puede leer ahora".into()),
        Key::Nothing => return Err("ese elemento ya no está en el historial".into()),
    };
    let mut map = deadlines_to_edit()?;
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
/// does not know the lock may write. The deadline of an image that cannot be
/// read now is kept until it is known whose it is.
fn sweep() -> Result<()> {
    if deadlines()?.is_empty() {
        return Ok(());
    }
    let _held = exclusive()?;
    if !uncoordinated().is_empty() {
        return Ok(());
    }
    let mut map = deadlines()?;
    let path = history_path();
    let mut history = common::json_object(&path)?;
    let now = common::now();
    let due = |map: &Map<String, Value>, key: &String| {
        map.get(key)
            .is_some_and(|at| at.as_f64().is_none_or(|at| at <= now))
    };
    let mut alive = Vec::new();
    let mut seen = Vec::new();
    let (mut gone, mut blind) = (false, false);
    for entry in entries(&history) {
        match key(entry) {
            Key::Known(key) if due(&map, &key) => {
                gone = true;
                continue;
            }
            Key::Known(key) => seen.push(key),
            Key::Unreadable => blind = true,
            Key::Nothing => {}
        }
        alive.push(entry.clone());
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
            if used.contains(&file) {
                continue;
            }
            match picture(&file) {
                Ok(data) if due(&map, &mark("i", &data)) => remove(&file)?,
                Err(error) => blind |= may_come_back(&error),
                Ok(_) => {}
            }
        }
    }
    map.retain(|key, at| {
        blind && key.starts_with("i:") && !seen.contains(key)
            || seen.contains(key) && at.as_f64().is_some_and(|at| at > now)
    });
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
    // There from the first answer on: who watches it cannot watch a file that
    // does not exist. Where it cannot be made, the answer says it all the same.
    let lost = lost_path();
    if !lost.exists()
        && lost
            .parent()
            .is_some_and(|folder| fs::create_dir_all(folder).is_ok())
    {
        let _ = fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .mode(0o600)
            .open(&lost)
            .and_then(|mut file| io::Write::write_all(&mut file, b"{}"));
    }
    let history = json_load(&history_path(), Value::Null);
    let list = entries(&history);
    let deadlines = deadlines();
    let config = json_load(&clipse().join("config.json"), Value::Null);
    let (found, _) = listeners();
    let mut expiring = Map::new();
    let (mut overdue, mut blind) = (0, false);
    let due = |at: &Value| at.as_f64().is_none_or(|at| at <= common::now());
    if let Ok(map) = &deadlines
        && !map.is_empty()
    {
        let mut unseen = map.clone();
        for entry in list {
            match key(entry) {
                Key::Known(key) => {
                    unseen.shift_remove(&key);
                    if let Some(at) = map.get(&key) {
                        overdue += usize::from(due(at));
                        expiring.insert(text(&entry["recorded"]).to_string(), at.clone());
                    }
                }
                Key::Unreadable => blind = true,
                Key::Nothing => {}
            }
        }
        if blind {
            overdue += unseen
                .iter()
                .filter(|(key, at)| key.starts_with("i:") && due(at))
                .count();
        }
    }
    let waiting = match uncoordinated() {
        _ if deadlines.is_err() => "damaged",
        _ if overdue == 0 => "",
        "" if blind => "unreadable",
        other => other,
    };
    Ok(json!({
        "installed": installed("clipse").is_some(),
        "watcher": watcher(found),
        "kinds": { "text": found[0], "image": found[1] },
        "overdue": overdue,
        // Why what is due stays for now: "listener", "open", "unreadable",
        // "damaged" or "".
        "waiting": waiting,
        // The last copies that were not kept: { text: { reason, at, count } }.
        "lost": match json_load(&lost_path(), Value::Null) {
            Value::Object(map) => map,
            _ => Map::new(),
        },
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
