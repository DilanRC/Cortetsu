//! cortetsu-system-update: the repository part of Ajustes > Actualizaciones.
//!
//!   plan    (user)  pending official-repository updates with installed and
//!                   new version and download size: libalpm on a private copy
//!                   of the sync databases (like checkupdates); no root.
//!   history (user)  the transactions in pacman's log, newest first: when,
//!                   which command, the result and every package changed.
//!   advisories (user)  Arch Security Tracker issue groups that affect
//!                   installed packages, with the OSV summaries already cached.
//!   cves    (user)  OSV summaries for the CVEs of one advisory the user
//!                   opened (advisories.rs says why only then).
//!   start   (root, through pkexec)  launches `run` as a transient system
//!                   unit, so closing Ajustes or restarting the shell never
//!                   interrupts pacman; refuses if one already runs or the
//!                   pacman database is locked.
//!   run     (root, only inside that unit)  through libalpm: sync the
//!                   databases, prepare the full upgrade, commit it with its
//!                   hooks, publishing its state in STATUS_DIR/status.json.
//!
//! Only a full upgrade exists: there is no argument naming a package, so a
//! partial upgrade cannot be asked for. AUR and Flatpak stay with the user.
//! The percentage is 100 only after the hooks and a check that nothing is
//! left to upgrade.

mod advisories;
mod alpmops;
mod history;
mod progress;

use alpm::TransFlag;
use progress::{Phase, Tracker, needs_reboot, percent};
use serde_json::{Value, json};
use std::{
    fs,
    io::Write,
    path::PathBuf,
    process::{Command, ExitCode},
    sync::{
        Arc, Mutex,
        atomic::{AtomicBool, Ordering},
    },
    thread,
    time::{Duration, Instant, SystemTime, UNIX_EPOCH},
};

const UNIT: &str = "cortetsu-system-upgrade";
const STATUS_DIR: &str = "/run/cortetsu-update";
const LOG_PATH: &str = "/var/log/cortetsu-update.log";

/// A test system (scripts/features/test-system-update-alpm.sh): a directory
/// with its own pacman.conf, state and log. Honoured only without root, so
/// it can never point the privileged run at another configuration.
pub fn test_dir() -> Option<PathBuf> {
    std::env::var_os("CORTETSU_UPDATE_TEST_DIR")
        .filter(|_| !is_root())
        .map(PathBuf::from)
}

fn status_dir() -> PathBuf {
    test_dir().unwrap_or_else(|| STATUS_DIR.into())
}

fn log_path() -> PathBuf {
    test_dir().map_or_else(|| LOG_PATH.into(), |d| d.join("cortetsu-update.log"))
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let words: Vec<&str> = args.iter().map(String::as_str).collect();
    // Through pkexec only start and run exist: polkit allows the binary with
    // any argument, and the reading commands have no business as root.
    if is_root() && !matches!(words.as_slice(), ["start"] | ["run"]) {
        eprintln!("as root only start and run are accepted");
        return ExitCode::from(3);
    }
    let code = match words.as_slice() {
        ["plan"] => plan(),
        ["start"] => start(),
        ["run"] => run(),
        ["history"] => history(),
        ["advisories"] => advisories(false),
        ["advisories", "--refresh"] => advisories(true),
        ["cves", ids @ ..] if !ids.is_empty() => {
            let ids: Vec<String> = ids.iter().map(|s| s.to_string()).collect();
            println!("{}", advisories::cves(&ids));
            0
        }
        _ => {
            eprintln!("usage: cortetsu-system-update plan|history|advisories [--refresh]|cves CVE…|start|run");
            2
        }
    };
    ExitCode::from(code)
}

fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

pub fn is_root() -> bool {
    fs::read_to_string("/proc/self/status")
        .ok()
        .and_then(|s| s.lines().find(|l| l.starts_with("Uid:")).map(str::to_owned))
        .is_some_and(|l| l.split_whitespace().nth(2) == Some("0"))
}

fn plan() -> u8 {
    let result = (|| {
        let dir = checkup_dir()?;
        fs::create_dir_all(&dir).map_err(|e| format!("{}: {e}", dir.display()))?;
        // One plan at a time; a plan killed while syncing leaves libalpm's
        // db.lck behind (checkupdates removes it in a trap), so the one
        // holding this lock removes it.
        let guard = fs::File::create(dir.join(".plan.lock")).map_err(|e| e.to_string())?;
        match guard.try_lock() {
            Ok(()) => {}
            Err(fs::TryLockError::WouldBlock) => return Err("Ya hay una comprobación en curso".to_string()),
            Err(fs::TryLockError::Error(e)) => return Err(format!("{}: {e}", dir.display())),
        }
        let _ = fs::remove_file(dir.join("db.lck"));
        let mut handle = alpmops::private(&dir)?;
        alpmops::watch(&handle, &Arc::default(), |_| {});
        alpmops::sync(&mut handle)?;
        let packages = alpmops::prepare(&mut handle, TransFlag::NO_LOCK)?;
        alpmops::release(&mut handle);
        Ok::<_, String>(packages)
    })();
    let value = match result {
        Ok(packages) => {
            let total: u64 = packages.iter().filter_map(|p| p["size"].as_u64()).sum();
            json!({"packages": packages, "download": total, "error": ""})
        }
        Err(error) => json!({"packages": [], "download": 0, "error": error}),
    };
    println!("{value}");
    0
}

