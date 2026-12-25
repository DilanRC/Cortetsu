//! `cortetsu-hook`: runs the user's own scripts when something changes.
//!
//! `run EVENT key=value…` runs `~/.config/cortetsu/hooks/EVENT.d/*` in order, each
//! with `CORTETSU_EVENT` and `CORTETSU_KEY`, and leaves: nothing stays resident.
//! `modules/HookEvents.qml` and `data/long-jobs.fish` call it while the preference
//! is on.
//!
//! It is code with the user's permissions, so it only runs what nobody else could
//! have written, and it cuts what does not end.
use crate::common::{self, Result, emit, json_load, state};
use nix::{
    sys::signal::{Signal, killpg},
    unistd::{Pid, getuid},
};
use serde_json::{Value, json};
use std::{
    fs::{self, File, OpenOptions},
    io::{Read, Seek, SeekFrom, Write},
    os::unix::{
        fs::{DirBuilderExt, MetadataExt, OpenOptionsExt},
        process::CommandExt,
    },
    path::{Path, PathBuf},
    process::{Command, Stdio},
    thread::sleep,
    time::{Duration, Instant},
};

pub const EVENTS: [&str; 5] = ["context", "theme", "monitors", "job", "update"];
/// A script that needs longer starts something else and leaves.
const PATIENCE: Duration = Duration::from_secs(30);
/// Between asking it to end and ending it.
const GRACE: Duration = Duration::from_secs(2);
/// What the scripts write is kept up to here, then it starts again.
const LOG_LIMIT: u64 = 256 * 1024;

fn root() -> PathBuf {
    common::config().join("cortetsu/hooks")
}

/// Why this path is not to be trusted: somebody else could have written it.
fn foreign(path: &Path) -> Option<String> {
    let name = path.file_name().unwrap_or_default().to_string_lossy();
    match fs::metadata(path) {
        Err(error) => Some(format!("no se puede leer {name}: {error}")),
        Ok(about) if about.uid() != getuid().as_raw() => Some(format!("{name} es de otro usuario")),
        Ok(about) if about.mode() & 0o022 != 0 => {
            Some(format!("otros usuarios pueden escribir en {name}"))
        }
        Ok(_) => None,
    }
}

struct Hook {
    path: PathBuf,
    name: String,
    /// Not executable: how the user turns one off.
    off: bool,
    refused: Option<String>,
}

fn hooks(event: &str) -> Vec<Hook> {
    let folder = root().join(format!("{event}.d"));
    let mut names: Vec<String> = fs::read_dir(&folder)
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|entry| entry.file_name().into_string().ok())
        // What editors and dotfile managers leave beside it.
        .filter(|name| !name.starts_with('.') && !name.ends_with('~'))
        .collect();
    names.sort();
    // Whoever can write in a folder can change what is in it.
    let around = common::config().join("cortetsu");
    let outside = [around.as_path(), &root(), &folder]
        .into_iter()
        .find_map(foreign);
    names
        .into_iter()
        .filter_map(|name| {
            // A link counts as what it points to, and where that is.
            let path = folder.join(&name);
            let real = match path.canonicalize() {
                Ok(real) if real.is_file() => real,
                Ok(_) => return None,
                Err(error) => {
                    let refused = Some(format!("no se puede leer: {error}"));
                    return Some(Hook {
                        path,
                        name,
                        off: false,
                        refused,
                    });
                }
            };
            let refused = outside
                .clone()
                .or_else(|| foreign(&real))
                .or_else(|| foreign(real.parent()?));
            let off = fs::metadata(&real).is_ok_and(|about| about.mode() & 0o100 == 0);
            // What was looked at is what runs, not where the link points later.
            Some(Hook {
                path: real,
                name,
                off,
                refused,
            })
        })
        .collect()
}

