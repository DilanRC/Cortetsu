// F5 H-3: listening ports for the Hardware Center's network section.
//
// Source: /proc/net/{tcp,tcp6,udp,udp6}, read directly. `ss -ltunp` was the
// alternative; it reads the same files (netlink sock_diag) and, without root,
// hides the process of other users' sockets just the same, so it would add a
// dependency and a text format to parse for no extra information. Owners come
// from /proc/<pid>/fd, which only the user's own processes allow: a socket
// that none of them holds is reported by the uid column the kernel gives for
// it ("system" below uid 1000, "other" above), never with a PID.
//
// TCP listens in state 0A. UDP has no listen state: a socket bound and not
// connected is state 07 (TCP_CLOSE). Nothing here changes anything.
//
// A port of a container belongs to root here (docker-proxy), so its name and
// its project come from Docker, when it is running (docker.rs). The project of
// one of your own processes is the repository it runs in.
use crate::util::*;
use serde_json::{Value, json};
use std::{
    collections::{BTreeMap, BTreeSet, HashMap},
    net::{IpAddr, Ipv4Addr, Ipv6Addr},
    os::unix::fs::MetadataExt,
    path::{Path, PathBuf},
};

const MAX_PORTS: usize = 500;
// Accounts below this are the system's (root, daemons); useradd starts at 1000.
const FIRST_USER_UID: u32 = 1000;

// (pid, name, start time in clock ticks): with the PID, start names one process.
pub type Owner = (u32, String, Option<i64>);

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Socket {
    pub proto: &'static str,
    pub ip: IpAddr,
    pub port: u16,
    pub uid: u32,
    pub inode: u64,
}

// /proc/net prints each 32-bit word of an address as the number it holds in
// host (little-endian) memory, so the bytes come out reversed: 0100007F is
// 127.0.0.1. IPv6 is four such words in order. The port is plain big-endian hex.
fn hex_word(chunk: &str) -> Option<[u8; 4]> {
    u32::from_str_radix(chunk, 16).ok().map(u32::to_le_bytes)
}

fn hex_address(text: &str, v6: bool) -> Option<IpAddr> {
    if !v6 {
        if text.len() != 8 {
            return None;
        }
        return Some(IpAddr::V4(Ipv4Addr::from(hex_word(text)?)));
    }
    if text.len() != 32 || !text.is_ascii() {
        return None;
    }
    let mut out = [0u8; 16];
    for word in 0..4 {
        out[word * 4..word * 4 + 4].copy_from_slice(&hex_word(&text[word * 8..word * 8 + 8])?);
    }
    Some(IpAddr::V6(Ipv6Addr::from(out)))
}

fn hex_endpoint(text: &str, v6: bool) -> Option<(IpAddr, u16)> {
    let (address, port) = text.split_once(':')?;
    Some((
        hex_address(address, v6)?,
        u16::from_str_radix(port, 16).ok()?,
    ))
}

// The listening (or bound, for UDP) sockets of one /proc/net table. A line the
// parser does not understand is skipped: one odd row must not hide the rest.
// TCP: state 0A. UDP: state 07 (TCP_CLOSE) is a bound, unconnected socket; a
// connected one is 01, so the state alone tells them apart.
pub fn parse_table(text: &str, proto: &'static str, v6: bool) -> Vec<Socket> {
    let listening_state = if proto == "udp" { "07" } else { "0A" };
    text.lines()
        .skip(1)
        .filter_map(|line| {
            let f: Vec<&str> = line.split_whitespace().collect();
            if f.len() < 10 || f[3] != listening_state {
                return None;
            }
            let (ip, port) = hex_endpoint(f[1], v6)?;
            Some(Socket {
                proto,
                ip,
                port,
                uid: f[7].parse().ok()?,
                inode: f[9].parse().ok()?,
            })
        })
        .collect()
}

