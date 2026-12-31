// What a game did, from the log MangoHud writes while it runs. `connect` adds
// two or three lines to MangoHud.conf so that it keeps one per game and
// `disconnect` leaves the file as it was. `collect` reads the logs that ended,
// says how it went and keeps the figures.
//
// MangoHud closes its log when the game does, but a game that is killed says
// nothing: `collect` waits for the process that holds the log, so it runs while
// a game is open and at no other time.
use crate::util::*;
use fs2::FileExt;
use serde_json::{Value, json};
use std::{
    fs::{self, File, OpenOptions},
    io::{BufRead, BufReader},
    os::unix::fs::{MetadataExt, OpenOptionsExt},
    path::{Path, PathBuf},
    time::{Duration, SystemTime},
};

const BEGIN: &str = "\n# Cortetsu, resumen de cada partida: se quita al apagarlo en Ajustes\n";
const END: &str = "# Cortetsu, fin\n";
/// One sample each 100 ms: an hour of game is 4 MB, and 36 000 samples.
const INTERVAL_MS: u64 = 100;
/// A menu that opens and closes is not a game.
const SHORTEST_SECONDS: f64 = 60.0;
/// An older log is kept without a notice: nobody is waiting for it.
const RECENT: Duration = Duration::from_secs(600);
const SETTLE_SECONDS: f64 = 10.0;
const MAX_GAMES: usize = 100;
const MAX_LOGS: usize = 10;
const MAX_LOG_BYTES: u64 = 256 * 1024 * 1024;

/// The samples of a MangoHud log.
#[derive(Default)]
pub struct Log {
    pub fps: Vec<f64>,
    /// Milliseconds of a frame, from the best to the worst.
    pub times: Vec<f64>,
    temps: Vec<f64>,
    seconds: f64,
}

impl Log {
    /// The frame that `percent` of them do not exceed.
    pub fn percentile(&self, percent: usize) -> f64 {
        self.times[(self.times.len() * percent).div_ceil(100) - 1]
    }
}

pub fn read_log(path: &Path, limit: u64) -> Result<Log> {
    if !path.is_absolute() {
        return Err("La ruta del registro debe ser absoluta".into());
    }
    let file = OpenOptions::new()
        .read(true)
        .custom_flags(nix::libc::O_NONBLOCK)
        .open(path)
        .map_err(|error| error.to_string())?;
    let about = file.metadata().map_err(|error| error.to_string())?;
    if !about.is_file() {
        return Err("El registro debe ser un archivo normal".into());
    }
    if about.len() > limit {
        return Err(format!("El registro supera {} MiB", limit / 1024 / 1024));
    }
    let mut lines = BufReader::new(file).split(b'\n').map_while(|line| {
        line.ok()
            .map(|line| String::from_utf8_lossy(&line).into_owned())
    });
    let columns = lines
        .find_map(|line| {
            let line = line.trim_start_matches('\u{feff}').trim();
            line.starts_with("fps,frametime,")
                .then(|| line.split(',').map(str::to_owned).collect::<Vec<_>>())
        })
        .ok_or("El archivo no contiene métricas de MangoHud")?;
    let column = |name: &str| columns.iter().position(|column| column == name);
    let (temp, elapsed) = (column("gpu_temp"), column("elapsed"));
    let mut log = Log::default();
    let mut clock: Option<(f64, f64)> = None;
    for line in lines {
        let fields: Vec<_> = line.trim().split(',').collect();
        let sample = |at: Option<usize>| {
            fields
                .get(at?)?
                .parse::<f64>()
                .ok()
                .filter(|number| number.is_finite() && *number > 0.0)
        };
        let (Some(fps), Some(time)) = (sample(Some(0)), sample(Some(1))) else {
            continue;
        };
        if fps >= 1_000_000.0 || time > 60_000.0 {
            continue;
        }
        log.fps.push(fps);
        log.times.push(time);
        log.temps
            .extend(sample(temp).filter(|celsius| *celsius < 200.0));
        if let Some(now) = sample(elapsed) {
            clock = Some((clock.map_or(now, |(first, _)| first), now));
        }
    }
    if log.times.is_empty() {
        return Err("El registro no tiene muestras válidas".into());
    }
    log.seconds = clock.map_or(0.0, |(first, last)| (last - first) / 1e9);
    log.times.sort_unstable_by(f64::total_cmp);
    Ok(log)
}

