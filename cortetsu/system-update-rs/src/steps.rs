//! The steps after the repositories in an «Actualizar todo»: the AUR, built
//! by yay as the user who asked (PKEXEC_UID), and Flatpak's system
//! installation. Both run inside the same unit, under the one authorization
//! polkit gave `start-all`. yay never gets root: its `--sudo` is this
//! helper's `priv` mode, answered by bridge.rs.

use crate::{
    alpmops,
    bridge::{self, Server},
    logsink, test_dir,
    unit::HELPER,
};
use std::{
    io::{PipeReader, Read},
    os::{fd::OwnedFd, unix::net::UnixDatagram, unix::process::CommandExt},
    path::PathBuf,
    process::{Child, Command, Stdio},
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
        mpsc,
    },
    thread,
    time::Duration,
};

const YAY: &str = "/usr/bin/yay";
const FLATPAK: &str = "/usr/bin/flatpak";

/// How a step that did not finish ended.
#[derive(Debug, PartialEq, Eq)]
pub enum StepError {
    /// A stop was asked for and obeyed: nothing half-done was left.
    Cancelled,
    Failed(String),
}

impl From<String> for StepError {
    fn from(e: String) -> Self {
        StepError::Failed(e)
    }
}

/// The user yay builds as.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Account {
    pub uid: u32,
    pub gid: u32,
    pub home: PathBuf,
}

/// A passwd line (`name:x:uid:gid:gecos:home:shell`) for `uid`, refusing
/// root and system accounts without a home.
pub fn parse_account(line: &str, uid: u32) -> Result<Account, String> {
    let fields: Vec<&str> = line.trim_end().split(':').collect();
    let parsed = (fields.len() == 7)
        .then(|| {
            Some((
                fields[2].parse::<u32>().ok()?,
                fields[3].parse::<u32>().ok()?,
            ))
        })
        .flatten();
    match parsed {
        Some((u, gid)) if u == uid && uid != 0 && fields[5].starts_with('/') => Ok(Account {
            uid,
            gid,
            home: PathBuf::from(fields[5]),
        }),
        _ => Err(format!("usuario {uid} no válido para compilar AUR")),
    }
}

pub fn account(uid: u32) -> Result<Account, String> {
    if test_dir().is_some() {
        return Ok(Account {
            uid,
            gid: uid,
            home: std::env::var_os("HOME").map_or_else(|| "/".into(), PathBuf::from),
        });
    }
    let out = Command::new("getent")
        .args(["passwd", &uid.to_string()])
        .output()
        .map_err(|e| format!("getent: {e}"))?;
    parse_account(&String::from_utf8_lossy(&out.stdout), uid)
}

/// Whether the AUR step can run here: yay installed (or the test's fake).
pub fn has_yay() -> bool {
    test_yay().is_some() || (test_dir().is_none() && std::path::Path::new(YAY).exists())
}

pub fn has_flatpak() -> bool {
    test_flatpak().is_some() || (test_dir().is_none() && std::path::Path::new(FLATPAK).exists())
}

fn test_yay() -> Option<PathBuf> {
    test_dir().and(std::env::var_os("CORTETSU_UPDATE_TEST_YAY").map(PathBuf::from))
}

fn test_flatpak() -> Option<PathBuf> {
    test_dir().and(std::env::var_os("CORTETSU_UPDATE_TEST_FLATPAK").map(PathBuf::from))
}

/// A locale value safe to pass on (LANG=es_MX.UTF-8).
fn lang() -> String {
    std::env::var("LANG")
        .ok()
        .filter(|l| {
            l.chars()
                .all(|c| c.is_ascii_alphanumeric() || "_.@-".contains(c))
        })
        .unwrap_or_else(|| "C.UTF-8".into())
}

