//! The only way to root during the AUR step. yay builds as the user and
//! asks for root through its `--sudo` program, which is this helper in
//! `priv` mode: it sends pacman's arguments over a datagram socket the
//! unit handed to yay as fd 3, and the unit (root) checks them against
//! the few forms yay uses and runs /usr/bin/pacman itself.
//!
//! Who can talk to it: only processes that inherit fd 3, that is yay and
//! what it starts (git, makepkg and each PKGBUILD). The socket has no path,
//! so no other program of the session can reach it. A PKGBUILD is code
//! whose package root installs, scriptlets included: it is trusted with
//! root already, exactly as with `yay` and `sudo`. The checks keep a bug or
//! a confused request from doing anything but what yay does: install repo
//! packages, install package files the user owns, mark install reasons and
//! remove the make dependencies this same run installed. No shell, no
//! other program, no pacman option that changes roots, databases, hooks or
//! overwrite rules.

use crate::{logsink, test_dir};
use std::{
    collections::BTreeSet,
    fs,
    io::PipeWriter,
    os::unix::{fs::MetadataExt, net::UnixDatagram},
    path::{Component, Path, PathBuf},
    process::{Command, Stdio},
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
    },
    thread,
    time::Duration,
};

/// yay's `--sudoflags`: the first word the helper receives from yay.
pub const SUDO_WORD: &str = "priv";
/// The descriptor yay inherits; the shell in steps.rs moves the socket there.
pub const FD: i32 = 3;
/// Set to FD in yay's environment: `priv` reads the socket only then.
pub const FD_ENV: &str = "CORTETSU_PRIV_FD";
const PACMAN: &str = "/usr/bin/pacman";
/// A request larger than this is refused (yay sends a few paths).
pub const MAX_REQUEST: usize = 256 * 1024;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Op {
    Sync,
    Database,
    Upgrade,
    Remove,
}

/// A package name as makepkg allows it: alphanumerics and @ . _ + -, not
/// starting with - or . (so it can never read as an option).
pub fn is_name(s: &str) -> bool {
    !s.is_empty()
        && s.len() <= 255
        && !s.starts_with(['-', '.'])
        && s.chars()
            .all(|c| c.is_ascii_alphanumeric() || "@._+-".contains(c))
}

/// `repo/name` or `name`, as yay names repository dependencies.
fn is_sync_target(s: &str) -> bool {
    match s.split_once('/') {
        Some((repo, name)) => is_name(repo) && is_name(name),
        None => is_name(s),
    }
}

/// What `-U` may install: an absolute path without `..`, to a regular file
/// (not a link) named like a package and owned by the user yay runs as.
fn is_package_file(s: &str, uid: u32, stat: &dyn Fn(&Path) -> Option<(u32, bool)>) -> bool {
    let path = Path::new(s);
    let name = path.file_name().and_then(|n| n.to_str()).unwrap_or("");
    path.is_absolute()
        && path
            .components()
            .all(|c| matches!(c, Component::RootDir | Component::Normal(_)))
        && name.contains(".pkg.tar")
        && !name.ends_with(".sig")
        && stat(path).is_some_and(|(owner, regular)| regular && owner == uid)
}

/// The owner of a path and whether it is a regular file, without following
/// a final symbolic link.
pub fn stat(path: &Path) -> Option<(u32, bool)> {
    fs::symlink_metadata(path)
        .ok()
        .map(|m| (m.uid(), m.file_type().is_file()))
}