fn mean(values: &[f64]) -> Option<f64> {
    (!values.is_empty()).then(|| values.iter().sum::<f64>() / values.len() as f64)
}

fn folder() -> PathBuf {
    state_home().join("cortetsu/games")
}

fn own_logs() -> PathBuf {
    folder().join("logs")
}

fn settings() -> PathBuf {
    let path = config_home().join("MangoHud/MangoHud.conf");
    // Through a link: replacing the link would leave its file behind.
    fs::canonicalize(&path).unwrap_or(path)
}

/// The value MangoHud would take: the last one that is not a comment.
fn option<'a>(text: &'a str, name: &str) -> Option<&'a str> {
    text.lines().rev().find_map(|line| {
        let (key, value) = line.split_once('=').unwrap_or((line, "1"));
        (key.trim() == name).then(|| value.split('#').next().unwrap_or("").trim())
    })
}

/// The text without what Cortetsu added.
fn without(text: &str) -> String {
    match text.split_once(BEGIN) {
        Some((before, rest)) => match rest.split_once(END) {
            // What was written after it keeps a line of its own.
            Some((_, after))
                if !(before.is_empty() || before.ends_with('\n') || after.is_empty()) =>
            {
                format!("{before}\n{after}")
            }
            Some((_, after)) => format!("{before}{after}"),
            None => text.to_owned(),
        },
        None => text.to_owned(),
    }
}

fn with(text: &str) -> String {
    let clean = without(text);
    let mut added = String::new();
    if option(&clean, "output_folder").is_none() {
        added += &format!("output_folder={}\n", own_logs().display());
    }
    if option(&clean, "autostart_log").is_none() {
        added += "autostart_log=1\n";
    }
    if option(&clean, "log_interval").is_none() {
        added += &format!("log_interval={INTERVAL_MS}\n");
    }
    if added.is_empty() {
        clean
    } else {
        format!("{clean}{BEGIN}{added}{END}")
    }
}

fn change(edit: fn(&str) -> String) -> Result<()> {
    let path = settings();
    let old = match fs::read_to_string(&path) {
        Ok(text) => Some(text),
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => None,
        Err(error) => return Err(error.to_string()),
    };
    let new = edit(old.as_deref().unwrap_or(""));
    match old {
        Some(old) if old == new => Ok(()),
        // There was no file before Cortetsu made it.
        Some(_) if new.is_empty() => remove(&path),
        None if new.is_empty() => Ok(()),
        _ => atomic(&path, new.as_bytes()),
    }
}

/// Where MangoHud leaves the logs: the user's folder, if they had one.
fn source() -> PathBuf {
    fs::read_to_string(settings())
        .ok()
        .and_then(|text| option(&text, "output_folder").map(PathBuf::from))
        .filter(|path| path.is_absolute())
        .unwrap_or_else(own_logs)
}

/// Every log of the folder, oldest first.
fn logs(folder: &Path) -> Vec<(SystemTime, PathBuf)> {
    let mut all: Vec<_> = children(folder)
        .into_iter()
        .filter(|path| {
            let name = basename(path);
            name.ends_with(".csv") && !name.ends_with("_summary.csv")
        })
        .filter_map(|path| {
            let about = fs::metadata(&path).ok().filter(fs::Metadata::is_file)?;
            Some((about.modified().ok()?, path))
        })
        .collect();
    all.sort();
    all
}

