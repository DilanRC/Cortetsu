//! Reading pacman's own output (LC_ALL=C, --noprogressbar) into phases,
//! and the overall percentage. Pure functions: the runner feeds them lines
//! and byte counts, the tests feed them recorded transcripts.

use std::collections::BTreeSet;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Phase {
    Sync,
    Resolve,
    Download,
    Verify,
    Install,
    Hooks,
    Check,
    Done,
    Failed,
}

impl Phase {
    pub fn key(self) -> &'static str {
        match self {
            Phase::Sync => "sync",
            Phase::Resolve => "resolve",
            Phase::Download => "download",
            Phase::Verify => "verify",
            Phase::Install => "install",
            Phase::Hooks => "hooks",
            Phase::Check => "check",
            Phase::Done => "done",
            Phase::Failed => "failed",
        }
    }
}

/// What one transaction has said so far.
#[derive(Debug, Default)]
pub struct Transcript {
    pub phase: Option<Phase>,
    pub step: (u32, u32),
    pub current: String,
    pub pacnew: BTreeSet<String>,
    pub errors: Vec<String>,
}

impl Transcript {
    pub fn feed(&mut self, line: &str) {
        let line = line.trim_end();
        let text = line.trim_start();
        if let Some(rest) = text.strip_prefix("warning: ")
            && let Some(path) = rest.split(" installed as ").nth(1)
            && path.ends_with(".pacnew")
        {
            self.pacnew.insert(path.to_string());
            return;
        }
        if let Some(rest) = text.strip_prefix("error: ") {
            self.errors.push(rest.to_string());
            return;
        }
        match text {
            "resolving dependencies..." | "looking for conflicting packages..." => {
                self.phase = Some(Phase::Resolve)
            }
            ":: Retrieving packages..." => self.phase = Some(Phase::Download),
            t if t.starts_with("checking keyring")
                || t.starts_with("checking package integrity")
                || t.starts_with("loading package files")
                || t.starts_with("checking for file conflicts")
                || t.starts_with("checking available disk space") =>
            {
                self.phase = Some(Phase::Verify)
            }
            ":: Processing package changes..." => {
                self.phase = Some(Phase::Install);
                self.step = (0, 0);
            }
            ":: Running post-transaction hooks..." => {
                self.phase = Some(Phase::Hooks);
                self.step = (0, 0);
            }
            t => {
                if let Some((step, what)) = counted(t) {
                    self.step = step;
                    self.current = what.to_string();
                }
            }
        }
    }
}

/// "(3/12) upgrading foo" -> ((3, 12), "upgrading foo").
fn counted(text: &str) -> Option<((u32, u32), &str)> {
    let rest = text.strip_prefix('(')?;
    let (counts, what) = rest.split_once(") ")?;
    let (i, n) = counts.split_once('/')?;
    let (i, n) = (i.trim().parse().ok()?, n.trim().parse().ok()?);
    (n > 0 && i <= n).then_some(((i, n), what))
}

/// Overall percentage. It never reaches 100 before the check after the
/// hooks has passed: Done is the only phase that is 100.
pub fn percent(phase: Phase, step: (u32, u32), bytes: u64, total: u64) -> u32 {
    let share = |i: u32, n: u32| {
        if n == 0 {
            0.0
        } else {
            f64::from(i) / f64::from(n)
        }
    };
    let (start, span, done) = match phase {
        Phase::Sync => (0.0, 3.0, 0.0),
        Phase::Resolve => (3.0, 2.0, 0.0),
        Phase::Download => (
            5.0,
            55.0,
            if total == 0 {
                1.0
            } else {
                (bytes as f64 / total as f64).min(1.0)
            },
        ),
        Phase::Verify => (60.0, 5.0, 0.0),
        Phase::Install => (65.0, 25.0, share(step.0, step.1)),
        Phase::Hooks => (90.0, 7.0, share(step.0, step.1)),
        Phase::Check => (97.0, 2.0, 0.0),
        Phase::Done => return 100,
        Phase::Failed => return 0,
    };
    ((start + span * done).floor() as u32).min(99)
}

/// Packages whose new version only takes effect after a reboot.
pub fn needs_reboot(name: &str) -> bool {
    const EXACT: [&str; 6] = [
        "glibc",
        "systemd",
        "dbus",
        "dbus-broker",
        "amd-ucode",
        "intel-ucode",
    ];
    EXACT.contains(&name)
        || name.starts_with("linux")
        || name.starts_with("nvidia")
        || name.starts_with("systemd-")
        || name.ends_with("-dkms")
}

