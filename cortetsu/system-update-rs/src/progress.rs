//! What a libalpm transaction has reported so far, and the overall
//! percentage. Pure: the runner turns libalpm callbacks into `Signal`s, the
//! tests feed recorded sequences of them.

use std::collections::{BTreeMap, BTreeSet};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Phase {
    Sync,
    Resolve,
    Download,
    Verify,
    Install,
    Hooks,
    Check,
    /// The AUR packages, built by yay as the user (steps.rs).
    Aur,
    /// Flatpak applications of the system installation.
    Flatpak,
    Done,
    Failed,
    Cancelled,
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
            Phase::Aur => "aur",
            Phase::Flatpak => "flatpak",
            Phase::Done => "done",
            Phase::Failed => "failed",
            Phase::Cancelled => "cancelled",
        }
    }
}

/// One libalpm callback, reduced to what Ajustes shows.
#[derive(Debug, Clone, PartialEq)]
pub enum Signal {
    /// RetrieveStart: package files are being fetched.
    Retrieve,
    /// Keyring, integrity, loading, file conflicts, disk space.
    Verify,
    /// TransactionStart: packages are changed from here on.
    Transaction,
    /// Download progress of one file: name, bytes so far.
    Downloaded(String, u64),
    /// Progress callback of a package operation: what, index, count.
    Operation(String, u32, u32),
    /// HookStart(post): the post-transaction hooks begin.
    Hooks,
    /// HookRunStart: description, position, total.
    Hook(String, u32, u32),
    Pacnew(String),
    Error(String),
}

/// What one transaction has said so far.
#[derive(Debug, Default)]
pub struct Tracker {
    pub phase: Option<Phase>,
    pub step: (u32, u32),
    pub current: String,
    pub pacnew: BTreeSet<String>,
    pub errors: Vec<String>,
    /// Errors once packages are being installed (scriptlets, hooks): the
    /// transaction may still complete, but not cleanly. A mirror that failed
    /// while downloading is not one of them: another mirror is tried.
    pub install_errors: Vec<String>,
    files: BTreeMap<String, u64>,
}

impl Tracker {
    pub fn feed(&mut self, signal: Signal) {
        match signal {
            Signal::Retrieve => self.phase = Some(Phase::Download),
            Signal::Verify => self.phase = Some(Phase::Verify),
            Signal::Transaction => {
                self.phase = Some(Phase::Install);
                self.step = (0, 0);
            }
            // Databases are fetched before RetrieveStart; they are not
            // package bytes.
            Signal::Downloaded(file, bytes) => {
                if self.phase == Some(Phase::Download)
                    && !file.ends_with(".db")
                    && !file.ends_with(".sig")
                {
                    self.files.insert(file, bytes);
                }
            }
            Signal::Operation(what, i, n) => {
                if n > 0 && i <= n {
                    self.step = (i, n);
                    self.current = what;
                }
            }
            Signal::Hooks => {
                self.phase = Some(Phase::Hooks);
                self.step = (0, 0);
            }
            Signal::Hook(what, i, n) => {
                if n > 0 && i <= n {
                    self.step = (i, n);
                    self.current = what;
                }
            }
            Signal::Pacnew(path) => {
                self.pacnew.insert(path);
            }
            Signal::Error(text) => {
                if matches!(self.phase, Some(Phase::Install | Phase::Hooks)) {
                    // libalpm says that a command failed, not whose it was.
                    self.install_errors.push(match self.phase {
                        Some(Phase::Hooks) if !self.current.is_empty() => {
                            format!("{}: {text}", self.current)
                        }
                        _ => text.clone(),
                    });
                }
                self.errors.push(text);
            }
        }
    }

    /// Package bytes fetched so far in this transaction.
    pub fn bytes(&self) -> u64 {
        self.files.values().sum()
    }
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
        // Neither yay nor flatpak says how far it is: a fixed share that the
        // caller scales (run.rs) and Ajustes shows as indeterminate.
        Phase::Aur | Phase::Flatpak => return 99,
        Phase::Done => return 100,
        Phase::Failed | Phase::Cancelled => return 0,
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
        || name == "linux"
        // Kernels (linux-zen, linux-cachyos-lts…), their bundled modules and
        // firmware; not headers, docs or linux-api-headers, nor linuxdoc-*.
        || (name.starts_with("linux-") && !name.ends_with("-headers") && !name.ends_with("-docs"))
        || name.starts_with("nvidia")
        || name.starts_with("systemd-")
        || name.ends_with("-dkms")
}