/// The process that is still writing the log. By the file and not its name: a
/// game of Steam lives in a container with paths of its own.
fn writer(log: &Path) -> Option<i32> {
    let about = fs::metadata(log).ok()?;
    let me = nix::unistd::getuid().as_raw();
    children(&procfs()).into_iter().find_map(|process| {
        let pid = basename(&process).parse::<i32>().ok()?;
        (fs::metadata(&process).ok()?.uid() == me).then_some(())?;
        fs::read_dir(process.join("fd"))
            .ok()?
            .flatten()
            .any(|fd| {
                fs::metadata(fd.path())
                    .is_ok_and(|open| (open.dev(), open.ino()) == (about.dev(), about.ino()))
            })
            .then_some(pid)
    })
}

/// "eldenring.exe_2026-12-24_21-44-05.csv" → "eldenring".
fn game(log: &Path) -> String {
    let name = basename(log);
    let stem = name.trim_end_matches(".csv");
    let mut parts = stem.rsplitn(3, '_');
    let (_, _, name) = (parts.next(), parts.next(), parts.next().unwrap_or(stem));
    let name: String = name
        .strip_suffix(".exe")
        .unwrap_or(name)
        .chars()
        .filter(|c| !c.is_control())
        .collect();
    if name.is_empty() {
        "Juego".into()
    } else {
        name
    }
}

fn seconds(when: SystemTime) -> u64 {
    when.duration_since(SystemTime::UNIX_EPOCH)
        .map_or(0, |since| since.as_secs())
}

/// What makes two games comparable.
const CONTEXT: [&str; 4] = ["window", "limit", "profile", "power"];
/// With fewer, the worst 1 % is a single frame.
const ENOUGH_SAMPLES: usize = 100;

/// How it is being played, while it is. The log says none of it. The size is
/// the one of the window: what the game draws inside is not known.
fn context(pid: i32) -> Value {
    let clients = hypr_json(&["clients"]);
    let window = clients
        .as_array()
        .into_iter()
        .flatten()
        .find(|client| client["pid"].as_i64() == Some(pid.into()))
        .and_then(|client| Some((client["size"][0].as_i64()?, client["size"][1].as_i64()?)));
    let Some((width, height)) = window else {
        return Value::Null;
    };
    let limit = fs::read_to_string(settings())
        .ok()
        .and_then(|text| option(&text, "fps_limit").map(str::to_owned))
        .unwrap_or_default();
    let profile = run_str("powerprofilesctl", &["get"], 2.0)
        .ok()
        .filter(|output| output.code == 0)
        .map(|output| output.stdout.trim().to_owned())
        .unwrap_or_default();
    let mains = children(&sysfs().join("class/power_supply"))
        .iter()
        .filter(|supply| read(&supply.join("type")) == "Mains")
        .find_map(|supply| integer(&supply.join("online")));
    json!({"window": format!("{width}×{height}"), "limit": limit, "profile": profile,
        "power": mains.map_or("", |on| if on == 0 { "battery" } else { "mains" })})
}

