use fs2::FileExt;
use serde_json::Value;
use std::{
    env,
    fs::{self, File, OpenOptions},
    io::{self, Read, Write},
    os::unix::fs::{OpenOptionsExt, PermissionsExt},
    path::{Path, PathBuf},
    process::{Command, Output, Stdio},
    thread,
    time::{Duration, Instant, SystemTime, UNIX_EPOCH},
};

pub type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;
pub fn home() -> PathBuf {
    env::var_os("HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/"))
}
pub fn xdg(var: &str, fallback: &str) -> PathBuf {
    env::var_os(var)
        .filter(|s| !s.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home().join(fallback))
}
pub fn state() -> PathBuf {
    xdg("XDG_STATE_HOME", ".local/state").join("cortetsu")
}
pub fn config() -> PathBuf {
    xdg("XDG_CONFIG_HOME", ".config")
}
pub fn cache() -> PathBuf {
    xdg("XDG_CACHE_HOME", ".cache").join("cortetsu")
}
pub fn expand(path: &str) -> PathBuf {
    if path == "~" {
        home()
    } else if let Some(p) = path.strip_prefix("~/") {
        home().join(p)
    } else {
        PathBuf::from(path)
    }
}
pub fn now() -> f64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs_f64()
}
pub fn json_load(path: &Path, default: Value) -> Value {
    fs::read(path)
        .ok()
        .and_then(|b| serde_json::from_slice(&b).ok())
        .unwrap_or(default)
}
pub fn json_object(path: &Path) -> Result<Value> {
    let value = match fs::read(path) {
        Ok(bytes) => serde_json::from_slice(&bytes)?,
        Err(e) if e.kind() == io::ErrorKind::NotFound => serde_json::json!({}),
        Err(e) => return Err(e.into()),
    };
    if !value.is_object() {
        return Err(format!("{} must be a JSON object", path.display()).into());
    }
    Ok(value)
}
/// `preferences.json`, or what a new installation starts with: no integration
/// on, and the mark that tells the shell the file is not one from before the
/// switches (CortetsuConfig.integrationsRevision), which it would read as
/// seven of them on.
pub fn preferences_object(path: &Path) -> Result<Value> {
    let mut value = json_object(path)?;
    if !path.exists() {
        value["enabledIntegrations"] = serde_json::json!([]);
        value["integrationsRevision"] = serde_json::json!(2);
    }
    Ok(value)
}
pub fn atomic(path: &Path, data: &[u8], mode: u32) -> io::Result<()> {
    let parent = path
        .parent()
        .ok_or_else(|| io::Error::other("path has no parent"))?;
    fs::create_dir_all(parent)?;
    let nonce = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_nanos();
    let tmp = parent.join(format!(
        ".{}.{}.{}.tmp",
        path.file_name().unwrap_or_default().to_string_lossy(),
        std::process::id(),
        nonce
    ));
    let result = (|| {
        let mut f = OpenOptions::new()
            .write(true)
            .create_new(true)
            .mode(mode)
            .open(&tmp)?;
        f.write_all(data)?;
        f.sync_all()?;
        fs::set_permissions(&tmp, fs::Permissions::from_mode(mode))?;
        fs::rename(&tmp, path)?;
        File::open(parent)?.sync_all()
    })();
    if result.is_err() {
        let _ = fs::remove_file(&tmp);
    }
    result
}
pub fn json_save(path: &Path, value: &Value) -> Result<()> {
    let mut bytes = serde_json::to_vec_pretty(value)?;
    bytes.push(b'\n');
    atomic(path, &bytes, 0o600)?;
    Ok(())
}
pub fn lock(path: &Path, nonblock: bool) -> io::Result<File> {
    fs::create_dir_all(
        path.parent()
            .ok_or_else(|| io::Error::other("lock parent"))?,
    )?;
    let f = OpenOptions::new()
        .read(true)
        .write(true)
        .create(true)
        .truncate(false)
        .mode(0o600)
        .custom_flags(nix::libc::O_NOFOLLOW | nix::libc::O_CLOEXEC)
        .open(path)?;
    if nonblock {
        f.try_lock_exclusive()?
    } else {
        f.lock_exclusive()?
    }
    Ok(f)
}
pub fn emit(v: &Value) -> Result<()> {
    let mut out = io::stdout().lock();
    serde_json::to_writer(&mut out, v)?;
    out.write_all(b"\n")?;
    Ok(())
}
/// The loopback server a test names in `variable`: "http://127.0.0.1:PORT" and
/// nothing after it, so no request or token can be sent to another machine.
pub fn test_base(variable: &str) -> Option<String> {
    env::var(variable).ok().filter(|base| loopback(base))
}
fn loopback(base: &str) -> bool {
    base.strip_prefix("http://127.0.0.1:")
        .is_some_and(|port| port.parse::<u16>().is_ok())
}
/// `url`, or its path on the simulated server of the tests.
pub fn endpoint(variable: &str, url: &str) -> String {
    match test_base(variable) {
        Some(base) => format!("{base}/{}", url.splitn(4, '/').nth(3).unwrap_or("")),
        None => url.to_owned(),
    }
}
pub fn which(name: &str) -> Option<PathBuf> {
    let p = Path::new(name);
    if p.components().count() > 1 {
        return executable(p).then(|| p.to_path_buf());
    }
    env::split_paths(&env::var_os("PATH").unwrap_or_default())
        .map(|d| d.join(name))
        .find(|p| executable(p))
}
/// Also in ~/.local/bin, where some tools install themselves and that the PATH
/// of the shell may lack.
pub fn installed(name: &str) -> Option<PathBuf> {
    which(name)
        .or_else(|| Some(home().join(".local/bin").join(name)).filter(|path| executable(path)))
}
pub fn executable(p: &Path) -> bool {
    fs::metadata(p).is_ok_and(|m| m.is_file() && m.permissions().mode() & 0o111 != 0)
}
pub fn run(command: &mut Command, input: Option<&[u8]>, timeout: Duration) -> io::Result<Output> {
    command
        .stdin(if input.is_some() {
            Stdio::piped()
        } else {
            Stdio::null()
        })
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());
    let mut child = command.spawn()?;
    let stdout = child
        .stdout
        .take()
        .ok_or_else(|| io::Error::other("stdout unavailable"))?;
    let stderr = child
        .stderr
        .take()
        .ok_or_else(|| io::Error::other("stderr unavailable"))?;
    let reader = |stream: Box<dyn Read + Send>| {
        thread::spawn(move || {
            let mut bytes = Vec::new();
            let _ = stream.take(32 * 1024 * 1024).read_to_end(&mut bytes);
            bytes
        })
    };
    let out = reader(Box::new(stdout));
    let err = reader(Box::new(stderr));
    if let Some(bytes) = input
        && let Some(mut stream) = child.stdin.take()
        && let Err(e) = stream.write_all(bytes)
    {
        let _ = child.kill();
        let _ = child.wait();
        let _ = out.join();
        let _ = err.join();
        return Err(e);
    }
    let start = Instant::now();
    // A command that ends in milliseconds is noticed in milliseconds; one that
    // runs for seconds is polled at most every 50 ms instead of every 10.
    let mut pause = Duration::from_millis(1);
    let status = loop {
        if let Some(s) = child.try_wait()? {
            break s;
        }
        if start.elapsed() >= timeout {
            let _ = child.kill();
            let _ = child.wait();
            let _ = out.join();
            let _ = err.join();
            return Err(io::Error::new(io::ErrorKind::TimedOut, "command timed out"));
        }
        thread::sleep(pause);
        pause = (pause * 2).min(Duration::from_millis(50));
    };
    Ok(Output {
        status,
        stdout: out.join().unwrap_or_default(),
        stderr: err.join().unwrap_or_default(),
    })
}
/// Sleeps in poll(2) until `fd` is readable (a listener with a connection
/// waiting) or `wait` passes, whichever is first. Replaces a sleep loop that
/// woke the process 20 to 50 times a second to find nothing.
pub fn wait_readable(fd: &impl std::os::fd::AsFd, wait: Duration) {
    use nix::poll::{PollFd, PollFlags, PollTimeout, poll};
    let timeout = PollTimeout::try_from(wait).unwrap_or(PollTimeout::MAX);
    let mut fds = [PollFd::new(fd.as_fd(), PollFlags::POLLIN)];
    // An interrupting signal or an error just ends the wait: callers re-check.
    let _ = poll(&mut fds, timeout);
}
pub fn call(name: &str, args: &[&str], timeout: u64) -> io::Result<Output> {
    run(
        Command::new(name).args(args),
        None,
        Duration::from_secs(timeout),
    )
}
pub fn text(v: &Value) -> &str {
    v.as_str().unwrap_or("")
}
pub fn number(v: &Value) -> f64 {
    v.as_f64()
        .or_else(|| v.as_str().and_then(|s| s.parse().ok()))
        .unwrap_or(0.0)
}
pub fn integer(v: &Value, fallback: i64) -> i64 {
    match v {
        Value::Bool(b) => i64::from(*b),
        Value::Number(n) => n
            .as_i64()
            .or_else(|| n.as_f64().filter(|v| v.is_finite()).map(|v| v as i64))
            .unwrap_or(fallback),
        Value::String(s) => s.parse().unwrap_or(fallback),
        _ => fallback,
    }
}