/// Runs one to its end, or to its time. `Err` says what went wrong.
fn execute(
    hook: &Hook,
    event: &str,
    values: &[(String, &str)],
    log: &mut File,
) -> std::result::Result<(), String> {
    let from = log.seek(SeekFrom::End(0)).unwrap_or(0);
    let output = || log.try_clone().map_or_else(|_| Stdio::null(), Stdio::from);
    let mut child = Command::new(&hook.path)
        .env("CORTETSU_EVENT", event)
        .envs(values.iter().map(|(key, value)| (key, *value)))
        .current_dir(common::home())
        .stdin(Stdio::null())
        .stdout(output())
        .stderr(output())
        // Its own group: cutting it reaches what it started.
        .process_group(0)
        .spawn()
        .map_err(|error| format!("no arranca: {error}"))?;
    let group = Pid::from_raw(child.id() as i32);
    let start = Instant::now();
    let mut pause = Duration::from_millis(1);
    let status = loop {
        match child.try_wait() {
            Ok(Some(status)) => break status,
            Ok(None) if start.elapsed() < PATIENCE => {
                sleep(pause);
                pause = (pause * 2).min(Duration::from_millis(100));
            }
            _ => {
                let _ = killpg(group, Signal::SIGTERM);
                sleep(GRACE);
                let _ = killpg(group, Signal::SIGKILL);
                let _ = child.wait();
                return Err(format!("se cortó a los {} s", PATIENCE.as_secs()));
            }
        }
    };
    if status.success() {
        return Ok(());
    }
    let mut said = Vec::new();
    let _ = log.seek(SeekFrom::Start(from));
    let _ = log.take(64 * 1024).read_to_end(&mut said);
    let said = String::from_utf8_lossy(&said);
    let last = said
        .lines()
        .rev()
        .map(str::trim)
        .find(|line| !line.is_empty());
    let code = status
        .code()
        .map_or("lo interrumpió una señal".into(), |code| {
            format!("código {code}")
        });
    Err(match last {
        Some(line) => format!("{code}. {}", line.chars().take(160).collect::<String>()),
        None => code,
    })
}

fn run(event: &str, values: &[String]) -> Result<i32> {
    let mut read = vec![];
    for value in values {
        let Some((key, value)) = value.split_once('=').filter(|(key, _)| {
            !key.is_empty() && *key != "event" && key.bytes().all(|b| b.is_ascii_lowercase())
        }) else {
            return usage();
        };
        read.push((format!("CORTETSU_{}", key.to_uppercase()), value));
    }
    let ready = || {
        let preferences = json_load(
            &common::config().join("cortetsu/preferences.json"),
            json!({}),
        );
        let found = if preferences["hooks"] == true {
            hooks(event)
        } else {
            vec![]
        };
        let any = found.iter().any(|hook| !hook.off || hook.refused.is_some());
        any.then_some(found)
    };
    if ready().is_none() {
        return Ok(0);
    }
    // The next change waits for this one. It can be minutes: what may run is
    // looked at again when its turn comes.
    let _turn = common::lock(&state().join(format!("hooks/{event}.lock")), false)?;
    let Some(found) = ready() else {
        return Ok(0);
    };
    let mut log = OpenOptions::new()
        .read(true)
        .append(true)
        .create(true)
        .mode(0o600)
        .open(state().join("hooks/salida.log"))?;
    if log.metadata()?.len() > LOG_LIMIT {
        log.set_len(0)?;
    }
    let mut failed = vec![];
    for hook in found.iter().filter(|hook| !hook.off) {
        let label = format!("{event}.d/{}", hook.name);
        writeln!(
            log,
            "== {} {label}",
            chrono::Local::now().format("%Y-%m-%d %H:%M:%S")
        )?;
        let done = match &hook.refused {
            Some(reason) => Err(format!("no se ejecuta: {reason}")),
            None => execute(hook, event, &read, &mut log),
        };
        if let Err(reason) = done {
            writeln!(log, "{label}: {reason}")?;
            failed.push(format!("{label}: {reason}"));
        }
    }
    if failed.is_empty() {
        return Ok(0);
    }
    let _ = common::call(
        "notify-send",
        &[
            "-a",
            "Cortetsu",
            "Un script tuyo no terminó bien",
            &failed.join("\n"),
        ],
        5,
    );
    Ok(1)
}

fn list() -> Value {
    let rows: Vec<Value> = EVENTS
        .iter()
        .flat_map(|event| hooks(event).into_iter().map(move |hook| (event, hook)))
        .map(|(event, hook)| {
            json!({
                "event": event,
                "name": hook.name,
                "state": if hook.refused.is_some() { "refused" } else if hook.off { "off" } else { "ready" },
                "reason": hook.refused.unwrap_or_default(),
            })
        })
        .collect();
    json!({"folder": root(), "hooks": rows})
}

fn prepare() -> Result<i32> {
    for event in EVENTS {
        fs::DirBuilder::new()
            .recursive(true)
            .mode(0o700)
            .create(root().join(format!("{event}.d")))?;
    }
    Ok(0)
}

fn usage() -> Result<i32> {
    eprintln!(
        "uso: cortetsu-hook prepare | list | run {} [clave=valor…]",
        EVENTS.join("|")
    );
    Ok(2)
}

pub fn main(args: &[String]) -> Result<i32> {
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    match args.as_slice() {
        ["prepare"] => prepare(),
        ["list"] => emit(&list()).map(|()| 0),
        ["run", event, ..] if EVENTS.contains(event) => {
            let values: Vec<String> = args[2..].iter().map(|value| (*value).to_owned()).collect();
            run(event, &values)
        }
        _ => usage(),
    }
}