/// What is kept of a log. A short or unreadable one keeps its name, so that it
/// is not read again, and nothing else.
fn figures(path: &Path, ended: SystemTime, before: &[Value], context: Value) -> Value {
    let name = game(path);
    let mut entry = json!({"log": basename(path), "game": name, "ended": seconds(ended)});
    let Some(log) = read_log(path, MAX_LOG_BYTES)
        .ok()
        .filter(|log| log.seconds >= SHORTEST_SECONDS)
    else {
        return entry;
    };
    // As MangoHud reckons it: frames over time.
    let fps = 1000.0 / mean(&log.times).unwrap_or(f64::INFINITY);
    let mut same = before
        .iter()
        .filter(|other| other["game"] == entry["game"] && other["fps"].is_number());
    let last = same.clone().next();
    let previous = same
        .find(|other| context.is_object() && other["context"] == context)
        .map_or(Value::Null, |other| other["fps"].clone());
    // The last time was not like this one: said, instead of a difference that
    // would look like a better or a worse game.
    let changed = match last {
        Some(last) if previous.is_null() && context.is_object() && last["context"].is_object() => {
            json!(
                CONTEXT
                    .iter()
                    .filter(|key| last["context"][**key] != context[**key])
                    .collect::<Vec<_>>()
            )
        }
        _ => json!([]),
    };
    let low = if log.times.len() >= ENOUGH_SAMPLES {
        round(1000.0 / log.percentile(99), 1)
    } else {
        Value::Null
    };
    for (key, value) in [
        ("seconds", round(log.seconds, 0)),
        ("fps", round(fps, 1)),
        ("low_fps", low),
        ("samples", json!(log.times.len())),
        ("context", context),
        ("changed", changed),
        (
            "temp_c",
            mean(&log.temps).map_or(Value::Null, |t| round(t, 0)),
        ),
        (
            "temp_max_c",
            log.temps
                .iter()
                .copied()
                .max_by(f64::total_cmp)
                .map_or(Value::Null, |t| round(t, 0)),
        ),
        ("previous_fps", previous),
    ] {
        entry[key] = value;
    }
    entry
}

fn length(seconds: f64) -> String {
    let minutes = (seconds / 60.0).round() as u64;
    if minutes < 60 {
        format!("{minutes} min")
    } else {
        format!("{} h {} min", minutes / 60, minutes % 60)
    }
}

/// The notice, or nothing for a game without figures.
fn words(entry: &Value) -> Option<(String, String)> {
    let fps = entry["fps"].as_f64()?;
    let mut first = vec![format!("{fps:.0} FPS de media")];
    if let Some(low) = entry["low_fps"].as_f64() {
        first.push(format!("1 % peor: {low:.0}"));
    }
    if let (Some(mean), Some(most)) = (entry["temp_c"].as_f64(), entry["temp_max_c"].as_f64()) {
        first.push(format!("GPU a {mean:.0} °C, máximo {most:.0}"));
    }
    let mut second = vec![length(entry["seconds"].as_f64()?)];
    if let Some(previous) = entry["previous_fps"].as_f64() {
        let more = fps.round() - previous.round();
        second.push(match more {
            0.0 => "igual que la vez anterior".into(),
            more if more > 0.0 => format!("{more:.0} FPS más que la vez anterior"),
            less => format!("{:.0} FPS menos que la vez anterior", -less),
        });
    } else if let Some(changed) = entry["changed"].as_array().filter(|all| !all.is_empty()) {
        let names: Vec<&str> = changed
            .iter()
            .filter_map(|key| {
                Some(match key.as_str()? {
                    "window" => "el tamaño de la ventana",
                    "limit" => "el límite de FPS",
                    "profile" => "el perfil de energía",
                    _ => "la corriente",
                })
            })
            .collect();
        second.push(format!("no se compara: cambió {}", names.join(", ")));
    }
    Some((
        format!("Partida terminada: {}", text(entry, "game", "Juego")),
        format!("{}\n{}", first.join(" · "), second.join(" · ")),
    ))
}

fn tell(entry: &Value) {
    let Some((title, body)) = words(entry) else {
        return;
    };
    let _ = run_str(
        "notify-send",
        &[
            "--app-name=Cortetsu",
            "--icon=applications-games-symbolic",
            "--hint=string:desktop-entry:cortetsu",
            "--",
            &title,
            &body,
        ],
        5.0,
    );
}

fn held(path: &Path) -> Option<File> {
    fs::create_dir_all(path.parent()?).ok()?;
    let file = OpenOptions::new()
        .create(true)
        .append(true)
        .mode(0o600)
        .custom_flags(nix::libc::O_NOFOLLOW)
        .open(path)
        .ok()?;
    file.try_lock_exclusive().ok()?;
    Some(file)
}

