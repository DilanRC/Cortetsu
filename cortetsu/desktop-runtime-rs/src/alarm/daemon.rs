//! The session-owned loop: settle, announce, sleep until the next alarm.
use super::core::*;
use super::notifier::*;
use super::*;
use crate::common::{Ticker, lock, now};
use std::{
    io::{Seek, SeekFrom, Write},
    sync::{Arc, mpsc},
    thread,
    time::{Duration, Instant},
};

/// How long a second daemon waits for the lock before giving up. The CLI's
/// `wake` takes the lock shared for an instant, and a daemon that is being
/// replaced is still releasing it: losing then must not mean exiting for good.
const LOCK_WAIT: Duration = Duration::from_secs(5);

fn installed_helper() -> PathBuf {
    PathBuf::from(env::var_os("HOME").unwrap_or_default()).join(".local/bin/cortetsu-alarm")
}
fn answer(key: &str) {
    let key = key.to_owned();
    let _ = mutate(move |s, time| match key.as_str() {
        "snooze" => snooze(s.clone(), DEFAULT_SNOOZE_MINUTES, time).or(Ok(s)),
        _ => Ok(dismiss(s)),
    });
}
/// The lock of the single daemon, waiting up to `LOCK_WAIT` for it. `None`:
/// another daemon holds it for real.
pub(super) fn take_lock(wait: Duration) -> Result<Option<std::fs::File>> {
    let until = Instant::now() + wait;
    loop {
        match lock(&sibling("alarm-daemon.lock"), true) {
            Ok(file) => return Ok(Some(file)),
            Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => {
                if Instant::now() >= until {
                    return Ok(None);
                }
                thread::sleep(Duration::from_millis(100));
            }
            Err(e) => return Err(e.into()),
        }
    }
}
pub(super) fn run() -> Result<i32> {
    let Some(mut guard) = take_lock(LOCK_WAIT)? else {
        return Ok(0);
    };
    let mut signals = signal_hook::iterator::Signals::new([signal_hook::consts::SIGUSR1])?;
    let (tx, rx) = mpsc::channel();
    let ticker = Ticker::new(tx.clone());
    let signal_tx = tx.clone();
    thread::spawn(move || {
        for _ in signals.forever() {
            if signal_tx.send(()).is_err() {
                break;
            }
        }
    });
    guard.seek(SeekFrom::Start(0))?;
    guard.set_len(0)?;
    writeln!(guard, "{}", std::process::id())?;
    guard.flush()?;
    let action_tx = tx.clone();
    let mut notifier = Notifier::new(Arc::new(move |key| {
        answer(key);
        let _ = action_tx.send(());
    }));
    loop {
        let wait = match pass(&mut notifier) {
            Ok(state) => {
                let mut wait = sleep_for(&state, now());
                if let Some(retry) = notifier.next_retry() {
                    wait = wait.min((retry - now()).max(0.25));
                }
                wait
            }
            Err(e) => {
                // An unreadable state file must not kill the daemon: look again soon.
                eprintln!("cortetsu-alarm: {e}");
                30.0
            }
        };
        ticker.arm(wait);
        if rx.recv().is_err() {
            break;
        }
        // Adopt a newly installed helper without a shell reload; same PID.
        let installed = installed_helper();
        if let Ok(running) = env::current_exe()
            && crate::pomodoro::replaced(&running, &installed)
        {
            use std::os::unix::process::CommandExt;
            drop(guard);
            let error = std::process::Command::new(&installed).arg("daemon").exec();
            return Err(error.into());
        }
    }
    Ok(0)
}
/// One pass: settle under the lock, announce outside it (a slow server must
/// not hold the CLI), mark what was delivered, close stale cards.
fn pass(notifier: &mut Notifier) -> Result<State> {
    let current = {
        let _l = lock(&sibling("alarm-state.lock"), false)?;
        settle(now())?
    };
    let (rang, lost) = notifier.announce(&current, now());
    let current = if rang.is_empty() && lost.is_empty() {
        current
    } else {
        let _l = lock(&sibling("alarm-state.lock"), false)?;
        let mut latest = settle(now())?;
        for r in latest.ringing.iter_mut() {
            r.notified |= rang.contains(&key(r));
        }
        for r in latest.missed.iter_mut() {
            r.notified |= lost.contains(&key(r));
        }
        json_save(&path(), &to_value(&latest))?;
        latest
    };
    notifier.close_stale(&current.ringing.iter().map(|r| r.id).collect());
    Ok(current)
}
