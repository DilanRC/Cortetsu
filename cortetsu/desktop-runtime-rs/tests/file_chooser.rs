//! Contract of the FileChooser portal backend on a private session bus, with a
//! fake shell answering over the helper's socket. Direct calls cover accept,
//! cancel, a silent shell, a shell that never acknowledges, `Request.Close`,
//! queueing, validation of the shell's answer and the missing shell. A last
//! test routes real xdg-desktop-portal 1.22 to the backend with the repo's
//! `.portal` and routing config. Every test skips when `dbus-daemon` is
//! missing; the xdg-desktop-portal one also when it is not installed.
use serde_json::{Value, json};
use std::collections::HashMap;
use std::{
    fs,
    io::{BufRead, BufReader, Write},
    os::unix::{fs::PermissionsExt, net::UnixStream},
    path::{Path, PathBuf},
    process::{Child, Command, Stdio},
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
        mpsc,
    },
    thread,
    time::{Duration, Instant},
};
use zbus::{
    blocking::{Connection, Proxy, connection::Builder, fdo::DBusProxy},
    zvariant::{DeserializeDict, ObjectPath, OwnedValue, SerializeDict, Type, Value as Variant},
};

const NAME: &str = "org.freedesktop.impl.portal.desktop.cortetsu";
const PATH: &str = "/org/freedesktop/portal/desktop";
const GTK: &str = "org.freedesktop.impl.portal.desktop.gtk";
const IFACE: &str = "org.freedesktop.impl.portal.FileChooser";
const SECS: Duration = Duration::from_secs(20);

type FilterTuple = (String, Vec<(u32, String)>);
type ChoiceTuple = (String, String, Vec<(String, String)>, String);

#[derive(SerializeDict, Type, Default, Clone)]
#[zvariant(signature = "a{sv}")]
struct Opts {
    handle_token: Option<String>,
    multiple: Option<bool>,
    filters: Option<Vec<FilterTuple>>,
    current_filter: Option<FilterTuple>,
    choices: Option<Vec<ChoiceTuple>>,
    current_name: Option<String>,
    current_folder: Option<Vec<u8>>,
    files: Option<Vec<Vec<u8>>>,
}

#[derive(DeserializeDict, Type, Debug, Default)]
#[zvariant(signature = "a{sv}")]
struct Res {
    uris: Option<Vec<String>>,
    choices: Option<Vec<(String, String)>>,
    current_filter: Option<FilterTuple>,
}

/// A stand-in for the GTK backend on the private bus. `hang` keeps the call
/// open until its `Request` is closed and then answers 2, like GTK.
struct GtkFake {
    hang: bool,
    calls: mpsc::Sender<String>,
}

struct GtkRequest(mpsc::Sender<()>);

#[zbus::interface(name = "org.freedesktop.impl.portal.Request")]
impl GtkRequest {
    fn close(&self) {
        let _ = self.0.send(());
    }
}

#[zbus::interface(name = "org.freedesktop.impl.portal.FileChooser")]
impl GtkFake {
    async fn open_file(
        &self,
        #[zbus(connection)] conn: &zbus::Connection,
        handle: ObjectPath<'_>,
        app_id: &str,
        _parent_window: &str,
        title: &str,
        _options: HashMap<String, OwnedValue>,
    ) -> (u32, HashMap<String, OwnedValue>) {
        let _ = self.calls.send(format!("{app_id}|{title}"));
        if self.hang {
            let (tx, rx) = mpsc::channel();
            let server = conn.object_server();
            server.at(&handle, GtkRequest(tx)).await.unwrap();
            let closed = blocking::unblock(move || rx.recv_timeout(SECS).is_ok()).await;
            let _ = server.remove::<GtkRequest, _>(&handle).await;
            return (if closed { 2 } else { 0 }, HashMap::new());
        }
        let uris = Variant::from(vec!["file:///from-gtk".to_owned()]);
        (
            0,
            HashMap::from([("uris".into(), OwnedValue::try_from(uris).unwrap())]),
        )
    }
}

fn script(path: &Path, body: &str) {
    fs::write(path, format!("#!/bin/sh\n{body}\n")).unwrap();
    fs::set_permissions(path, fs::Permissions::from_mode(0o755)).unwrap();
}

fn wait_for(what: &str, mut ready: impl FnMut() -> bool) {
    let start = Instant::now();
    while !ready() {
        assert!(start.elapsed() < SECS, "timed out waiting for {what}");
        thread::sleep(Duration::from_millis(20));
    }
}