fn history() -> u8 {
    let value = alpmops::log_file()
        .and_then(|path| fs::read(&path).map_err(|e| format!("{}: {e}", path.display())))
        .map(|bytes| history::to_json(history::parse(&String::from_utf8_lossy(&bytes)), 50))
        .unwrap_or_else(|error| json!({"transactions": [], "error": error}));
    println!("{value}");
    0
}

/// The private databases live in the user's runtime directory, never in a
/// shared one like /tmp.
fn checkup_dir() -> Result<PathBuf, String> {
    std::env::var_os("XDG_RUNTIME_DIR")
        .map(|d| PathBuf::from(d).join("cortetsu-checkup-db"))
        .ok_or_else(|| "XDG_RUNTIME_DIR no está definido".to_string())
}

fn advisories(refresh: bool) -> u8 {
    // Whichever databases were synced last tell whether the fix is already
    // in the repositories: the private ones of `plan`, or the system's.
    let handle = alpmops::freshest(checkup_dir().ok().as_deref());
    let value = match handle {
        Ok(handle) => {
            let (installed, repo) = alpmops::versions(&handle);
            advisories::report(refresh, &installed, &repo)
        }
        Err(error) => json!({"advisories": [], "checked_ms": 0, "stale": false, "error": error}),
    };
    println!("{value}");
    0
}

fn unit_active() -> bool {
    Command::new("systemctl")
        .args(["is-active", "--quiet", UNIT])
        .status()
        .is_ok_and(|s| s.success())
}

fn start() -> u8 {
    let answer = |state: &str, code: u8| {
        println!("{}", json!({"state": state}));
        code
    };
    if !is_root() {
        return answer("not-root", 3);
    }
    if unit_active() {
        return answer("running", 0);
    }
    if alpmops::lock_path().is_ok_and(|p| p.exists()) {
        return answer("locked", 4);
    }
    let Ok(me) = std::env::current_exe() else {
        return answer("failed", 1);
    };
    let started = Command::new("systemd-run")
        .args([
            "--unit",
            UNIT,
            "--collect",
            "--quiet",
            "--property=Type=exec",
        ])
        .arg("--description=Cortetsu system upgrade")
        .arg(me)
        .arg("run")
        .status();
    match started {
        Ok(s) if s.success() => answer("started", 0),
        _ => answer("failed", 1),
    }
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
    alpmops::sync(&mut handle).map_err(|e| format!("No se pudieron sincronizar las bases de datos: {e}"))?;
    tracker.lock().unwrap().phase = Some(Phase::Resolve);
    let packages = alpmops::prepare(&mut handle, TransFlag::NONE)
        .map_err(|e| format!("No se pudo resolver la actualización: {e}"))?;
    {
        let mut s = status.lock().unwrap();
        s.set("download", json!(packages.iter().filter_map(|p| p["size"].as_u64()).sum::<u64>()));
        s.set("packages", json!(packages));
    }
    if packages.is_empty() {
        alpmops::release(&mut handle);
        return Ok(packages);
    }
    // So the history names Ajustes as the origin of this transaction; just
    // before it, so nothing else can take the name.
    let _ = handle.log_action(history::CORTETSU_PREFIX, format!("{}\n", history::CORTETSU_RUNNING));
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
        return Err(format!("Tras actualizar aún quedan paquetes pendientes: {}", left.join(", ")));
    }
    Ok(packages)
}

fn run() -> u8 {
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
        let (status, tracker, stop) = (Arc::clone(&status), Arc::clone(&tracker), Arc::clone(&stop));
        thread::spawn(move || {
            let mut speed = (0, Instant::now());
            while !stop.load(Ordering::Relaxed) {
                let snapshot = tracker.lock().unwrap();
                let mut s = status.lock().unwrap();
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
            log(if packages.is_empty() { "nothing to upgrade" } else { "done" });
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
        let mut status = Status { value: json!({"download": 100}) };
        let mut tracker = Tracker::default();
        tracker.feed(progress::Signal::Retrieve);
        tracker.feed(progress::Signal::Downloaded("a.pkg.tar.zst".into(), 500));
        let mut speed = (0, Instant::now());
        publish(&mut status, &tracker, &mut speed);
        assert_eq!(status.value["bytes"], 100);
        assert_eq!(status.value["phase"], "download");
        assert_eq!(status.value["percent"], 60);
        tracker.feed(progress::Signal::Transaction);
        publish(&mut status, &tracker, &mut speed);
        assert_eq!(status.value["bytes"], 100, "after the download the whole of it is fetched");
    }
}
