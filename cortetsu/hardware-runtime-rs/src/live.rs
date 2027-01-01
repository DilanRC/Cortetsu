// One-shot reads the shell asks for at a precise moment, from the service that
// knows: what UPower says now, when NetworkManager's scan really ended and
// which network interfaces are hardware.
use crate::util::*;
use serde_json::{Map, Value, json};
use std::{fs, path::Path};

const NM: &str = "org.freedesktop.NetworkManager";

fn bus(args: &[&str], seconds: f64) -> Option<String> {
    let mut all = vec!["--system", "--timeout=3"];
    all.extend(args);
    run_str("busctl", &all, seconds)
        .ok()
        .filter(|r| r.code == 0)
        .map(|r| r.stdout)
}

/// `{device, onBattery}` as UPower answers them now; `{}` without an answer.
pub fn battery() -> (Value, i32) {
    let up = "org.freedesktop.UPower";
    let ask = |args: &[&str]| serde_json::from_str::<Value>(&bus(args, 4.)?).ok();
    let device = ask(&[
        "--json=short",
        "call",
        up,
        "/org/freedesktop/UPower/devices/DisplayDevice",
        "org.freedesktop.DBus.Properties",
        "GetAll",
        "s",
        "org.freedesktop.UPower.Device",
    ]);
    let on_battery = ask(&[
        "--json=short",
        "get-property",
        up,
        "/org/freedesktop/UPower",
        up,
        "OnBattery",
    ]);
    match (device, on_battery) {
        (Some(d), Some(b)) => (json!({"device": d["data"][0], "onBattery": b["data"]}), 0),
        _ => (json!({}), 1),
    }
}

/// Asks for a scan and waits for `LastScan` to move: an accepted request is
/// not a finished scan, and a refused one may still find one on its way.
pub fn wifi_scan(device: &str) -> (Value, i32) {
    let failed = (json!({"outcome": "timeout"}), 1);
    let path = match run_str(
        "nmcli",
        &["-g", "GENERAL.DBUS-PATH", "device", "show", device],
        4.,
    ) {
        Ok(r) if r.code == 0 && !r.stdout.trim().is_empty() => r.stdout.trim().to_string(),
        _ => return failed,
    };
    let wireless = format!("{NM}.Device.Wireless");
    let last = || bus(&["get-property", NM, &path, &wireless, "LastScan"], 4.);
    let Some(was) = last() else { return failed };
    let _ = bus(
        &["call", NM, &path, &wireless, "RequestScan", "a{sv}", "0"],
        4.,
    );
    for _ in 0..20 {
        if !wait_interruptible(0.5) {
            break;
        }
        match last() {
            Some(now) if now != was => return (json!({"outcome": "fresh"}), 0),
            Some(_) => {}
            None => return failed,
        }
    }
    (json!({"outcome": "timeout"}), 0)
}

fn kind(dir: &Path) -> String {
    if dir.join("device").exists() {
        return "physical".into();
    }
    if dir.join("bridge").is_dir() {
        return "bridge".into();
    }
    if dir.join("tun_flags").exists() {
        return "tunnel".into();
    }
    if let Some(named) = fs::read_to_string(dir.join("uevent"))
        .unwrap_or_default()
        .lines()
        .find_map(|l| l.strip_prefix("DEVTYPE="))
    {
        return named.into();
    }
    // Tied to another interface (veth has no DEVTYPE): what goes through it
    // goes through that one, or stays inside.
    let number = |file: &str| read(&dir.join(file)).parse::<u64>().ok();
    let tied = number("ifindex").zip(number("iflink"));
    if dir.join("master").exists() || tied.is_some_and(|(own, other)| own != other) {
        return "linked".into();
    }
    format!("type{}", read(&dir.join("type")))
}

/// `{name: kind}` for every interface.
pub fn interfaces() -> (Value, i32) {
    let kinds: Map<String, Value> = children(&sysfs().join("class/net"))
        .iter()
        .map(|dir| (basename(dir), json!(kind(dir))))
        .collect();
    let code = i32::from(kinds.is_empty());
    (Value::Object(kinds), code)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn a_kind_comes_from_what_the_kernel_shows() {
        let root = std::env::temp_dir().join(format!("cortetsu-live-{}", nonce()));
        let make = |name: &str, dirs: &[&str], files: &[(&str, &str)]| {
            let dir = root.join(name);
            fs::create_dir_all(&dir).unwrap();
            for d in dirs {
                fs::create_dir_all(dir.join(d)).unwrap();
            }
            for (file, text) in files {
                fs::write(dir.join(file), text).unwrap();
            }
            kind(&dir)
        };
        let found = [
            make("eth0", &["device"], &[]),
            make("docker0", &["bridge"], &[("uevent", "DEVTYPE=bridge\n")]),
            make("tun0", &[], &[("tun_flags", "0x1001")]),
            make(
                "wg0",
                &[],
                &[("uevent", "DEVTYPE=wireguard\nINTERFACE=wg0\n")],
            ),
            make(
                "veth1",
                &[],
                &[
                    ("uevent", "INTERFACE=veth1\n"),
                    ("type", "1\n"),
                    ("ifindex", "18\n"),
                    ("iflink", "2\n"),
                ],
            ),
            make("veth2", &["master"], &[("type", "1\n")]),
            make(
                "odd0",
                &[],
                &[("type", "1\n"), ("ifindex", "9\n"), ("iflink", "9\n")],
            ),
        ];
        fs::remove_dir_all(&root).unwrap();
        assert_eq!(
            found,
            [
                "physical",
                "bridge",
                "tunnel",
                "wireguard",
                "linked",
                "linked",
                "type1"
            ]
        );
    }
}
