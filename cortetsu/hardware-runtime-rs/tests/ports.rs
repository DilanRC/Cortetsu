mod common;
use common::*;
use serde_json::Value;
use std::{
    fs,
    io::{Read, Write},
    os::unix::{fs::symlink, net::UnixListener},
    path::Path,
    process::Command,
};

// F5 H-3: the --ports probe on captured /proc/net tables. CORTETSU_PROCFS_ROOT
// points at a temporary tree: net/ from the fixtures (their uid column 1000 is
// rewritten to the test user's) and one process dir whose fd/ links hold two
// of the sockets. Nothing reads the real /proc.
fn fixture(name: &str) -> String {
    fs::read_to_string(
        Path::new(env!("CARGO_MANIFEST_DIR"))
            .join("tests/fixtures/ports")
            .join(name),
    )
    .unwrap()
}
fn mine(table: &str, uid: u32) -> String {
    table
        .lines()
        .map(|line| {
            let mut f: Vec<&str> = line.split_whitespace().collect();
            let uid = uid.to_string();
            if f.get(7) == Some(&"1000") {
                f[7] = &uid;
            }
            f.join(" ")
        })
        .collect::<Vec<_>>()
        .join("\n")
}
fn tree(t: &tempfile::TempDir, tables: &[&str]) -> std::path::PathBuf {
    let proc = t.path().join("proc");
    fs::create_dir_all(proc.join("net")).unwrap();
    let uid = nix::unistd::Uid::current().as_raw();
    for name in tables {
        fs::write(proc.join("net").join(name), mine(&fixture(name), uid)).unwrap();
    }
    proc
}
fn hold(proc: &Path, pid: u32, comm: &str, start: u64, inodes: &[u64]) {
    let fd = proc.join(pid.to_string()).join("fd");
    fs::create_dir_all(&fd).unwrap();
    fs::write(proc.join(pid.to_string()).join("comm"), format!("{comm}\n")).unwrap();
    // proc(5): after "(comm)" the state is field 0 and the start time field 19.
    fs::write(
        proc.join(pid.to_string()).join("stat"),
        format!("{pid} ({comm}) S{} {start} 0 0 0\n", " 0".repeat(18)),
    )
    .unwrap();
    for (i, inode) in inodes.iter().enumerate() {
        symlink(format!("socket:[{inode}]"), fd.join((i + 3).to_string())).unwrap();
    }
    // A non-socket fd must not confuse the scan.
    symlink("/dev/null", fd.join("0")).unwrap();
}
fn probe(t: &tempfile::TempDir, proc: &Path) -> (Value, i32) {
    let out = Command::new(env!("CARGO_BIN_EXE_cortetsu-hardware-runtime"))
        .args(["cortetsu-hardware-probe", "--ports"])
        .env("HOME", t.path())
        .env("CORTETSU_PROCFS_ROOT", proc)
        .env(
            "CORTETSU_SERVICES_FILE",
            Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/ports/services"),
        )
        .output()
        .unwrap();
    (
        serde_json::from_slice(&out.stdout).unwrap(),
        out.status.code().unwrap(),
    )
}

#[test]
fn lists_every_family_exposed_first_with_my_processes_named() {
    let t = setup();
    let proc = tree(&t, &["tcp", "tcp6", "udp", "udp6"]);
    hold(&proc, 4242, "python3", 987654, &[50001, 50021]);
    hold(&proc, 4300, "node", 123, &[50003]);
    let (v, code) = probe(&t, &proc);
    assert_eq!(code, 0);
    let ports = v["ports"].as_array().unwrap();
    let endpoints: Vec<&str> = ports
        .iter()
        .map(|p| p["endpoint"].as_str().unwrap())
        .collect();
    assert_eq!(
        endpoints[0], "0.0.0.0:22",
        "all-interface listeners come first: {endpoints:?}"
    );
    for must in [
        "[::]:22",
        "[::1]:631",
        "[::ffff:192.168.1.5]:9000",
        "[2001:db8::5]:7088",
        "192.168.1.5:8000",
        "[fe80::1]:546",
    ] {
        assert!(
            endpoints.contains(&must),
            "{must} missing from {endpoints:?}"
        );
    }
    // Established TCP and connected UDP are not listeners.
    assert!(!endpoints.contains(&"192.168.1.5:44"), "{endpoints:?}");
    let last_exposed = ports
        .iter()
        .rposition(|p| p["scope"] != "loopback")
        .unwrap();
    let first_loop = ports.iter().position(|p| p["scope"] == "loopback").unwrap();
    assert!(last_exposed < first_loop);
    let by = |e: &str, proto: &str| {
        ports
            .iter()
            .find(|p| p["endpoint"] == e && p["proto"] == proto)
            .unwrap()
    };
    let web = by("127.0.0.1:8080", "tcp");
    assert_eq!(
        (
            web["owner"].as_str(),
            web["pid"].as_u64(),
            web["process"].as_str()
        ),
        (Some("self"), Some(4242), Some("python3"))
    );
    assert_eq!(by("192.168.1.5:8000", "tcp")["process"], "node");
    // PID and start time name one process; a reused PID has a later start.
    assert_eq!(web["start_ticks"], 987654);
    assert_eq!(by("192.168.1.5:8000", "tcp")["start_ticks"], 123);
    assert_eq!(by("0.0.0.0:22", "tcp")["service"], "ssh");
    assert_eq!(by("0.0.0.0:22", "tcp")["owner"], "system");
    assert_eq!(by("0.0.0.0:5353", "udp")["service"], "mdns");
    // Mine by uid, held by no process of mine: reported as such, no PID.
    assert_eq!(by("127.0.0.1:80", "tcp")["owner"], "unknown");
    assert!(by("127.0.0.1:80", "tcp")["pid"].is_null());
    assert_eq!(v["truncated"], false);
}

