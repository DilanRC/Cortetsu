//! One signal to one process, named by PID and start time.
//!
//! `deliver` does it with the caller's own permissions and `ask` hands it to
//! the privileged helper (src/main.rs) over its socket. Both ends of the socket use
//! this file, so the protocol lives in one place: the request is one line,
//! `PID START_TICKS SIGNAL`, and the answer is one outcome word.

use rustix::{
    event::{PollFd, PollFlags, poll},
    io::Errno,
    process::{Pid, PidfdFlags, Signal, pidfd_open, pidfd_send_signal},
};
use std::{
    fs,
    io::{self, BufRead, BufReader, Read, Write},
    os::unix::net::{UnixDatagram, UnixStream},
    path::Path,
    time::Duration,
};

pub const SOCKET: &str = "/run/cortetsu-signal.sock";
/// The longest valid request is 38 bytes.
pub const MAX_LINE: u64 = 64;

/// Everything the helper can send. There is no way to name another signal.
const SIGNALS: [(&str, Signal); 5] = [
    ("INT", Signal::INT),
    ("TERM", Signal::TERM),
    ("KILL", Signal::KILL),
    ("STOP", Signal::STOP),
    ("CONT", Signal::CONT),
];

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Outcome {
    Sent,
    /// The kernel refused: the process belongs to someone else.
    Denied,
    Gone,
    /// The PID now names another process; it got nothing.
    Replaced,
    /// The process needs the privileged helper, and it did not answer.
    Unavailable,
    /// INT to PID 1: systemd reboots the machine when it gets it.
    Refused,
    Failed,
}

const OUTCOMES: [(Outcome, &str); 7] = [
    (Outcome::Sent, "sent"),
    (Outcome::Denied, "denied"),
    (Outcome::Gone, "gone"),
    (Outcome::Replaced, "replaced"),
    (Outcome::Unavailable, "unavailable"),
    (Outcome::Refused, "refused"),
    (Outcome::Failed, "failed"),
];

impl Outcome {
    pub fn name(self) -> &'static str {
        OUTCOMES
            .iter()
            .find(|(o, _)| *o == self)
            .map_or("failed", |(_, n)| n)
    }
    fn parse(word: &str) -> Option<Self> {
        OUTCOMES.iter().find(|(_, n)| *n == word).map(|(o, _)| *o)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Request {
    pub pid: i32,
    /// Start time in clock ticks since boot. With the PID it names one
    /// process: a reused PID gets a later start.
    pub start: u64,
    name: &'static str,
    signal: Signal,
}

impl Request {
    pub fn new(pid: i32, start: u64, signal: &str) -> Option<Self> {
        let (name, signal) = SIGNALS.iter().find(|(n, _)| *n == signal)?;
        (pid > 0).then_some(Self {
            pid,
            start,
            name,
            signal: *signal,
        })
    }
    /// `PID START_TICKS SIGNAL`, nothing before, between or after.
    pub fn parse(line: &str) -> Option<Self> {
        let digits = |s: &str| !s.is_empty() && s.bytes().all(|b| b.is_ascii_digit());
        let mut words = line.split(' ');
        let (pid, start, signal) = (words.next()?, words.next()?, words.next()?);
        if words.next().is_some() || !digits(pid) || !digits(start) {
            return None;
        }
        Self::new(pid.parse().ok()?, start.parse().ok()?, signal)
    }
    pub fn signal(&self) -> &'static str {
        self.name
    }
}

/// State letter and start time (fields 3 and 22 of /proc/PID/stat). The command name before it may itself hold
/// spaces and parentheses. Always the real /proc: a simulated tree must never
/// decide which process gets a signal.
pub fn state_and_start(pid: i32) -> Option<(char, u64)> {
    let stat = fs::read(format!("/proc/{pid}/stat")).ok()?;
    let stat = String::from_utf8_lossy(&stat);
    let mut fields = stat[stat.rfind(')')? + 1..].split_whitespace();
    let state = fields.next()?.chars().next()?;
    Some((state, fields.nth(18)?.parse().ok()?))
}

pub fn start_ticks(pid: i32) -> Option<u64> {
    state_and_start(pid).map(|(_, start)| start)
}

/// The process name for a log line: control characters would let a process
/// forge fields in the journal's own protocol.
pub fn process_name(pid: i32) -> String {
    let comm = fs::read(format!("/proc/{pid}/comm")).unwrap_or_default();
    let name: String = String::from_utf8_lossy(&comm)
        .trim_end_matches('\n')
        .chars()
        .map(|c| if c.is_control() { '?' } else { c })
        .collect();
    if name.is_empty() { "?".into() } else { name }
}

