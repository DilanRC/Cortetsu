//! `run`: the upgrade itself, inside the transient unit `start` launched.
//! It drives libalpm (alpmops), follows it through a Tracker and publishes
//! the state Ajustes reads in STATUS_DIR/status.json. In the «all» mode
//! (`start-all`) the AUR and Flatpak follow the repositories (steps.rs).

use crate::{
    UNIT, alpmops, history, is_root,
    logsink::{self, log},
    now_ms,
    progress::{Phase, Tracker, needs_reboot, needs_relogin, percent},
    steps::{self, StepError},
    test_dir,
};
use alpm::TransFlag;
use serde_json::{Value, json};
use std::{
    collections::BTreeMap,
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
/// What `run` was started for.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Mode {
    /// `start`: the official repositories.
    Repo,
    /// `start-all`: the repositories, then the AUR as this user, then Flatpak.
    /// `start-all no-aur` leaves the AUR out: its integration (INT-DEV-05) is
    /// off in the user's settings, so nothing may ask aur.archlinux.org.
    All { uid: u32, aur: bool },
}

/// What `start` and `install` were asked to run.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Scope {
    Repo,
    All { aur: bool },
}

fn status_dir() -> PathBuf {
    test_dir().unwrap_or_else(|| STATUS_DIR.into())
}

pub fn status_file() -> PathBuf {
    status_dir().join("status.json")
}

/// The state Ajustes reads, replaced atomically.
struct Status {
    value: Value,
    /// Who may read it: every local user, or (with the AUR step, whose build
    /// output is in "log") only this group.
    group: Option<u32>,
}

impl Status {
    fn write(&mut self) {
        self.value["updated_ms"] = json!(now_ms());
        let dir = status_dir();
        let tmp = dir.join(".status.json.tmp");
        let _ = fs::remove_file(&tmp);
        let written = fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .mode(if self.group.is_some() { 0o640 } else { 0o644 })
            .open(&tmp)
            .and_then(|mut f| {
                if self.group.is_some() {
                    std::os::unix::fs::fchown(&f, None, self.group)?;
                }
                f.write_all(self.value.to_string().as_bytes())
            });
        if written.is_ok() {
            let _ = fs::rename(&tmp, status_file());
        }
    }
    fn set(&mut self, key: &str, value: Value) {
        self.value[key] = value;
    }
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
        logsink::current()
    } else {
        tracker.current.clone()
    };
    if !step_phase && !current.is_empty() && status.value["current"] != json!(current) {
        logsink::remember(&current);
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
    status.set("log", json!(logsink::lines()));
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

/// A stop asked for before the install starts cancels cleanly: nothing
/// changed yet. The download is a transaction of its own (DOWNLOAD_ONLY), so
/// a stop during it takes effect when it ends, before anything is installed.
/// ponytail: libalpm offers no safe way to cut a download midway from
/// another thread (trans_interrupt needs the handle the commit holds);
/// revisit if waiting for a long download turns out to matter.
fn check_stop(stop: &AtomicBool) -> Result<(), StepError> {
    if stop.load(Ordering::Relaxed) {
        return Err(StepError::Cancelled);
    }
    Ok(())
}

/// A transaction prepared with `flags`, or why it could not be.
fn resolve(handle: &mut alpm::Alpm, flags: TransFlag) -> Result<Vec<Value>, String> {
    alpmops::prepare(handle, flags)
        .map_err(|e| format!("No se pudo resolver la actualización: {e}"))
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
) -> Result<Outcome, StepError> {
    let mut handle = alpmops::system()?;
    alpmops::watch(&handle, tracker, log);
    alpmops::sync(&mut handle).map_err(|e| {
        format!("No se pudieron sincronizar las bases de datos: {e}. ¿Hay conexión a internet?")
    })?;
    check_stop(stop)?;
    alpmops::lock(tracker).phase = Some(Phase::Resolve);
    let packages = resolve(&mut handle, TransFlag::NONE)?;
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
    check_stop(stop)?;
    resolve(&mut handle, TransFlag::DOWNLOAD_ONLY)?;
    alpmops::commit(&mut handle).map_err(|e| download_error(&e, tracker))?;
    // The test system stops here as a cancel during the download would.
    if test_dir().is_some()
        && std::env::var_os("CORTETSU_UPDATE_TEST_STOP_AFTER_DOWNLOAD").is_some()
    {
        stop.store(true, Ordering::Relaxed);
    }
    check_stop(stop)?;
    resolve(&mut handle, TransFlag::NONE)?;
    if let Err(error) = check_stop(stop) {
        alpmops::release(&mut handle);
        return Err(error);
    }
    // From here a stop is not obeyed: like pacman, the transaction finishes
    // (run() registered the signals as a flag only). Say so before it starts.
    alpmops::lock(tracker).phase = Some(Phase::Verify);
    // So the history names Ajustes as the origin of this transaction; just
    // before it, so nothing else can take the name.
    let _ = handle.log_action(
        history::CORTETSU_PREFIX,
        format!("{}\n", history::CORTETSU_RUNNING),
    );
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
        )
        .into());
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
fn step_result<T>(result: &Result<T, StepError>) -> &'static str {
    match result {
        Ok(_) => "done",
        Err(StepError::Cancelled) => "cancelled",
        Err(StepError::Failed(_)) => "failed",
    }
}