struct Session {
    dir: tempfile::TempDir,
    address: String,
    children: Vec<Child>,
}

impl Drop for Session {
    fn drop(&mut self) {
        for child in self.children.iter_mut().rev() {
            let _ = child.kill();
            let _ = child.wait();
        }
    }
}

impl Session {
    /// A private bus whose only activatable services are the ones a test
    /// adds, so nothing of the real session can stand in for the helper.
    fn new() -> Option<Self> {
        if Command::new("dbus-daemon")
            .arg("--version")
            .stdout(Stdio::null())
            .status()
            .is_err()
        {
            eprintln!("skipped: dbus-daemon is not installed");
            return None;
        }
        let dir = tempfile::tempdir().unwrap();
        for sub in ["home", "run", "services", "data", "config"] {
            fs::create_dir_all(dir.path().join(sub)).unwrap();
        }
        fs::set_permissions(dir.path().join("run"), fs::Permissions::from_mode(0o700)).unwrap();
        let socket = dir.path().join("bus");
        let config = dir.path().join("bus.conf");
        fs::write(
            &config,
            format!(
                r#"<busconfig><type>session</type><listen>unix:path={}</listen>
<auth>EXTERNAL</auth><servicedir>{}</servicedir>
<policy context="default"><allow send_destination="*" eavesdrop="true"/><allow receive_sender="*"/><allow own="*"/></policy></busconfig>"#,
                socket.display(),
                dir.path().join("services").display()
            ),
        )
        .unwrap();
        let mut me = Self {
            address: format!("unix:path={}", socket.display()),
            dir,
            children: Vec::new(),
        };
        let mut bus = me.command("dbus-daemon");
        bus.arg(format!("--config-file={}", config.display()))
            .arg("--nofork");
        me.children.push(bus.stdout(Stdio::null()).spawn().unwrap());
        wait_for("the bus", || socket.exists());
        Some(me)
    }

    fn path(&self, sub: &str) -> PathBuf {
        self.dir.path().join(sub)
    }

    fn command(&self, program: impl AsRef<std::ffi::OsStr>) -> Command {
        let mut c = Command::new(program);
        c.env_clear()
            .env("PATH", std::env::var_os("PATH").unwrap())
            .env("DBUS_SESSION_BUS_ADDRESS", &self.address)
            .env("HOME", self.path("home"))
            .env("XDG_RUNTIME_DIR", self.path("run"))
            .env("XDG_DATA_HOME", self.path("data"))
            .env("XDG_CONFIG_HOME", self.path("config"))
            .env("XDG_DATA_DIRS", "/usr/share")
            .env("CORTETSU_SHELL_PATH", self.dir.path());
        c
    }

    fn client(&self) -> Connection {
        Builder::address(self.address.as_str())
            .unwrap()
            .method_timeout(SECS)
            .build()
            .unwrap()
    }

    fn has_owner(&self, name: &str) -> bool {
        DBusProxy::new(&self.client())
            .ok()
            .and_then(|p| p.name_has_owner(name.try_into().unwrap()).ok())
            .unwrap_or(false)
    }

    /// The fake `qs`: records which socket and token the helper hands the shell.
    fn qs(&self, body: &str) {
        script(&self.path("qs"), body);
    }

    fn recording_qs(&self) {
        let dir = self.dir.path().display();
        self.qs(&format!(
            "echo \"$@\" >> {dir}/qs-args\n[ \"$5\" = filechooser ] && [ \"$6\" = ping ] && echo ok\n[ \"$5\" = filechooser ] && [ \"$6\" = request ] && echo \"$7 $8\" >> {dir}/requests\nexit 0"
        ));
    }

    fn backend_command(&self, env: &[(&str, &str)]) -> Command {
        let mut c = self.command(env!("CARGO_BIN_EXE_cortetsu-desktop-runtime"));
        c.arg("cortetsu-file-chooser")
            .env("CORTETSU_QS_BIN", self.path("qs"))
            .env("CORTETSU_FILE_CHOOSER_IDLE_MS", "60000")
            .envs(env.iter().copied())
            .stderr(fs::File::create(self.path("backend.log")).unwrap());
        c
    }

    fn backend(&mut self, env: &[(&str, &str)]) {
        let child = self
            .backend_command(env)
            .stdout(Stdio::null())
            .spawn()
            .unwrap();
        self.children.push(child);
        wait_for("the backend name", || self.has_owner(NAME));
    }
}

