//! cortetsu-system-update: the repository part of Ajustes > Actualizaciones.
//!
//!   plan    (user)  pending official-repository updates with installed and
//!                   new version and download size: libalpm on a private copy
//!                   of the sync databases (like checkupdates); no root.
//!   history (user)  the transactions in pacman's log, newest first: when,
//!                   which command, the result and every package changed.
//!   advisories (user)  Arch Security Tracker issue groups that affect
//!                   installed packages, with the OSV summaries already cached
//!                   (`--all`: every group, installed or not).
//!   cve     (user)  the whole OSV record of one CVE the user opened.
//!   cves    (user)  OSV summaries for the CVEs of one advisory the user
//!                   opened (advisories.rs says why only then).
//!   start   (root, through pkexec)  launches `run` as a transient system
//!                   unit, so closing Ajustes or restarting the shell never
//!                   interrupts pacman; refuses if one already runs or the
//!                   pacman database is locked.
//!   start-all [no-aur] (root, through pkexec)  the same, for `run all UID`
//!                   (`run all-no-aur UID` skips the AUR step): after
//!                   the repositories, the AUR (yay as the caller, PKEXEC_UID)
//!                   and Flatpak, under the same single authorization.
//!   cancel  (root, through pkexec)  asks the running unit to stop where
//!                   that is safe (before installing, between AUR requests).
//!   run     (root, only inside that unit)  through libalpm: sync the
//!                   databases, download, then install the full upgrade with
//!                   its hooks, publishing its state in STATUS_DIR/status.json.
//!   priv    (user, yay's --sudo)  bridge.rs: a pacman request yay makes,
//!                   sent to the unit, which checks and runs it.
//!   setup-state (user), install repo|all [no-aur] (root)  install.rs.
//!
//! Only a full upgrade exists: there is no argument naming a repository
//! package, so a partial upgrade cannot be asked for. The percentage is 100
//! only after the hooks and a check that nothing is left to upgrade.

mod advisories;
mod alpmops;
mod bridge;
mod history;
mod install;
mod logsink;
mod progress;
mod run;
mod steps;
mod unit;

use alpm::TransFlag;
use run::Scope;
use serde_json::json;
use std::{
    fs,
    path::PathBuf,
    process::ExitCode,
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
    // As root only the commands that need it: the reading ones have no
    // business there, and `priv` is the user's side of the bridge.
    if is_root() && !allowed_as_root(&words) {
        eprintln!("as root only start, start-all, cancel, install and run are accepted");
        return ExitCode::from(3);
    }
    let code = match words.as_slice() {
        ["plan"] => plan(),
        ["start"] => unit::start(Scope::Repo),
        ["start-all"] => unit::start(Scope::All { aur: true }),
        ["start-all", "no-aur"] => unit::start(Scope::All { aur: false }),
        ["cancel"] => unit::cancel(),
        ["install", "repo"] => install::install(Scope::Repo),
        ["install", "all"] => install::install(Scope::All { aur: true }),
        ["install", "all", "no-aur"] => install::install(Scope::All { aur: false }),
        ["setup-state"] => install::setup_state(),
        ["run", rest @ ..] => match run::parse_mode(rest) {
            Some(mode) => run::run(mode),
            None => 2,
        },
        // yay with "sudoloop" refreshes sudo's ticket with a bare `-v`, and
        // repeats it without a pause until it succeeds. There is no ticket
        // here: nothing to refresh.
        ["-v"] => 0,
        [word, rest @ ..] if *word == bridge::SUDO_WORD => {
            let rest: Vec<String> = rest.iter().map(|s| s.to_string()).collect();
            bridge::client(&rest)
        }
        ["history"] => history(),
        ["advisories"] => advisories(false, false),
        ["advisories", "--refresh"] => advisories(false, true),
        ["advisories", "--all"] => advisories(true, false),
        ["cve", id] => {
            println!("{}", advisories::record(id));
            0
        }
        ["cves", ids @ ..] if !ids.is_empty() => {
            let ids: Vec<String> = ids.iter().map(|s| s.to_string()).collect();
            println!("{}", advisories::cves(&ids));
            0
        }
        _ => {
            eprintln!(
                "usage: cortetsu-system-update plan|history|advisories [--refresh|--all]|cves CVE…|cve CVE|setup-state|start|start-all [no-aur]|cancel|install repo|install all [no-aur]|run [all|all-no-aur UID]"
            );
            2
        }
    };
    ExitCode::from(code)
}

