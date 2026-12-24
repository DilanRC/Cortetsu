//! Installing the root part from Ajustes, in the same authorization as the
//! upgrade it was needed for.
//!
//!   setup-state (user)  whether the helper in /usr/local/libexec and the
//!                       polkit policy are this build's: {"ready", "installed",
//!                       "self"}.
//!   install repo|all [no-aur] (root, through `pkexec <self> install …`, polkit's
//!                       generic exec action: admin password, shown by
//!                       Cortetsu's agent)  copies this binary to HELPER and
//!                       the policy, both owned by root, then starts the
//!                       upgrade from HELPER, so one password covers both.
//!
//! The copy is what makes the narrow actions safe: polkit runs HELPER as
//! root for any active-session caller, so it must not be a file the user can
//! change. Running `pkexec` on the user's own copy is the same trust as
//! `sudo scripts/install-system-updater.sh`: the user authorises it.

use crate::{is_root, run::Scope, unit};
use serde_json::json;
use std::{
    fs,
    io::Write,
    os::unix::fs::{OpenOptionsExt, PermissionsExt},
    path::Path,
};

pub const POLICY_PATH: &str = "/usr/share/polkit-1/actions/org.cortetsu.system-update.policy";
pub const POLICY: &str = include_str!("../../../config/polkit/org.cortetsu.system-update.policy");

fn same(path: &str, bytes: &[u8]) -> bool {
    fs::read(path).is_ok_and(|b| b == bytes)
}

pub fn setup_state() -> u8 {
    let me = std::env::current_exe().ok();
    let own = me.as_deref().and_then(|p| fs::read(p).ok());
    let installed = Path::new(unit::HELPER).exists() && Path::new(POLICY_PATH).exists();
    let ready = own.as_deref().is_some_and(|b| same(unit::HELPER, b))
        && same(POLICY_PATH, POLICY.as_bytes());
    println!(
        "{}",
        json!({"ready": ready, "installed": installed,
               "self": me.map(|p| p.display().to_string()).unwrap_or_default()})
    );
    0
}

/// Writes `bytes` to `path` with `mode` through a temporary file in the same
/// directory and a rename, so a reader never sees half a file.
fn replace(path: &str, bytes: &[u8], mode: u32) -> Result<(), String> {
    let path = Path::new(path);
    let dir = path.parent().ok_or("sin directorio")?;
    let tmp = dir.join(format!(
        ".{}.new",
        path.file_name().and_then(|n| n.to_str()).unwrap_or("x")
    ));
    let _ = fs::remove_file(&tmp);
    let mut file = fs::OpenOptions::new()
        .write(true)
        .create_new(true)
        .mode(mode)
        .open(&tmp)
        .map_err(|e| format!("{}: {e}", tmp.display()))?;
    file.write_all(bytes)
        .and_then(|()| file.sync_all())
        .map_err(|e| format!("{}: {e}", tmp.display()))?;
    fs::set_permissions(&tmp, fs::Permissions::from_mode(mode)).map_err(|e| e.to_string())?;
    fs::rename(&tmp, path).map_err(|e| format!("{}: {e}", path.display()))
}

pub fn install(scope: Scope) -> u8 {
    if !is_root() {
        println!("{}", json!({"state": "not-root"}));
        return 3;
    }
    let result = (|| {
        let me = fs::read("/proc/self/exe").map_err(|e| format!("/proc/self/exe: {e}"))?;
        let dir = Path::new(unit::HELPER).parent().ok_or("sin directorio")?;
        fs::create_dir_all(dir).map_err(|e| format!("{}: {e}", dir.display()))?;
        fs::set_permissions(dir, fs::Permissions::from_mode(0o755)).map_err(|e| e.to_string())?;
        replace(unit::HELPER, &me, 0o755)?;
        replace(POLICY_PATH, POLICY.as_bytes(), 0o644)
    })();
    if let Err(error) = result {
        eprintln!("install: {error}");
        println!("{}", json!({"state": "install-failed"}));
        return 1;
    }
    unit::start(scope)
}