/// One dialog as the shell sees it.
struct Dialog {
    request: Value,
    token: String,
    stream: UnixStream,
    reader: BufReader<UnixStream>,
}

impl Dialog {
    fn connect(line: &str) -> Self {
        let (socket, token) = line.split_once(' ').unwrap();
        let mode = fs::metadata(socket).unwrap().permissions().mode() & 0o777;
        assert_eq!(mode, 0o600, "socket must be private");
        let stream = UnixStream::connect(socket).unwrap();
        let mut reader = BufReader::new(stream.try_clone().unwrap());
        let mut text = String::new();
        reader.read_line(&mut text).unwrap();
        let request: Value = serde_json::from_str(&text).unwrap();
        assert_eq!(request["token"], token);
        Self {
            request,
            token: token.to_owned(),
            stream,
            reader,
        }
    }

    fn send(&mut self, mut line: Value) {
        line["token"] = json!(self.token);
        let _ = writeln!(self.stream, "{line}");
    }

    fn ack(&mut self) {
        self.send(json!({"event": "shown"}));
    }

    fn done(&mut self, mut line: Value) {
        line["event"] = json!("done");
        self.send(line);
    }

    /// True when the helper closed the dialog.
    fn closed_within(&mut self, limit: Duration) -> bool {
        self.reader.get_ref().set_read_timeout(Some(limit)).unwrap();
        let mut rest = String::new();
        matches!(self.reader.read_line(&mut rest), Ok(0))
    }
}

/// Plays the shell: `handler(n, dialog)` runs on its own thread for the n-th
/// request; the requests it saw come back on the receiver.
struct Shell(Arc<AtomicBool>);

impl Drop for Shell {
    fn drop(&mut self) {
        self.0.store(true, Ordering::Relaxed);
    }
}

fn shell(
    dir: PathBuf,
    handler: impl Fn(usize, &mut Dialog) + Send + Sync + 'static,
) -> (Shell, mpsc::Receiver<Value>) {
    let (tx, rx) = mpsc::channel();
    let stop = Arc::new(AtomicBool::new(false));
    let (flag, handler) = (stop.clone(), Arc::new(handler));
    thread::spawn(move || {
        let mut seen = 0;
        while !flag.load(Ordering::Relaxed) {
            let lines: Vec<String> = fs::read_to_string(dir.join("requests"))
                .map(|t| t.lines().map(str::to_owned).collect())
                .unwrap_or_default();
            while seen < lines.len() {
                let (line, n, tx, handler) =
                    (lines[seen].clone(), seen, tx.clone(), handler.clone());
                seen += 1;
                thread::spawn(move || {
                    let mut dialog = Dialog::connect(&line);
                    let _ = tx.send(dialog.request.clone());
                    handler(n, &mut dialog);
                });
            }
            thread::sleep(Duration::from_millis(10));
        }
    });
    (Shell(stop), rx)
}

fn call(conn: &Connection, method: &str, handle: &str, opts: Opts) -> (u32, Res) {
    let handle = ObjectPath::try_from(handle).unwrap();
    let reply = conn
        .call_method(
            Some(NAME),
            PATH,
            Some(IFACE),
            method,
            &(handle, "org.example.App", "wayland:x", "Título", opts),
        )
        .unwrap();
    reply.body().deserialize().unwrap()
}

fn text_file(s: &Session, name: &str) -> String {
    let path = s.path(name);
    fs::write(&path, "x").unwrap();
    path.to_string_lossy().into_owned()
}

fn filters() -> Opts {
    Opts {
        filters: Some(vec![
            ("Texto".into(), vec![(0, "*.txt".into())]),
            (
                "Imágenes".into(),
                vec![(0, "*.png".into()), (1, "image/jpeg".into())],
            ),
        ]),
        choices: Some(vec![(
            "enc".into(),
            "Codificación".into(),
            vec![
                ("u8".into(), "UTF-8".into()),
                ("l1".into(), "Latin-1".into()),
            ],
            "u8".into(),
        )]),
        current_folder: Some(b"/srv/privado-xyz\0".to_vec()),
        ..Opts::default()
    }
}