fn collect() -> Result<Value> {
    // The one that has it looks again before it leaves.
    let Some(_lock) = held(&folder().join(".lock")) else {
        return Ok(json!({"waiting": true}));
    };
    let store = folder().join("history.json");
    let source = source();
    let mut told = 0;
    let mut playing = (PathBuf::new(), Value::Null);
    loop {
        let mut history = json_file(&store, json!([]));
        let known = history.as_array_mut().ok_or("historial dañado")?;
        // The oldest ones of a long folder that was there before are not news.
        let all = logs(&source);
        let next = all
            .iter()
            .rev()
            .take(MAX_GAMES / 2)
            .rev()
            .find(|(_, path)| {
                let name = basename(path);
                !known.iter().any(|entry| entry["log"] == name.as_str())
            });
        let Some((_, path)) = next else { break };
        if let Some(pid) = writer(path) {
            // Once per game, when its window has had time to take its size.
            if playing.0 != *path {
                if !wait_interruptible(SETTLE_SECONDS) {
                    break;
                }
                playing = (path.clone(), context(pid));
            }
            if !cortetsu_signal::wait_end(pid) || cancelled() {
                break;
            }
            continue;
        }
        let ended = fs::metadata(path)
            .and_then(|about| about.modified())
            .map_err(|error| error.to_string())?;
        let seen = if playing.0 == *path {
            playing.1.clone()
        } else {
            Value::Null
        };
        let entry = figures(path, ended, known, seen);
        known.insert(0, entry.clone());
        known.truncate(MAX_GAMES);
        atomic_json(&store, &history)?;
        if ended.elapsed().unwrap_or_default() < RECENT {
            tell(&entry);
            told += 1;
        }
    }
    // Only in the folder that is ours.
    if source == own_logs() {
        let all = logs(&source);
        for (_, path) in &all[..all.len().saturating_sub(MAX_LOGS)] {
            remove(path)?;
            let summary = basename(path).replace(".csv", "_summary.csv");
            remove(&path.with_file_name(summary))?;
        }
    }
    Ok(json!({"told": told}))
}

