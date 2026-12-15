//! `run`: the upgrade itself, inside the transient unit `start` launched.
//! It drives libalpm (alpmops), follows it through a Tracker and publishes
//! the state Ajustes reads in STATUS_DIR/status.json. In the «all» mode
//! (`start-all`) the AUR and Flatpak follow the repositories (aur.rs).

use crate::{
    UNIT, alpmops, aur, history, is_root, now_ms,
    progress::{Phase, Tracker, needs_reboot, needs_relogin, percent},
    test_dir,
};
use alpm::TransFlag;
use serde_json::{Value, json};
use std::{
    collections::{BTreeMap, VecDeque},
    fs,
    io::Write,
    os::unix::fs::OpenOptionsExt,
    path::PathBuf,
    sync::{
        Arc, Mutex,
        atomic::{AtomicBool, Ordering},
    },
    thread,
    time::{Duration, Instant},
};

const STATUS_DIR: &str = "/run/cortetsu-update";
const LOG_PATH: &str = "/var/log/cortetsu-update.log";
/// The last lines Ajustes shows; the whole of it stays in LOG_PATH.
const LOG_LINES: usize = 200;

/// What `run` was started for.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Mode {
    /// `start`: the official repositories.
    Repo,
    /// `start-all`: the repositories, then the AUR as this user, then Flatpak.
    All { uid: u32 },
}

static RING: Mutex<VecDeque<String>> = Mutex::new(VecDeque::new());
/// The last line yay or flatpak printed, shown as what happens now.
static CURRENT: Mutex<String> = Mutex::new(String::new());

fn status_dir() -> PathBuf {
    test_dir().unwrap_or_else(|| STATUS_DIR.into())
}

pub fn status_file() -> PathBuf {
    status_dir().join("status.json")
}

fn log_path() -> PathBuf {
    test_dir().map_or_else(|| LOG_PATH.into(), |d| d.join("cortetsu-update.log"))
}

/// The state Ajustes reads, replaced atomically.
struct Status {
    value: Value,
}

impl Status {
    fn write(&mut self) {
        self.value["updated_ms"] = json!(now_ms());
        let dir = status_dir();
        let tmp = dir.join(".status.json.tmp");
        if fs::write(&tmp, self.value.to_string()).is_ok() {
            let _ = fs::rename(&tmp, status_file());
        }
    }
    fn set(&mut self, key: &str, value: Value) {
        self.value[key] = value;
    }
}

pub(crate) fn log(line: &str) {
    // The build output of the user's AUR packages: not for every local user.
    if let Ok(mut f) = fs::OpenOptions::new()
        .create(true)
        .append(true)
        .mode(0o640)
        .open(log_path())
    {
        let _ = writeln!(f, "{} {line}", now_ms() / 1000);
    }
    remember(line);
}

/// Into the lines Ajustes shows only.
fn remember(line: &str) {
    let mut ring = alpmops::lock(&RING);
    if ring.len() == LOG_LINES {
        ring.pop_front();
    }
    ring.push_back(line.chars().take(400).collect());
}

/// A line of yay or flatpak: logged, and shown as the current activity.
pub(crate) fn step_line(line: &str) {
    log(line);
    *alpmops::lock(&CURRENT) = line.chars().take(200).collect();
}