// "all": every interface; "loopback": this machine only; "specific": one
// address (a LAN address is reachable from outside, so it ranks with "all").
pub fn scope(ip: &IpAddr) -> &'static str {
    let v4 = match ip {
        IpAddr::V4(a) => Some(*a),
        IpAddr::V6(a) => a.to_ipv4_mapped(),
    };
    let unspecified = ip.is_unspecified() || v4.is_some_and(|a| a.is_unspecified());
    let loopback = ip.is_loopback() || v4.is_some_and(|a| a.is_loopback());
    if unspecified {
        "all"
    } else if loopback {
        "loopback"
    } else {
        "specific"
    }
}

fn endpoint(ip: &IpAddr, port: u16) -> String {
    match ip {
        IpAddr::V4(a) => format!("{a}:{port}"),
        IpAddr::V6(a) => format!("[{a}]:{port}"),
    }
}

// (port, "tcp"|"udp") -> first name /etc/services gives it.
pub fn parse_services(text: &str) -> HashMap<(u16, String), String> {
    let mut out = HashMap::new();
    for line in text.lines() {
        let line = line.split('#').next().unwrap_or("");
        let mut it = line.split_whitespace();
        let (Some(name), Some(spec)) = (it.next(), it.next()) else {
            continue;
        };
        let Some((port, proto)) = spec.split_once('/') else {
            continue;
        };
        if let Ok(port) = port.parse::<u16>() {
            out.entry((port, proto.to_string()))
                .or_insert_with(|| name.to_string());
        }
    }
    out
}

// inode -> (pid, name, start ticks) for the sockets held by `my_uid`'s own processes. The
// lowest PID wins when a socket is shared (a fork). Other users' /proc/<pid>/fd
// are not readable, and are not tried. `wanted` holds only inodes this user can
// own, so the scan stops as soon as every one is resolved.
pub fn socket_owners(proc: &Path, my_uid: u32, wanted: &BTreeSet<u64>) -> HashMap<u64, Owner> {
    let mut out: HashMap<u64, Owner> = HashMap::new();
    if wanted.is_empty() {
        return out;
    }
    let mut pids: Vec<(u32, std::path::PathBuf)> = children(proc)
        .into_iter()
        .filter_map(|p| Some((basename(&p).parse().ok()?, p)))
        .collect();
    pids.sort_by_key(|(pid, _)| *pid);
    for (pid, dir) in pids {
        if out.len() == wanted.len() {
            break;
        }
        if std::fs::metadata(&dir).ok().map(|m| m.uid()) != Some(my_uid) {
            continue;
        }
        let Ok(fds) = std::fs::read_dir(dir.join("fd")) else {
            continue;
        };
        let mut identity: Option<(String, Option<i64>)> = None;
        for fd in fds.flatten() {
            let Ok(target) = std::fs::read_link(fd.path()) else {
                continue;
            };
            let Some(inode) = target
                .to_str()
                .and_then(|t| t.strip_prefix("socket:["))
                .and_then(|t| t.strip_suffix(']'))
                .and_then(|t| t.parse::<u64>().ok())
            else {
                continue;
            };
            if wanted.contains(&inode) && !out.contains_key(&inode) {
                let (name, start) = identity.get_or_insert_with(|| {
                    (
                        read(&dir.join("comm")).trim().chars().take(64).collect(),
                        crate::hardware::start_ticks_in(proc, pid),
                    )
                });
                out.insert(inode, (pid, name.clone(), *start));
            }
        }
    }
    out
}

fn rank(scope: &str) -> u8 {
    match scope {
        "all" => 0,
        "specific" => 1,
        _ => 2,
    }
}