#[test]
fn open_file_returns_the_chosen_uri_choices_and_filter() {
    let Some(mut s) = Session::new() else { return };
    s.recording_qs();
    let file = text_file(&s, "a b.png");
    let picked = file.clone();
    let (_shell, requests) = shell(s.dir.path().to_owned(), move |_, d| {
        d.ack();
        d.done(json!({"accept": true, "paths": [&picked], "filter": 1, "choices": {"enc": "l1"}}));
    });
    s.backend(&[]);
    let (code, res) = call(
        &s.client(),
        "OpenFile",
        "/org/freedesktop/portal/desktop/request/1_9/a",
        filters(),
    );
    assert_eq!(code, 0, "{res:?}");
    let uris = res.uris.unwrap();
    assert_eq!(uris.len(), 1);
    assert!(
        uris[0].starts_with("file:///") && uris[0].ends_with("/a%20b.png"),
        "{uris:?}"
    );
    assert_eq!(res.choices.unwrap(), [("enc".to_owned(), "l1".to_owned())]);
    assert_eq!(res.current_filter.unwrap().0, "Imágenes");

    let request = requests.recv_timeout(SECS).unwrap();
    assert_eq!(request["method"], "open");
    assert_eq!(request["appId"], "org.example.App");
    assert_eq!(request["title"], "Título");
    assert_eq!(request["currentFolder"], "/srv/privado-xyz");
    assert_eq!(
        request["filters"][1]["patterns"][1],
        json!({"kind": "mime", "value": "image/jpeg"})
    );
    assert_eq!(request["choices"][0]["options"][1]["id"], "l1");
    assert!(
        request.get("parentWindow").is_none(),
        "no window id goes to the shell"
    );

    // Neither `qs ipc` nor the helper's stderr ever carries a path.
    let args = fs::read_to_string(s.path("qs-args")).unwrap();
    let log = fs::read_to_string(s.path("backend.log")).unwrap();
    for leak in [&file, "/srv/privado-xyz", "a b.png", "Título"] {
        assert!(
            !args.contains(leak) && !log.contains(leak),
            "leaked {leak}: {args}{log}"
        );
    }
    assert!(args.contains("ipc call filechooser request"));
    assert_eq!(
        fs::read_dir(s.path("run/cortetsu")).unwrap().count(),
        0,
        "socket removed"
    );
}

#[test]
fn cancel_is_response_one_and_save_files_are_made_unique() {
    let Some(mut s) = Session::new() else { return };
    s.recording_qs();
    fs::write(s.path("home/a.txt"), "").unwrap();
    let folder = s.path("home").to_string_lossy().into_owned();
    let (_shell, requests) = shell(s.dir.path().to_owned(), move |n, d| {
        d.ack();
        match n {
            0 => d.done(json!({"accept": false})),
            1 => d.done(json!({"accept": true, "paths": [&folder]})),
            _ => d.done(json!({"accept": true, "paths": [format!("{folder}/nuevo.txt")]})),
        }
    });
    s.backend(&[]);
    let conn = s.client();
    let handle = |n: u32| format!("/org/freedesktop/portal/desktop/request/1_9/r{n}");
    assert_eq!(call(&conn, "OpenFile", &handle(0), Opts::default()).0, 1);

    let files = Opts {
        files: Some(vec![b"a.txt\0".to_vec(), b"b.txt\0".to_vec()]),
        ..Opts::default()
    };
    let (code, res) = call(&conn, "SaveFiles", &handle(1), files);
    assert_eq!(code, 0);
    let tails: Vec<String> = res
        .uris
        .unwrap()
        .iter()
        .map(|u| u.rsplit('/').next().unwrap().to_owned())
        .collect();
    assert_eq!(
        tails,
        ["a%20(1).txt", "b.txt"],
        "an existing name is not overwritten"
    );

    let save = Opts {
        current_name: Some("../nota.txt".into()),
        ..Opts::default()
    };
    let (code, res) = call(&conn, "SaveFile", &handle(2), save);
    assert_eq!(code, 0);
    assert!(res.uris.unwrap()[0].ends_with("/nuevo.txt"));
    let seen: Vec<Value> = requests.try_iter().collect();
    assert_eq!(seen[1]["method"], "saveFiles");
    assert_eq!(seen[1]["files"], json!(["a.txt", "b.txt"]));
    assert_eq!(
        seen[2]["currentName"], ".._nota.txt",
        "a name is one component"
    );
}

