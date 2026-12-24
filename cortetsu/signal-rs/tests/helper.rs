// The real helper binary behind a socket, as systemd starts it: the listening
// socket is its standard input. Targets are `sleep` children of the test.
use cortetsu_signal::{Outcome, Request, Via, ask, deliver, process_name, send, start_ticks};
use std::{
    io::{BufRead, BufReader, Read, Write},
    net::Shutdown,
    os::{
        fd::OwnedFd,
        unix::{
            net::{UnixListener, UnixStream},
            process::ExitStatusExt,
        },
    },
    path::PathBuf,
    process::{Child, Command, Stdio},
    sync::atomic::{AtomicU32, Ordering},
    thread,
    time::{Duration, Instant},
};

struct Helper {
    child: Child,
    socket: PathBuf,
}
impl Helper {
    fn start(uid: u32, idle: u32) -> Self {
        static NEXT: AtomicU32 = AtomicU32::new(0);
        let socket = std::env::temp_dir().join(format!(
            "cortetsu-signal-test-{}-{}.sock",
            std::process::id(),
            NEXT.fetch_add(1, Ordering::Relaxed)
        ));
        let _ = std::fs::remove_file(&socket);
        let listener = UnixListener::bind(&socket).unwrap();
        let child = Command::new(env!("CARGO_BIN_EXE_cortetsu-signal-helper"))
            .args([uid.to_string(), idle.to_string()])
            .stdin(Stdio::from(OwnedFd::from(listener)))
            .spawn()
            .unwrap();
        Self { child, socket }
    }
    fn raw(&self, request: &[u8]) -> String {
        let mut stream = UnixStream::connect(&self.socket).unwrap();
        stream
            .set_read_timeout(Some(Duration::from_secs(5)))
            .unwrap();
        // A rejected client may find the socket already closed.
        let _ = stream.write_all(request);
        let _ = stream.shutdown(Shutdown::Write);
        let mut answer = String::new();
        let _ = stream.read_to_string(&mut answer);
        answer
    }
}
impl Drop for Helper {
    fn drop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
        let _ = std::fs::remove_file(&self.socket);
    }
}

struct Target(Child);
impl Target {
    fn new() -> Self {
        // A test run from a background job inherits SIGINT ignored.
        let target = Self(
            Command::new("env")
                .args(["--default-signal=INT", "sleep", "60"])
                .spawn()
                .unwrap(),
        );
        let end = Instant::now() + Duration::from_secs(5);
        while process_name(target.pid()) != "sleep" {
            assert!(Instant::now() < end, "sleep did not start");
            thread::sleep(Duration::from_millis(1));
        }
        target
    }
    fn pid(&self) -> i32 {
        self.0.id() as i32
    }
    fn request(&self, signal: &str) -> Request {
        Request::new(self.pid(), start_ticks(self.pid()).unwrap(), signal).unwrap()
    }
    fn alive(&mut self) -> bool {
        thread::sleep(Duration::from_millis(50));
        self.0.try_wait().unwrap().is_none()
    }
    fn state(&self) -> char {
        let stat = std::fs::read_to_string(format!("/proc/{}/stat", self.pid())).unwrap();
        stat[stat.rfind(')').unwrap() + 2..].chars().next().unwrap()
    }
    fn reaches(&self, state: char) -> bool {
        let end = Instant::now() + Duration::from_secs(5);
        while Instant::now() < end {
            if self.state() == state {
                return true;
            }
            thread::sleep(Duration::from_millis(2));
        }
        false
    }
}
impl Drop for Target {
    fn drop(&mut self) {
        let _ = self.0.kill();
        let _ = self.0.wait();
    }
}

fn my_uid() -> u32 {
    rustix::process::getuid().as_raw()
}

#[test]
fn the_five_signals_reach_the_process() {
    let helper = Helper::start(my_uid(), 30);
    for (signal, number) in [("TERM", 15), ("INT", 2), ("KILL", 9)] {
        let mut target = Target::new();
        assert_eq!(
            ask(&helper.socket, &target.request(signal)).unwrap(),
            Outcome::Sent
        );
        assert_eq!(target.0.wait().unwrap().signal(), Some(number), "{signal}");
    }
    let target = Target::new();
    assert_eq!(
        ask(&helper.socket, &target.request("STOP")).unwrap(),
        Outcome::Sent
    );
    assert!(target.reaches('T'), "STOP pauses");
    assert_eq!(
        ask(&helper.socket, &target.request("CONT")).unwrap(),
        Outcome::Sent
    );
    assert!(target.reaches('S'), "CONT resumes");
}

#[test]
fn a_request_nobody_waits_for_is_dropped() {
    let helper = Helper::start(my_uid(), 30);
    let pause = |signal| {
        let pid = helper.child.id() as i32;
        let request = Request::new(pid, start_ticks(pid).unwrap(), signal).unwrap();
        assert_eq!(deliver(&request), Outcome::Sent);
    };
    let mut target = Target::new();
    pause("STOP");
    let mut client = UnixStream::connect(&helper.socket).unwrap();
    let start = start_ticks(target.pid()).unwrap();
    writeln!(client, "{} {start} KILL", target.pid()).unwrap();
    // shutdown and not only drop: a process another test is launching holds a
    // copy of every descriptor until it executes.
    client.shutdown(Shutdown::Both).unwrap();
    drop(client);
    pause("CONT");
    // The next client is served, after the abandoned one.
    let mut other = Target::new();
    let request = other.request("KILL");
    assert_eq!(ask(&helper.socket, &request).unwrap(), Outcome::Sent);
    other.0.wait().unwrap();
    assert!(target.alive(), "a signal arrived after its client gave up");
}

