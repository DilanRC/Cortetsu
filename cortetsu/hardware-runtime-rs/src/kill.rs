//! `cortetsu kill PID|NAME [--signal S] [--all] [--json]`: one signal, no
//! questions. Exit codes are part of the contract (docs/HARDWARE_CENTER.md):
//! 0 sent, 1 no such process, 2 usage, 3 ambiguous name, 4 not permitted or
//! signal helper missing, 5 the PID changed owner, 6 any other failure, 7 INT
//! to PID 1, which is never sent.
use cortetsu_signal::{Outcome, Request, SOCKET, Via, process_name, send, state_and_start};
use serde_json::{Value, json};
use std::{fs, path::Path};

const USAGE: &str =
    "uso: cortetsu kill <pid|nombre> [--signal TERM|KILL|INT|STOP|CONT] [--all] [--json]
  Sin --signal envía TERM. Un nombre debe coincidir entero; con varias
  coincidencias hace falta --all.
  Salida: 0 enviada, 1 no existe, 2 uso, 3 nombre ambiguo, 4 sin permiso o
  sin servicio de señales, 5 el PID ya es otro proceso, 6 otro fallo,
  7 rechazada: INT al PID 1 reiniciaría el equipo.";

#[derive(Debug, PartialEq)]
struct Options {
    target: String,
    signal: String,
    all: bool,
    json: bool,
}

fn parse(args: &[String]) -> Result<Options, String> {
    let (mut target, mut signal, mut all, mut json) = (None, "TERM".to_string(), false, false);
    let mut words = args.iter();
    while let Some(word) = words.next() {
        let value = match word.as_str() {
            "--all" | "-a" => {
                all = true;
                continue;
            }
            "--json" | "-j" => {
                json = true;
                continue;
            }
            "--signal" | "-s" => words.next().ok_or("falta la señal tras --signal")?.as_str(),
            _ if word.starts_with("--signal=") => &word["--signal=".len()..],
            _ if word.starts_with('-') => return Err(format!("opción desconocida: {word}")),
            _ if target.is_some() => return Err("solo se admite un proceso o nombre".into()),
            _ if word.is_empty() => return Err("el nombre está vacío".into()),
            _ => {
                target = Some(word.clone());
                continue;
            }
        };
        let name = value.to_ascii_uppercase();
        signal = name.strip_prefix("SIG").unwrap_or(&name).to_string();
        if Request::new(1, 0, &signal).is_none() {
            return Err(format!("señal no admitida: {value}"));
        }
    }
    Ok(Options {
        target: target.ok_or("falta el PID o el nombre")?,
        signal,
        all,
        json,
    })
}

// The kernel keeps 15 bytes of the name. A longer one is compared with the
// program's own file name in argv[0].
const COMM_LEN: usize = 15;
fn named(pid: i32, name: &str) -> bool {
    let comm = fs::read(format!("/proc/{pid}/comm")).unwrap_or_default();
    let comm = comm.strip_suffix(b"\n").unwrap_or(&comm);
    if name.len() <= COMM_LEN {
        return comm == name.as_bytes();
    }
    let Ok(cmdline) = fs::read(format!("/proc/{pid}/cmdline")) else {
        return false;
    };
    let program = cmdline.split(|b| *b == 0).next().unwrap_or_default();
    comm == &name.as_bytes()[..COMM_LEN]
        && program.rsplit(|b| *b == b'/').next() == Some(name.as_bytes())
}

/// Live processes as PID and start time, without this one.
fn find(target: &str) -> Vec<(i32, u64)> {
    // A zombie has already ended: no signal reaches it.
    let identify = |pid: i32| {
        state_and_start(pid)
            .filter(|(state, _)| *state != 'Z')
            .map(|(_, start)| (pid, start))
    };
    if target.bytes().all(|b| b.is_ascii_digit()) {
        return target.parse().ok().and_then(identify).into_iter().collect();
    }
    let me = std::process::id() as i32;
    let mut found = fs::read_dir("/proc")
        .into_iter()
        .flatten()
        .filter_map(|entry| entry.ok()?.file_name().to_str()?.parse().ok())
        .filter(|pid| *pid != me)
        // The identity first: a PID reused after the name matched is refused.
        .filter_map(|pid| identify(pid).filter(|_| named(pid, target)))
        .collect::<Vec<_>>();
    found.sort_unstable();
    found
}

fn code(outcome: Outcome) -> i32 {
    match outcome {
        Outcome::Sent => 0,
        Outcome::Gone => 1,
        Outcome::Denied | Outcome::Unavailable => 4,
        Outcome::Replaced => 5,
        Outcome::Failed => 6,
        Outcome::Refused => 7,
    }
}