#[test]
fn a_missing_ipv6_table_is_fine_and_no_table_is_an_error() {
    let t = setup();
    let proc = tree(&t, &["tcp", "udp"]);
    let (v, code) = probe(&t, &proc);
    assert_eq!(code, 0);
    assert!(
        v["ports"]
            .as_array()
            .unwrap()
            .iter()
            .all(|p| p["family"] == "ipv4")
    );
    let empty = t.path().join("empty");
    fs::create_dir_all(&empty).unwrap();
    let (v, code) = probe(&t, &empty);
    assert_eq!(code, 1);
    assert!(v["error"].is_string());
    assert_eq!(v["ports"].as_array().unwrap().len(), 0);
}

#[test]
fn a_missing_services_file_only_drops_the_names() {
    let t = setup();
    let proc = tree(&t, &["tcp"]);
    let out = Command::new(env!("CARGO_BIN_EXE_cortetsu-hardware-runtime"))
        .args(["cortetsu-hardware-probe", "--ports"])
        .env("HOME", t.path())
        .env("CORTETSU_PROCFS_ROOT", &proc)
        .env("CORTETSU_SERVICES_FILE", t.path().join("nope"))
        .output()
        .unwrap();
    let v: Value = serde_json::from_slice(&out.stdout).unwrap();
    assert!(out.status.success());
    assert!(
        v["ports"]
            .as_array()
            .unwrap()
            .iter()
            .all(|p| p["service"].is_null())
    );
}

// A daemon that answers one request with `answer` and hands back what it was
// asked; `comm` is the program the PID file points at.
struct Daemon {
    listener: UnixListener,
    dir: std::path::PathBuf,
}
fn daemon(t: &tempfile::TempDir, proc: &Path, comm: &str) -> Daemon {
    fs::create_dir_all(proc.join("777")).unwrap();
    fs::write(proc.join("777/comm"), format!("{comm}\n")).unwrap();
    fs::write(t.path().join("docker.pid"), "777").unwrap();
    Daemon {
        listener: UnixListener::bind(t.path().join("docker.sock")).unwrap(),
        dir: t.path().into(),
    }
}
impl Daemon {
    fn ask(&self, proc: &Path, args: &[&str], answer: &'static str) -> (Value, Option<String>) {
        self.listener.set_nonblocking(true).unwrap();
        let listener = self.listener.try_clone().unwrap();
        let (done, over) = std::sync::mpsc::channel::<()>();
        let serve = std::thread::spawn(move || {
            loop {
                if let Ok((mut client, _)) = listener.accept() {
                    client.set_nonblocking(false).unwrap();
                    let mut asked = [0u8; 512];
                    let n = client.read(&mut asked).unwrap();
                    client.write_all(answer.as_bytes()).unwrap();
                    return Some(String::from_utf8_lossy(&asked[..n]).into_owned());
                }
                if over
                    .recv_timeout(std::time::Duration::from_millis(5))
                    .is_ok()
                {
                    return None;
                }
            }
        });
        let out = Command::new(env!("CARGO_BIN_EXE_cortetsu-hardware-runtime"))
            .arg("cortetsu-hardware-probe")
            .args(args)
            .env("HOME", &self.dir)
            .env("CORTETSU_PROCFS_ROOT", proc)
            .env("CORTETSU_DOCKER_PIDFILE", self.dir.join("docker.pid"))
            .env("CORTETSU_DOCKER_SOCKET", self.dir.join("docker.sock"))
            .output()
            .unwrap();
        let _ = done.send(());
        (
            serde_json::from_slice(&out.stdout).unwrap_or(Value::Null),
            serve.join().unwrap(),
        )
    }
}
const CONTAINERS: &str = concat!(
    "HTTP/1.0 200 OK\r\nContent-Type: application/json\r\n\r\n",
    r#"[{"Id":"aa","Names":["/tienda-web-1"],"Image":"nginx:1.29","Labels":{"com.docker.compose.project":"tienda","com.docker.compose.project.working_dir":"/home/x/tienda"},"#,
    r#""Ports":[{"IP":"0.0.0.0","PrivatePort":80,"PublicPort":22,"Type":"tcp"},{"PrivatePort":443,"Type":"tcp"},{"IP":"127.0.0.1","PrivatePort":80,"PublicPort":8080,"Type":"tcp"}]}]"#
);