/// yay as `account`, AUR packages only (-Sua: the repositories are done),
/// with every menu answered and root only through `priv`.
fn yay_command(account: &Account) -> Command {
    let sudo = if test_dir().is_some() {
        std::env::current_exe().map_or_else(|_| HELPER.into(), |p| p.display().to_string())
    } else {
        HELPER.to_string()
    };
    let yay_args = [
        "-Sua",
        "--noconfirm",
        "--sudo",
        &sudo,
        "--sudoflags",
        bridge::SUDO_WORD,
        "--removemake",
        "--answerclean",
        "None",
        "--answerdiff",
        "None",
        "--answeredit",
        "None",
        "--answerupgrade",
        "None",
    ]
    .map(str::to_owned);
    // The socket arrives as stdin; the shell moves it to fd 3 and gives yay
    // /dev/null instead (std marks every other descriptor close-on-exec).
    let fd = bridge::FD;
    let fd_env = format!("{}={fd}", bridge::FD_ENV);
    let mut cmd = Command::new("/bin/sh");
    cmd.args(["-c", &format!("exec {fd}<&0 </dev/null; exec \"$@\""), "sh"]);
    match test_yay() {
        Some(fake) => {
            cmd.args(["/usr/bin/env", &fd_env]).arg(fake);
        }
        None => {
            // setpriv: the user's own groups, no root capability left, and
            // no_new_privs so nothing in a PKGBUILD can gain privileges
            // (sudo, setuid programs) on its own.
            cmd.arg("/usr/bin/setpriv")
                .arg(format!("--reuid={}", account.uid))
                .arg(format!("--regid={}", account.gid))
                .args(["--init-groups", "--no-new-privs", "--reset-env", "--"])
                // env changes directory as the user: root may not be allowed
                // into a home on FUSE or NFS.
                .arg("/usr/bin/env")
                .arg(format!("--chdir={}", account.home.display()))
                .args([&format!("LANG={}", lang()), &fd_env])
                .arg(YAY);
        }
    }
    if test_yay().is_some() {
        cmd.current_dir(&account.home);
    }
    cmd.args(yay_args);
    cmd
}

/// Runs yay for the AUR. `busy` is true while a pacman it asked for runs.
pub fn yay(
    account: &Account,
    stop: &Arc<AtomicBool>,
    busy: &Arc<AtomicBool>,
) -> Result<(), StepError> {
    let (ours, theirs) = UnixDatagram::pair().map_err(|e| e.to_string())?;
    let mut cmd = yay_command(account);
    cmd.stdin(Stdio::from(OwnedFd::from(theirs)));
    let server = Server {
        socket: ours,
        uid: account.uid,
        stop: Arc::clone(stop),
        busy: Arc::clone(busy),
        before: alpmops::installed()?,
    };
    supervise(cmd, stop, busy, Some(server), "yay")
}

/// `flatpak update` of the system installation, as root.
pub fn flatpak(stop: &Arc<AtomicBool>) -> Result<(), StepError> {
    let mut cmd = Command::new(test_flatpak().unwrap_or_else(|| FLATPAK.into()));
    cmd.args(["update", "--system", "-y", "--noninteractive"])
        .stdin(Stdio::null());
    supervise(cmd, stop, &Arc::default(), None, "flatpak")
}

