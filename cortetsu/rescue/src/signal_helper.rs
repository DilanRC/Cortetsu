//! Retires the privileged signal helper after a rollback, so going back never
//! leaves anything with privileges behind.
//!
//! It lives here because every rollback ends in this crate: `cortetsu-rescue
//! rollback`, `cortetsu-platform system rollback` and, through the second,
//! `cortetsu rollback`. `cortetsu-signal-setup`, from the same bundle, decides
//! what is there to remove and whether this is the account's own installation.

use crate::{Roots, transaction::capture_pointers};
use std::{
    io,
    process::{Command, Stdio},
};

/// Exit code of a rollback that was done but could not retire the helper.
pub const RETAINED: u8 = 3;

/// Runs a rollback and then retires the helper. The second value is false if
/// the helper may still be there; the reason is already on stderr.
///
/// A rollback that failed without moving anything leaves the helper alone.
pub fn retire_after<T, E>(
    roots: &Roots,
    rollback: impl FnOnce() -> Result<T, E>,
) -> (Result<T, E>, bool) {
    let before = capture_pointers(roots).ok();
    let result = rollback();
    let moved = capture_pointers(roots).ok() != before;
    let retired = (result.is_err() && !moved)
        || retire().unwrap_or_else(|error| {
            eprintln!("ERROR: no se pudo retirar el servicio de señales: {error}");
            false
        });
    (result, retired)
}

fn retire() -> io::Result<bool> {
    // The executable's own path, so the bundle just left and not the recovered
    // one, which may predate the helper.
    let setup = std::env::current_exe()?.with_file_name("cortetsu-signal-setup");
    Command::new(&setup)
        .args(["remove", "--own-install-only"])
        .stdin(Stdio::null())
        // stdout belongs to the rollback's own report.
        .stdout(io::stderr())
        .status()
        .map(|status| status.success())
        .map_err(|error| io::Error::new(error.kind(), format!("{}: {error}", setup.display())))
}
