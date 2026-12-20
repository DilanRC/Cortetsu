//! A private session bus with a fake org.freedesktop.Notifications checks what
//! the alarm daemon says and how it answers a button, without the user's
//! session, a notification daemon or any sound.
use serde_json::{Value, json};
use std::{
    collections::HashMap,
    fs,
    io::{BufRead, BufReader},
    process::{Child, Command, Stdio},
    sync::{Arc, Mutex},
    thread,
    time::{Duration, Instant},
};
use tempfile::TempDir;
use zbus::{blocking::connection::Builder, zvariant::OwnedValue};

struct Guard(Child);
impl Drop for Guard {
    fn drop(&mut self) {
        let _ = self.0.kill();
        let _ = self.0.wait();
    }
}
#[derive(Clone, Debug)]
struct Sent {
    id: u32,
    summary: String,
    body: String,
    actions: Vec<String>,
    urgency: u8,
}
#[derive(Default)]
struct Log {
    sent: Vec<Sent>,
    closed: Vec<u32>,
}
struct Server(Arc<Mutex<Log>>);
#[zbus::interface(name = "org.freedesktop.Notifications")]
impl Server {
    #[allow(clippy::too_many_arguments)]
    fn notify(
        &self,
        _app: &str,
        _replaces: u32,
        _icon: &str,
        summary: &str,
        body: &str,
        actions: Vec<String>,
        hints: HashMap<String, OwnedValue>,
        _expire: i32,
    ) -> u32 {
        let mut log = self.0.lock().unwrap();
        let id = log.sent.len() as u32 + 40;
        let urgency = hints
            .get("urgency")
            .and_then(|v| u8::try_from(v).ok())
            .unwrap_or(1);
        log.sent.push(Sent {
            id,
            summary: summary.into(),
            body: body.into(),
            actions,
            urgency,
        });
        id
    }
    fn close_notification(&self, id: u32) {
        self.0.lock().unwrap().closed.push(id);
    }
}

struct Fixture {
    home: TempDir,
    _bus: Guard,
    address: String,
    log: Arc<Mutex<Log>>,
    server: zbus::blocking::Connection,
}
fn fixture() -> Fixture {
    let mut child = Command::new("dbus-daemon")
        .args(["--session", "--nofork", "--nopidfile", "--print-address=1"])
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .expect("dbus-daemon is required for protocol tests");
    let mut address = String::new();
    BufReader::new(child.stdout.take().unwrap())
        .read_line(&mut address)
        .unwrap();
    let address = address.trim().to_owned();
    let log = Arc::new(Mutex::new(Log::default()));
    let server = Builder::address(address.as_str())
        .unwrap()
        .name("org.freedesktop.Notifications")
        .unwrap()
        .serve_at("/org/freedesktop/Notifications", Server(log.clone()))
        .unwrap()
        .build()
        .unwrap();
    Fixture {
        home: TempDir::new().unwrap(),
        _bus: Guard(child),
        address,
        log,
        server,
    }
}
impl Fixture {
    fn command(&self, args: &[&str], bus: &str) -> Command {
        let mut c = Command::new(env!("CARGO_BIN_EXE_cortetsu-desktop-runtime"));
        c.arg("cortetsu-alarm")
            .args(args)
            .env("HOME", self.home.path())
            .env("XDG_STATE_HOME", self.home.path().join("state"))
            .env("DBUS_SESSION_BUS_ADDRESS", bus)
            .stdout(Stdio::null());
        c
    }
    fn state_path(&self) -> std::path::PathBuf {
        self.home.path().join("state/cortetsu/alarms.json")
    }
    fn state(&self) -> Value {
        fs::read(self.state_path())
            .ok()
            .and_then(|b| serde_json::from_slice(&b).ok())
            .unwrap_or(Value::Null)
    }
    fn write(&self, alarms: Value) {
        fs::create_dir_all(self.state_path().parent().unwrap()).unwrap();
        fs::write(self.state_path(), json!({"alarms":alarms}).to_string()).unwrap();
    }
    fn sent(&self) -> Vec<Sent> {
        self.log.lock().unwrap().sent.clone()
    }
}
/// An alarm that is `seconds_ago` late; the minute it lands on decides the
/// lateness, so tests use values far from the 10 minute grace line.
fn due(id: u32, seconds_ago: i64, label: &str) -> Value {
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_secs() as i64;
    let at = chrono::DateTime::from_timestamp(now - seconds_ago, 0)
        .unwrap()
        .with_timezone(&chrono::Local);
    json!({"id":id,"time":at.format("%H:%M").to_string(),"days":[1,2,3,4,5,6,7],"label":label,
        "enabled":true,"armedAt":(now - seconds_ago - 120) as f64})
}
fn wait(mut check: impl FnMut() -> bool, what: &str) {
    let until = Instant::now() + Duration::from_secs(8);
    while !check() {
        assert!(Instant::now() < until, "timed out: {what}");
        thread::sleep(Duration::from_millis(25));
    }
}

