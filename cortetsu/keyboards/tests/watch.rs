//! `watch` reports a hotplug and leaves nothing behind when it is killed.
//!
//! A fake udevadm stands in for the real one: it records its pid, waits for
//! the test to plug a keyboard into a fake sysfs, prints one udev line and
//! then blocks like the real monitor does.

use cortetsu_keyboards::testing::{FakeNode, FakeSys, TYPING, encode};
use std::fs;
use std::io::{BufRead, BufReader};
use std::path::Path;
use std::process::{Command, Stdio};
use std::time::{Duration, Instant};

fn write(path: &Path, contents: &str) {
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(path, contents).unwrap();
}

fn alive(pid: &str) -> bool {
    // A zombie has exited; only a running or sleeping process counts.
    fs::read_to_string(format!("/proc/{pid}/stat"))
        .map(|stat| !stat.split_whitespace().nth(2).is_some_and(|state| state == "Z"))
        .unwrap_or(false)
}

/// The PID the fake udevadm leaves. The shell creates the file before it writes
/// in it, so a file that exists may still be empty.
fn written_pid(pidfile: &Path) -> String {
    let deadline = Instant::now() + Duration::from_secs(3);
    loop {
        let text = fs::read_to_string(pidfile).unwrap_or_default();
        if text.ends_with('\n') {
            return text.trim().to_owned();
        }
        assert!(Instant::now() < deadline, "the fake udevadm left no PID");
        std::thread::sleep(Duration::from_millis(20));
    }
}

#[test]
fn hotplug_is_reported_and_udevadm_dies_with_the_watcher() {
    let mut sys = FakeSys::new();
    let base = sys.path().to_path_buf();
    let go = base.join("go");
    let pidfile = base.join("udevadm.pid");
    let fake = base.join("udevadm");
    write(
        &fake,
        &format!(
            "#!/bin/sh\necho $$ > {pid}\nwhile [ ! -e {go} ]; do sleep 0.05; done\n\
             echo 'UDEV  [1.0] add      /devices/pci0000:00/usb1/1-2 (input)'\nexec sleep 60\n",
            pid = pidfile.display(),
            go = go.display()
        ),
    );
    Command::new("chmod").arg("+x").arg(&fake).status().unwrap();

    let mut watcher = Command::new(env!("CARGO_BIN_EXE_cortetsu-keybinds"))
        .arg("watch")
        .env("CORTETSU_SYSFS", sys.path())
        .env("CORTETSU_UDEV_DATA", sys.udev_data())
        .env("CORTETSU_UDEVADM", &fake)
        .env("CORTETSU_HYPRCTL", "false")
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let mut lines = BufReader::new(watcher.stdout.take().unwrap()).lines();
    let initial: serde_json::Value = serde_json::from_str(&lines.next().unwrap().unwrap()).unwrap();
    assert_eq!((initial["protocol"].as_u64(), initial["event"].as_str()), (Some(2), Some("initial")));
    assert_eq!(initial["keyboards"].as_array().unwrap().len(), 0);

    let started = Instant::now();
    sys.file("pci0000:00/usb1/1-2/idVendor", "1a2c");
    sys.input(FakeNode {
        path: "pci0000:00/usb1/1-2/1-2:1.0/0003:1A2C:2124.0001/input",
        name: "SEMICO USB Keyboard",
        phys: "usb-0000:00:14.0-2/input0",
        id: (0x3, 0x1a2c, 0x2124),
        ev: "120013",
        key: encode(TYPING),
    });
    write(&go, "");
    let changed: serde_json::Value = serde_json::from_str(&lines.next().unwrap().unwrap()).unwrap();
    let latency = started.elapsed();
    assert_eq!(changed["event"], "changed");
    assert_eq!(changed["keyboards"][0]["kind"], "usb");
    assert!(latency < Duration::from_secs(2), "hotplug took {latency:?}");
    eprintln!("hotplug latency: {latency:?}");

    let udevadm = fs::read_to_string(&pidfile).unwrap().trim().to_owned();
    assert!(alive(&udevadm));
    // SIGKILL: no handler runs, only the kernel's parent-death signal.
    watcher.kill().unwrap();
    watcher.wait().unwrap();
    let deadline = Instant::now() + Duration::from_secs(3);
    while alive(&udevadm) && Instant::now() < deadline {
        std::thread::sleep(Duration::from_millis(20));
    }
    assert!(!alive(&udevadm), "udevadm {udevadm} outlived the watcher");
}

#[test]
fn a_closed_stdout_ends_the_watcher_and_its_udevadm() {
    let sys = FakeSys::new();
    let pidfile = sys.path().join("udevadm.pid");
    let fake = sys.path().join("udevadm");
    write(&fake, &format!("#!/bin/sh\n: > {0}\nsleep .2\necho $$ > {0}\nexec sleep 60\n", pidfile.display()));
    Command::new("chmod").arg("+x").arg(&fake).status().unwrap();
    let mut watcher = Command::new(env!("CARGO_BIN_EXE_cortetsu-keybinds"))
        .arg("watch")
        .env("CORTETSU_SYSFS", sys.path())
        .env("CORTETSU_UDEV_DATA", sys.udev_data())
        .env("CORTETSU_UDEVADM", &fake)
        .env("CORTETSU_HYPRCTL", "false")
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let mut reader = BufReader::new(watcher.stdout.take().unwrap());
    let mut first = String::new();
    reader.read_line(&mut first).unwrap();
    assert!(first.contains("\"initial\""));
    let udevadm = written_pid(&pidfile);
    drop(reader); // the editor stops reading but stays alive
    let deadline = Instant::now() + Duration::from_secs(10);
    let status = loop {
        if let Some(status) = watcher.try_wait().unwrap() {
            break Some(status);
        }
        if Instant::now() > deadline {
            let _ = watcher.kill();
            break None;
        }
        std::thread::sleep(Duration::from_millis(50));
    };
    assert!(status.is_some(), "watch kept running with nobody reading");
    let deadline = Instant::now() + Duration::from_secs(3);
    while alive(&udevadm) && Instant::now() < deadline {
        std::thread::sleep(Duration::from_millis(20));
    }
    assert!(!alive(&udevadm), "udevadm {udevadm} outlived the watcher");
}
