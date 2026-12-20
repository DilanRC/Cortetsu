use crate::common::*;
use fs2::FileExt;
use nix::{
    sys::signal::{Signal, kill},
    sys::time::TimeSpec,
    time::{ClockId, ClockNanosleepFlags, clock_nanosleep},
    unistd::Pid,
};
use serde_json::{Value, json};
use std::{
    env,
    fs::File,
    io::{Read, Seek, SeekFrom, Write},
    path::PathBuf,
    sync::mpsc,
    thread,
    time::Duration,
};

const CONFIG: [&str; 4] = [
    "focusMinutes",
    "shortBreakMinutes",
    "longBreakMinutes",
    "sessionsBeforeLongBreak",
];
fn defaults() -> Value {
    json!({"schema":2,"phase":"IDLE","targetEndTimestamp":0.0,"pausedRemainingMs":0,"pausedPhase":"FOCUS","completedSessions":0,"focusMinutes":25,"shortBreakMinutes":5,"longBreakMinutes":15,"sessionsBeforeLongBreak":4,"timerTotalMs":0})
}
/// A phase with a running clock. TIMER is the free countdown: one run, no
/// breaks, and it ends in IDLE.
fn active(phase: &str) -> bool {
    matches!(phase, "FOCUS" | "BREAK" | "LONG_BREAK" | "TIMER")
}
/// The longest free timer: 24 hours.
const TIMER_MAX_SECONDS: u64 = 86_400;
const TIMER_HELP: &str = "Ejemplos: 5m, 1h30m, 90s, 1:30, 1:05:00 o 130 (= 1 min 30 s)";
fn timer_number(digits: &str, what: &str) -> std::result::Result<u64, String> {
    if digits.is_empty() || digits.len() > 6 || !digits.bytes().all(|b| b.is_ascii_digit()) {
        return Err(format!("«{what}» no es un número válido. {TIMER_HELP}"));
    }
    Ok(digits.parse().unwrap_or(0))
}
/// Parses the duration of the free timer into seconds.
///
/// Three forms, all case-insensitive:
/// - units, in descending order and each at most once: `1h30m`, `5m`, `90s`, `1h 5m 10s`;
/// - clock: `m:ss` or `h:mm:ss` (`1:30` = 1 min 30 s, `1:05:00` = 1 h 5 min);
/// - bare digits read like a microwave, right-aligned as HHMMSS: `5` = 5 s,
///   `130` = 1:30, `10000` = 1 h. Minutes and seconds must stay below 60.
///
/// Zero and anything over 24 h is rejected with a message for the user.
pub fn parse_timer(input: &str) -> std::result::Result<u64, String> {
    let t = input.trim().to_lowercase();
    if t.is_empty() {
        return Err(format!("Escribe una duración. {TIMER_HELP}"));
    }
    let chars: Vec<char> = t.chars().collect();
    if chars
        .windows(3)
        .any(|w| w[0].is_ascii_digit() && w[1].is_whitespace() && w[2].is_ascii_digit())
    {
        return Err(format!(
            "«{}»: no separes las cifras de un número. {TIMER_HELP}",
            input.trim()
        ));
    }
    let bad = |what: &str| format!("«{what}» no es una duración válida. {TIMER_HELP}");
    let sexagesimal = |what: &str, v: u64| {
        if v < 60 {
            Ok(v)
        } else {
            Err(format!(
                "«{what}»: los minutos y segundos deben ser menores que 60. Usa unidades, p. ej. 90s"
            ))
        }
    };
    let seconds = if t.contains(':') {
        let parts: Vec<&str> = t.split(':').collect();
        if parts.len() > 3 {
            return Err(bad(input.trim()));
        }
        let mut n = Vec::new();
        for p in &parts {
            n.push(timer_number(p.trim(), input.trim())?);
        }
        let (h, m, s) = match n[..] {
            [m, s] => (0, m, sexagesimal(input.trim(), s)?),
            [h, m, s] => (
                h,
                sexagesimal(input.trim(), m)?,
                sexagesimal(input.trim(), s)?,
            ),
            _ => return Err(bad(input.trim())),
        };
        h * 3600 + m * 60 + s
    } else if t.bytes().all(|b| b.is_ascii_digit()) {
        let n = timer_number(&t, input.trim())?;
        let (h, m, s) = (n / 10_000, n / 100 % 100, n % 100);
        sexagesimal(input.trim(), m)?;
        sexagesimal(input.trim(), s)?;
        h * 3600 + m * 60 + s
    } else {
        let mut rest = t.replace([' ', '\t'], "");
        let mut total = 0u64;
        let mut last: i32 = -1;
        while !rest.is_empty() {
            let end = rest.find(|c: char| !c.is_ascii_digit()).unwrap_or(0);
            let unit = rest[end..].chars().next();
            let rank: i32 = match unit {
                Some('h') => 0,
                Some('m') => 1,
                Some('s') => 2,
                _ => return Err(bad(input.trim())),
            };
            if rank <= last {
                return Err(format!(
                    "«{}»: usa horas, minutos y segundos en ese orden y una vez cada uno. {TIMER_HELP}",
                    input.trim()
                ));
            }
            let value = timer_number(&rest[..end], input.trim())?;
            total += value * [3600, 60, 1][rank as usize];
            last = rank;
            rest = rest[end + 1..].to_owned();
        }
        total
    };
    if seconds == 0 {
        return Err("La duración debe ser mayor que cero".to_owned());
    }
    if seconds > TIMER_MAX_SECONDS {
        return Err("El máximo es 24 h".to_owned());
    }
    Ok(seconds)
}
pub fn normalize(raw: Value) -> Value {
    let mut s = defaults();
    if let Some(m) = raw.as_object() {
        for (k, v) in m {
            s[k] = v.clone();
        }
    }
    if !matches!(
        text(&s["phase"]),
        "IDLE" | "FOCUS" | "BREAK" | "LONG_BREAK" | "TIMER" | "PAUSED" | "COMPLETED"
    ) {
        s["phase"] = json!("IDLE");
    }
    if s["phase"] == "PAUSED" && !active(text(&s["pausedPhase"])) {
        s["pausedPhase"] = json!("FOCUS");
    }
    for (k, d) in CONFIG.into_iter().zip([25, 5, 15, 4]) {
        s[k] = json!(integer(&s[k], d).max(1));
    }
    for k in ["completedSessions", "pausedRemainingMs"] {
        s[k] = json!(integer(&s[k], 0).max(0));
    }
    s["timerTotalMs"] =
        json!(integer(&s["timerTotalMs"], 0).clamp(0, TIMER_MAX_SECONDS as i64 * 1000));
    if integer(&s["timerTotalMs"], 0) == 0 {
        if s["phase"] == "TIMER" {
            s["phase"] = json!("IDLE");
            s["targetEndTimestamp"] = json!(0.0);
        }
        if s["pausedPhase"] == "TIMER" {
            s["pausedPhase"] = json!("FOCUS");
            if s["phase"] == "PAUSED" {
                s["phase"] = json!("IDLE");
            }
        }
    }
    let t = number(&s["targetEndTimestamp"]);
    s["targetEndTimestamp"] = json!(if t.is_finite() { t.max(0.0) } else { 0.0 });
    if active(text(&s["phase"])) && number(&s["targetEndTimestamp"]) == 0.0 {
        s["phase"] = json!("IDLE");
        s["pausedPhase"] = json!("FOCUS");
    }
    s["schema"] = json!(2);
    s
}
fn duration(s: &Value, p: &str) -> f64 {
    number(
        &s[match p {
            "FOCUS" => "focusMinutes",
            "LONG_BREAK" => "longBreakMinutes",
            _ => "shortBreakMinutes",
        }],
    ) * 60.0
}
fn phase_seconds(s: &Value, p: &str) -> f64 {
    if p == "TIMER" {
        number(&s["timerTotalMs"]) / 1000.0
    } else {
        duration(s, p)
    }
}
pub fn advance(raw: Value, now: f64) -> Value {
    let mut s = normalize(raw);
    let phase = text(&s["phase"]).to_owned();
    if !active(&phase) {
        return s;
    }
    let target = number(&s["targetEndTimestamp"]);
    let d = phase_seconds(&s, &phase);
    if target - now > d {
        s["targetEndTimestamp"] = json!(now + d);
        return s;
    }
    if now < target {
        return s;
    }
    if phase == "TIMER" {
        s["phase"] = json!("IDLE");
        s["targetEndTimestamp"] = json!(0.0);
        s["pausedRemainingMs"] = json!(0);
        s["pausedPhase"] = json!("FOCUS");
        s["timerTotalMs"] = json!(0);
        return s;
    }
    let next = if phase == "FOCUS" {
        s["completedSessions"] = json!(integer(&s["completedSessions"], 0).saturating_add(1));
        if integer(&s["completedSessions"], 0) % integer(&s["sessionsBeforeLongBreak"], 4) == 0 {
            "LONG_BREAK"
        } else {
            "BREAK"
        }
    } else {
        "FOCUS"
    };
    s["phase"] = json!(next);
    s["targetEndTimestamp"] = json!(now + duration(&s, next));
    s["pausedRemainingMs"] = json!(0);
    s["pausedPhase"] = json!(next);
    s
}
pub fn apply(raw: Value, command: &str, now: f64) -> Result<Value> {
    if !matches!(
        command,
        "status" | "start" | "pause" | "resume" | "skip" | "reset" | "cancel"
    ) {
        return Err(format!("unknown command: {command}").into());
    }
    let mut s = advance(raw, now);
    let p = text(&s["phase"]).to_owned();
    match command {
        "start" => {
            s["phase"] = json!("FOCUS");
            s["targetEndTimestamp"] = json!(now + duration(&s, "FOCUS"));
            s["pausedRemainingMs"] = json!(0);
            s["pausedPhase"] = json!("FOCUS");
        }
        "pause" if active(&p) => {
            s["pausedRemainingMs"] =
                json!(((number(&s["targetEndTimestamp"]) - now) * 1000.0).max(0.0) as i64);
            s["pausedPhase"] = json!(p);
            s["targetEndTimestamp"] = json!(0.0);
            s["phase"] = json!("PAUSED");
        }
        "resume" if p == "PAUSED" => {
            s["phase"] = s["pausedPhase"].clone();
            s["targetEndTimestamp"] =
                json!(now + integer(&s["pausedRemainingMs"], 0).max(1) as f64 / 1000.0);
            s["pausedRemainingMs"] = json!(0);
        }
        "skip" if matches!(p.as_str(), "BREAK" | "LONG_BREAK") => {
            s["phase"] = json!("FOCUS");
            s["targetEndTimestamp"] = json!(now + duration(&s, "FOCUS"));
            s["pausedRemainingMs"] = json!(0);
            s["pausedPhase"] = json!("FOCUS");
        }
        "cancel" if p == "TIMER" || (p == "PAUSED" && s["pausedPhase"] == "TIMER") => {
            let previous = s;
            s = defaults();
            for k in CONFIG {
                s[k] = previous[k].clone();
            }
            s["completedSessions"] = previous["completedSessions"].clone();
        }
        "reset" => {
            let previous = s;
            s = defaults();
            for k in CONFIG {
                s[k] = previous[k].clone();
            }
        }
        _ => {}
    }
    Ok(normalize(s))
}
/// Starts the free timer; from IDLE or another timer. A pomodoro phase, running
/// or paused, is refused rather than silently dropped. The pomodoro settings
/// and session count are kept.
pub fn start_timer(raw: Value, seconds: u64, now: f64) -> std::result::Result<Value, String> {
    let mut s = advance(raw, now);
    let phase = text(&s["phase"]);
    let pomodoro_paused = phase == "PAUSED" && text(&s["pausedPhase"]) != "TIMER";
    if matches!(phase, "FOCUS" | "BREAK" | "LONG_BREAK") || pomodoro_paused {
        return Err("Hay un pomodoro en curso; deténlo antes".to_owned());
    }
    s["phase"] = json!("TIMER");
    s["timerTotalMs"] = json!(seconds * 1000);
    s["targetEndTimestamp"] = json!(now + seconds as f64);
    s["pausedRemainingMs"] = json!(0);
    s["pausedPhase"] = json!("TIMER");
    Ok(normalize(s))
}
fn path() -> PathBuf {
    env::var("CORTETSU_POMODORO_STATE")
        .ok()
        .filter(|s| !s.is_empty())
        .map(|s| expand(&s))
        .unwrap_or_else(|| state().join("pomodoro.json"))
}
fn sibling(name: &str) -> PathBuf {
    path().with_file_name(name)
}
fn settle(now: f64) -> Result<Value> {
    let old = normalize(json_load(&path(), json!({})));
    let new = advance(old.clone(), now);
    if new != old {
        json_save(&path(), &new)?;
        let title = match (text(&old["phase"]), text(&new["phase"])) {
            ("FOCUS", "BREAK") => Some((
                "Sesión de concentración completada",
                "Toca un descanso corto",
            )),
            ("FOCUS", "LONG_BREAK") => Some((
                "Ciclo de concentración completado",
                "Toca un descanso largo",
            )),
            ("BREAK" | "LONG_BREAK", "FOCUS") => {
                Some(("Descanso terminado", "Listo para concentrarte"))
            }
            ("TIMER", "IDLE") => Some(("Temporizador terminado", "Se acabó el tiempo")),
            _ => None,
        };
        if let Some((title, message)) = title {
            json_save(
                &sibling("pomodoro-notification.json"),
                &json!({"sequence":std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH)?.as_nanos()as u64,"title":title,"message":message}),
            )?;
        }
    }
    Ok(new)
}
fn wake() {
    if let Ok(mut f) = File::open(sibling("pomodoro-daemon.lock")) {
        if FileExt::try_lock_shared(&f).is_ok() {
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
/// Sends one tick after `seconds` of CLOCK_BOOTTIME, which keeps counting
/// while the machine is suspended: a phase that ends during s2idle is settled
/// right after resume instead of after the rest of a monotonic wait.
pub(crate) fn boottime_tick(tx: mpsc::Sender<()>, seconds: f64) {
    thread::spawn(move || {
        let t = TimeSpec::from_duration(Duration::from_secs_f64(seconds.max(0.0)));
        let _ = clock_nanosleep(ClockId::CLOCK_BOOTTIME, ClockNanosleepFlags::empty(), &t);
        let _ = tx.send(());
    });
}
/// True when the installed helper now resolves into another helpers
/// generation than the running binary. The helper is a wrapper script next to
/// the multicall binary, so the generation directories are compared.
pub(crate) fn replaced(running: &std::path::Path, installed: &std::path::Path) -> bool {
    let dir = |p: &std::path::Path| {
        p.canonicalize()
            .ok()
            .and_then(|p| p.parent().map(|d| d.to_path_buf()))
    };
    match (dir(running), dir(installed)) {
        (Some(a), Some(b)) => a != b,
        _ => false,
    }
}
fn installed_helper() -> PathBuf {
    PathBuf::from(env::var_os("HOME").unwrap_or_default()).join(".local/bin/cortetsu-pomodoro")
}
fn daemon() -> Result<i32> {
    let event = sibling("pomodoro-notification.json");
    if !event.exists() {
        json_save(&event, &json!({"sequence":0}))?;
    }
    let mut guard = match lock(&sibling("pomodoro-daemon.lock"), true) {
        Ok(v) => v,
        Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => return Ok(0),
        Err(e) => return Err(e.into()),
    };
    let mut signals = signal_hook::iterator::Signals::new([signal_hook::consts::SIGUSR1])?;
    let (tx, rx) = mpsc::channel();
    let signal_tx = tx.clone();
    thread::spawn(move || {
        for _ in signals.forever() {
            if signal_tx.send(()).is_err() {
                break;
            }
        }
    });
    guard.seek(SeekFrom::Start(0))?;
    guard.set_len(0)?;
    writeln!(guard, "{}", std::process::id())?;
    guard.flush()?;
    loop {
        let current = {
            let _l = lock(&sibling("pomodoro-state.lock"), false)?;
            settle(now())?
        };
        if active(text(&current["phase"])) {
            let seconds = (number(&current["targetEndTimestamp"]) - now()).clamp(0.0, 30.0);
            boottime_tick(tx.clone(), seconds);
        }
        if rx.recv().is_err() {
            break;
        }
        // Adopt a newly installed helper without a shell reload; same PID, so
        // the Quickshell Process keeps owning it. The lock fd is close-on-exec.
        let installed = installed_helper();
        if let Ok(running) = env::current_exe()
            && replaced(&running, &installed)
        {
            use std::os::unix::process::CommandExt;
            drop(guard);
            let error = std::process::Command::new(&installed).arg("daemon").exec();
            return Err(error.into());
        }
    }
    Ok(0)
}
pub fn main(args: &[String]) -> Result<i32> {
    let command = args.first().map(String::as_str).unwrap_or("status");
    if command == "daemon" {
        return daemon();
    }
    if command == "wake" {
        wake();
        return Ok(0);
    }
    if !matches!(
        command,
        "status" | "start" | "pause" | "resume" | "skip" | "reset" | "cancel" | "timer"
    ) {
        eprintln!("unknown command: {command}");
        return Ok(2);
    }
    let seconds = if command == "timer" {
        match parse_timer(&args[1..].join(" ")) {
            Ok(v) => Some(v),
            Err(message) => {
                eprintln!("{message}");
                return Ok(2);
            }
        }
    } else {
        None
    };
    let (s, changed) = {
        let _l = lock(&sibling("pomodoro-state.lock"), false)?;
        let time = now();
        let current = settle(time)?;
        let next = match seconds {
            Some(v) => match start_timer(current.clone(), v, time) {
                Ok(v) => v,
                Err(message) => {
                    eprintln!("{message}");
                    return Ok(2);
                }
            },
            None => apply(current.clone(), command, time)?,
        };
        let changed = next != current;
        if changed {
            json_save(&path(), &next)?;
        }
        (next, changed)
    };
    if changed {
        wake();
    }
    emit(&s)?;
    Ok(0)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn boottime_tick_wakes_the_loop() {
        let (tx, rx) = mpsc::channel();
        boottime_tick(tx, 0.05);
        assert!(rx.recv_timeout(Duration::from_secs(2)).is_ok());
    }
    #[test]
    fn replaced_compares_resolved_binaries() {
        // helpers-old/{binary,wrapper}, helpers-new/{binary,wrapper}; the
        // installed link points at a wrapper, the running exe is a binary.
        let d = tempfile::tempdir().unwrap();
        for g in ["old", "new"] {
            std::fs::create_dir(d.path().join(g)).unwrap();
            for f in ["cortetsu-desktop-runtime", "cortetsu-pomodoro"] {
                std::fs::write(d.path().join(g).join(f), "").unwrap();
            }
        }
        let link = d.path().join("installed");
        std::os::unix::fs::symlink(d.path().join("old/cortetsu-pomodoro"), &link).unwrap();
        let running = d.path().join("old/cortetsu-desktop-runtime");
        assert!(
            !replaced(&running, &link),
            "same generation must not re-exec"
        );
        std::fs::remove_file(&link).unwrap();
        std::os::unix::fs::symlink(d.path().join("new/cortetsu-pomodoro"), &link).unwrap();
        assert!(replaced(&running, &link));
        assert!(!replaced(&running, &d.path().join("missing")));
    }
    #[test]
    fn phase_clock_and_pause_contract() {
        let n = 1_000_000.;
        let mut s = defaults();
        s["phase"] = json!("FOCUS");
        s["targetEndTimestamp"] = json!(n + 600.);
        let p = apply(s.clone(), "pause", n).unwrap();
        assert_eq!(p["pausedRemainingMs"], 600000);
        assert_eq!(
            apply(p, "resume", n + 3600.).unwrap()["targetEndTimestamp"],
            n + 4200.
        );
        assert_eq!(
            advance(s, n - 7200.)["targetEndTimestamp"],
            n - 7200. + 1500.
        );
    }
    #[test]
    fn invalid_state_recovers_without_dropping_user_keys() {
        let s = normalize(
            json!({"phase":"FOCUS","targetEndTimestamp":"x","focusMinutes":-1,"own":"retained"}),
        );
        assert_eq!(s["phase"], "IDLE");
        assert_eq!(s["focusMinutes"], 1);
        assert_eq!(s["own"], "retained");
    }
    #[test]
    fn timer_parser_accepts_the_documented_forms() {
        for (input, seconds) in [
            ("5m", 300),
            ("1h30m", 5400),
            ("1H 5M 10S", 3910),
            ("90s", 90),
            ("90m", 5400),
            ("130", 90),
            ("5", 5),
            ("10000", 3600),
            ("240000", 86_400),
            ("1:30", 90),
            ("90:00", 5400),
            ("1:05:00", 3900),
            ("24h", 86_400),
            ("  45s ", 45),
        ] {
            assert_eq!(parse_timer(input), Ok(seconds), "{input}");
        }
    }
    #[test]
    fn timer_parser_rejects_bad_input_with_a_message() {
        for input in [
            "",
            "   ",
            "0",
            "0s",
            "00:00",
            "abc",
            "5x",
            "m5",
            "1m1h",
            "1h1h",
            "5m5m",
            "90",
            "175",
            "1:60",
            "1:2:3:4",
            "25h",
            "86401s",
            "240001",
            "1234567",
            "-5m",
            "1.5h",
            "1:",
            ":30",
            "99999999999999999999s",
            "1 5m",
            "1 30",
            "1h 3 0m",
        ] {
            let e = parse_timer(input).expect_err(input);
            assert!(!e.is_empty(), "{input}");
        }
        assert!(parse_timer("25h").unwrap_err().contains("24 h"));
    }
    #[test]
    fn timer_counts_down_pauses_resumes_and_ends_in_idle() {
        let n = 1_000_000.;
        let mut base = defaults();
        base["completedSessions"] = json!(3);
        let t = start_timer(base, 130, n).unwrap();
        assert_eq!(t["phase"], "TIMER");
        assert_eq!(t["targetEndTimestamp"], n + 130.);
        assert_eq!(t["timerTotalMs"], 130_000);
        assert_eq!(t["completedSessions"], 3);
        let p = apply(t.clone(), "pause", n + 30.).unwrap();
        assert_eq!(p["phase"], "PAUSED");
        assert_eq!(p["pausedPhase"], "TIMER");
        assert_eq!(p["pausedRemainingMs"], 100_000);
        let r = apply(p.clone(), "resume", n + 500.).unwrap();
        assert_eq!(r["phase"], "TIMER");
        assert_eq!(r["targetEndTimestamp"], n + 600.);
        // a paused timer never expires
        assert_eq!(advance(p, n + 99_999.)["phase"], "PAUSED");
        // skip does nothing to a timer
        assert_eq!(apply(t.clone(), "skip", n + 1.).unwrap()["phase"], "TIMER");
        // the end is IDLE, with no break and no session counted
        let done = advance(t.clone(), n + 131.);
        assert_eq!(done["phase"], "IDLE");
        assert_eq!(done["timerTotalMs"], 0);
        assert_eq!(done["completedSessions"], 3);
        // a clock set back is clamped to the total
        assert_eq!(
            advance(t.clone(), n - 7200.)["targetEndTimestamp"],
            n - 7200. + 130.
        );
        // cancel drops the timer and keeps the pomodoro settings and sessions
        let c = apply(t, "cancel", n + 5.).unwrap();
        assert_eq!(c["phase"], "IDLE");
        assert_eq!(c["completedSessions"], 3);
        assert_eq!(c["focusMinutes"], 25);
    }
    #[test]
    fn timer_refuses_a_pomodoro_in_progress() {
        let n = 1_000_000.;
        for phase in ["FOCUS", "BREAK", "LONG_BREAK"] {
            let mut s = defaults();
            s["phase"] = json!(phase);
            s["targetEndTimestamp"] = json!(n + 600.);
            let e = start_timer(s.clone(), 60, n).unwrap_err();
            assert!(e.contains("pomodoro en curso"));
            let paused = apply(s, "pause", n).unwrap();
            assert!(start_timer(paused, 60, n).is_err(), "{phase} paused");
        }
        // IDLE and another timer (running or paused) are replaced
        let t = start_timer(defaults(), 60, n).unwrap();
        assert!(start_timer(t.clone(), 90, n + 1.).is_ok());
        let p = apply(t, "pause", n + 2.).unwrap();
        assert_eq!(start_timer(p, 90, n + 3.).unwrap()["timerTotalMs"], 90_000);
    }
    #[test]
    fn cancel_leaves_a_pomodoro_alone_and_old_state_still_loads() {
        let n = 1_000_000.;
        let mut s = defaults();
        s["phase"] = json!("FOCUS");
        s["targetEndTimestamp"] = json!(n + 600.);
        assert_eq!(apply(s, "cancel", n).unwrap()["phase"], "FOCUS");
        // state written before the timer existed has no timerTotalMs
        let old = normalize(
            json!({"schema":2,"phase":"FOCUS","targetEndTimestamp":n + 9.,"focusMinutes":25}),
        );
        assert_eq!(old["phase"], "FOCUS");
        assert_eq!(old["timerTotalMs"], 0);
        // a TIMER without a total (damaged file) recovers to IDLE
        let broken = normalize(json!({"phase":"TIMER","targetEndTimestamp":n + 9.}));
        assert_eq!(broken["phase"], "IDLE");
        let paused =
            normalize(json!({"phase":"PAUSED","pausedPhase":"TIMER","pausedRemainingMs":5}));
        assert_eq!(paused["phase"], "IDLE");
    }
}