#[test]
fn another_uid_is_rejected() {
    let helper = Helper::start(my_uid() + 1, 30);
    let mut target = Target::new();
    assert_eq!(
        ask(&helper.socket, &target.request("KILL")).unwrap(),
        Outcome::Denied
    );
    assert!(target.alive(), "a rejected client signals nobody");
}

#[test]
fn root_is_never_the_allowed_uid() {
    for args in [&["0"][..], &[], &["dilan"], &["1000", "30", "x"]] {
        let status = Command::new(env!("CARGO_BIN_EXE_cortetsu-signal-helper"))
            .args(args)
            .stdin(Stdio::null())
            .stderr(Stdio::null())
            .status()
            .unwrap();
        assert_eq!(status.code(), Some(2), "{args:?}");
    }
}

#[test]
fn anything_but_the_five_signals_is_refused() {
    let helper = Helper::start(my_uid(), 30);
    let mut target = Target::new();
    let (pid, start) = (target.pid(), start_ticks(target.pid()).unwrap());
    for request in [
        format!("{pid} {start} HUP\n"),
        format!("{pid} {start} SIGKILL\n"),
        format!("{pid} {start} 9\n"),
        format!("{pid} {start} KILL extra\n"),
        format!("{pid} {start} KILL"),
        format!("-{pid} {start} KILL\n"),
        format!("+{pid} {start} KILL\n"),
        format!("0 {start} KILL\n"),
        format!("{pid} KILL\n"),
        // Valid but for its length.
        format!("{pid:0>80} {start} KILL\n"),
        "\n".into(),
    ] {
        let answer = helper.raw(request.as_bytes());
        assert_eq!(answer, "failed\n", "{request:?}");
    }
    assert!(target.alive(), "a refused request signals nobody");
    assert_eq!(Request::new(pid, start, "HUP"), None);
}

#[test]
fn a_reused_pid_gets_no_signal() {
    let helper = Helper::start(my_uid(), 30);
    let mut target = Target::new();
    let start = start_ticks(target.pid()).unwrap();
    for other in [start - 1, start + 1] {
        let request = Request::new(target.pid(), other, "KILL").unwrap();
        assert_eq!(ask(&helper.socket, &request).unwrap(), Outcome::Replaced);
        assert_eq!(deliver(&request), Outcome::Replaced);
    }
    assert!(target.alive(), "the newcomer survives");
}

// A start time that is not PID 1's: if the refusal is missing the answer is
// `replaced`, and nothing is ever sent to it.
#[test]
fn int_to_pid_1_is_refused_and_nothing_else_is() {
    let helper = Helper::start(my_uid(), 30);
    for signal in ["INT", "TERM", "KILL", "STOP", "CONT"] {
        let request = Request::new(1, u64::MAX, signal).unwrap();
        let expected = if signal == "INT" {
            Outcome::Refused
        } else {
            Outcome::Replaced
        };
        assert_eq!(deliver(&request), expected, "{signal}");
        assert_eq!(ask(&helper.socket, &request).unwrap(), expected, "{signal}");
    }
}

#[test]
fn a_process_that_ended_is_gone() {
    let helper = Helper::start(my_uid(), 30);
    let mut target = Target::new();
    let request = target.request("TERM");
    target.0.kill().unwrap();
    target.0.wait().unwrap();
    assert_eq!(ask(&helper.socket, &request).unwrap(), Outcome::Gone);
    assert_eq!(deliver(&request), Outcome::Gone);
}

#[test]
fn a_silent_client_does_not_block_the_next_one() {
    let helper = Helper::start(my_uid(), 30);
    let _silent = UnixStream::connect(&helper.socket).unwrap();
    let mut target = Target::new();
    assert_eq!(
        ask(&helper.socket, &target.request("TERM")).unwrap(),
        Outcome::Sent
    );
    target.0.wait().unwrap();
}

#[test]
fn the_helper_leaves_when_idle() {
    let mut helper = Helper::start(my_uid(), 1);
    let end = Instant::now() + Duration::from_secs(5);
    while Instant::now() < end {
        if let Some(status) = helper.child.try_wait().unwrap() {
            assert!(status.success());
            return;
        }
        thread::sleep(Duration::from_millis(20));
    }
    panic!("the helper stays with nobody to answer");
}

// Only what the kernel refuses goes to the helper. PID 1 is the one process
// of another user every machine has; CONT does nothing to it.
#[test]
fn only_a_refused_signal_is_handed_over() {
    if my_uid() == 0 {
        return;
    }
    let path = std::env::temp_dir().join(format!("cortetsu-signal-fake-{}", std::process::id()));
    let _ = std::fs::remove_file(&path);
    let missing = path.with_extension("missing");
    let mut own = Target::new();
    assert_eq!(
        send(&missing, &own.request("TERM")),
        (Outcome::Sent, Via::Direct)
    );
    own.0.wait().unwrap();

    let start = start_ticks(1).unwrap();
    let request = Request::new(1, start, "CONT").unwrap();
    assert_eq!(
        send(&missing, &request),
        (Outcome::Unavailable, Via::Helper)
    );
    let listener = UnixListener::bind(&path).unwrap();
    let server = thread::spawn(move || {
        let (mut stream, _) = listener.accept().unwrap();
        let mut line = String::new();
        BufReader::new(&stream).read_line(&mut line).unwrap();
        stream.write_all(b"sent\n").unwrap();
        line
    });
    assert_eq!(send(&path, &request), (Outcome::Sent, Via::Helper));
    assert_eq!(server.join().unwrap(), format!("1 {start} CONT\n"));
    std::fs::remove_file(&path).unwrap();
}