pub fn main(action: &str) -> (Value, i32) {
    let done = match action {
        "connect" => fs::create_dir_all(own_logs())
            .map_err(|error| error.to_string())
            .and_then(|()| change(with))
            .map(|()| json!({"ok": true, "folder": source()})),
        "disconnect" => change(without).map(|()| json!({"ok": true})),
        "collect" => collect(),
        _ => {
            eprintln!("cortetsu-hardware-probe: --games requires connect, disconnect or collect");
            return (Value::Null, 2);
        }
    };
    match done {
        Ok(value) => (value, 0),
        Err(error) => (json!({"ok": false, "error": error}), 1),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn what_was_added_leaves_no_trace() {
        for text in ["", "fps\n", "fps", "a=1\n\n", "# output_folder=/x\nfps"] {
            let on = with(text);
            assert_eq!(option(&on, "autostart_log"), Some("1"), "{text:?}");
            assert_eq!(with(&on), on, "twice is once");
            assert_eq!(without(&on), text);
            // Somebody wrote after it: its lines are still lines.
            let after = without(&format!("{on}no_display\n"));
            assert_eq!(after.lines().last(), Some("no_display"), "{after:?}");
            assert!(after.starts_with(text), "{after:?}");
        }
        // Each one keeps the folder and the interval that it had.
        let own = "output_folder=/mis/registros # aquí\nlog_interval=0\n";
        let on = with(own);
        assert_eq!(option(&on, "output_folder"), Some("/mis/registros"));
        assert_eq!(option(&on, "log_interval"), Some("0"));
        assert_eq!(without(&on), own);
        let all = format!("{own}autostart_log=5\n");
        assert_eq!(with(&all), all, "nothing to add");
    }

    #[test]
    fn the_name_of_a_game_is_the_one_of_its_program() {
        for (log, name) in [
            ("eldenring.exe_2026-12-24_21-44-05.csv", "eldenring"),
            ("mi_juego_2026-12-24_21-44-05.csv", "mi_juego"),
            ("raro.csv", "raro"),
        ] {
            assert_eq!(game(Path::new(log)), name);
        }
    }

    #[test]
    fn the_notice_compares_with_the_previous_time() {
        let entry = |fps: f64, previous: Value| json!({"game": "x", "seconds": 4000, "fps": fps, "low_fps": 41.2, "temp_c": 71.0, "temp_max_c": 78.0, "previous_fps": previous});
        assert_eq!(
            words(&entry(87.4, json!(81.0))).unwrap(),
            (
                "Partida terminada: x".into(),
                "87 FPS de media · 1 % peor: 41 · GPU a 71 °C, máximo 78\n1 h 7 min · 6 FPS más que la vez anterior".into()
            )
        );
        assert!(
            words(&entry(80.0, json!(81.0)))
                .unwrap()
                .1
                .ends_with("1 FPS menos que la vez anterior")
        );
        assert!(
            words(&entry(81.2, json!(81.0)))
                .unwrap()
                .1
                .ends_with("igual que la vez anterior")
        );
        assert!(
            words(&entry(81.2, Value::Null))
                .unwrap()
                .1
                .ends_with("1 h 7 min")
        );
        let mut other = entry(120.0, Value::Null);
        other["changed"] = json!(["window", "limit"]);
        other["low_fps"] = Value::Null;
        let told = words(&other).unwrap().1;
        assert!(
            told.ends_with("no se compara: cambió el tamaño de la ventana, el límite de FPS"),
            "{told}"
        );
        assert!(!told.contains("1 % peor"), "{told}");
        assert!(
            words(&json!({"game": "x"})).is_none(),
            "a short one says nothing"
        );
    }

    #[test]
    fn only_games_played_alike_are_compared() {
        let folder = tempfile::tempdir().unwrap();
        let write = |name: &str, samples: usize, frame: f64| {
            let path = folder.path().join(name);
            let step = 70_000_000_000 / samples as u64;
            let rows: String = (0..samples)
                .map(|i| format!("{:.1},{frame},60,{}\n", 1000.0 / frame, i as u64 * step + 1))
                .collect();
            fs::write(
                &path,
                format!("os,cpu\nx,y\nfps,frametime,gpu_temp,elapsed\n{rows}"),
            )
            .unwrap();
            path
        };
        let now = SystemTime::now();
        let how = |window: &str| json!({"window": window, "limit": "", "profile": "performance", "power": "mains"});
        let first = figures(&write("a_1_1.csv", 700, 10.0), now, &[], how("1920×1080"));
        assert_eq!(
            (&first["fps"], &first["previous_fps"]),
            (&json!(100.0), &Value::Null)
        );
        // Smaller, and faster: what changed is said and no improvement is.
        let small = figures(
            &write("a_1_2.csv", 700, 5.0),
            now,
            std::slice::from_ref(&first),
            how("1280×720"),
        );
        assert_eq!(
            (&small["previous_fps"], &small["changed"]),
            (&Value::Null, &json!(["window"]))
        );
        // Back as it was: with the one that was like it, not with the last.
        let again = figures(
            &write("a_1_3.csv", 700, 8.0),
            now,
            &[small, first.clone()],
            how("1920×1080"),
        );
        assert_eq!(
            (&again["previous_fps"], &again["changed"]),
            (&json!(100.0), &json!([]))
        );
        // Not known how it was played: nothing to compare.
        let blind = figures(&write("a_1_4.csv", 60, 8.0), now, &[first], Value::Null);
        assert_eq!(
            (&blind["previous_fps"], &blind["low_fps"]),
            (&Value::Null, &Value::Null)
        );
    }
}