#[test]
fn an_answer_outside_the_request_is_response_two() {
    let Some(mut s) = Session::new() else { return };
    s.recording_qs();
    let (_shell, _) = shell(s.dir.path().to_owned(), |n, d| {
        d.ack();
        match n {
            0 => d.done(json!({"accept": true, "paths": ["/no/such/file"]})),
            1 => d.done(json!({"accept": true, "paths": ["relativo", "/a/../b"]})),
            _ => d.done(json!({"accept": true, "paths": ["/etc/hostname", "/etc/passwd"]})),
        }
    });
    s.backend(&[]);
    let conn = s.client();
    for n in 0..3 {
        let handle = format!("/org/freedesktop/portal/desktop/request/1_9/v{n}");
        let (code, res) = call(&conn, "OpenFile", &handle, Opts::default());
        assert_eq!((code, res.uris), (2, None), "answer {n}");
    }
}

#[test]
fn a_silent_or_unacknowledging_shell_never_hangs_the_call() {
    let Some(mut s) = Session::new() else { return };
    s.recording_qs();
    let (_shell, _) = shell(s.dir.path().to_owned(), |n, d| {
        if n == 0 {
            // Alive but wedged: it never says it shows the dialog.
            assert!(d.closed_within(SECS));
        } else {
            d.ack();
            assert!(
                d.closed_within(SECS),
                "the helper closes the dialog on timeout"
            );
        }
    });
    s.backend(&[
        ("CORTETSU_FILE_CHOOSER_ACK_MS", "300"),
        ("CORTETSU_FILE_CHOOSER_TIMEOUT_MS", "600"),
    ]);
    let conn = s.client();
    let start = Instant::now();
    assert_eq!(
        call(
            &conn,
            "OpenFile",
            "/org/freedesktop/portal/desktop/request/1_9/n",
            Opts::default()
        )
        .0,
        2
    );
    assert!(
        start.elapsed() < Duration::from_secs(5),
        "no ack: {:?}",
        start.elapsed()
    );
    let start = Instant::now();
    assert_eq!(
        call(
            &conn,
            "SaveFile",
            "/org/freedesktop/portal/desktop/request/1_9/s",
            Opts::default()
        )
        .0,
        2
    );
    assert!(
        start.elapsed() < Duration::from_secs(5),
        "no answer: {:?}",
        start.elapsed()
    );
}

#[test]
fn without_a_shell_the_call_ends_with_two() {
    let Some(mut s) = Session::new() else { return };
    for body in ["exit 1", "echo 'Target not found.'\nexit 0"] {
        s.qs(body);
        if !s.has_owner(NAME) {
            s.backend(&[]);
        }
        let start = Instant::now();
        let (code, _) = call(
            &s.client(),
            "OpenFile",
            "/org/freedesktop/portal/desktop/request/1_9/x",
            Opts::default(),
        );
        assert_eq!(code, 2, "{body}");
        assert!(
            start.elapsed() < Duration::from_secs(4),
            "{body}: {:?}",
            start.elapsed()
        );
    }
}

#[test]
fn request_close_ends_the_dialog_and_the_call() {
    let Some(mut s) = Session::new() else { return };
    s.recording_qs();
    let (closed_tx, closed) = mpsc::channel();
    let (_shell, requests) = shell(s.dir.path().to_owned(), move |_, d| {
        d.ack();
        let _ = closed_tx.send(d.closed_within(SECS));
    });
    s.backend(&[]);
    let conn = s.client();
    let handle = "/org/freedesktop/portal/desktop/request/1_9/c";
    let caller = {
        let conn = conn.clone();
        thread::spawn(move || call(&conn, "OpenFile", handle, Opts::default()).0)
    };
    requests.recv_timeout(SECS).unwrap();
    conn.call_method(
        Some(NAME),
        handle,
        Some("org.freedesktop.impl.portal.Request"),
        "Close",
        &(),
    )
    .unwrap();
    assert_eq!(caller.join().unwrap(), 2);
    assert!(
        closed.recv_timeout(SECS).unwrap(),
        "the dialog saw the socket close"
    );
    // The Request object is gone once the call is over.
    assert!(
        conn.call_method(
            Some(NAME),
            handle,
            Some("org.freedesktop.impl.portal.Request"),
            "Close",
            &()
        )
        .is_err()
    );
}