// Pure: sockets and what was learned about them in, the page's rows out,
// exposed first, then by port.
pub fn rows(
    sockets: &[Socket],
    owners: &HashMap<u64, Owner>,
    services: &HashMap<(u16, String), String>,
    my_uid: u32,
) -> (Vec<Value>, bool) {
    let mut keyed: BTreeMap<(u8, u16, &str, String, i64, u32), Value> = BTreeMap::new();
    for s in sockets {
        let scope = scope(&s.ip);
        let held = owners.get(&s.inode);
        let owner = match (held, s.uid) {
            (Some(_), _) => "self",
            (None, uid) if uid == my_uid => "unknown",
            (None, uid) if uid < FIRST_USER_UID => "system",
            _ => "other",
        };
        let pid = held.map(|(pid, _, _)| *pid);
        let service = services.get(&(s.port, s.proto.to_string()));
        let address = s.ip.to_string();
        let value = json!({
            "proto": s.proto,
            "family": if s.ip.is_ipv4() { "ipv4" } else { "ipv6" },
            "address": address,
            "port": s.port,
            "endpoint": endpoint(&s.ip, s.port),
            "scope": scope,
            "service": service,
            "owner": owner,
            "pid": pid,
            "process": held.map(|(_, name, _)| name),
            "start_ticks": held.and_then(|(_, _, start)| *start),
            "uid": s.uid,
        });
        // SO_REUSEPORT gives several sockets of one process the same row.
        keyed
            .entry((
                rank(scope),
                s.port,
                s.proto,
                address,
                pid.map_or(-1, i64::from),
                s.uid,
            ))
            .or_insert(value);
    }
    let truncated = keyed.len() > MAX_PORTS;
    (keyed.into_values().take(MAX_PORTS).collect(), truncated)
}

// The repository a process of yours runs in, under your home folder.
fn project_of(proc: &Path, pid: u64, home: &Path) -> Value {
    let cwd: PathBuf =
        std::fs::read_link(proc.join(pid.to_string()).join("cwd")).unwrap_or_default();
    cwd.ancestors()
        .take_while(|dir| *dir != home && dir.starts_with(home))
        .find(|dir| dir.join(".git").exists())
        .map_or(
            Value::Null,
            |dir| json!({"name": basename(dir), "directory": dir}),
        )
}

pub fn probe() -> (Value, i32) {
    let proc = procfs();
    let my_uid = nix::unistd::Uid::current().as_raw();
    let mut sockets = vec![];
    let mut readable = 0;
    for (file, proto, v6) in [
        ("tcp", "tcp", false),
        ("tcp6", "tcp", true),
        ("udp", "udp", false),
        ("udp6", "udp", true),
    ] {
        // tcp6/udp6 are absent when IPv6 is off: only all four missing is an error.
        if let Ok(text) = std::fs::read_to_string(proc.join("net").join(file)) {
            readable += 1;
            sockets.extend(parse_table(&text, proto, v6));
        }
    }
    if readable == 0 {
        return (
            json!({"error": "no se pudo leer /proc/net", "ports": []}),
            1,
        );
    }
    // Only this user's own sockets can be held by a process this user may scan.
    let wanted: BTreeSet<u64> = sockets
        .iter()
        .filter(|s| s.uid == my_uid)
        .map(|s| s.inode)
        .collect();
    let owners = socket_owners(&proc, my_uid, &wanted);
    let services_path = std::env::var_os("CORTETSU_SERVICES_FILE")
        .map(std::path::PathBuf::from)
        .unwrap_or_else(|| "/etc/services".into());
    let services = parse_services(&read(&services_path));
    let (mut ports, truncated) = rows(&sockets, &owners, &services, my_uid);
    let published = crate::docker::ports();
    for row in &mut ports {
        if let Some(pid) = row["pid"].as_u64() {
            row["project"] = project_of(&proc, pid, &home());
        } else if let Some(held) = crate::docker::holder(
            &published,
            &text(row, "proto", ""),
            &text(row, "address", ""),
            row["port"].as_u64().unwrap_or(0),
        ) {
            row["container"] = held.container.clone();
            row["project"] = held.project.clone();
        }
    }
    (json!({"ports": ports, "truncated": truncated}), 0)
}

#[cfg(test)]
mod tests {
    use super::*;

