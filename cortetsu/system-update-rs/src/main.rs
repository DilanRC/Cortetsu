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
mod run;

use alpm::TransFlag;
use serde_json::json;
use std::{
    fs,
    path::PathBuf,
    process::{Command, ExitCode},
    sync::Arc,
    time::{SystemTime, UNIX_EPOCH},
};

pub const UNIT: &str = "cortetsu-system-upgrade";

/// A test system (scripts/features/test-system-update-alpm.sh): a directory
/// with its own pacman.conf, state and log. Honoured only without root, so
/// it can never point the privileged run at another configuration.
pub fn test_dir() -> Option<PathBuf> {
    std::env::var_os("CORTETSU_UPDATE_TEST_DIR")
        .filter(|_| !is_root())
        .map(PathBuf::from)
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let words: Vec<&str> = args.iter().map(String::as_str).collect();
    // Through pkexec only start and run exist: polkit allows the binary with
    // any argument, and the reading commands have no business as root.
    if is_root() && !allowed_as_root(&words) {
        eprintln!("as root only start and run are accepted");
        return ExitCode::from(3);
    }
    let code = match words.as_slice() {
        ["plan"] => plan(),
        ["start"] => start(),
        ["run"] => run::run(),
        ["history"] => history(),
        ["advisories"] => advisories(false),
        ["advisories", "--refresh"] => advisories(true),
        ["cves", ids @ ..] if !ids.is_empty() => {
            let ids: Vec<String> = ids.iter().map(|s| s.to_string()).collect();
            println!("{}", advisories::cves(&ids));
            0
        }
        _ => {
            eprintln!(
                "usage: cortetsu-system-update plan|history|advisories [--refresh]|cves CVE…|start|run"
            );
            2
        }
    };
    ExitCode::from(code)
}

/// Through pkexec only `start` and `run`, with no other argument: polkit
/// allows the binary as such, and the reading commands have no business as
/// root.
fn allowed_as_root(words: &[&str]) -> bool {
    matches!(words, ["start"] | ["run"])
}

pub fn now_ms() -> u64 {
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
            Err(fs::TryLockError::WouldBlock) => {
                return Err("Ya hay una comprobación en curso".to_string());
            }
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
    const LIMIT: u64 = 4 << 20;
    let value = alpmops::log_file()
        .and_then(|path| {
            history::read_tail(&path, LIMIT).map_err(|e| format!("{}: {e}", path.display()))
        })
        .map(|text| history::to_json(history::parse(&text), 50))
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

/// Whether the unit exists in any live state: `is-active` says no while it
/// is deactivating, which lasts as long as a commit that ignores the stop.
fn unit_active() -> bool {
    Command::new("systemctl")
        .args(["show", "--property=ActiveState", "--value", UNIT])
        .output()
        .is_ok_and(|o| {
            matches!(
                String::from_utf8_lossy(&o.stdout).trim(),
                "active" | "activating" | "deactivating" | "reloading"
            )
        })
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
        // Nobody holding it means an earlier transaction died: say so, and
        // leave removing it to the user, who can check what happened.
        return if libalpm_running() {
            answer("locked", 4)
        } else {
            answer("stale-lock", 4)
        };
    }
    // An old status.json (/run lives until reboot) must not stand for this
    // run if the unit dies before writing its first state.
    let status = run::status_file();
    let _ = fs::remove_file(&status);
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
            // SIGTERM reaches only `run`, which ignores it once the commit
            // started; hooks are not signalled. Only after TimeoutStopSec
            // does systemd SIGKILL the whole cgroup.
            "--property=KillMode=mixed",
            // Long enough for any dkms build or mkinitcpio; a hook hung past
            // it must not block shutdown forever.
            "--property=TimeoutStopSec=1h",
        ])
        .arg("--description=Cortetsu system upgrade")
        .arg(me)
        .arg("run")
        .status();
    if !started.is_ok_and(|s| s.success()) {
        return answer("failed", 1);
    }
    // Type=exec reports success once execve ran; a helper that cannot load
    // (a new libalpm soname) dies right after. Wait for its first state.
    for _ in 0..30 {
        if status.exists() {
            return answer("started", 0);
        }
        if !unit_active() {
            return answer("failed", 1);
        }
        std::thread::sleep(std::time::Duration::from_millis(100));
    }
    if unit_active() {
        answer("started", 0)
    } else {
        answer("failed", 1)
    }
}

/// Whether a program that takes libalpm's lock is running.
fn libalpm_running() -> bool {
    // Our own run is the unit, which unit_active() already covers in every
    // live state (deactivating included).
    const USERS: [&str; 6] = [
        "pacman",
        "paru",
        "yay",
        "pamac-daemon",
        "pikaur",
        "packagekitd",
    ];
    fs::read_dir("/proc")
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|e| fs::read_to_string(e.path().join("comm")).ok())
        .any(|comm| USERS.contains(&comm.trim()))
}

#[cfg(test)]
mod tests {
    use super::allowed_as_root;

    #[test]
    fn root_accepts_only_start_and_run_alone() {
        assert!(allowed_as_root(&["start"]));
        assert!(allowed_as_root(&["run"]));
        for words in [
            &[][..],
            &["plan"],
            &["history"],
            &["advisories", "--refresh"],
            &["cves", "CVE-2024-1234"],
            &["start", "x"],
            &["run", "--refresh"],
            &["start", "run"],
            &["Start"],
        ] {
            assert!(!allowed_as_root(words), "{words:?}");
        }
    }
}
