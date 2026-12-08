//! cortetsu-system-update: the repository part of Ajustes > Actualizaciones.
//!
//!   plan    (user)  pending official-repository updates with installed and
//!                   new version and download size, read from a private copy
//!                   of the pacman databases (checkupdates); no root.
//!   start   (root, through pkexec)  launches `run` as a transient system
//!                   unit, so closing Ajustes or restarting the shell never
//!                   interrupts pacman; refuses if one already runs or the
//!                   pacman database is locked.
//!   run     (root, only inside that unit)  pacman -Sy, then the plan, then
//!                   pacman -Su, publishing its state in STATUS_PATH.
//!
//! Only a full upgrade exists: there is no argument naming a package, so a
//! partial upgrade cannot be asked for. AUR and Flatpak stay with the user.
//! The percentage is 100 only after the hooks and a check that nothing is
//! left to upgrade.

mod progress;

use progress::{Phase, Transcript, needs_reboot, percent, plan_line};
use serde_json::{Value, json};
use std::{
    collections::BTreeMap,
    fs,
    io::{BufRead, BufReader, Write},
    path::{Path, PathBuf},
    process::{Command, ExitCode, Stdio},
    sync::{Arc, Mutex},
    thread,
    time::{Duration, Instant, SystemTime, UNIX_EPOCH},
};