/// Immutable generation resources. Explicit source mode is for checkout tools/tests.
pub fn resources() -> PathBuf {
    if let Some(root) = env::var_os("CORTETSU_RESOURCE_ROOT") {
        return PathBuf::from(root);
    }
    if let Some(root) = env::var_os("CORTETSU_REPO_ROOT") {
        return PathBuf::from(root).join("cortetsu");
    }
    let runtime = env::var_os("CORTETSU_RUNTIME_ROOT")
        .map(PathBuf::from)
        .unwrap_or_else(|| config().join("quickshell/cortetsu"));
    runtime
        .join("current")
        .canonicalize()
        .unwrap_or_else(|_| runtime.join("current"))
}

#[cfg(test)]
mod wait_tests {
    use super::*;
    use std::os::unix::net::{UnixListener, UnixStream};

    #[test]
    fn wait_readable_returns_on_a_connection_and_otherwise_at_the_deadline() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("s");
        let listener = UnixListener::bind(&path).unwrap();
        let quiet = Instant::now();
        wait_readable(&listener, Duration::from_millis(80));
        assert!(
            quiet.elapsed() >= Duration::from_millis(70),
            "waited for the deadline"
        );
        let _client = UnixStream::connect(&path).unwrap();
        let ready = Instant::now();
        wait_readable(&listener, Duration::from_secs(10));
        assert!(
            ready.elapsed() < Duration::from_secs(1),
            "a waiting connection ends the wait at once"
        );
        assert!(listener.accept().is_ok());
    }

    #[test]
    fn run_notices_a_fast_command_quickly_and_still_times_out() {
        let fast = Instant::now();
        let out = run(
            Command::new("true").stdin(Stdio::null()),
            None,
            Duration::from_secs(5),
        )
        .unwrap();
        assert!(out.status.success());
        assert!(fast.elapsed() < Duration::from_millis(500));
        let slow = run(
            Command::new("sleep").arg("5"),
            None,
            Duration::from_millis(150),
        );
        assert_eq!(slow.unwrap_err().kind(), io::ErrorKind::TimedOut);
    }
}