/// Checks one request: `pacman -S|-D|-U|-R <flags> -- <targets>` in the
/// forms yay 12–13 sends, with --noconfirm (pacman must never wait for an
/// answer nobody can give). Returns the arguments for /usr/bin/pacman.
///
/// `deps` holds the names a successful `-S` of this run asked for: `-R` may
/// remove only those (yay's --removemake). A name `-S` skipped with --needed
/// is in it too; yay asks to remove only what it installed. A provider or
/// group name never matches, so its removal is refused and left to the user.
pub fn validate(
    args: &[String],
    uid: u32,
    deps: &BTreeSet<String>,
    stat: &dyn Fn(&Path) -> Option<(u32, bool)>,
) -> Result<Vec<String>, String> {
    let mut words = args.iter().map(String::as_str);
    if words.next() != Some("pacman") {
        return Err("solo se admite pacman".into());
    }
    let op = match words.next() {
        Some("-S") => Op::Sync,
        Some("-D") => Op::Database,
        Some("-U") => Op::Upgrade,
        Some("-R") => Op::Remove,
        other => return Err(format!("operación no admitida: {}", other.unwrap_or(""))),
    };
    let mut flags: BTreeSet<&str> = BTreeSet::new();
    loop {
        let Some(word) = words.next() else {
            return Err("falta «--» antes de los paquetes".into());
        };
        let allowed = match word {
            "--" => break,
            "--noconfirm" | "-q" => true,
            "--config" => {
                if words.next() != Some("/etc/pacman.conf") {
                    return Err("--config solo puede ser /etc/pacman.conf".into());
                }
                continue;
            }
            "--needed" => matches!(op, Op::Sync | Op::Upgrade),
            "--asdeps" | "--asexplicit" => op != Op::Remove,
            "-s" | "-u" => op == Op::Remove,
            _ => false,
        };
        if !allowed || !flags.insert(word) {
            return Err(format!("opción no admitida: {word}"));
        }
    }
    if !flags.contains("--noconfirm") {
        return Err("falta --noconfirm".into());
    }
    if flags.contains("--asdeps") && flags.contains("--asexplicit") {
        return Err("--asdeps y --asexplicit a la vez".into());
    }
    if op == Op::Database && !flags.contains("--asdeps") && !flags.contains("--asexplicit") {
        return Err("-D sin --asdeps ni --asexplicit".into());
    }
    let targets: Vec<&str> = words.collect();
    if targets.is_empty() {
        return Err("sin paquetes".into());
    }
    for target in &targets {
        let ok = match op {
            Op::Sync => is_sync_target(target),
            Op::Database => is_name(target),
            Op::Upgrade => is_package_file(target, uid, stat),
            Op::Remove => deps.contains(*target),
        };
        if !ok {
            return Err(format!("paquete no admitido: {target}"));
        }
    }
    Ok(args[1..].to_vec())
}

/// The names a validated `-S` installs, without their repository.
pub fn installed_names(args: &[String]) -> Vec<String> {
    if args.get(1).map(String::as_str) != Some("-S") {
        return Vec::new();
    }
    args.iter()
        .skip_while(|a| *a != "--")
        .skip(1)
        .map(|t| t.rsplit('/').next().unwrap_or(t).to_string())
        .collect()
}

/// Request: the words, each ended by a NUL. Answer: `exit N` or `denied …`.
pub fn encode(args: &[String]) -> Vec<u8> {
    let mut out = Vec::new();
    for a in args {
        out.extend_from_slice(a.as_bytes());
        out.push(0);
    }
    out
}

pub fn decode(bytes: &[u8]) -> Option<Vec<String>> {
    if bytes.last() != Some(&0) {
        return None;
    }
    bytes[..bytes.len() - 1]
        .split(|b| *b == 0)
        .map(|w| String::from_utf8(w.to_vec()).ok())
        .collect()
}

/// `priv` mode: yay's sudo. Runs as the user, never as root.
pub fn client(args: &[String]) -> u8 {
    let Some(socket) = inherited_socket() else {
        eprintln!("cortetsu-system-update priv: solo dentro de una actualización de Ajustes");
        return 1;
    };
    if socket.send(&encode(args)).is_err() {
        eprintln!("cortetsu-system-update priv: la actualización ya no escucha");
        return 1;
    }
    let mut buf = vec![0u8; 4096];
    let Ok(n) = socket.recv(&mut buf) else {
        eprintln!("cortetsu-system-update priv: sin respuesta");
        return 1;
    };
    let answer = String::from_utf8_lossy(&buf[..n]).into_owned();
    if let Some(code) = answer.strip_prefix("exit ") {
        return code.trim().parse::<u8>().unwrap_or(1);
    }
    eprintln!("cortetsu-system-update priv: {answer}");
    1
}