/// Starts `cmd` in a process group of its own with its output in the log,
/// serves the bridge if any, and on a stop ends the group, once no pacman
/// is running. Ok only if it exits 0 and no stop was asked for.
fn supervise(
    mut cmd: Command,
    stop: &Arc<AtomicBool>,
    busy: &Arc<AtomicBool>,
    server: Option<Server>,
    name: &str,
) -> Result<(), StepError> {
    let (reader, writer) = std::io::pipe().map_err(|e| e.to_string())?;
    cmd.stdout(writer.try_clone().map_err(|e| e.to_string())?)
        .stderr(writer.try_clone().map_err(|e| e.to_string())?)
        .process_group(0);
    let mut child = cmd.spawn().map_err(|e| format!("{name}: {e}"))?;
    // The command keeps its copies of the pipe and the socket: drop them so
    // the pipe closes with the child's.
    drop(cmd);
    let drained = read_lines(reader);
    let done = Arc::new(AtomicBool::new(false));
    // The server keeps a writer for pacman's output; without one, ours goes
    // now, so the pipe closes when the child's copies do.
    let serving = match server {
        Some(server) => {
            let done = Arc::clone(&done);
            Some(thread::spawn(move || server.serve(writer, &done)))
        }
        None => {
            drop(writer);
            None
        }
    };
    let (status, signalled) = wait(&mut child, stop, busy);
    done.store(true, Ordering::Relaxed);
    // Joining the server is what guarantees no pacman runs past this point.
    if let Some(serving) = serving {
        let _ = serving.join();
    }
    // A daemon a PKGBUILD started may keep the pipe open: wait a moment for
    // the last lines, never for the pipe to close.
    let _ = drained.recv_timeout(Duration::from_secs(2));
    // A stop that arrived too late to end anything is not a cancel: the step
    // finished on its own.
    if signalled || (stop.load(Ordering::Relaxed) && status != Some(0)) {
        return Err(StepError::Cancelled);
    }
    match status {
        Some(0) => Ok(()),
        Some(code) => Err(format!("{name} terminó con el código {code}").into()),
        None => Err(format!("{name} terminó por una señal").into()),
    }
}

/// Waits for `child`; a stop ends its group (SIGTERM, then SIGKILL after
/// 15 s), but never while `busy`. Says whether it had to signal.
fn wait(child: &mut Child, stop: &AtomicBool, busy: &AtomicBool) -> (Option<i32>, bool) {
    let group = child.id();
    let mut signalled: Option<std::time::Instant> = None;
    loop {
        if let Ok(Some(status)) = child.try_wait() {
            return (status.code(), signalled.is_some());
        }
        if stop.load(Ordering::Relaxed) && !busy.load(Ordering::SeqCst) {
            match signalled {
                None => {
                    kill_group(group, "TERM");
                    signalled = Some(std::time::Instant::now());
                }
                Some(at) if at.elapsed() > Duration::from_secs(15) => kill_group(group, "KILL"),
                Some(_) => {}
            }
        }
        thread::sleep(Duration::from_millis(200));
    }
}

fn kill_group(group: u32, signal: &str) {
    let _ = Command::new("/usr/bin/kill")
        .args(["-s", signal, "--", &format!("-{group}")])
        .stderr(Stdio::null())
        .status();
}

/// Each line `reader` gives, without colours or progress-bar redraws, into
/// the log. The receiver hears once the pipe closes.
fn read_lines(mut reader: PipeReader) -> mpsc::Receiver<()> {
    let (tx, rx) = mpsc::channel();
    thread::spawn(move || {
        let mut pending = Vec::new();
        let mut buf = [0u8; 8192];
        while let Ok(n) = reader.read(&mut buf) {
            if n == 0 {
                break;
            }
            for &b in &buf[..n] {
                if b == b'\n' || b == b'\r' {
                    emit(&pending);
                    pending.clear();
                } else if pending.len() < 4096 {
                    pending.push(b);
                }
            }
        }
        emit(&pending);
        let _ = tx.send(());
    });
    rx
}

fn emit(bytes: &[u8]) {
    let line = logsink::strip_ansi(&String::from_utf8_lossy(bytes));
    let line = line.trim();
    if !line.is_empty() {
        logsink::step_line(line);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_a_user_from_passwd() {
        assert_eq!(
            parse_account("dilan:x:1000:1000::/home/dilan:/usr/bin/fish\n", 1000),
            Ok(Account {
                uid: 1000,
                gid: 1000,
                home: "/home/dilan".into()
            })
        );
        for (line, uid) in [
            ("root:x:0:0::/root:/bin/bash", 0),
            ("dilan:x:1000:1000::/home/dilan:/usr/bin/fish", 1001),
            ("nobody:x:65534:65534::relative:/usr/bin/nologin", 65534),
            ("", 1000),
            ("dilan:x:1000:1000:/home/dilan", 1000),
        ] {
            assert!(parse_account(line, uid).is_err(), "{line}");
        }
    }
}
