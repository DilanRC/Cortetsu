// The container behind a published port. Docker's socket is root by another
// name, so this file does two things with it and no more: read the list of
// running containers, and stop one, named by its full ID, when asked to.
//
// The socket is often held by systemd (`docker.socket`): connecting to it
// starts Docker. Nothing connects unless the PID the daemon wrote is a live
// `dockerd`, so opening the page never starts it.
use crate::util::*;
use serde_json::{Value, json};
use std::{
    io::{Read, Write},
    net::IpAddr,
    os::unix::net::UnixStream,
    path::PathBuf,
    time::Duration,
};

const LIST_SECONDS: u64 = 1;
// Docker gives a container ten seconds before it kills it, or what its own
// StopTimeout says.
const STOP_SECONDS: u64 = 60;
const MAX_ANSWER: u64 = 8 * 1024 * 1024;

fn path(variable: &str, fallback: &str) -> PathBuf {
    std::env::var_os(variable).map_or_else(|| fallback.into(), PathBuf::from)
}

fn running() -> bool {
    let pid = read(&path("CORTETSU_DOCKER_PIDFILE", "/run/docker.pid"));
    pid.trim()
        .parse::<u32>()
        .is_ok_and(|pid| read(&procfs().join(pid.to_string()).join("comm")).trim() == "dockerd")
}

// (HTTP status, body). HTTP/1.0: the daemon closes when it is done and does
// not chunk the answer.
fn request(method: &str, target: &str, seconds: u64) -> std::io::Result<(u16, String)> {
    let mut socket = UnixStream::connect(path("CORTETSU_DOCKER_SOCKET", "/run/docker.sock"))?;
    let limit = Some(Duration::from_secs(seconds));
    socket.set_read_timeout(limit)?;
    socket.set_write_timeout(limit)?;
    write!(
        socket,
        "{method} {target} HTTP/1.0\r\nHost: docker\r\nContent-Length: 0\r\n\r\n"
    )?;
    let mut answer = String::new();
    socket.take(MAX_ANSWER).read_to_string(&mut answer)?;
    let (head, body) = answer.split_once("\r\n\r\n").unwrap_or((&answer, ""));
    let status = head.split(' ').nth(1).and_then(|code| code.parse().ok());
    Ok((status.unwrap_or(0), body.to_string()))
}

pub struct Published {
    proto: String,
    ip: IpAddr,
    port: u16,
    pub container: Value,
    pub project: Value,
}

// Pure: the daemon's list in, one entry per published port out.
fn published(list: &Value) -> Vec<Published> {
    let mut out = vec![];
    for container in list.as_array().into_iter().flatten() {
        let labels = &container["Labels"];
        let name = container["Names"][0].as_str().unwrap_or("");
        let id = container["Id"].as_str().unwrap_or("");
        let project = labels["com.docker.compose.project"]
            .as_str()
            .map_or(Value::Null, |project| {
                json!({"name": project, "directory": labels["com.docker.compose.project.working_dir"]})
            });
        for port in container["Ports"].as_array().into_iter().flatten() {
            let (Some(proto), Some(Ok(ip)), Some(Ok(number))) = (
                port["Type"].as_str(),
                port["IP"].as_str().map(str::parse),
                port["PublicPort"].as_u64().map(u16::try_from),
            ) else {
                continue;
            };
            out.push(Published {
                proto: proto.into(),
                ip,
                port: number,
                container: json!({"id": id, "name": name.trim_start_matches('/'), "image": container["Image"]}),
                project: project.clone(),
            });
        }
    }
    out
}

// What the running containers publish; empty without Docker, or without
// permission to ask it. The list of ports is still right then.
pub fn ports() -> Vec<Published> {
    if !running() {
        return vec![];
    }
    match request("GET", "/containers/json", LIST_SECONDS) {
        Ok((200, body)) => published(&serde_json::from_str(&body).unwrap_or_default()),
        _ => vec![],
    }
}

pub fn holder<'a>(all: &'a [Published], proto: &str, ip: &str, port: u64) -> Option<&'a Published> {
    let ip: IpAddr = ip.parse().ok()?;
    all.iter()
        .find(|p| p.proto == proto && u64::from(p.port) == port && p.ip == ip)
}

pub fn act(arg: &str) -> (Value, i32) {
    let id = arg.strip_prefix("stop:").unwrap_or("");
    if id.len() != 64
        || !id
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
    {
        eprintln!("cortetsu-hardware-probe: --container requires stop:FULL_ID");
        return (Value::Null, 2);
    }
    let (outcome, detail) = if !running() {
        ("gone", String::new())
    } else {
        match request("POST", &format!("/containers/{id}/stop"), STOP_SECONDS) {
            Ok((204 | 304, _)) => ("ok", String::new()),
            Ok((404, _)) => ("gone", String::new()),
            Ok((_, body)) => {
                let said: Value = serde_json::from_str(&body).unwrap_or_default();
                ("failed", text(&said, "message", ""))
            }
            Err(error) if error.kind() == std::io::ErrorKind::PermissionDenied => {
                ("denied", String::new())
            }
            Err(error) => ("failed", error.to_string()),
        }
    };
    (json!({"outcome": outcome, "detail": detail}), 0)
}