/// Packages a reboot does not need but the running session keeps in its
/// old version until it ends: the compositor, the GL/Vulkan drivers every
/// client loaded, and the shell Ajustes itself runs in.
pub fn needs_relogin(name: &str) -> bool {
    matches!(
        name,
        "hyprland" | "aquamarine" | "mesa" | "lib32-mesa" | "vulkan-radeon" | "vulkan-intel"
    ) || name.starts_with("quickshell")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn follows_a_transaction_from_its_signals() {
        let mut t = Tracker::default();
        let mut seen = vec![];
        let signals = [
            Signal::Downloaded("core.db".into(), 900),
            Signal::Retrieve,
            Signal::Downloaded("bash-5.3-x86_64.pkg.tar.zst".into(), 40),
            Signal::Downloaded("bash-5.3-x86_64.pkg.tar.zst.sig".into(), 1),
            Signal::Downloaded("mesa-26-x86_64.pkg.tar.zst".into(), 60),
            Signal::Downloaded("bash-5.3-x86_64.pkg.tar.zst".into(), 50),
            Signal::Verify,
            Signal::Transaction,
            Signal::Operation("bash".into(), 1, 2),
            Signal::Pacnew("/etc/bash.bashrc.pacnew".into()),
            Signal::Operation("mesa".into(), 2, 2),
            Signal::Operation("bad".into(), 3, 2),
            Signal::Hooks,
            Signal::Hook("Updating the info directory file...".into(), 2, 3),
        ];
        for signal in signals {
            t.feed(signal);
            if let Some(phase) = t.phase
                && seen.last() != Some(&phase)
            {
                seen.push(phase);
            }
            if t.phase == Some(Phase::Download) {
                assert!(t.bytes() <= 110);
            }
        }
        assert_eq!(
            seen,
            [Phase::Download, Phase::Verify, Phase::Install, Phase::Hooks]
        );
        assert_eq!(
            t.bytes(),
            110,
            "databases and signatures are not package bytes; a file counts once"
        );
        assert_eq!(t.step, (2, 3));
        assert_eq!(t.current, "Updating the info directory file...");
        assert_eq!(
            t.pacnew.iter().collect::<Vec<_>>(),
            ["/etc/bash.bashrc.pacnew"]
        );
        t.feed(Signal::Error(
            "failed to commit transaction (conflicting files)".into(),
        ));
        assert_eq!(
            t.install_errors,
            [format!("{}: {}", t.current, t.errors[0])],
            "raised while running hooks, by the one that was running"
        );
        assert_eq!(
            t.errors,
            ["failed to commit transaction (conflicting files)"]
        );
    }

    #[test]
    fn a_mirror_failing_while_downloading_is_not_a_warning() {
        let mut t = Tracker::default();
        t.feed(Signal::Retrieve);
        t.feed(Signal::Error(
            "failed retrieving file 'a.pkg.tar.zst' from mirror".into(),
        ));
        t.feed(Signal::Transaction);
        assert!(t.install_errors.is_empty());
        t.feed(Signal::Hooks);
        t.feed(Signal::Error("command failed to execute correctly".into()));
        assert_eq!(t.install_errors, ["command failed to execute correctly"]);
        assert_eq!(t.errors.len(), 2);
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
    fn relogin_packages() {
        for name in ["hyprland", "mesa", "lib32-mesa", "quickshell-git"] {
            assert!(needs_relogin(name) && !needs_reboot(name), "{name}");
        }
        for name in ["bash", "linux", "mesa-utils", "hyprland-qt-support"] {
            assert!(!needs_relogin(name), "{name}");
        }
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
        for name in [
            "linux",
            "linux-cachyos-lts",
            "linux-cachyos-nvidia-open",
            "linux-firmware-amdgpu",
        ] {
            assert!(needs_reboot(name), "{name}");
        }
        for name in [
            "bash",
            "mesa",
            "hyprland",
            "linuxdoc-tools",
            "linux-api-headers",
            "linux-cachyos-headers",
            "linux-docs",
        ] {
            assert!(!needs_reboot(name), "{name}");
        }
    }
}