#[test]
fn a_vanished_caller_closes_its_dialog() {
    let Some(mut s) = Session::new() else { return };
    if Command::new("gdbus")
        .arg("help")
        .stdout(Stdio::null())
        .status()
        .is_err()
    {
        eprintln!("skipped: gdbus is not installed");
        return;
    }
    s.recording_qs();
    let (closed_tx, closed) = mpsc::channel();
    let (_shell, requests) = shell(s.dir.path().to_owned(), move |_, d| {
        d.ack();
        let _ = closed_tx.send(d.closed_within(SECS));
    });
    s.backend(&[]);
    // A separate process is the caller, so killing it drops its connection.
    let mut caller = Command::new("gdbus")
        .args([
            "call",
            "--address",
            &s.address,
            "--dest",
            NAME,
            "--object-path",
            PATH,
        ])
        .args([
            "--method",
            "org.freedesktop.impl.portal.FileChooser.OpenFile",
        ])
        .args([
            "/org/freedesktop/portal/desktop/request/1_9/g",
            "app",
            "",
            "t",
            "{}",
        ])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .unwrap();
    requests.recv_timeout(SECS).unwrap();
    caller.kill().unwrap();
    let _ = caller.wait();
    assert!(
        closed.recv_timeout(SECS).unwrap(),
        "the dialog closed with its caller"
    );
}

#[test]
fn dialogs_are_shown_one_at_a_time_in_order() {
    let Some(mut s) = Session::new() else { return };
    s.recording_qs();
    let file = text_file(&s, "q.txt");
    let (order_tx, order) = mpsc::channel();
    let dir = s.dir.path().to_owned();
    let (_shell, _) = shell(s.dir.path().to_owned(), move |n, d| {
        let lines = fs::read_to_string(dir.join("requests"))
            .unwrap()
            .lines()
            .count();
        let _ = order_tx.send((n, lines));
        d.ack();
        thread::sleep(Duration::from_millis(400));
        let _ = order_tx.send((
            n,
            fs::read_to_string(dir.join("requests"))
                .unwrap()
                .lines()
                .count(),
        ));
        d.done(json!({"accept": true, "paths": [&file]}));
    });
    s.backend(&[]);
    let conn = s.client();
    let callers: Vec<_> = (0..3)
        .map(|n| {
            let conn = conn.clone();
            thread::spawn(move || {
                let handle = format!("/org/freedesktop/portal/desktop/request/1_9/q{n}");
                call(&conn, "OpenFile", &handle, Opts::default()).0
            })
        })
        .collect();
    let codes: Vec<u32> = callers.into_iter().map(|c| c.join().unwrap()).collect();
    assert_eq!(codes, [0, 0, 0]);
    // While a dialog is up, the next request has not been handed to the shell.
    for (n, lines) in order.try_iter() {
        assert_eq!(lines, n + 1, "dialog {n} saw {lines} requests");
    }
}

#[test]
fn the_helper_leaves_when_idle() {
    let Some(mut s) = Session::new() else { return };
    s.recording_qs();
    let file = text_file(&s, "i.txt");
    let (_shell, _) = shell(s.dir.path().to_owned(), move |_, d| {
        d.ack();
        d.done(json!({"accept": true, "paths": [&file]}));
    });
    s.backend(&[("CORTETSU_FILE_CHOOSER_IDLE_MS", "500")]);
    assert_eq!(
        call(
            &s.client(),
            "OpenFile",
            "/org/freedesktop/portal/desktop/request/1_9/i",
            Opts::default()
        )
        .0,
        0
    );
    wait_for("the idle exit", || !s.has_owner(NAME));
}

#[test]
fn the_helper_exits_with_its_bus() {
    let Some(mut s) = Session::new() else { return };
    s.recording_qs();
    s.backend(&[]);
    s.children[0].kill().unwrap();
    let helper = s.children.last_mut().unwrap();
    wait_for("the helper to follow its bus", || {
        helper.try_wait().unwrap().is_some()
    });
}

fn real_portal() -> Option<PathBuf> {
    let path = std::env::var_os("CORTETSU_TEST_XDP").map_or_else(
        || PathBuf::from("/usr/lib/xdg-desktop-portal"),
        PathBuf::from,
    );
    path.exists().then_some(path)
}