/// Waits for a process to end. False when it cannot know, or a signal came.
pub fn wait_end(pid: i32) -> bool {
    let Some(pid) = Pid::from_raw(pid) else {
        return false;
    };
    match pidfd_open(pid, PidfdFlags::empty()) {
        Ok(fd) => poll(&mut [PollFd::new(&fd, PollFlags::IN)], None).is_ok(),
        Err(error) => error == Errno::SRCH,
    }
}

/// Sends the signal with the caller's own permissions.
///
/// The pidfd is opened before the start time is read. If the start matches,
/// the pidfd is either that process or one that ended earlier, and signalling
/// an ended process reaches nobody: a reused PID can never get the signal.
///
/// The one request it turns down by itself is INT to PID 1. Here, and not in
/// the clients, so that neither they nor the helper can send it.
pub fn deliver(request: &Request) -> Outcome {
    if request.pid == 1 && request.signal == Signal::INT {
        return Outcome::Refused;
    }
    let Some(pid) = Pid::from_raw(request.pid) else {
        return Outcome::Failed;
    };
    let fd = match pidfd_open(pid, PidfdFlags::empty()) {
        Ok(fd) => fd,
        Err(Errno::SRCH) => return Outcome::Gone,
        Err(_) => return Outcome::Failed,
    };
    match start_ticks(request.pid) {
        None => return Outcome::Gone,
        Some(start) if start != request.start => return Outcome::Replaced,
        Some(_) => {}
    }
    match pidfd_send_signal(&fd, request.signal) {
        Ok(()) => Outcome::Sent,
        Err(Errno::PERM) => Outcome::Denied,
        Err(Errno::SRCH) => Outcome::Gone,
        Err(_) => Outcome::Failed,
    }
}

/// Hands the request to the privileged helper. systemd holds the socket and starts
/// the helper on the first connection.
pub fn ask(socket: &Path, request: &Request) -> io::Result<Outcome> {
    let mut stream = UnixStream::connect(socket)?;
    let limit = Some(Duration::from_secs(5));
    stream.set_read_timeout(limit)?;
    stream.set_write_timeout(limit)?;
    // A refused client may find the socket closed before it writes; the answer
    // is already waiting for it, and says why.
    let sent = writeln!(stream, "{} {} {}", request.pid, request.start, request.name);
    let line = read_line(&stream).map_err(|error| sent.err().unwrap_or(error))?;
    Outcome::parse(&line).ok_or_else(|| io::Error::other(format!("respuesta no válida: {line:?}")))
}

pub fn read_line(stream: &UnixStream) -> io::Result<String> {
    let mut line = String::new();
    BufReader::new(stream.take(MAX_LINE)).read_line(&mut line)?;
    match line.strip_suffix('\n') {
        Some(line) => Ok(line.to_string()),
        None => Err(io::ErrorKind::InvalidData.into()),
    }
}

/// Which way a signal went.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Via {
    Direct,
    Helper,
}

/// The whole path for a client: its own processes directly, and whatever the
/// kernel refuses through the helper. The helper logs what it does; the
/// direct ones are logged here.
pub fn send(socket: &Path, request: &Request) -> (Outcome, Via) {
    let name = process_name(request.pid);
    match deliver(request) {
        Outcome::Denied => (
            ask(socket, request).unwrap_or_else(|error| {
                eprintln!("cortetsu-signal: {}: {error}", socket.display());
                Outcome::Unavailable
            }),
            Via::Helper,
        ),
        outcome => {
            log(&line(request, &name, outcome, None));
            (outcome, Via::Direct)
        }
    }
}

pub fn line(request: &Request, name: &str, outcome: Outcome, asked_by: Option<u32>) -> String {
    let by = asked_by.map_or(String::new(), |uid| format!(" uid={uid}"));
    format!(
        "signal={} pid={} name={name} result={}{by}",
        request.name,
        request.pid,
        outcome.name()
    )
}

/// One line in the journal, over journald's own socket. Losing it (no
/// journald) never stops a signal. `message` holds no newlines.
pub fn log(message: &str) {
    if let Ok(socket) = UnixDatagram::unbound() {
        let _ = socket.set_nonblocking(true);
        let _ = socket.send_to(
            format!("PRIORITY=5\nSYSLOG_IDENTIFIER=cortetsu-signal\nMESSAGE={message}\n")
                .as_bytes(),
            "/run/systemd/journal/socket",
        );
    }
}
