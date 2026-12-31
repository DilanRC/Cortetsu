mod common;
use common::*;
use serde_json::Value;
use std::{fs, process::Command};

/// The bus and polkit are doubles, and only their folder is on PATH: neither
/// the services nor the programs of this machine decide anything here.
#[test]
fn a_package_without_service_and_a_service_without_permission_are_told_apart() {
    let t = setup();
    let bin = t.path().join("only");
    fs::create_dir_all(&bin).unwrap();
    let log = t.path().join("asked.log");
    exe(
        &bin.join("busctl"),
        "#!/bin/sh\n[ \"$1\" = --user ] && exit 1\necho '[{\"name\":\"org.freedesktop.UDisks2\",\"pid\":7},{\"name\":\"org.freedesktop.UPower\",\"pid\":null}]'\n",
    );
    exe(
        &bin.join("pkcheck"),
        &format!("#!/bin/sh\necho \"$2\" >> '{}'\nexit 1\n", log.display()),
    );
    for program in ["udisksctl", "upower", "nmcli", "gamemoded", "nvidia-smi"] {
        exe(
            &bin.join(program),
            &format!("#!/bin/sh\necho ran-{program} >> '{}'\n", log.display()),
        );
    }
    let v = output(
        Command::new(env!("CARGO_BIN_EXE_cortetsu-hardware-runtime"))
            .args(["cortetsu-hardware-probe", "--capabilities"])
            .env("HOME", t.path())
            .env("XDG_RUNTIME_DIR", t.path().join("run"))
            .env("PATH", &bin)
            .output()
            .unwrap(),
    );
    let state = |id: &str| -> &Value {
        &v["capabilities"]
            .as_array()
            .unwrap()
            .iter()
            .find(|row| row["id"] == id)
            .unwrap()["state"]
    };
    assert_eq!(state("volumes"), "denied");
    assert_eq!(state("network"), "stopped");
    assert_eq!(state("battery"), "on-demand");
    assert_eq!(state("bluetooth"), "absent");
    assert_eq!(state("game-mode"), "unknown", "its bus did not answer");
    assert!(v["time"].is_number());
    // Looking runs none of them: only polkit is asked.
    assert_eq!(
        fs::read_to_string(&log).unwrap().trim(),
        "org.freedesktop.udisks2.filesystem-mount"
    );
}