    const TCP: &str = include_str!("../tests/fixtures/ports/tcp");
    const TCP6: &str = include_str!("../tests/fixtures/ports/tcp6");
    const UDP: &str = include_str!("../tests/fixtures/ports/udp");
    const UDP6: &str = include_str!("../tests/fixtures/ports/udp6");
    const SERVICES: &str = include_str!("../tests/fixtures/ports/services");

    fn all() -> Vec<Socket> {
        [
            parse_table(TCP, "tcp", false),
            parse_table(TCP6, "tcp", true),
            parse_table(UDP, "udp", false),
            parse_table(UDP6, "udp", true),
        ]
        .concat()
    }
    fn ep(s: &[Socket]) -> Vec<String> {
        s.iter().map(|s| endpoint(&s.ip, s.port)).collect()
    }

    #[test]
    fn tcp_keeps_only_listeners_and_decodes_little_endian() {
        let t = parse_table(TCP, "tcp", false);
        assert_eq!(
            ep(&t),
            [
                "127.0.0.1:8080",
                "0.0.0.0:22",
                "192.168.1.5:8000",
                "127.0.0.1:80"
            ]
        );
        assert_eq!(t[1].uid, 0);
        assert_eq!(t[0].inode, 50001);
    }

    #[test]
    fn ipv6_all_loopback_mapped_and_global() {
        let t = parse_table(TCP6, "tcp", true);
        assert_eq!(
            ep(&t),
            [
                "[::]:22",
                "[::1]:631",
                "[::ffff:192.168.1.5]:9000",
                "[::ffff:127.0.0.1]:9001",
                "[2001:db8::5]:7088"
            ]
        );
        let scopes: Vec<_> = t.iter().map(|s| scope(&s.ip)).collect();
        assert_eq!(
            scopes,
            ["all", "loopback", "specific", "loopback", "specific"]
        );
    }

    #[test]
    fn udp_is_bound_and_unconnected_only() {
        assert_eq!(
            ep(&parse_table(UDP, "udp", false)),
            ["127.0.0.54:53", "0.0.0.0:5353", "0.0.0.0:5353"]
        );
        assert_eq!(
            ep(&parse_table(UDP6, "udp", true)),
            ["[fe80::1]:546", "[::]:5353"]
        );
    }

    #[test]
    fn malformed_lines_are_skipped_not_fatal() {
        let t = "hdr\ngarbage\n 0: 0100007F:1F90 00000000:0000 0A 0:0 0:0 0 1000 0 7 1\n 1: ZZ:1 0:0 0A\n";
        assert_eq!(ep(&parse_table(t, "tcp", false)), ["127.0.0.1:8080"]);
        assert!(parse_table("", "tcp", false).is_empty());
        assert!(hex_address("0100007F", true).is_none());
        assert!(hex_address("0100007", false).is_none());
    }

    #[test]
    fn services_first_name_wins_and_comments_go() {
        let s = parse_services(SERVICES);
        assert_eq!(s[&(22, "tcp".into())], "ssh");
        assert_eq!(s[&(5353, "udp".into())], "mdns");
        assert_eq!(s[&(631, "tcp".into())], "ipp");
        assert!(!s.contains_key(&(5353, "tcp".into())));
    }