/// Copies what the transaction has said into the published state.
fn publish(status: &mut Status, tracker: &Tracker, speed: &mut (u64, Instant), run: &Flags) {
    let total = status.value["download"].as_u64().unwrap_or(0);
    let phase = tracker.phase.unwrap_or(Phase::Sync);
    let bytes = match phase {
        Phase::Sync | Phase::Resolve | Phase::Download => tracker.bytes().min(total),
        _ => total,
    };
    let elapsed = speed.1.elapsed().as_secs_f64();
    if elapsed >= 1.0 {
        let rate = if phase == Phase::Download {
            (bytes.saturating_sub(speed.0) as f64 / elapsed) as u64
        } else {
            0
        };
        status.set("speed", json!(rate));
        *speed = (bytes, Instant::now());
    }
    let step_phase = matches!(phase, Phase::Aur | Phase::Flatpak);
    let current = if step_phase {
        alpmops::lock(&CURRENT).clone()
    } else {
        tracker.current.clone()
    };
    if !step_phase && !current.is_empty() && status.value["current"] != json!(current) {
        remember(&current);
    }
    let repo = percent(phase, tracker.step, bytes, total);
    // «all»: the repositories take the first 70 %, the AUR and Flatpak,
    // which tell no progress, stand at 70 and 90.
    let shown = match (status.value["mode"].as_str(), phase) {
        (Some("all"), Phase::Aur) => 70,
        (Some("all"), Phase::Flatpak) => 90,
        (Some("all"), _) => repo * 7 / 10,
        _ => repo,
    };
    status.set("phase", json!(phase.key()));
    status.set("bytes", json!(bytes));
    status.set("step", json!([tracker.step.0, tracker.step.1]));
    status.set("current", json!(current));
    status.set("percent", json!(shown));
    status.set("pacnew", json!(tracker.pacnew));
    status.set("log", json!(*alpmops::lock(&RING)));
    let asked = run.stop.load(Ordering::Relaxed);
    status.set("cancelling", json!(asked));
    // A stop is obeyed before the install and between yay's requests;
    // during the install, its hooks and a pacman yay asked for it is not.
    let safe = match phase {
        Phase::Sync | Phase::Resolve | Phase::Download | Phase::Flatpak => true,
        Phase::Aur => !run.busy.load(Ordering::SeqCst),
        _ => false,
    };
    status.set("cancellable", json!(safe && !asked));
}

/// The flags the run shares with its heartbeat and its steps.
#[derive(Default)]
struct Flags {
    /// A stop was asked for (SIGTERM from `cancel`, the unit stopping).
    stop: Arc<AtomicBool>,
    /// A pacman the AUR step asked for is running.
    busy: Arc<AtomicBool>,
}

/// What `upgrade` brings back: the packages it changed and what libalpm
/// reported as an error while committing without failing the transaction (a
/// hook or scriptlet that failed, such as mkinitcpio).
struct Outcome {
    packages: Vec<Value>,
    warnings: Vec<String>,
}

const CANCELLED: &str = "cancelled";

/// A stop asked for before the install starts cancels cleanly: nothing
/// changed yet. The download is a transaction of its own (DOWNLOAD_ONLY), so
/// a stop during it takes effect when it ends, before anything is installed.
/// ponytail: libalpm offers no safe way to cut a download midway from
/// another thread (trans_interrupt needs the handle the commit holds);
/// revisit if waiting for a long download turns out to matter.
fn cancelled(stop: &AtomicBool) -> Result<(), String> {
    if stop.load(Ordering::Relaxed) {
        return Err(CANCELLED.into());
    }
    Ok(())
}

/// A failed download, with the hint that matters most: no network.
fn download_error(e: &str, tracker: &alpmops::Shared) -> String {
    let detail = alpmops::lock(tracker)
        .errors
        .last()
        .cloned()
        .unwrap_or_default();
    format!(
        "No se pudieron descargar los paquetes: {e}{}. Comprueba la conexión; nada se instaló",
        if detail.is_empty() {
            String::new()
        } else {
            format!(" ({detail})")
        }
    )
}

