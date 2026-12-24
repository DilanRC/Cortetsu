//! cortetsu-signal-helper UID [IDLE_SECONDS]
//!
//! The only part of Cortetsu that signals other users' processes. systemd
//! starts it, with CAP_KILL, when someone connects to its socket, which arrives as
//! standard input. It answers UID and nobody else (SO_PEERCRED, whatever the
//! socket's file mode says), sends one of five signals to one process and
//! logs it. It runs no command, opens no path it is given and reads nothing
//! but `PID START_TICKS SIGNAL`. With no client for a while it exits.

use cortetsu_signal::{Outcome, Request, deliver, line, log, process_name, read_line};
use rustix::{
    event::{PollFd, PollFlags, Timespec, poll},
    net::sockopt::socket_peercred,
};
use std::{
    io::{self, Write},
    os::{
        fd::AsFd,
        unix::net::{UnixListener, UnixStream},
    },
    process::ExitCode,
    time::{Duration, Instant},
};

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let parsed = match args.as_slice() {
        [uid] => uid.parse().ok().zip(Some(30)),
        [uid, idle] => uid.parse().ok().zip(idle.parse().ok()),
        _ => None,
    };
    let Some((uid, idle)) = parsed.filter(|(uid, _)| *uid != 0) else {
        eprintln!("usage: cortetsu-signal-helper UID [IDLE_SECONDS] (UID is not root)");
        return ExitCode::from(2);
    };
    match serve(uid, idle) {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("cortetsu-signal-helper: {error}");
            ExitCode::FAILURE
        }
    }
}

fn serve(uid: u32, idle: i64) -> io::Result<()> {
    let listener = UnixListener::from(io::stdin().as_fd().try_clone_to_owned()?);
    // A client that left between poll and accept must not block the exit.
    listener.set_nonblocking(true)?;
    let idle = Timespec {
        tv_sec: idle,
        tv_nsec: 0,
    };
    // Renewed while in use, so systemd can tell a paused helper from a busy
    // one (RuntimeMaxSec in the unit).
    let started = Instant::now();
    while started.elapsed() < Duration::from_secs(120) {
        // A connection that arrives after the timeout stays in systemd's
        // queue and starts the next instance.
        let mut ready = [PollFd::new(&listener, PollFlags::IN)];
        match poll(&mut ready, Some(&idle)) {
            Ok(0) => return Ok(()),
            Ok(_) => {}
            Err(rustix::io::Errno::INTR) => continue,
            Err(error) => return Err(error.into()),
        }
        match listener.accept() {
            Ok((stream, _)) => answer(stream, uid),
            Err(error)
                if matches!(
                    error.kind(),
                    io::ErrorKind::WouldBlock
                        | io::ErrorKind::Interrupted
                        | io::ErrorKind::ConnectionAborted
                ) => {}
            Err(error) => return Err(error),
        }
    }
    Ok(())
}

/// Whether the other end closed. Closing only its writing half does not count.
fn gone(stream: &UnixStream) -> bool {
    let mut state = [PollFd::new(stream, PollFlags::empty())];
    poll(&mut state, Some(&Timespec::default())).is_ok()
        && state[0].revents().contains(PollFlags::HUP)
}

/// One request per connection. A client that says nothing holds the helper
/// for a second at most.
fn answer(mut stream: UnixStream, uid: u32) {
    let limit = Some(Duration::from_secs(1));
    let ready = stream
        .set_nonblocking(false)
        .and_then(|()| stream.set_read_timeout(limit))
        .and_then(|()| stream.set_write_timeout(limit));
    let Ok(peer) = socket_peercred(&stream) else {
        return;
    };
    if ready.is_err() {
        return;
    }
    let peer = peer.uid.as_raw();
    if peer != uid {
        log(&format!("result=rejected uid={peer}"));
        let _ = stream.write_all(b"denied\n");
        return;
    }
    let outcome = match read_line(&stream).ok().as_deref().and_then(Request::parse) {
        // The client gave up (a helper that was paused meanwhile): it already
        // reported a failure, so a late signal would surprise.
        Some(_) if gone(&stream) => {
            log(&format!("result=abandoned uid={peer}"));
            return;
        }
        Some(request) => {
            let name = process_name(request.pid);
            let outcome = deliver(&request);
            log(&line(&request, &name, outcome, Some(peer)));
            outcome
        }
        None => {
            log(&format!("result=malformed uid={peer}"));
            Outcome::Failed
        }
    };
    let _ = stream.write_all(format!("{}\n", outcome.name()).as_bytes());
}