    #[test]
    fn rows_order_exposed_first_and_name_owners() {
        let mut owners = HashMap::new();
        owners.insert(50001, (4242, "python3".to_string(), Some(777)));
        owners.insert(50003, (4243, "node".to_string(), None));
        let (rows, truncated) = rows(&all(), &owners, &parse_services(SERVICES), 1000);
        assert!(!truncated);
        let scopes: Vec<&str> = rows.iter().map(|r| r["scope"].as_str().unwrap()).collect();
        let first_loopback = scopes.iter().position(|s| *s == "loopback").unwrap();
        assert!(scopes[..first_loopback].iter().all(|s| *s != "loopback"));
        assert!(scopes[first_loopback..].iter().all(|s| *s == "loopback"));
        assert_eq!(scopes[0], "all");
        // Within a scope: by port.
        assert_eq!(rows[0]["endpoint"], "0.0.0.0:22");
        let by = |endpoint: &str, proto: &str| {
            rows.iter()
                .find(|r| r["endpoint"] == endpoint && r["proto"] == proto)
                .unwrap()
                .clone()
        };
        let web = by("127.0.0.1:8080", "tcp");
        assert_eq!(
            (web["owner"].as_str(), web["pid"].as_u64()),
            (Some("self"), Some(4242))
        );
        assert_eq!(web["process"], "python3");
        assert_eq!(web["start_ticks"], 777);
        let ssh = by("0.0.0.0:22", "tcp");
        assert_eq!(
            (ssh["owner"].as_str(), ssh["service"].as_str()),
            (Some("system"), Some("ssh"))
        );
        assert!(ssh["pid"].is_null());
        // Mine by uid but nobody of mine holds it: not guessed.
        assert_eq!(by("127.0.0.1:80", "tcp")["owner"], "unknown");
        // Another user's, above the system range.
        let (other, _) = rows_for_uid(1234);
        assert_eq!(other, "other");
    }

    #[test]
    fn owners_scan_only_my_processes_and_resolves_every_wanted_inode() {
        let dir = tempfile::tempdir().unwrap();
        let mine = nix::unistd::Uid::current().as_raw();
        for (pid, inodes) in [(10u32, vec![1u64]), (20, vec![2, 99]), (30, vec![3])] {
            let fd = dir.path().join(pid.to_string()).join("fd");
            std::fs::create_dir_all(&fd).unwrap();
            std::fs::write(dir.path().join(pid.to_string()).join("comm"), "p\n").unwrap();
            for (i, inode) in inodes.iter().enumerate() {
                std::os::unix::fs::symlink(format!("socket:[{inode}]"), fd.join(i.to_string()))
                    .unwrap();
            }
        }
        let wanted: BTreeSet<u64> = [1, 2].into();
        let owners = socket_owners(dir.path(), mine, &wanted);
        assert_eq!(owners.len(), 2);
        assert_eq!(owners[&1].0, 10);
        assert_eq!(owners[&2].0, 20);
        // A uid that owns none of the directories scans nothing.
        assert!(socket_owners(dir.path(), mine + 1, &wanted).is_empty());
        assert!(socket_owners(dir.path(), mine, &BTreeSet::new()).is_empty());
    }

    fn rows_for_uid(uid: u32) -> (String, bool) {
        let s = Socket {
            proto: "tcp",
            ip: "0.0.0.0".parse().unwrap(),
            port: 1,
            uid,
            inode: 9,
        };
        let (r, t) = rows(&[s], &HashMap::new(), &HashMap::new(), 1000);
        (r[0]["owner"].as_str().unwrap().to_string(), t)
    }

    #[test]
    fn duplicates_of_one_process_collapse_but_distinct_owners_do_not() {
        let mut owners = HashMap::new();
        // The two reuse-port sockets of fixtures udp (50021, 50022), one process.
        owners.insert(50021, (7, "avahi".to_string(), None));
        owners.insert(50022, (7, "avahi".to_string(), None));
        let (r, _) = rows(
            &parse_table(UDP, "udp", false),
            &owners,
            &HashMap::new(),
            1000,
        );
        assert_eq!(r.iter().filter(|r| r["port"] == 5353).count(), 1);
        let (r, _) = rows(
            &parse_table(UDP, "udp", false),
            &HashMap::new(),
            &HashMap::new(),
            1000,
        );
        assert_eq!(r.iter().filter(|r| r["port"] == 5353).count(), 1);
    }

    #[test]
    fn the_list_is_capped() {
        let many: Vec<Socket> = (1..=600u16)
            .map(|port| Socket {
                proto: "tcp",
                ip: "0.0.0.0".parse().unwrap(),
                port,
                uid: 0,
                inode: port as u64,
            })
            .collect();
        let (r, truncated) = rows(&many, &HashMap::new(), &HashMap::new(), 1000);
        assert_eq!((r.len(), truncated), (MAX_PORTS, true));
    }
}