/// The upgrade itself.
fn upgrade(
    status: &Mutex<Status>,
    tracker: &alpmops::Shared,
    stop: &AtomicBool,
) -> Result<Outcome, String> {
    let mut handle = alpmops::system()?;
    alpmops::watch(&handle, tracker, log);
    alpmops::sync(&mut handle).map_err(|e| {
        format!("No se pudieron sincronizar las bases de datos: {e}. ¿Hay conexión a internet?")
    })?;
    cancelled(stop)?;
    alpmops::lock(tracker).phase = Some(Phase::Resolve);
    let packages = alpmops::prepare(&mut handle, TransFlag::NONE)
        .map_err(|e| format!("No se pudo resolver la actualización: {e}"))?;
    {
        let mut s = alpmops::lock(status);
        s.set(
            "download",
            json!(
                packages
                    .iter()
                    .filter_map(|p| p["size"].as_u64())
                    .sum::<u64>()
            ),
        );
        s.set("packages", json!(packages));
    }
    if packages.is_empty() {
        alpmops::release(&mut handle);
        return Ok(Outcome {
            packages,
            warnings: Vec::new(),
        });
    }
    // Download everything first, as a transaction of its own: a stop
    // during it leaves the packages in the cache and the system untouched.
    alpmops::release(&mut handle);
    cancelled(stop)?;
    alpmops::prepare(&mut handle, TransFlag::DOWNLOAD_ONLY)
        .map_err(|e| format!("No se pudo resolver la actualización: {e}"))?;
    alpmops::commit(&mut handle).map_err(|e| download_error(&e, tracker))?;
    // The test system stops here as a cancel during the download would.
    if test_dir().is_some()
        && std::env::var_os("CORTETSU_UPDATE_TEST_STOP_AFTER_DOWNLOAD").is_some()
    {
        stop.store(true, Ordering::Relaxed);
    }
    cancelled(stop)?;
    alpmops::prepare(&mut handle, TransFlag::NONE)
        .map_err(|e| format!("No se pudo resolver la actualización: {e}"))?;
    if let Err(error) = cancelled(stop) {
        alpmops::release(&mut handle);
        return Err(error);
    }
    // From here a stop is not obeyed: say so before the commit starts.
    alpmops::lock(tracker).phase = Some(Phase::Verify);
    // So the history names Ajustes as the origin of this transaction; just
    // before it, so nothing else can take the name.
    let _ = handle.log_action(
        history::CORTETSU_PREFIX,
        format!("{}\n", history::CORTETSU_RUNNING),
    );
    // From here a stop is not obeyed: like pacman, the transaction finishes
    // (run() registered SIGTERM/SIGINT/SIGHUP as a flag only).
    alpmops::commit(&mut handle).map_err(|e| {
        let detail = alpmops::lock(tracker).errors.last().cloned();
        match detail {
            Some(d) => format!("La actualización no se completó: {e} ({d})"),
            None => format!("La actualización no se completó: {e}"),
        }
    })?;
    drop(handle);
    let warnings = alpmops::lock(tracker).install_errors.clone();
    // Done only when nothing is left to upgrade against the synced databases.
    alpmops::lock(tracker).phase = Some(Phase::Check);
    let left = alpmops::pending(&alpmops::system()?);
    if !left.is_empty() {
        return Err(format!(
            "Tras actualizar aún quedan paquetes pendientes: {}",
            left.join(", ")
        ));
    }
    Ok(Outcome { packages, warnings })
}

/// The installed AUR (foreign) packages and their versions: what is in the
/// local database and no sync database.
fn foreign() -> BTreeMap<String, String> {
    let Ok(handle) = alpmops::system() else {
        return BTreeMap::new();
    };
    let (installed, repo) = alpmops::versions(&handle);
    installed
        .into_iter()
        .filter(|(name, _)| !repo.contains_key(name))
        .collect()
}

/// How a step ended, as status.json's "steps" says it.
fn step_result(result: &Result<(), String>) -> &'static str {
    match result {
        Ok(()) => "done",
        Err(e) if e == CANCELLED => "cancelled",
        Err(_) => "failed",
    }
}

/// The steps after the repositories, in the «all» mode. Returns the AUR
/// packages that changed and the errors, each prefixed with its step.
fn after_repo(
    uid: u32,
    status: &Mutex<Status>,
    tracker: &alpmops::Shared,
    run: &Flags,
) -> (Vec<String>, Vec<String>) {
    let mut errors = Vec::new();
    let mut changed = Vec::new();
    let set_step = |key: &str, value: &str| {
        alpmops::lock(status).value["steps"][key] = json!(value);
    };
    let enter = |phase: Phase| {
        alpmops::lock(&CURRENT).clear();
        alpmops::lock(tracker).phase = Some(phase);
    };
    if aur::has_yay() && !run.stop.load(Ordering::Relaxed) {
        enter(Phase::Aur);
        set_step("aur", "running");
        log("AUR: yay -Sua");
        let before = foreign();
        let result = aur::account(uid).and_then(|account| aur::aur(&account, &run.stop, &run.busy));
        let after = foreign();
        changed = after
            .iter()
            .filter(|(name, version)| before.get(*name) != Some(*version))
            .map(|(name, _)| name.clone())
            .collect();
        set_step("aur", step_result(&result));
        if let Err(e) = result.as_ref().map_err(String::as_str)
            && e != CANCELLED
        {
            errors.push(format!("AUR: {e}"));
        }
    } else {
        set_step(
            "aur",
            if aur::has_yay() {
                "cancelled"
            } else {
                "skipped"
            },
        );
    }
    if aur::has_flatpak() && !run.stop.load(Ordering::Relaxed) {
        enter(Phase::Flatpak);
        set_step("flatpak", "running");
        log("Flatpak: flatpak update --system");
        let result = aur::flatpak(&run.stop);
        set_step("flatpak", step_result(&result));
        if let Err(e) = result.as_ref().map_err(String::as_str)
            && e != CANCELLED
        {
            errors.push(format!("Flatpak: {e}"));
        }
    } else {
        set_step(
            "flatpak",
            if aur::has_flatpak() {
                "cancelled"
            } else {
                "skipped"
            },
        );
    }
    (changed, errors)
}

