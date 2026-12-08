//! `run`: the upgrade itself, inside the transient unit `start` launched.
//! It drives libalpm (alpmops), follows it through a Tracker and publishes
//! the state Ajustes reads in STATUS_DIR/status.json.

use crate::{
    UNIT, alpmops, history, is_root, now_ms,
    progress::{Phase, Tracker, needs_reboot, percent},
    test_dir,
};
use alpm::TransFlag;
use serde_json::{Value, json};
use std::{
    fs,
    io::Write,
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

fn log(line: &str) {
    if let Ok(mut f) = fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(log_path())
    {
        let _ = writeln!(f, "{} {line}", now_ms() / 1000);
    }
}

/// Copies what the transaction has said into the published state.
fn publish(status: &mut Status, tracker: &Tracker, speed: &mut (u64, Instant)) {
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
    status.set("phase", json!(phase.key()));
    status.set("bytes", json!(bytes));
    status.set("step", json!([tracker.step.0, tracker.step.1]));
    status.set("current", json!(tracker.current));
    status.set("percent", json!(percent(phase, tracker.step, bytes, total)));
    status.set("pacnew", json!(tracker.pacnew));
}

/// What `upgrade` brings back: the packages it changed and what libalpm
/// reported as an error while committing without failing the transaction (a
/// hook or scriptlet that failed, such as mkinitcpio).
struct Outcome {
    packages: Vec<Value>,
    warnings: Vec<String>,
}

/// A stop asked for before the commit starts cancels cleanly: nothing
/// changed yet.
/// ponytail: trans_commit downloads and installs in one call, so a stop
/// during a long download waits for the whole transaction. Splitting it with
/// TransFlag::DOWNLOAD_ONLY would let it cancel there; revisit if stops
/// during downloads turn out to matter.
fn cancelled(stop: &AtomicBool) -> Result<(), String> {
    if stop.load(Ordering::Relaxed) {
        return Err("Actualización cancelada antes de instalar; el sistema no cambió".into());
    }
    Ok(())
}

/// The upgrade itself.
fn upgrade(
    status: &Mutex<Status>,
    tracker: &alpmops::Shared,
    stop: &AtomicBool,
) -> Result<Outcome, String> {
    let mut handle = alpmops::system()?;
    alpmops::watch(&handle, tracker, log);
    alpmops::sync(&mut handle)
        .map_err(|e| format!("No se pudieron sincronizar las bases de datos: {e}"))?;
    cancelled(stop)?;
    alpmops::lock(tracker).phase = Some(Phase::Resolve);
    let packages = alpmops::prepare(&mut handle, TransFlag::NONE)
        .map_err(|e| format!("No se pudo resolver la actualización: {e}"))?;
    {
        let mut s = status.lock().unwrap_or_else(|e| e.into_inner());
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
    if let Err(error) = cancelled(stop) {
        alpmops::release(&mut handle);
        return Err(error);
    }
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

/// Holds a logind block inhibitor (shutdown and sleep) while the upgrade
/// runs: `systemd-inhibit` keeps it until its `cat` sees stdin close, which
/// happens when this value is dropped or the process dies.
fn inhibit() -> Option<std::process::Child> {
    let mut child = std::process::Command::new("systemd-inhibit")
        .args([
            "--what=shutdown:sleep",
            "--who=Cortetsu",
            "--why=Actualizando el sistema",
            "--mode=block",
            "cat",
        ])
        .stdin(std::process::Stdio::piped())
        .stdout(std::process::Stdio::null())
        .spawn()
        .map_err(|e| log(&format!("no inhibitor: {e}")))
        .ok()?;
    // Without logind it exits at once: the upgrade goes on, unguarded.
    thread::sleep(Duration::from_millis(200));
    if let Ok(Some(code)) = child.try_wait() {
        log(&format!("no inhibitor: systemd-inhibit exited ({code})"));
        return None;
    }
    Some(child)
}

pub fn run() -> u8 {
    // Only the transient unit started by `start` runs this.
    let unit = is_root() && std::env::var_os("INVOCATION_ID").is_some();
    if !unit && test_dir().is_none() {
        eprintln!("run is only for the {UNIT} unit");
        return 3;
    }
    let _ = fs::create_dir_all(status_dir());
    let status = Arc::new(Mutex::new(Status {
        value: json!({"state": "running", "phase": Phase::Sync.key(), "percent": 0, "packages": [], "download": 0,
                      "bytes": 0, "speed": 0, "step": [0, 0], "current": "", "pacnew": [], "reboot": [],
                      "warnings": [], "error": "", "started_ms": now_ms()}),
    }));
    let tracker: alpmops::Shared = Arc::default();
    alpmops::lock(&tracker).phase = Some(Phase::Sync);
    // A stop (unit stopped, shutdown) only sets this flag instead of killing
    // the process mid-install; upgrade() obeys it only before the commit.
    let stop_asked = Arc::new(AtomicBool::new(false));
    for signal in [
        signal_hook::consts::SIGTERM,
        signal_hook::consts::SIGINT,
        signal_hook::consts::SIGHUP,
    ] {
        if signal_hook::flag::register(signal, Arc::clone(&stop_asked)).is_err() {
            eprintln!("could not guard against signal {signal}");
            return 1;
        }
    }
    let inhibitor = if unit { inhibit() } else { None };
    log("start");
    // The heartbeat: long hooks (dkms, mkinitcpio) send no callbacks for
    // minutes, and Ajustes takes a state older than STALE_MS for a dead unit.
    let stop = Arc::new(AtomicBool::new(false));
    let beat = {
        let (status, tracker, stop) =
            (Arc::clone(&status), Arc::clone(&tracker), Arc::clone(&stop));
        thread::spawn(move || {
            let mut speed = (0, Instant::now());
            while !stop.load(Ordering::Relaxed) {
                let snapshot = tracker.lock().unwrap_or_else(|e| e.into_inner());
                let mut s = status.lock().unwrap_or_else(|e| e.into_inner());
                publish(&mut s, &snapshot, &mut speed);
                drop(snapshot);
                s.write();
                drop(s);
                thread::sleep(Duration::from_millis(500));
            }
        })
    };
    let result = upgrade(&status, &tracker, &stop_asked);
    stop.store(true, Ordering::Relaxed);
    let _ = beat.join();
    if let Some(mut child) = inhibitor {
        drop(child.stdin.take());
        let _ = child.wait();
    }
    if stop_asked.load(Ordering::Relaxed) {
        log("a stop was asked for; the transaction was not cut");
    }

    let pacnew = json!(tracker.lock().unwrap_or_else(|e| e.into_inner()).pacnew);
    let mut s = status.lock().unwrap_or_else(|e| e.into_inner());
    s.set("pacnew", pacnew);
    s.set("speed", json!(0));
    match result {
        Ok(Outcome { packages, warnings }) => {
            let reboot: Vec<_> = packages
                .iter()
                .filter_map(|p| p["name"].as_str())
                .filter(|n| needs_reboot(n))
                .collect();
            s.set("reboot", json!(reboot));
            for warning in &warnings {
                log(&format!("warning: {warning}"));
            }
            s.set("warnings", json!(warnings));
            let download = s.value["download"].clone();
            s.set("bytes", download);
            s.set("state", json!("done"));
            s.set("phase", json!(Phase::Done.key()));
            s.set("percent", json!(100));
            s.write();
            log(if packages.is_empty() {
                "nothing to upgrade"
            } else {
                "done"
            });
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
        publish(&mut status, &tracker, &mut speed);
        assert_eq!(status.value["bytes"], 100);
        assert_eq!(status.value["phase"], "download");
        assert_eq!(status.value["percent"], 60);
        tracker.feed(crate::progress::Signal::Transaction);
        publish(&mut status, &tracker, &mut speed);
        assert_eq!(
            status.value["bytes"], 100,
            "after the download the whole of it is fetched"
        );
    }
}
