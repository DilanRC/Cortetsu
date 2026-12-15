//! The update's log: every line goes to LOG_PATH (0640) and the last
//! LOG_LINES into the ring status.json carries; the AUR and Flatpak steps
//! also set the line shown as what happens now.

use crate::{alpmops, now_ms, test_dir};
use std::{
    collections::VecDeque, fs, io::Write, os::unix::fs::OpenOptionsExt, path::PathBuf, sync::Mutex,
};

const LOG_PATH: &str = "/var/log/cortetsu-update.log";
/// The last lines Ajustes shows; the whole of it stays in LOG_PATH.
const LOG_LINES: usize = 200;

static RING: Mutex<VecDeque<String>> = Mutex::new(VecDeque::new());
/// The last line yay or flatpak printed, shown as what happens now.
static CURRENT: Mutex<String> = Mutex::new(String::new());

fn log_path() -> PathBuf {
    test_dir().map_or_else(|| LOG_PATH.into(), |d| d.join("cortetsu-update.log"))
}

/// A log an older helper created readable by everyone becomes 0640.
pub fn restrict() {
    let _ = fs::set_permissions(
        log_path(),
        std::os::unix::fs::PermissionsExt::from_mode(0o640),
    );
}

pub fn log(line: &str) {
    // The build output of the user's AUR packages: not for every local user.
    if let Ok(mut f) = fs::OpenOptions::new()
        .create(true)
        .append(true)
        .mode(0o640)
        .open(log_path())
    {
        let _ = writeln!(f, "{} {line}", now_ms() / 1000);
    }
    remember(line);
}

/// Into the lines Ajustes shows only.
pub fn remember(line: &str) {
    let mut ring = alpmops::lock(&RING);
    if ring.len() == LOG_LINES {
        ring.pop_front();
    }
    ring.push_back(line.chars().take(400).collect());
}

/// A line of yay or flatpak: logged, and shown as the current activity.
pub fn step_line(line: &str) {
    log(line);
    *alpmops::lock(&CURRENT) = line.chars().take(200).collect();
}

pub fn lines() -> Vec<String> {
    alpmops::lock(&RING).iter().cloned().collect()
}

pub fn current() -> String {
    alpmops::lock(&CURRENT).clone()
}

pub fn clear_current() {
    alpmops::lock(&CURRENT).clear();
}

/// Text without ANSI escape sequences (CSI … final byte) or other controls.
pub fn strip_ansi(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    let mut chars = s.chars().peekable();
    while let Some(c) = chars.next() {
        if c == '\u{1b}' {
            if chars.peek() == Some(&'[') {
                chars.next();
                for c in chars.by_ref() {
                    if ('@'..='~').contains(&c) {
                        break;
                    }
                }
            }
        } else if !c.is_control() || c == '\t' {
            out.push(c);
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn strips_colours_and_controls() {
        assert_eq!(
            strip_ansi("\u{1b}[1m\u{1b}[31m -> \u{1b}[0m\u{1b}[0merror\u{7}"),
            " -> error"
        );
        assert_eq!(strip_ansi("a\tb"), "a\tb");
    }
}