/// The steps after the repositories, in the «all» mode. Returns the AUR
/// packages that changed and the errors, each prefixed with its step.
fn after_repo(
    uid: u32,
    aur: bool,
    status: &Mutex<Status>,
    tracker: &alpmops::Shared,
    run: &Flags,
) -> (Vec<String>, Vec<String>) {
    let mut errors = Vec::new();
    // A step whose tool is missing is skipped; one a stop came before is
    // cancelled; otherwise it runs and says how it ended.
    let mut step = |key: &str,
                    label: &str,
                    phase: Phase,
                    present: bool,
                    body: &mut dyn FnMut() -> Result<(), StepError>| {
        let set = |value: &str| alpmops::lock(status).value["steps"][key] = json!(value);
        if !present {
            set("skipped");
            return;
        }
        if run.stop.load(Ordering::Relaxed) {
            set("cancelled");
            return;
        }
        logsink::clear_current();
        alpmops::lock(tracker).phase = Some(phase);
        set("running");
        let result = body();
        set(step_result(&result));
        if let Err(StepError::Failed(e)) = result {
            errors.push(format!("{label}: {e}"));
        }
    };
    let mut changed = Vec::new();
    if aur {
        step("aur", "AUR", Phase::Aur, steps::has_yay(), &mut || {
            log("AUR: yay -Sua");
            let before = foreign();
            let result = steps::account(uid)
                .map_err(StepError::from)
                .and_then(|account| steps::yay(&account, &run.stop, &run.busy));
            let after = foreign();
            changed = after
                .iter()
                .filter(|(name, version)| before.get(*name) != Some(*version))
                .map(|(name, _)| name.clone())
                .collect();
            result
        });
    }
    step(
        "flatpak",
        "Flatpak",
        Phase::Flatpak,
        steps::has_flatpak(),
        &mut || {
            log("Flatpak: flatpak update --system");
            steps::flatpak(&run.stop)
        },
    );
    (changed, errors)
}

/// `run` (repositories), `run all UID` or `run all-no-aur UID`.
pub fn parse_mode(words: &[&str]) -> Option<Mode> {
    match words {
        [] => Some(Mode::Repo),
        [word @ ("all" | "all-no-aur"), uid]
            if !uid.is_empty() && uid.len() <= 10 && uid.bytes().all(|b| b.is_ascii_digit()) =>
        {
            uid.parse().ok().filter(|u| *u != 0).map(|uid| Mode::All {
                uid,
                aur: *word == "all",
            })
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
    logsink::restrict();
    let all = matches!(mode, Mode::All { .. });
    let aur = matches!(mode, Mode::All { aur: true, .. });
    let pending = |on: bool| json!(if on { "pending" } else { "skipped" });
    // "off": left out by the user's settings, so Ajustes does not mention it.
    let aur_step = if all && !aur {
        json!("off")
    } else {
        pending(aur)
    };
    let status = Arc::new(Mutex::new(Status {
        value: json!({"state": "running", "mode": if all { "all" } else { "repo" }, "phase": Phase::Sync.key(),
                      "percent": 0, "packages": [], "download": 0, "bytes": 0, "speed": 0, "step": [0, 0],
                      "current": "", "pacnew": [], "reboot": [], "relogin": [], "aur": [], "warnings": [],
                      "error": "", "log": [], "cancellable": true, "cancelling": false,
                      "steps": {"repo": "running", "aur": aur_step, "flatpak": pending(all)},
                      "started_ms": now_ms()}),
        group: match mode {
            Mode::All { uid, .. } => steps::account(uid).ok().map(|a| a.gid),
            Mode::Repo => None,
        },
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
    alpmops::lock(&status).value["steps"]["repo"] = json!(step_result(&result));
    let (aur_changed, step_errors) = match (mode, &result) {
        (Mode::All { uid, aur }, Ok(_)) => after_repo(uid, aur, &status, &tracker, &flags),
        (Mode::All { .. }, Err(_)) => {
            // Never started: not pending in a finished run.
            let mut s = alpmops::lock(&status);
            if aur {
                s.value["steps"]["aur"] = json!("skipped");
            }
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
            let steps_cancelled = stopped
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
            } else if steps_cancelled {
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
        Err(StepError::Cancelled) => {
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
        Err(StepError::Failed(error)) => {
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
            group: None,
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
