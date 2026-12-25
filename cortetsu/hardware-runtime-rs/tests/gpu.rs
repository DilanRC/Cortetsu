//! Who uses the NVIDIA card, over a temporary /proc and /sys. `nvidia-smi` is a
//! double that leaves a mark: with the card asleep nobody may run it, and
//! nothing outside those two trees may be opened.
use serde_json::Value;
use std::{
    fs,
    os::unix::fs::{PermissionsExt, symlink},
    path::Path,
    process::Command,
};

fn put(path: impl AsRef<Path>, text: &str) {
    fs::create_dir_all(path.as_ref().parent().unwrap()).unwrap();
    fs::write(path, text).unwrap();
}

struct Machine(tempfile::TempDir);

impl Machine {
    fn new(status: &str) -> Self {
        let machine = Self(tempfile::tempdir().unwrap());
        let sys = machine.0.path().join("sys");
        let device = sys.join("bus/pci/devices/0000:01:00.0");
        put(device.join("vendor"), "0x10de\n");
        put(device.join("class"), "0x030000\n");
        put(device.join("device"), "0x25ad\n");
        put(device.join("power/runtime_status"), status);
        for (node, vendor) in [
            ("card1", "0x10de"),
            ("renderD128", "0x10de"),
            ("card2", "0x1002"),
            ("renderD129", "0x1002"),
        ] {
            put(
                sys.join("class/drm").join(node).join("device/vendor"),
                vendor,
            );
        }
        for (pid, comm, opens) in [
            (100, "juego", &["/dev/nvidiactl", "/dev/nvidia0"][..]),
            (101, "editor", &["/dev/dri/renderD129"]),
            (102, "video", &["/dev/dri/renderD128"]),
            (103, "consulta", &["/dev/nvidiactl", "/dev/nvidia-modeset"]),
        ] {
            let process = machine.0.path().join(format!("proc/{pid}"));
            put(process.join("comm"), comm);
            fs::create_dir_all(process.join("fd")).unwrap();
            for (index, target) in opens.iter().enumerate() {
                symlink(target, process.join(format!("fd/{index}"))).unwrap();
            }
        }
        machine.program(
            "nvidia-smi",
            "echo \"$*\" >> \"$MARK\"\nprintf '# gpu pid type fb command\\n 0 100 G 2150 juego\\n'",
        );
        machine
    }

    fn program(&self, name: &str, body: &str) {
        let path = self.0.path().join("bin").join(name);
        put(&path, &format!("#!/bin/sh\n{body}\n"));
        fs::set_permissions(path, fs::Permissions::from_mode(0o755)).unwrap();
    }

    fn monitor(&self, output: &str, status: &str, enabled: &str) {
        let node = self.0.path().join("sys/class/drm").join(output);
        put(node.join("status"), status);
        put(node.join("enabled"), enabled);
    }

    fn command(&self, option: &str) -> Command {
        let root = self.0.path();
        let mut command = Command::new(env!("CARGO_BIN_EXE_cortetsu-hardware-runtime"));
        command
            .args(["cortetsu-hardware-probe", option])
            .env("PATH", format!("{}:/usr/bin", root.join("bin").display()))
            .env("MARK", root.join("mark"))
            .env("CORTETSU_SYSFS_ROOT", root.join("sys"))
            .env("CORTETSU_PROCFS_ROOT", root.join("proc"))
            .env("XDG_RUNTIME_DIR", root)
            .env("XDG_CACHE_HOME", root.join("cache"));
        command
    }

    fn ask(&self, option: &str) -> Value {
        serde_json::from_slice(&self.command(option).output().unwrap().stdout).unwrap()
    }

    fn mark(&self) -> String {
        fs::read_to_string(self.0.path().join("mark")).unwrap_or_default()
    }
}

fn names(answer: &Value) -> Vec<&str> {
    answer["users"]
        .as_array()
        .unwrap()
        .iter()
        .map(|user| user["name"].as_str().unwrap())
        .collect()
}

#[test]
fn an_awake_card_says_who_and_how_much() {
    let machine = Machine::new("active");
    machine.monitor("card1-HDMI-A-1", "connected", "enabled");
    machine.monitor("card1-DP-1", "disconnected", "disabled");
    machine.monitor("card2-eDP-1", "connected", "enabled");
    let answer = machine.ask("--gpu-users");
    assert_eq!(answer["status"], "active");
    assert_eq!(answer["displays"], serde_json::json!(["HDMI-A-1"]));
    // Neither the one of the other card nor the one that only asks the driver.
    assert_eq!(names(&answer), ["juego", "video"]);
    assert_eq!(answer["users"][0]["vram_mib"], 2150);
    assert_eq!(answer["users"][1]["vram_mib"], Value::Null);
    assert_eq!(machine.mark(), "pmon -i 0000:01:00.0 -c 1 -s m\n");
}

#[test]
fn a_card_that_sleeps_is_read_twelve_times_and_never_asked() {
    let machine = Machine::new("suspended");
    for _ in 0..12 {
        let answer = machine.ask("--gpu-users");
        assert_eq!(answer["status"], "suspended");
        assert_eq!(names(&answer), ["juego", "video"]);
    }
    assert_eq!(machine.mark(), "", "asking the driver wakes it");
}

#[test]
fn ollama_is_asked_only_when_it_runs() {
    let machine = Machine::new("active");
    machine.program("ollama", "echo \"$*\" >> \"$MARK\"\n[ \"$1\" = ps ] && printf 'NAME ID SIZE\\nllama3:8b a 5GB\\nqwen:4b b 3GB\\n'\nexit 0");
    assert_eq!(machine.ask("--free-ollama")["outcome"], "none");
    assert_eq!(machine.mark(), "", "it is not started to be asked");
    put(machine.0.path().join("proc/200/comm"), "ollama");
    let answer = machine.ask("--free-ollama");
    assert_eq!(answer["outcome"], "ok");
    assert_eq!(machine.mark(), "ps\nstop llama3:8b\nstop qwen:4b\n");
    machine.program("ollama", "echo no >&2; exit 1");
    let failed = machine.command("--free-ollama").output().unwrap();
    assert!(!failed.status.success());
}