/// One pending wake-up for a daemon loop, on CLOCK_BOOTTIME (which counts the
/// time the machine is suspended, so a deadline that passes in s2idle fires
/// right after resume).
///
/// `arm` replaces the previous wake-up: a sleeper armed earlier finds a newer
/// generation when it wakes and sends nothing. Without that, every signal that
/// re-armed the loop left its own sleeper behind, and each of them sent a tick
/// when its time came: N signals meant N extra loop passes.
pub struct Ticker {
    tx: std::sync::mpsc::Sender<()>,
    generation: std::sync::Arc<std::sync::atomic::AtomicU64>,
}
impl Ticker {
    pub fn new(tx: std::sync::mpsc::Sender<()>) -> Self {
        Ticker {
            tx,
            generation: Default::default(),
        }
    }
    pub fn arm(&self, seconds: f64) {
        use std::sync::atomic::Ordering::SeqCst;
        let mine = self.generation.fetch_add(1, SeqCst) + 1;
        let generation = self.generation.clone();
        let tx = self.tx.clone();
        thread::spawn(move || {
            let t =
                nix::sys::time::TimeSpec::from_duration(Duration::from_secs_f64(seconds.max(0.0)));
            let _ = nix::time::clock_nanosleep(
                nix::time::ClockId::CLOCK_BOOTTIME,
                nix::time::ClockNanosleepFlags::empty(),
                &t,
            );
            if generation.load(SeqCst) == mine {
                let _ = tx.send(());
            }
        });
    }
}

#[cfg(test)]
mod ticker_tests {
    use super::*;
    #[test]
    fn ticker_wakes_the_loop() {
        let (tx, rx) = std::sync::mpsc::channel();
        Ticker::new(tx).arm(0.05);
        assert!(rx.recv_timeout(Duration::from_secs(2)).is_ok());
    }
    #[test]
    fn rearming_leaves_one_wakeup_not_one_per_signal() {
        let (tx, rx) = std::sync::mpsc::channel();
        let ticker = Ticker::new(tx);
        for _ in 0..25 {
            ticker.arm(0.1);
        }
        assert!(rx.recv_timeout(Duration::from_secs(2)).is_ok());
        thread::sleep(Duration::from_millis(300));
        assert_eq!(rx.try_iter().count(), 0, "stale sleepers must stay quiet");
    }
}

#[cfg(test)]
mod endpoint_tests {
    use super::*;

    #[test]
    fn a_test_base_is_a_loopback_port_and_nothing_else() {
        assert!(loopback("http://127.0.0.1:8080"));
        for base in [
            "",
            "https://example.org",
            "http://127.0.0.1",
            "http://127.0.0.1:80@example.org",
            "http://127.0.0.1:80.example.org",
            "http://127.0.0.1:80/path",
            "http://localhost:80",
        ] {
            assert!(!loopback(base), "{base}");
        }
    }

    #[test]
    fn without_a_test_base_the_url_is_the_service_own() {
        let url = "https://oauth2.googleapis.com/token?a=b/c";
        assert_eq!(endpoint("CORTETSU_NO_SUCH_BASE", url), url);
    }
}