const UNIT: &str = "cortetsu-system-upgrade";
const STATUS_DIR: &str = "/run/cortetsu-update";
const STATUS_PATH: &str = "/run/cortetsu-update/status.json";
const LOG_PATH: &str = "/var/log/cortetsu-update.log";
const LOCK_PATH: &str = "/var/lib/pacman/db.lck";

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let code = match args
        .iter()
        .map(String::as_str)
        .collect::<Vec<_>>()
        .as_slice()
    {
        ["plan"] => plan(),
        ["start"] => start(),
        ["run"] => run(),
        _ => {
            eprintln!("usage: cortetsu-system-update plan|start|run");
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

fn is_root() -> bool {
    fs::read_to_string("/proc/self/status")
        .ok()
        .and_then(|s| s.lines().find(|l| l.starts_with("Uid:")).map(str::to_owned))
        .is_some_and(|l| l.split_whitespace().nth(2) == Some("0"))
}

fn pacman() -> Command {
    let mut c = Command::new("pacman");
    c.env("LC_ALL", "C");
    c
}

/// Installed version of every package: `pacman -Q`.
fn installed() -> BTreeMap<String, String> {
    let out = pacman()
        .arg("-Q")
        .output()
        .map(|o| o.stdout)
        .unwrap_or_default();
    String::from_utf8_lossy(&out)
        .lines()
        .filter_map(|l| {
            l.split_once(' ')
                .map(|(n, v)| (n.to_string(), v.to_string()))
        })
        .collect()
}

/// The transaction pacman would run, from `pacman -Sup --print-format`.
fn print_plan(extra: &[&str]) -> Result<Vec<Value>, String> {
    let out = pacman()
        .args(["-Sup", "--print-format", "%n %v %s"])
        .args(extra)
        .stderr(Stdio::piped())
        .output()
        .map_err(|e| format!("pacman: {e}"))?;
    if !out.status.success() {
        return Err(String::from_utf8_lossy(&out.stderr).trim().to_string());
    }
    let versions = installed();
    Ok(String::from_utf8_lossy(&out.stdout)
        .lines()
        .filter_map(plan_line)
        .map(|(name, to, size)| {
            json!({"name": name, "from": versions.get(&name).cloned().unwrap_or_default(), "to": to, "size": size})
        })
        .collect())
}

fn plan() -> u8 {
    let runtime = std::env::var("XDG_RUNTIME_DIR").unwrap_or_else(|_| "/tmp".into());
    let db = PathBuf::from(runtime).join("cortetsu-checkup-db");
    let sync = Command::new("checkupdates")
        .arg("--nocolor")
        .env("CHECKUPDATES_DB", &db)
        .stdout(Stdio::null())
        .stderr(Stdio::piped())
        .output();
    let result = match sync {
        Err(e) => Err(format!("checkupdates: {e}")),
        // 0: updates, 2: none; anything else is a failure (no network, lock…).
        Ok(o) if !matches!(o.status.code(), Some(0 | 2)) => Err(format!(
            "checkupdates terminó con el código {}",
            o.status.code().unwrap_or(-1)
        )),
        Ok(_) => {
            let db = db.to_string_lossy().into_owned();
            print_plan(&["--dbpath", &db, "--logfile", "/dev/null"])
        }
    };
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
    if Path::new(LOCK_PATH).exists() {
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
        let tmp = Path::new(STATUS_DIR).join(".status.json.tmp");
        if fs::write(&tmp, self.value.to_string()).is_ok() {
            let _ = fs::rename(&tmp, STATUS_PATH);
        }
    }
    fn set(&mut self, key: &str, value: Value) {
        self.value[key] = value;
    }
    /// Runs a blocking step while refreshing the state every second, so a
    /// slow mirror is not mistaken for a dead unit (Ajustes: STALE_MS).
    fn beating<T: Send>(&mut self, step: impl FnOnce() -> T + Send) -> T {
        thread::scope(|scope| {
            let worker = scope.spawn(step);
            while !worker.is_finished() {
                self.write();
                thread::sleep(Duration::from_secs(1));
            }
            worker.join().expect("blocking step panicked")
        })
    }
}

/// `pacman -Qu` lines still pending; IgnorePkg entries are not pending.
fn pending(qu: &str) -> Vec<&str> {
    qu.lines()
        .map(str::trim)
        .filter(|l| !l.is_empty() && !l.ends_with("[ignored]"))
        .collect()
}

fn log(line: &str) {
    if let Ok(mut f) = fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(LOG_PATH)
    {
        let _ = writeln!(f, "{} {line}", now_ms() / 1000);
    }
}

/// Bytes of packages fetched into the cache since `since`, finished or still
/// `.part` (pacman 7 downloads into download-* subdirectories).
fn cache_bytes(dir: &Path, since: SystemTime) -> u64 {
    let Ok(entries) = fs::read_dir(dir) else {
        return 0;
    };
    entries
        .flatten()
        .map(|e| {
            let Ok(meta) = e.metadata() else { return 0 };
            if meta.is_dir() {
                return if e.file_name().to_string_lossy().starts_with("download-") {
                    cache_bytes(&e.path(), since)
                } else {
                    0
                };
            }
            let name = e.file_name().to_string_lossy().into_owned();
            let fresh = meta.modified().is_ok_and(|m| m >= since);
            if fresh
                && (name.ends_with(".part") || name.contains(".pkg.tar"))
                && !name.ends_with(".sig")
            {
                meta.len()
            } else {
                0
            }
        })
        .sum()
}

fn cache_dir() -> PathBuf {
    Command::new("pacman-conf")
        .arg("CacheDir")
        .output()
        .ok()
        .and_then(|o| String::from_utf8(o.stdout).ok())
        .and_then(|s| s.lines().next().map(PathBuf::from))
        .unwrap_or_else(|| "/var/cache/pacman/pkg".into())
}

fn run() -> u8 {
    // Only the transient unit started by `start` runs this.
    if !is_root() || std::env::var_os("INVOCATION_ID").is_none() {
        eprintln!("run is only for the {UNIT} unit");
        return 3;
    }
    let _ = fs::create_dir_all(STATUS_DIR);
    let mut status = Status {
        value: json!({"state": "running", "phase": Phase::Sync.key(), "percent": 0, "packages": [], "download": 0,
                      "bytes": 0, "speed": 0, "step": [0, 0], "current": "", "pacnew": [], "reboot": [],
                      "error": "", "started_ms": now_ms()}),
    };
    status.write();
    log("start");
    let fail = |status: &mut Status, error: String| {
        log(&format!("failed: {error}"));
        status.set("state", json!("failed"));
        status.set("phase", json!(Phase::Failed.key()));
        status.set("error", json!(error));
        status.write();
        1
    };

    let sync = status.beating(|| {
        pacman()
            .args(["-Sy", "--noconfirm", "--noprogressbar"])
            .output()
    });
    if !sync.as_ref().is_ok_and(|o| o.status.success()) {
        let detail = sync
            .map(|o| String::from_utf8_lossy(&o.stderr).trim().to_string())
            .unwrap_or_default();
        return fail(
            &mut status,
            format!("No se pudieron sincronizar las bases de datos: {detail}"),
        );
    }
    status.set("phase", json!(Phase::Resolve.key()));
    status.set("percent", json!(percent(Phase::Resolve, (0, 0), 0, 0)));
    status.write();
    let packages = match status.beating(|| print_plan(&[])) {
        Ok(p) => p,
        Err(e) => {
            return fail(
                &mut status,
                format!("No se pudo resolver la actualización: {e}"),
            );
        }
    };
    let total: u64 = packages.iter().filter_map(|p| p["size"].as_u64()).sum();
    status.set("packages", json!(packages));
    status.set("download", json!(total));
    if packages.is_empty() {
        status.set("state", json!("done"));
        status.set("phase", json!(Phase::Done.key()));
        status.set("percent", json!(100));
        status.write();
        log("nothing to upgrade");
        return 0;
    }
    status.write();

    let since = SystemTime::now() - Duration::from_secs(2);
    let transcript = Arc::new(Mutex::new(Transcript::default()));
    let mut child = match pacman()
        .args(["-Su", "--noconfirm", "--noprogressbar", "--color", "never"])
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
    {
        Ok(c) => c,
        Err(e) => return fail(&mut status, format!("pacman: {e}")),
    };
    let readers: Vec<_> = [
        child
            .stdout
            .take()
            .map(|s| Box::new(s) as Box<dyn std::io::Read + Send>),
        child
            .stderr
            .take()
            .map(|s| Box::new(s) as Box<dyn std::io::Read + Send>),
    ]
    .into_iter()
    .flatten()
    .map(|stream| {
        let transcript = Arc::clone(&transcript);
        thread::spawn(move || {
            for line in BufReader::new(stream).lines().map_while(Result::ok) {
                log(&line);
                transcript.lock().unwrap().feed(&line);
            }
        })
    })
    .collect();

    let cache = cache_dir();
    let (mut last_bytes, mut last_at) = (0u64, Instant::now());
    let exit = loop {
        let bytes = cache_bytes(&cache, since).min(total);
        let elapsed = last_at.elapsed().as_secs_f64();
        if elapsed >= 1.0 {
            status.set(
                "speed",
                json!(((bytes.saturating_sub(last_bytes)) as f64 / elapsed) as u64),
            );
            (last_bytes, last_at) = (bytes, Instant::now());
        }
        {
            let t = transcript.lock().unwrap();
            let phase = t.phase.unwrap_or(Phase::Resolve);
            let bytes = if matches!(phase, Phase::Resolve | Phase::Download) {
                bytes
            } else {
                total
            };
            status.set("phase", json!(phase.key()));
            status.set("bytes", json!(bytes));
            status.set("step", json!([t.step.0, t.step.1]));
            status.set("current", json!(t.current));
            status.set("percent", json!(percent(phase, t.step, bytes, total)));
            status.set("pacnew", json!(t.pacnew));
        }
        status.write();
        match child.try_wait() {
            Ok(Some(s)) => break s,
            Ok(None) => thread::sleep(Duration::from_millis(500)),
            Err(e) => return fail(&mut status, format!("pacman: {e}")),
        }
    };
    for reader in readers {
        let _ = reader.join();
    }
    let t = transcript.lock().unwrap();
    status.set("pacnew", json!(t.pacnew));
    if !exit.success() {
        let detail = t
            .errors
            .last()
            .cloned()
            .unwrap_or_else(|| format!("código {}", exit.code().unwrap_or(-1)));
        drop(t);
        return fail(
            &mut status,
            format!("pacman no completó la actualización: {detail}"),
        );
    }
    drop(t);

    // Done only when nothing is left to upgrade against the synced databases.
    status.set("phase", json!(Phase::Check.key()));
    status.set("percent", json!(percent(Phase::Check, (0, 0), 0, 0)));
    status.write();
    let left = pacman()
        .arg("-Qu")
        .output()
        .map(|o| o.stdout)
        .unwrap_or_default();
    if !pending(&String::from_utf8_lossy(&left)).is_empty() {
        return fail(
            &mut status,
            "Tras actualizar aún quedan paquetes pendientes".into(),
        );
    }
    let reboot: Vec<_> = packages
        .iter()
        .filter_map(|p| p["name"].as_str())
        .filter(|n| needs_reboot(n))
        .collect();
    status.set("reboot", json!(reboot));
    status.set("state", json!("done"));
    status.set("phase", json!(Phase::Done.key()));
    status.set("percent", json!(100));
    status.set("speed", json!(0));
    status.write();
    log("done");
    0
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ignored_packages_are_not_pending() {
        assert!(pending("").is_empty());
        assert!(pending("linux 6.1-1 -> 6.2-1 [ignored]\n").is_empty());
        assert_eq!(
            pending("bash 5.3-1 -> 5.3-2\nlinux 6.1-1 -> 6.2-1 [ignored]\n"),
            ["bash 5.3-1 -> 5.3-2"]
        );
    }

    #[test]
    fn beating_returns_the_step_result() {
        let mut status = Status { value: json!({}) };
        assert_eq!(status.beating(|| 7), 7);
    }
}