#[test]
fn ringing_alarm_is_announced_with_buttons_and_snooze_button_snoozes() {
    let f = fixture();
    f.write(json!([due(1, 20, "Despertar")]));
    let _daemon = Guard(f.command(&["daemon"], &f.address).spawn().unwrap());
    wait(|| !f.sent().is_empty(), "notification sent");
    let n = f.sent()[0].clone();
    assert!(n.summary.starts_with("Alarma "), "{}", n.summary);
    assert_eq!(n.body, "Despertar");
    assert_eq!(
        n.actions,
        ["snooze", "Posponer 9 min", "dismiss", "Descartar"]
    );
    assert_eq!(n.urgency, 2, "critical keeps the buttons on screen");
    wait(
        || f.state()["ringing"][0]["notified"] == true,
        "marked notified",
    );
    // announced once: more settles do not repeat it
    thread::sleep(Duration::from_millis(400));
    assert_eq!(f.sent().len(), 1);
    // the button
    f.server
        .emit_signal(
            None::<&str>,
            "/org/freedesktop/Notifications",
            "org.freedesktop.Notifications",
            "ActionInvoked",
            &(n.id, "snooze"),
        )
        .unwrap();
    wait(
        || {
            f.state()["ringing"] == json!([])
                && f.state()["alarms"][0]["snoozeUntil"]
                    .as_f64()
                    .unwrap_or(0.0)
                    > 0.0
        },
        "snoozed",
    );
    let until = f.state()["alarms"][0]["snoozeUntil"].as_f64().unwrap();
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_secs_f64();
    assert!((until - now - 540.0).abs() < 10.0, "{until}");
}

#[test]
fn dismiss_button_and_an_action_for_someone_elses_notification() {
    let f = fixture();
    f.write(json!([due(1, 20, "")]));
    let _daemon = Guard(f.command(&["daemon"], &f.address).spawn().unwrap());
    wait(|| !f.sent().is_empty(), "notification sent");
    assert_eq!(f.sent()[0].body, "Es la hora");
    // another application's notification with the same key must be ignored
    f.server
        .emit_signal(
            None::<&str>,
            "/org/freedesktop/Notifications",
            "org.freedesktop.Notifications",
            "ActionInvoked",
            &(9999u32, "dismiss"),
        )
        .unwrap();
    thread::sleep(Duration::from_millis(300));
    assert_eq!(f.state()["ringing"].as_array().unwrap().len(), 1);
    f.server
        .emit_signal(
            None::<&str>,
            "/org/freedesktop/Notifications",
            "org.freedesktop.Notifications",
            "ActionInvoked",
            &(f.sent()[0].id, "dismiss"),
        )
        .unwrap();
    wait(|| f.state()["ringing"] == json!([]), "dismissed");
    assert_eq!(f.state()["alarms"][0]["snoozeUntil"], 0.0);
}

#[test]
fn answering_from_the_cli_closes_the_card() {
    let f = fixture();
    f.write(json!([due(1, 20, "x")]));
    let _daemon = Guard(f.command(&["daemon"], &f.address).spawn().unwrap());
    wait(|| !f.sent().is_empty(), "notification sent");
    assert!(
        f.command(&["dismiss"], &f.address)
            .status()
            .unwrap()
            .success()
    );
    let id = f.sent()[0].id;
    wait(|| f.log.lock().unwrap().closed.contains(&id), "card closed");
}

#[test]
fn missed_alarm_is_announced_as_lost_without_buttons() {
    let f = fixture();
    f.write(json!([due(1, 3 * 3600, "Tren <b>1</b>")]));
    let _daemon = Guard(f.command(&["daemon"], &f.address).spawn().unwrap());
    wait(|| !f.sent().is_empty(), "notification sent");
    let n = f.sent()[0].clone();
    assert!(n.summary.starts_with("Alarma perdida "), "{}", n.summary);
    assert!(
        n.body.starts_with("Tren &lt;b&gt;1&lt;/b&gt;: "),
        "{}",
        n.body
    );
    assert!(n.actions.is_empty());
    assert_eq!(n.urgency, 1);
    wait(
        || f.state()["missed"][0]["notified"] == true,
        "marked notified",
    );
    assert_eq!(f.state()["ringing"], json!([]));
}

#[test]
fn no_notification_server_leaves_the_alarm_ringing_in_the_state() {
    let f = fixture();
    f.write(json!([due(1, 20, "x")]));
    let mut daemon = Guard(
        f.command(&["daemon"], "unix:path=/nonexistent/bus")
            .spawn()
            .unwrap(),
    );
    wait(
        || {
            f.state()["ringing"]
                .as_array()
                .is_some_and(|r| r.len() == 1)
        },
        "rings in the state",
    );
    thread::sleep(Duration::from_millis(500));
    assert!(
        daemon.0.try_wait().unwrap().is_none(),
        "the daemon survives a missing bus"
    );
    assert_eq!(f.state()["ringing"][0]["notified"], false);
    assert!(f.sent().is_empty());
}