/// One "%n %v %s" line of `pacman -Sup --print-format`.
pub fn plan_line(line: &str) -> Option<(String, String, u64)> {
    let mut parts = line.split_whitespace();
    let (name, version, size) = (parts.next()?, parts.next()?, parts.next()?);
    if parts.next().is_some() || name.starts_with("::") {
        return None;
    }
    Some((name.to_string(), version.to_string(), size.parse().ok()?))
}

#[cfg(test)]
mod tests {
    use super::*;

    const TRANSCRIPT: &str = "\
:: Starting full system upgrade...
resolving dependencies...
looking for conflicting packages...

Packages (2) bash-5.3.20-3  mesa-1:26.0.2-1

Total Download Size:   34.10 MiB
:: Proceed with installation? [Y/n]
:: Retrieving packages...
 bash-5.3.20-3-x86_64 downloading...
checking keyring...
checking package integrity...
loading package files...
checking for file conflicts...
checking available disk space...
:: Processing package changes...
(1/2) upgrading bash
warning: /etc/bash.bashrc installed as /etc/bash.bashrc.pacnew
(2/2) upgrading mesa
:: Running post-transaction hooks...
(1/3) Arming ConditionNeedsUpdate...
(2/3) Updating the info directory file...
";

    #[test]
    fn reads_phases_steps_and_pacnew_from_pacman() {
        let mut t = Transcript::default();
        let mut seen = vec![];
        for line in TRANSCRIPT.lines() {
            t.feed(line);
            if seen.last() != t.phase.as_ref() {
                seen.push(t.phase.unwrap());
            }
        }
        assert_eq!(
            seen,
            [
                Phase::Resolve,
                Phase::Download,
                Phase::Verify,
                Phase::Install,
                Phase::Hooks
            ]
        );
        assert_eq!(t.step, (2, 3));
        assert_eq!(t.current, "Updating the info directory file...");
        assert_eq!(
            t.pacnew.iter().collect::<Vec<_>>(),
            ["/etc/bash.bashrc.pacnew"]
        );
        assert!(t.errors.is_empty());
        t.feed("error: failed to commit transaction (conflicting files)");
        assert_eq!(
            t.errors,
            ["failed to commit transaction (conflicting files)"]
        );
    }

    #[test]
    fn percent_rises_and_is_100_only_when_done() {
        assert_eq!(percent(Phase::Download, (0, 0), 50, 100), 32);
        assert_eq!(percent(Phase::Download, (0, 0), 500, 100), 60);
        assert_eq!(percent(Phase::Download, (0, 0), 0, 0), 60);
        assert_eq!(percent(Phase::Install, (1, 2), 0, 0), 77);
        assert_eq!(percent(Phase::Hooks, (3, 3), 0, 0), 97);
        assert_eq!(percent(Phase::Check, (0, 0), 0, 0), 97);
        assert_eq!(percent(Phase::Done, (0, 0), 0, 0), 100);
        for phase in [
            Phase::Sync,
            Phase::Resolve,
            Phase::Download,
            Phase::Verify,
            Phase::Install,
            Phase::Hooks,
            Phase::Check,
        ] {
            assert!(percent(phase, (9, 9), u64::MAX, 1) < 100, "{phase:?}");
        }
    }

    #[test]
    fn counted_lines_must_be_well_formed() {
        assert_eq!(
            counted("(3/12) upgrading foo"),
            Some(((3, 12), "upgrading foo"))
        );
        assert_eq!(counted("(13/12) upgrading foo"), None);
        assert_eq!(counted("(1/0) x"), None);
        assert_eq!(counted("(a/2) x"), None);
    }

    #[test]
    fn reboot_packages() {
        for name in [
            "linux-cachyos",
            "nvidia-open-dkms",
            "nvidia-utils",
            "glibc",
            "systemd",
            "systemd-libs",
            "intel-ucode",
        ] {
            assert!(needs_reboot(name), "{name}");
        }
        for name in ["bash", "mesa", "hyprland", "linuxdoc-tools-x"] {
            assert_eq!(needs_reboot(name), name.starts_with("linux"), "{name}");
        }
    }

    #[test]
    fn plan_lines() {
        assert_eq!(
            plan_line("bash 5.3.20-3 2107124"),
            Some(("bash".into(), "5.3.20-3".into(), 2107124))
        );
        assert_eq!(
            plan_line("mesa 1:26.0.2-1 0"),
            Some(("mesa".into(), "1:26.0.2-1".into(), 0))
        );
        assert_eq!(plan_line(":: Synchronizing package databases..."), None);
        assert_eq!(plan_line("bash 5.3"), None);
        assert_eq!(plan_line("bash 5.3 x"), None);
    }
}