fn text(outcome: Outcome) -> &'static str {
    match outcome {
        Outcome::Sent => "enviada",
        Outcome::Gone => "el proceso ya terminó",
        Outcome::Denied => "sin permiso",
        Outcome::Unavailable => {
            "es de otro usuario y el servicio de señales no responde; instálalo con «cortetsu signal-helper install»"
        }
        Outcome::Replaced => "el PID ya es otro proceso; no se envió nada",
        Outcome::Failed => "no se pudo enviar",
        Outcome::Refused => {
            "rechazada; INT al PID 1 reiniciaría el equipo. Para reiniciar usa «systemctl reboot»"
        }
    }
}

fn refuse(as_json: bool, code: i32, error: &str, message: &str, matches: Value) -> (Value, i32) {
    if as_json {
        let mut value = json!({"ok": false, "error": error, "message": message});
        if !matches.is_null() {
            value["matches"] = matches;
        }
        return (value, code);
    }
    eprintln!("ERROR: {message}");
    (Value::Null, code)
}

pub fn main(args: &[String]) -> (Value, i32) {
    if args.iter().any(|a| a == "--help" || a == "-h") {
        println!("{USAGE}");
        return (Value::Null, 0);
    }
    let options = match parse(args) {
        Ok(options) => options,
        Err(error) => {
            let as_json = args.iter().any(|a| a == "--json" || a == "-j");
            if !as_json {
                eprintln!("{USAGE}");
            }
            return refuse(as_json, 2, "usage", &error, Value::Null);
        }
    };
    let found = find(&options.target);
    if found.is_empty() {
        let message = format!("no existe el proceso {}", options.target);
        return refuse(options.json, 1, "not-found", &message, Value::Null);
    }
    if found.len() > 1 && !options.all {
        let pids = found.iter().map(|(pid, _)| *pid).collect::<Vec<_>>();
        let list = pids.iter().map(i32::to_string).collect::<Vec<_>>();
        let message = format!(
            "{} procesos se llaman {} ({}); usa el PID o --all",
            pids.len(),
            options.target,
            list.join(", ")
        );
        return refuse(options.json, 3, "ambiguous", &message, json!(pids));
    }
    let mut results = Vec::new();
    let mut outcomes = Vec::new();
    for (pid, start) in found {
        let name = process_name(pid);
        let (outcome, via) = Request::new(pid, start, &options.signal)
            .map_or((Outcome::Failed, Via::Direct), |request| {
                send(Path::new(SOCKET), &request)
            });
        if !options.json {
            let line = format!("{} {pid} {name}: {}", options.signal, text(outcome));
            if outcome == Outcome::Sent {
                println!("{line}");
            } else {
                eprintln!("{line}");
            }
        }
        let via = if via == Via::Helper {
            "helper"
        } else {
            "direct"
        };
        results.push(json!({"pid": pid, "name": name, "outcome": outcome.name(), "via": via}));
        outcomes.push(outcome);
    }
    let code = worst(&outcomes);
    if !options.json {
        return (Value::Null, code);
    }
    (
        json!({"ok": code == 0, "signal": options.signal, "processes": results}),
        code,
    )
}

// With --all, closing a parent may end its children first: a process that
// was already gone is no failure if another one got the signal.
fn worst(outcomes: &[Outcome]) -> i32 {
    let sent = outcomes.contains(&Outcome::Sent);
    outcomes
        .iter()
        .filter(|o| !(sent && **o == Outcome::Gone))
        .map(|o| code(*o))
        .max()
        .unwrap_or(0)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn args(line: &str) -> Vec<String> {
        line.split_whitespace().map(String::from).collect()
    }

    #[test]
    fn options_accept_the_five_signals_in_any_spelling() {
        for (line, signal) in [
            ("42", "TERM"),
            ("42 --signal KILL", "KILL"),
            ("--signal=sigint 42", "INT"),
            ("-s stop 42", "STOP"),
            ("42 -s SIGCONT", "CONT"),
        ] {
            assert_eq!(parse(&args(line)).unwrap().signal, signal, "{line}");
        }
        for line in ["", "42 43", "42 --signal", "42 --signal HUP", "42 -9", "-1"] {
            assert!(parse(&args(line)).is_err(), "{line:?}");
        }
    }

    #[test]
    fn a_process_that_ended_first_does_not_spoil_all() {
        use Outcome::*;
        assert_eq!(worst(&[Sent, Gone]), 0);
        assert_eq!(worst(&[Gone]), 1);
        assert_eq!(worst(&[Sent, Unavailable, Gone]), 4);
        assert_eq!(worst(&[Replaced]), 5);
        assert_eq!(worst(&[Sent, Refused]), 7);
    }

    // The start time is never PID 1's: without the refusal the answer would be
    // `Replaced`, so this test cannot signal it even when it fails.
    #[test]
    fn int_to_pid_1_has_its_own_code_and_message() {
        let request = Request::new(1, u64::MAX, "INT").unwrap();
        let (outcome, via) = send(Path::new("/nonexistent"), &request);
        assert_eq!((outcome, via), (Outcome::Refused, Via::Direct));
        assert_eq!(code(outcome), 7);
        assert!(text(outcome).contains("PID 1"));
    }
}