/// fd 3, only when the environment says it was handed over and it is a
/// socket: a stray descriptor 3 is never written to.
#[allow(unsafe_code)]
fn inherited_socket() -> Option<UnixDatagram> {
    use std::os::fd::FromRawFd;
    if std::env::var(FD_ENV).ok() != Some(FD.to_string()) {
        return None;
    }
    let target = fs::read_link(format!("/proc/self/fd/{FD}")).ok()?;
    if !target.to_string_lossy().starts_with("socket:") {
        return None;
    }
    // SAFETY: fd 3 is open (its /proc link exists), is a socket, and nothing
    // else in this short-lived process owns or closes it.
    Some(unsafe { UnixDatagram::from_raw_fd(FD) })
}

/// What the AUR step's pacman runs: /usr/bin/pacman (a fake in tests).
fn pacman() -> PathBuf {
    test_dir()
        .and(std::env::var_os("CORTETSU_UPDATE_TEST_PACMAN").map(PathBuf::from))
        .unwrap_or_else(|| PACMAN.into())
}

pub struct Server {
    pub socket: UnixDatagram,
    pub uid: u32,
    pub stop: Arc<AtomicBool>,
    pub busy: Arc<AtomicBool>,
}

impl Server {
    /// Answers requests until `done`, one at a time. A request arriving
    /// after a stop is refused; one already running is finished first.
    pub fn serve(self, out: PipeWriter, done: &AtomicBool) {
        let _ = self
            .socket
            .set_read_timeout(Some(Duration::from_millis(250)));
        let mut deps: BTreeSet<String> = BTreeSet::new();
        let mut buf = vec![0u8; MAX_REQUEST];
        while !done.load(Ordering::Relaxed) {
            let n = match self.socket.recv(&mut buf) {
                Ok(n) if n > 0 => n,
                // The read timeout: look at `done` again.
                Err(e)
                    if matches!(
                        e.kind(),
                        std::io::ErrorKind::WouldBlock | std::io::ErrorKind::TimedOut
                    ) =>
                {
                    continue;
                }
                // Nobody left to send, or an error that would repeat at once.
                _ => {
                    thread::sleep(Duration::from_millis(100));
                    continue;
                }
            };
            let answer = match decode(&buf[..n]) {
                _ if self.stop.load(Ordering::Relaxed) => "denied: actualización cancelada".into(),
                None => "denied: petición ilegible".into(),
                Some(args) => match validate(&args, self.uid, &deps, &stat) {
                    Err(why) => {
                        logsink::log(&logsink::strip_ansi(&format!(
                            "rechazado: {} ({why})",
                            args.join(" ")
                        )));
                        format!("denied: {why}")
                    }
                    Ok(pacman_args) => {
                        self.busy.store(true, Ordering::SeqCst);
                        logsink::log(&format!("root: pacman {}", pacman_args.join(" ")));
                        let code = run_pacman(&pacman_args, &out);
                        self.busy.store(false, Ordering::SeqCst);
                        if code == 0 {
                            deps.extend(installed_names(&args));
                        }
                        format!("exit {code}")
                    }
                },
            };
            let _ = self.socket.send(answer.as_bytes());
        }
    }
}