/// Real xdg-desktop-portal, the repo's `.portal`, service and routing file:
/// the frontend call reaches the backend, and the answer comes back as the
/// `Response` signal.
#[test]
fn xdg_desktop_portal_routes_file_chooser_to_the_backend() {
    let Some(xdp) = real_portal() else {
        eprintln!("skipped: xdg-desktop-portal is not installed");
        return;
    };
    let Some(mut s) = Session::new() else { return };
    s.recording_qs();
    let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../config/portal");
    let portals = s.path("data/xdg-desktop-portal/portals");
    fs::create_dir_all(&portals).unwrap();
    fs::copy(
        repo.join("cortetsu.portal"),
        portals.join("cortetsu.portal"),
    )
    .unwrap();
    fs::create_dir_all(s.path("config/xdg-desktop-portal")).unwrap();
    fs::copy(
        repo.join("hyprland-portals.conf"),
        s.path("config/xdg-desktop-portal/hyprland-portals.conf"),
    )
    .unwrap();
    // The activation file runs `$HOME/.local/bin/cortetsu-file-chooser`.
    fs::create_dir_all(s.path("home/.local/bin")).unwrap();
    let env: Vec<String> = [
        "CORTETSU_QS_BIN",
        "CORTETSU_SHELL_PATH",
        "CORTETSU_FILE_CHOOSER_IDLE_MS",
    ]
    .iter()
    .map(|k| {
        format!(
            "{k}={}",
            match *k {
                "CORTETSU_QS_BIN" => s.path("qs").display().to_string(),
                "CORTETSU_SHELL_PATH" => s.dir.path().display().to_string(),
                _ => "3000".into(),
            }
        )
    })
    .collect();
    script(
        &s.path("home/.local/bin/cortetsu-file-chooser"),
        &format!(
            "exec env {} {} cortetsu-file-chooser",
            env.join(" "),
            env!("CARGO_BIN_EXE_cortetsu-desktop-runtime")
        ),
    );
    let service =
        fs::read_to_string(repo.join("org.freedesktop.impl.portal.desktop.cortetsu.service"))
            .unwrap();
    fs::write(
        s.path("services/org.freedesktop.impl.portal.desktop.cortetsu.service"),
        service,
    )
    .unwrap();

    let file = text_file(&s, "r.txt");
    let (_shell, requests) = shell(s.dir.path().to_owned(), move |n, d| {
        d.ack();
        if n == 0 {
            d.done(json!({"accept": true, "paths": [&file]}));
        } else {
            d.done(json!({"accept": false}));
        }
    });
    let mut portal = s.command(xdp);
    portal
        .env("XDG_CURRENT_DESKTOP", "Hyprland")
        .stdout(Stdio::null())
        .stderr(Stdio::null());
    s.children.push(portal.spawn().unwrap());
    wait_for("xdg-desktop-portal", || {
        s.has_owner("org.freedesktop.portal.Desktop")
    });

    let conn = s.client();
    let unique = conn
        .unique_name()
        .unwrap()
        .as_str()
        .trim_start_matches(':')
        .replace('.', "_");
    let mut responses = Vec::new();
    for (n, method) in ["OpenFile", "SaveFile"].into_iter().enumerate() {
        let request = format!("/org/freedesktop/portal/desktop/request/{unique}/t{n}");
        let proxy = Proxy::new(
            &conn,
            "org.freedesktop.portal.Desktop",
            request.as_str(),
            "org.freedesktop.portal.Request",
        )
        .unwrap();
        let signals = proxy.receive_signal("Response").unwrap();
        let (tx, rx) = mpsc::channel();
        thread::spawn(move || {
            if let Some(signal) = signals.into_iter().next() {
                let _ = tx.send(signal.body().deserialize::<(u32, Res)>().unwrap());
            }
        });
        let opts = Opts {
            handle_token: Some(format!("t{n}")),
            ..filters()
        };
        conn.call_method(
            Some("org.freedesktop.portal.Desktop"),
            PATH,
            Some("org.freedesktop.portal.FileChooser"),
            method,
            &("", "Elegir", opts),
        )
        .unwrap();
        responses.push(rx.recv_timeout(SECS).expect("a Response signal"));
    }
    let (code, res) = &responses[0];
    assert_eq!(*code, 0, "{res:?}");
    assert!(res.uris.as_ref().unwrap()[0].ends_with("/r.txt"));
    assert_eq!(responses[1].0, 1, "a cancel reaches the app as response 1");
    let request = requests.recv_timeout(SECS).unwrap();
    assert_eq!(request["method"], "open");
    assert_eq!(request["filters"][0]["name"], "Texto");
}

fn gtk(s: &Session, hang: bool) -> (Connection, mpsc::Receiver<String>) {
    let (calls, seen) = mpsc::channel();
    let conn = Builder::address(s.address.as_str())
        .unwrap()
        .name(GTK)
        .unwrap()
        .serve_at(PATH, GtkFake { hang, calls })
        .unwrap()
        .build()
        .unwrap();
    (conn, seen)
}

fn uris(res: &Res) -> &[String] {
    res.uris.as_deref().unwrap_or_default()
}

