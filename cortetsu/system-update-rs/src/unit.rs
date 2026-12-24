//! The transient system unit that runs the upgrade: starting it from pkexec,
//! seeing whether it lives, and the shutdown inhibitor its run holds.

use crate::{UNIT, alpmops, is_root, run, run::Scope, steps};
use serde_json::json;
use std::{fs, process::Command, thread, time::Duration};

/// Where install.rs puts the helper, owned by root. The unit always runs
/// this file, never the one that called `start` (it may be the user's copy).
pub const HELPER: &str = "/usr/local/libexec/cortetsu/cortetsu-system-update";

/// The uid pkexec says asked for the upgrade: yay builds as this user.
fn validated_caller() -> Option<u32> {
    let uid: u32 = std::env::var("PKEXEC_UID").ok()?.parse().ok()?;
    steps::account(uid).ok().map(|a| a.uid)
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

/// What `start` prints as {"state": …} and exits with:
///
/// | state        | code | meaning                                            |
/// |--------------|------|----------------------------------------------------|
/// | `started`    | 0    | the unit runs and wrote (or is about to write) status |
/// | `running`    | 0    | a unit from an earlier start is still live         |
/// | `not-root`   | 3    | called without root (not through pkexec)           |
/// | `locked`     | 4    | db.lck exists and a libalpm program holds it       |
/// | `stale-lock` | 4    | db.lck exists and nothing that takes it is running |
/// | `no-user`    | 5    | `all` without a valid PKEXEC_UID (not through pkexec) |
/// | `failed`     | 1    | systemd-run failed or the unit died before its first state |
pub fn start(scope: Scope) -> u8 {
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
    let mut run_args = vec!["run".to_string()];
    if let Scope::All { aur } = scope {
        let Some(uid) = validated_caller() else {
            return answer("no-user", 5);
        };
        let word = if aur { "all" } else { "all-no-aur" };
        run_args.extend([word.to_string(), uid.to_string()]);
    }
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
        .arg(HELPER)
        .args(&run_args)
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
        thread::sleep(Duration::from_millis(100));
    }
    if unit_active() {
        answer("started", 0)
    } else {
        answer("failed", 1)
    }
}

/// `cancel` (root, through pkexec; polkit allows it to the active session
/// without a password): asks the run to stop. It only sets the run's stop
/// flag (SIGTERM to the main process); the run obeys where that is safe.
pub fn cancel() -> u8 {
    if !is_root() {
        println!("{}", json!({"state": "not-root"}));
        return 3;
    }
    if !unit_active() {
        println!("{}", json!({"state": "idle"}));
        return 0;
    }
    let sent = Command::new("systemctl")
        .args(["kill", "--kill-whom=main", "--signal=SIGTERM", UNIT])
        .status()
        .is_ok_and(|s| s.success());
    println!(
        "{}",
        json!({"state": if sent { "cancelling" } else { "failed" }})
    );
    u8::from(!sent)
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

/// Holds a logind block inhibitor (shutdown and sleep) while the upgrade
/// runs: `systemd-inhibit` keeps it until its `cat` sees stdin close, which
/// happens when this value is dropped or the process dies.
pub fn inhibit() -> Option<std::process::Child> {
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
        .map_err(|e| crate::logsink::log(&format!("no inhibitor: {e}")))
        .ok()?;
    // Without logind it exits at once: the upgrade goes on, unguarded.
    thread::sleep(Duration::from_millis(200));
    if let Ok(Some(code)) = child.try_wait() {
        crate::logsink::log(&format!("no inhibitor: systemd-inhibit exited ({code})"));
        return None;
    }
    Some(child)
}