fn run_pacman(args: &[String], out: &PipeWriter) -> i32 {
    let (Ok(o), Ok(e)) = (out.try_clone(), out.try_clone()) else {
        return 1;
    };
    Command::new(pacman())
        .args(args)
        .stdin(Stdio::null())
        .stdout(o)
        .stderr(e)
        .status()
        .ok()
        .and_then(|s| s.code())
        .unwrap_or(1)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn words(s: &str) -> Vec<String> {
        s.split_whitespace().map(str::to_owned).collect()
    }

    fn check(s: &str, deps: &[&str]) -> Result<Vec<String>, String> {
        let deps = deps.iter().map(|d| d.to_string()).collect();
        let stat = |p: &Path| match p.to_str() {
            Some("/home/u/.cache/yay/x/x-1-1-any.pkg.tar.zst") => Some((1000, true)),
            Some("/home/u/root-owned.pkg.tar.zst") => Some((0, true)),
            Some("/home/u/link.pkg.tar.zst") => Some((1000, false)),
            _ => None,
        };
        validate(&words(s), 1000, &deps, &stat)
    }

    #[test]
    fn accepts_what_yay_sends() {
        for request in [
            "pacman -S --noconfirm --config /etc/pacman.conf -- extra/cowsay",
            "pacman -S --needed --asdeps --noconfirm -- cowsay core/zlib",
            "pacman -D --asdeps -q --noconfirm --config /etc/pacman.conf -- cowsay",
            "pacman -D -q --asexplicit --noconfirm --config /etc/pacman.conf -- quickshell-git",
            "pacman -U --noconfirm --config /etc/pacman.conf -- /home/u/.cache/yay/x/x-1-1-any.pkg.tar.zst",
        ] {
            let args = check(request, &[]).unwrap_or_else(|e| panic!("{request}: {e}"));
            assert_eq!(args, words(request)[1..], "passed on unchanged");
        }
        check(
            "pacman -R -s -u --noconfirm --config /etc/pacman.conf -- cowsay",
            &["cowsay"],
        )
        .unwrap();
    }

    #[test]
    fn refuses_everything_else() {
        for request in [
            "",
            "sh -c id",
            "/usr/bin/pacman -S --noconfirm -- x",
            "-v",
            "pacman -Syu --noconfirm -- x",
            "pacman -S -y --noconfirm -- x",
            "pacman -S -u --noconfirm -- x",
            "pacman -Q --noconfirm -- x",
            "pacman -S -- x",
            "pacman -S --noconfirm x",
            "pacman -S --noconfirm --",
            "pacman -S --noconfirm --noconfirm -- x",
            "pacman -S --noconfirm --root /tmp/r -- x",
            "pacman -S --noconfirm --dbpath /tmp -- x",
            "pacman -S --noconfirm --config /tmp/evil.conf -- x",
            "pacman -S --noconfirm --config -- x",
            "pacman -S --noconfirm --overwrite * -- x",
            "pacman -S --noconfirm --hookdir /tmp -- x",
            "pacman -S --noconfirm --nodeps -- x",
            "pacman -S --noconfirm -dd -- x",
            "pacman -S --noconfirm --assume-installed glibc -- x",
            "pacman -S --noconfirm -- -x",
            "pacman -S --noconfirm -- .x",
            "pacman -S --noconfirm -- a/b/c",
            "pacman -S --noconfirm -- x;id",
            "pacman -S --noconfirm -- http://evil/x.pkg.tar.zst",
            "pacman -D --noconfirm -- x",
            "pacman -D --asdeps --asexplicit --noconfirm -- x",
            "pacman -U --noconfirm -- relative.pkg.tar.zst",
            "pacman -U --noconfirm -- /home/u/root-owned.pkg.tar.zst",
            "pacman -U --noconfirm -- /home/u/link.pkg.tar.zst",
            "pacman -U --noconfirm -- /home/u/missing.pkg.tar.zst",
            "pacman -U --noconfirm -- /home/u/.cache/yay/x/../../../../etc/x.pkg.tar.zst",
            "pacman -U --noconfirm -- /home/u/.cache/yay/x/x-1-1-any.pkg.tar.zst.sig",
            "pacman -U --noconfirm -- /etc/passwd",
            "pacman -R -s -u --noconfirm -- linux",
            "pacman -R -c --noconfirm -- cowsay",
            "pacman -R -n --noconfirm -- cowsay",
            "pacman -S -s --noconfirm -- x",
        ] {
            assert!(check(request, &["cowsay"]).is_err(), "accepted: {request}");
        }
    }

    #[test]
    fn remembers_what_sync_installed() {
        assert_eq!(
            installed_names(&words("pacman -S --noconfirm -- extra/cowsay zlib")),
            ["cowsay", "zlib"]
        );
        assert!(installed_names(&words("pacman -D --asdeps --noconfirm -- cowsay")).is_empty());
    }

    #[test]
    fn encodes_and_decodes() {
        let args = words("pacman -S --noconfirm -- x");
        assert_eq!(decode(&encode(&args)), Some(args));
        assert_eq!(decode(b"pacman"), None, "unterminated");
        assert_eq!(decode(b"\xff\0"), None, "not UTF-8");
    }
}