#[test]
fn a_dead_shell_hands_the_call_to_gtk_and_a_live_one_does_not() {
    let Some(mut s) = Session::new() else { return };
    let (_gtk, gtk_calls) = gtk(&s, false);
    s.qs("exit 1");
    s.backend(&[]);
    let handle = "/org/freedesktop/portal/desktop/request/1_9/f";
    let (code, res) = call(&s.client(), "OpenFile", handle, Opts::default());
    assert_eq!(
        (code, uris(&res)),
        (0, ["file:///from-gtk".to_owned()].as_slice())
    );
    assert_eq!(
        gtk_calls.recv_timeout(SECS).unwrap(),
        "org.example.App|Título"
    );

    // The shell comes back: the next call is Cortetsu's and GTK hears nothing.
    s.recording_qs();
    let file = text_file(&s, "vivo.txt");
    let (_shell, _) = shell(s.dir.path().to_owned(), move |_, d| {
        d.ack();
        d.done(json!({"accept": true, "paths": [&file]}));
    });
    let handle = "/org/freedesktop/portal/desktop/request/1_9/g";
    let (code, res) = call(&s.client(), "SaveFile", handle, Opts::default());
    assert_eq!(code, 0);
    assert!(uris(&res)[0].ends_with("/vivo.txt"), "{res:?}");
    assert!(
        gtk_calls.try_recv().is_err(),
        "a live shell is never bypassed"
    );
}

#[test]
fn a_shell_that_does_not_confirm_shown_hands_the_call_to_gtk() {
    let Some(mut s) = Session::new() else { return };
    let (_gtk, gtk_calls) = gtk(&s, false);
    s.recording_qs();
    let (closed_tx, closed) = mpsc::channel();
    let (_shell, _) = shell(s.dir.path().to_owned(), move |_, d| {
        let _ = closed_tx.send(d.closed_within(SECS));
    });
    s.backend(&[("CORTETSU_FILE_CHOOSER_ACK_MS", "300")]);
    let handle = "/org/freedesktop/portal/desktop/request/1_9/n";
    let (code, res) = call(&s.client(), "OpenFile", handle, Opts::default());
    assert_eq!(
        (code, uris(&res)),
        (0, ["file:///from-gtk".to_owned()].as_slice())
    );
    gtk_calls.recv_timeout(SECS).unwrap();
    assert!(
        closed.recv_timeout(SECS).unwrap(),
        "the unanswered dialog is closed"
    );
}

#[test]
fn a_shell_without_the_target_falls_back_at_once() {
    let Some(mut s) = Session::new() else { return };
    let (_gtk, gtk_calls) = gtk(&s, false);
    s.qs("echo 'Target not found.'\nexit 0");
    s.backend(&[]);
    let start = Instant::now();
    let handle = "/org/freedesktop/portal/desktop/request/1_9/t";
    assert_eq!(call(&s.client(), "OpenFile", handle, Opts::default()).0, 0);
    assert!(gtk_calls.try_recv().is_ok() && start.elapsed() < Duration::from_secs(4));
}

#[test]
fn close_during_the_forward_reaches_the_gtk_request() {
    let Some(mut s) = Session::new() else { return };
    let (_gtk, gtk_calls) = gtk(&s, true);
    s.qs("exit 1");
    s.backend(&[]);
    let conn = s.client();
    let handle = "/org/freedesktop/portal/desktop/request/1_9/h";
    let caller = {
        let conn = conn.clone();
        thread::spawn(move || call(&conn, "OpenFile", handle, Opts::default()).0)
    };
    gtk_calls.recv_timeout(SECS).unwrap();
    let start = Instant::now();
    conn.call_method(
        Some(NAME),
        handle,
        Some("org.freedesktop.impl.portal.Request"),
        "Close",
        &(),
    )
    .unwrap();
    // GTK answers 2 only when its own Request was closed; 0 would mean its timeout.
    assert_eq!(caller.join().unwrap(), 2);
    assert!(
        start.elapsed() < Duration::from_secs(5),
        "{:?}",
        start.elapsed()
    );
}

#[test]
fn without_gtk_either_the_answer_is_two() {
    let Some(mut s) = Session::new() else { return };
    s.qs("exit 1");
    s.backend(&[]);
    let handle = "/org/freedesktop/portal/desktop/request/1_9/z";
    let start = Instant::now();
    assert_eq!(call(&s.client(), "OpenFile", handle, Opts::default()).0, 2);
    assert!(start.elapsed() < Duration::from_secs(4));
}
