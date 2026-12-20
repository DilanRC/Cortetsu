//! Alarms at a local wall-clock time, with weekday repetition and snooze.
//!
//! The pure core (`parse_*`, `next_occurrence`, `advance`, `apply`) takes the
//! time zone and the clock as arguments, so DST and suspension are tested
//! without touching the machine. this module adds the state file, the lock and the
//! CLI; `notifier` and `daemon` are the session-owned half. Every process settles the state (an alarm that is due moves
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
//!
//! Layout: `core` is the pure model, `notifier` the D-Bus side, `daemon` the
//! loop. Nothing outside `core` is needed to test the clock rules.
mod core;
mod daemon;
mod notifier;

use crate::common::*;
use chrono::Local;
use core::*;
use nix::{
    sys::signal::{Signal, kill},
    unistd::Pid,
};
use serde_json::{Value, json};
use std::{
    env,
    fs::{self, File},
    io::Read,
    path::PathBuf,
};

const USAGE: &str = "Uso: cortetsu-alarm add HH:MM [--days lun,mar,...|--once] [--label texto] | list | remove ID | enable ID | disable ID | snooze [min] | dismiss";

// ------------------------------------------------------------ persistence

pub(super) fn path() -> PathBuf {
    env::var("CORTETSU_ALARM_STATE")
        .ok()
        .filter(|s| !s.is_empty())
        .map(|s| expand(&s))
        .unwrap_or_else(|| state().join("alarms.json"))
}
pub(super) fn sibling(name: &str) -> PathBuf {
    path().with_file_name(name)
}
/// Loads the file. One that is not JSON is set aside (`.corrupt-<time>`, never
/// over an earlier one) instead of being overwritten: alarms are the user's
/// data. Any other read error (permissions, I/O) aborts: writing on top of a
/// file that could not be read would destroy it.
fn load(now: f64) -> Result<State> {
    let file = path();
    match fs::read(&file) {
        Ok(bytes) => match serde_json::from_slice::<Value>(&bytes) {
            Ok(v) if v.is_object() => Ok(normalize(&v, now)),
            _ => {
                // Never over an earlier one, even within the same second.
                let kept = (0..)
                    .map(|n| match n {
                        0 => file.with_extension(format!("json.corrupt-{}", now as u64)),
                        n => file.with_extension(format!("json.corrupt-{}-{n}", now as u64)),
                    })
                    .find(|p| !p.exists())
                    .unwrap_or_default();
                eprintln!(
                    "cortetsu-alarm: {} no es un JSON válido; se aparta en {}",
                    file.display(),
                    kept.display()
                );
                fs::rename(&file, &kept)?;
                Ok(State::default())
            }
        },
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(State::default()),
        Err(e) => Err(format!("cortetsu-alarm: no se pudo leer {}: {e}", file.display()).into()),
    }
}
pub(super) fn settle(now: f64) -> Result<State> {
    let old = load(now)?;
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
pub(super) fn mutate<F>(change: F) -> Result<std::result::Result<State, Fail>>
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
        "daemon" => return daemon::run(),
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
}