#[test]
fn a_published_port_names_its_container_and_a_process_its_repository() {
    let t = setup();
    let proc = tree(&t, &["tcp", "tcp6"]);
    hold(&proc, 4242, "python3", 1, &[50001]);
    let repo = t.path().join("code/shop");
    fs::create_dir_all(repo.join("src")).unwrap();
    fs::create_dir_all(repo.join(".git")).unwrap();
    symlink(repo.join("src"), proc.join("4242/cwd")).unwrap();
    let (v, asked) = daemon(&t, &proc, "dockerd").ask(&proc, &["--ports"], CONTAINERS);
    assert!(asked.unwrap().starts_with("GET /containers/json HTTP/1.0"));
    let by = |endpoint: &str| {
        v["ports"]
            .as_array()
            .unwrap()
            .iter()
            .find(|p| p["endpoint"] == endpoint)
            .unwrap()
    };
    let web = by("0.0.0.0:22");
    assert_eq!(web["container"]["name"], "tienda-web-1");
    assert_eq!(web["container"]["image"], "nginx:1.29");
    assert_eq!(web["project"]["name"], "tienda");
    // The same number on another address is another port.
    assert!(by("[::]:22").get("container").is_none());
    // Mine: its process and its repository, whatever Docker publishes.
    let mine = by("127.0.0.1:8080");
    assert!(mine.get("container").is_none());
    assert_eq!(mine["project"]["name"], "shop");
}

#[test]
fn docker_is_never_asked_unless_its_daemon_is_already_running() {
    let t = setup();
    let proc = tree(&t, &["tcp"]);
    let daemon = daemon(&t, &proc, "bash");
    let (v, asked) = daemon.ask(&proc, &["--ports"], CONTAINERS);
    assert_eq!(asked, None);
    assert_eq!(v["ports"].as_array().unwrap().len(), 4);
    let id = "ab".repeat(32);
    let (v, asked) = daemon.ask(&proc, &["--container", &format!("stop:{id}")], "");
    assert_eq!((v["outcome"].as_str(), asked), (Some("gone"), None));
}

#[test]
fn stopping_names_one_container_by_its_full_id() {
    let t = setup();
    let proc = tree(&t, &["tcp"]);
    let daemon = daemon(&t, &proc, "dockerd");
    let id = "ab".repeat(32);
    let stop = format!("stop:{id}");
    let (v, asked) = daemon.ask(
        &proc,
        &["--container", &stop],
        "HTTP/1.0 204 No Content\r\n\r\n",
    );
    assert_eq!(v["outcome"], "ok");
    assert!(
        asked
            .unwrap()
            .starts_with(&format!("POST /containers/{id}/stop HTTP/1.0\r\n"))
    );
    let (v, _) = daemon.ask(
        &proc,
        &["--container", &stop],
        "HTTP/1.0 500 Oops\r\n\r\n{\"message\":\"no se deja\"}",
    );
    assert_eq!(
        (v["outcome"].as_str(), v["detail"].as_str()),
        (Some("failed"), Some("no se deja"))
    );
    for bad in [
        "stop:abc",
        "kill:x",
        &format!("stop:{}/../x", &id[5..]),
        &format!("stop:{}", id.to_uppercase()),
    ] {
        let (v, asked) = daemon.ask(&proc, &["--container", bad], "");
        assert_eq!((v, asked), (Value::Null, None), "{bad}");
    }
}