/// What root may run, each with exactly its arguments.
fn allowed_as_root(words: &[&str]) -> bool {
    match words {
        ["start"]
        | ["start-all"]
        | ["start-all", "no-aur"]
        | ["cancel"]
        | ["install", "repo" | "all"]
        | ["install", "all", "no-aur"] => true,
        ["run", rest @ ..] => run::parse_mode(rest).is_some(),
        _ => false,
    }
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

/// When this boot began, 0 when unknown.
fn boot_ms() -> u64 {
    std::fs::read_to_string("/proc/stat")
        .ok()
        .and_then(|text| {
            text.lines()
                .find_map(|line| line.strip_prefix("btime ")?.trim().parse::<u64>().ok())
        })
        .map_or(0, |seconds| seconds * 1000)
}

fn history() -> u8 {
    const LIMIT: u64 = 4 << 20;
    let value = alpmops::log_file()
        .and_then(|path| {
            history::read_tail(&path, LIMIT).map_err(|e| format!("{}: {e}", path.display()))
        })
        .map(|text| {
            let mut value = history::to_json(history::parse(&text), 50, |path| {
                std::path::Path::new(path).exists()
            });
            // What a reboot would still change is what came after the last one.
            value["boot_ms"] = json!(boot_ms());
            // grub-btrfs offers every snapshot in the boot menu.
            value["boot_menu"] = json!(std::path::Path::new("/boot/grub/grub-btrfs.cfg").exists());
            value
        })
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

fn advisories(all: bool, refresh: bool) -> u8 {
    // Whichever databases were synced last tell whether the fix is already
    // in the repositories: the private ones of `plan`, or the system's.
    let handle = alpmops::freshest(checkup_dir().ok().as_deref());
    let value = match handle {
        Ok(handle) => {
            let (installed, repo) = alpmops::versions(&handle);
            advisories::report(all, refresh, &installed, &repo)
        }
        Err(error) => json!({"advisories": [], "checked_ms": 0, "stale": false, "error": error}),
    };
    println!("{value}");
    0
}

#[cfg(test)]
mod tests {
    use super::allowed_as_root;

    #[test]
    fn root_accepts_only_its_commands() {
        for words in [
            &["start"][..],
            &["start-all"],
            &["cancel"],
            &["install", "repo"],
            &["install", "all"],
            &["run"],
            &["run", "all", "1000"],
            &["start-all", "no-aur"],
            &["install", "all", "no-aur"],
            &["run", "all-no-aur", "1000"],
        ] {
            assert!(allowed_as_root(words), "{words:?}");
        }
        for words in [
            &["priv", "pacman", "-S", "--noconfirm", "--", "x"][..],
            &["setup-state"],
            &["install"],
            &["install", "x"],
            &["install", "repo", "no-aur"],
            &["start", "no-aur"],
            &["run", "all-no-aur"],
            &["run", "all-no-aur", "0"],
            &["run", "all"],
            &["run", "all", "0"],
            &["run", "all", "-1"],
            &["run", "all", "1000", "x"],
            &["run", "all", "99999999999"],
            &["cancel", "now"],
            &["start-all", "x"],
            &[][..],
            &["plan"],
            &["history"],
            &["advisories", "--refresh"],
            &["advisories", "--all"],
            &["cve", "CVE-2024-1234"],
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