/// `run` (repositories) or `run all UID`.
pub fn parse_mode(words: &[&str]) -> Option<Mode> {
    match words {
        [] => Some(Mode::Repo),
        ["all", uid]
            if !uid.is_empty() && uid.len() <= 10 && uid.bytes().all(|b| b.is_ascii_digit()) =>
        {
            uid.parse()
                .ok()
                .filter(|u| *u != 0)
                .map(|uid| Mode::All { uid })
        }
        _ => None,
    }
}

pub fn run(mode: Mode) -> u8 {
    // Only the transient unit started by `start` runs this.
    let unit = is_root() && std::env::var_os("INVOCATION_ID").is_some();
    if !unit && test_dir().is_none() {
        eprintln!("run is only for the {UNIT} unit");
        return 3;
    }
    let _ = fs::create_dir_all(status_dir());
    // A log from an older helper was created readable by everyone.
    let _ = fs::set_permissions(
        log_path(),
        std::os::unix::fs::PermissionsExt::from_mode(0o640),
    );
    let all = matches!(mode, Mode::All { .. });
    let pending = |on: bool| json!(if on { "pending" } else { "skipped" });
    let status = Arc::new(Mutex::new(Status {
        value: json!({"state": "running", "mode": if all { "all" } else { "repo" }, "phase": Phase::Sync.key(),
                      "percent": 0, "packages": [], "download": 0, "bytes": 0, "speed": 0, "step": [0, 0],
                      "current": "", "pacnew": [], "reboot": [], "relogin": [], "aur": [], "warnings": [],
                      "error": "", "log": [], "cancellable": true, "cancelling": false,
                      "steps": {"repo": "running", "aur": pending(all), "flatpak": pending(all)},
                      "started_ms": now_ms()}),
    }));
    let tracker: alpmops::Shared = Arc::default();
    alpmops::lock(&tracker).phase = Some(Phase::Sync);
    // A stop (`cancel`, unit stopped, shutdown) only sets this flag instead
    // of killing the process mid-install; it is obeyed only where safe.
    let flags = Arc::new(Flags::default());
    for signal in [
        signal_hook::consts::SIGTERM,
        signal_hook::consts::SIGINT,
        signal_hook::consts::SIGHUP,
    ] {
        if signal_hook::flag::register(signal, Arc::clone(&flags.stop)).is_err() {
            eprintln!("could not guard against signal {signal}");
            return 1;
        }
    }
    let inhibitor = if unit { crate::unit::inhibit() } else { None };
    log(if all { "start (all)" } else { "start" });
    // The heartbeat: long hooks (dkms, mkinitcpio) send no callbacks for
    // minutes, and Ajustes takes a state older than STALE_MS for a dead unit.
    let beat_stop = Arc::new(AtomicBool::new(false));
    let beat = {
        let (status, tracker, stop, flags) = (
            Arc::clone(&status),
            Arc::clone(&tracker),
            Arc::clone(&beat_stop),
            Arc::clone(&flags),
        );
        thread::spawn(move || {
            let mut speed = (0, Instant::now());
            while !stop.load(Ordering::Relaxed) {
                let snapshot = alpmops::lock(&tracker);
                let mut s = alpmops::lock(&status);
                publish(&mut s, &snapshot, &mut speed, &flags);
                drop(snapshot);
                s.write();
                drop(s);
                thread::sleep(Duration::from_millis(500));
            }
        })
    };
    let result = upgrade(&status, &tracker, &flags.stop);
    alpmops::lock(&status).value["steps"]["repo"] = json!(match &result {
        Ok(_) => "done",
        Err(e) if e == CANCELLED => "cancelled",
        Err(_) => "failed",
    });
    let (aur_changed, step_errors) = match (mode, &result) {
        (Mode::All { uid }, Ok(_)) => after_repo(uid, &status, &tracker, &flags),
        (Mode::All { .. }, Err(_)) => {
            // Never started: not pending in a finished run.
            let mut s = alpmops::lock(&status);
            s.value["steps"]["aur"] = json!("skipped");
            s.value["steps"]["flatpak"] = json!("skipped");
            (Vec::new(), Vec::new())
        }
        _ => (Vec::new(), Vec::new()),
    };
    beat_stop.store(true, Ordering::Relaxed);
    let _ = beat.join();
    if let Some(mut child) = inhibitor {
        drop(child.stdin.take());
        let _ = child.wait();
    }
    let stopped = flags.stop.load(Ordering::Relaxed);
    if stopped {
        log("a stop was asked for; no transaction was cut");
    }

    let pacnew = json!(alpmops::lock(&tracker).pacnew);
    let mut s = alpmops::lock(&status);
    // The final state carries the whole log Ajustes keeps.
    let snapshot = alpmops::lock(&tracker);
    let mut speed = (0, Instant::now());
    publish(&mut s, &snapshot, &mut speed, &flags);
    drop(snapshot);
    s.set("pacnew", pacnew);
    s.set("speed", json!(0));
    s.set("cancellable", json!(false));
    s.set("aur", json!(aur_changed));
    match result {
        Ok(Outcome { packages, warnings }) => {
            let names: Vec<&str> = packages
                .iter()
                .filter_map(|p| p["name"].as_str())
                .chain(aur_changed.iter().map(String::as_str))
                .collect();
            let reboot: Vec<_> = names.iter().filter(|n| needs_reboot(n)).collect();
            let relogin: Vec<_> = names.iter().filter(|n| needs_relogin(n)).collect();
            s.set("reboot", json!(reboot));
            s.set("relogin", json!(relogin));
            for warning in &warnings {
                log(&format!("warning: {warning}"));
            }
            s.set("warnings", json!(warnings));
            let download = s.value["download"].clone();
            s.set("bytes", download);
            let cancelled = stopped
                && ["aur", "flatpak"]
                    .iter()
                    .any(|k| s.value["steps"][k] == json!("cancelled"));
            if !step_errors.is_empty() {
                log(&format!("failed: {}", step_errors.join("; ")));
                s.set("state", json!("failed"));
                s.set("phase", json!(Phase::Failed.key()));
                s.set(
                    "error",
                    json!(format!(
                        "Repositorios actualizados; {}",
                        step_errors.join("; ")
                    )),
                );
                s.set("percent", json!(0));
            } else if cancelled {
                log("cancelled after the repositories");
                s.set("state", json!("cancelled"));
                s.set("phase", json!(Phase::Cancelled.key()));
                s.set(
                    "error",
                    json!("Cancelada: los repositorios quedaron actualizados; lo que faltaba de AUR o Flatpak no se instaló"),
                );
                s.set("percent", json!(0));
            } else {
                s.set("state", json!("done"));
                s.set("phase", json!(Phase::Done.key()));
                s.set("percent", json!(100));
                log(if packages.is_empty() && aur_changed.is_empty() {
                    "nothing to upgrade"
                } else {
                    "done"
                });
            }
            s.write();
            u8::from(!step_errors.is_empty())
        }
        Err(error) if error == CANCELLED => {
            log("cancelled before installing anything");
            s.set("state", json!("cancelled"));
            s.set("phase", json!(Phase::Cancelled.key()));
            s.set(
                "error",
                json!("Cancelada antes de instalar: el sistema no cambió (lo descargado queda en la caché)"),
            );
            s.write();
            0
        }
        Err(error) => {
            log(&format!("failed: {error}"));
            s.set("state", json!("failed"));
            s.set("phase", json!(Phase::Failed.key()));
            s.set("error", json!(error));
            s.write();
            1
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn publish_never_counts_more_than_the_download() {
        let mut status = Status {
            value: json!({"download": 100}),
        };
        let mut tracker = Tracker::default();
        tracker.feed(crate::progress::Signal::Retrieve);
        tracker.feed(crate::progress::Signal::Downloaded(
            "a.pkg.tar.zst".into(),
            500,
        ));
        let mut speed = (0, Instant::now());
        let flags = Flags::default();
        publish(&mut status, &tracker, &mut speed, &flags);
        assert_eq!(status.value["bytes"], 100);
        assert_eq!(status.value["phase"], "download");
        assert_eq!(status.value["percent"], 60);
        tracker.feed(crate::progress::Signal::Transaction);
        publish(&mut status, &tracker, &mut speed, &flags);
        assert_eq!(
            status.value["bytes"], 100,
            "after the download the whole of it is fetched"
        );
    }
}
