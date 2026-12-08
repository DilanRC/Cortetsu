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
            let _ = fs::rename(&tmp, dir.join("status.json"));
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

/// The upgrade itself. Ok carries the packages it changed.
fn upgrade(status: &Mutex<Status>, tracker: &alpmops::Shared) -> Result<Vec<Value>, String> {
    let mut handle = alpmops::system()?;
    alpmops::watch(&handle, tracker, log);
    alpmops::sync(&mut handle)
        .map_err(|e| format!("No se pudieron sincronizar las bases de datos: {e}"))?;
    tracker.lock().unwrap().phase = Some(Phase::Resolve);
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
        return Ok(packages);
    }
    // So the history names Ajustes as the origin of this transaction; just
    // before it, so nothing else can take the name.
    let _ = handle.log_action(
        history::CORTETSU_PREFIX,
        format!("{}\n", history::CORTETSU_RUNNING),
    );
    alpmops::commit(&mut handle).map_err(|e| {
        let detail = tracker.lock().unwrap().errors.last().cloned();
        match detail {
            Some(d) => format!("La actualización no se completó: {e} ({d})"),
            None => format!("La actualización no se completó: {e}"),
        }
    })?;
    drop(handle);
    // Done only when nothing is left to upgrade against the synced databases.
    tracker.lock().unwrap().phase = Some(Phase::Check);
    let left = alpmops::pending(&alpmops::system()?);
    if !left.is_empty() {
        return Err(format!(
            "Tras actualizar aún quedan paquetes pendientes: {}",
            left.join(", ")
        ));
    }
    Ok(packages)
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
                      "error": "", "started_ms": now_ms()}),
    }));
    let tracker: alpmops::Shared = Arc::default();
    tracker.lock().unwrap().phase = Some(Phase::Sync);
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
    let result = upgrade(&status, &tracker);
    stop.store(true, Ordering::Relaxed);
    let _ = beat.join();

    let pacnew = json!(tracker.lock().unwrap_or_else(|e| e.into_inner()).pacnew);
    let mut s = status.lock().unwrap_or_else(|e| e.into_inner());
    s.set("pacnew", pacnew);
    s.set("speed", json!(0));
    match result {
        Ok(packages) => {
            let reboot: Vec<_> = packages
                .iter()
                .filter_map(|p| p["name"].as_str())
                .filter(|n| needs_reboot(n))
                .collect();
            s.set("reboot", json!(reboot));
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
