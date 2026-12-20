mod common;
use common::*;
use serde_json::Value;
use std::{fs, process::Command};

// F5 H-1: the probe's volume actions run udisksctl by argv, only on a device
// lsblk still calls a removable volume. lsblk and udisksctl are doubles on
// PATH: nothing here touches a real device.
fn setup_volumes() -> tempfile::TempDir {
    let t = setup();
    fs::write(
        t.path().join("lsblk.json"),
        include_str!("fixtures/lsblk-volumes.json"),
    )
    .unwrap();
    exe(
        &t.path().join("bin/lsblk"),
        &format!("#!/bin/sh\ncat '{}/lsblk.json'\n", t.path().display()),
    );
    // Logs its argv; DOUBLE_FAIL="unmount|<message>" makes that verb fail.
    exe(
        &t.path().join("bin/udisksctl"),
        &format!(
            "#!/bin/sh\necho \"$@\" >> '{log}'\nverb=\"$1\"\ncase \"$DOUBLE_FAIL\" in \"$verb|\"*) echo \"${{DOUBLE_FAIL#*|}}\" >&2; exit 1;; esac\n[ \"$verb\" = mount ] && echo \"Mounted $3 at /run/media/user/FOTOS.\"\nexit 0\n",
            log = t.path().join("udisks.log").display()
        ),
    );
    t
}
fn probe(t: &tempfile::TempDir, args: &[&str], fail: &str) -> Value {
    let mut all = vec!["cortetsu-hardware-probe"];
    all.extend_from_slice(args);
    output(
        Command::new(env!("CARGO_BIN_EXE_cortetsu-hardware-runtime"))
            .args(&all)
            .env("HOME", t.path())
            .env("XDG_RUNTIME_DIR", t.path().join("run"))
            .env("DOUBLE_FAIL", fail)
            .env(
                "PATH",
                format!("{}:/usr/bin:/bin", t.path().join("bin").display()),
            )
            .output()
            .unwrap(),
    )
}
fn calls(t: &tempfile::TempDir) -> Vec<String> {
    fs::read_to_string(t.path().join("udisks.log"))
        .unwrap_or_default()
        .lines()
        .map(str::to_string)
        .collect()
}

#[test]
fn the_list_is_the_classified_removable_volumes() {
    let t = setup_volumes();
    let v = probe(&t, &["--volumes"], "");
    let devices: Vec<&str> = v["volumes"]
        .as_array()
        .unwrap()
        .iter()
        .map(|x| x["device"].as_str().unwrap())
        .collect();
    assert_eq!(
        devices,
        [
            "/dev/sdb1",
            "/dev/sdc1",
            "/dev/mmcblk0",
            "/dev/mapper/luks-5a1c"
        ]
    );
    assert!(calls(&t).is_empty(), "listing never calls udisksctl");
}

#[test]
fn mount_and_unmount_pass_one_argv_and_report_the_mount_point() {
    let t = setup_volumes();
    let m = probe(&t, &["--volume", "mount:/dev/sdc1"], "");
    assert_eq!(m["outcome"], "ok");
    assert_eq!(m["mountpoint"], "/run/media/user/FOTOS");
    let u = probe(&t, &["--volume", "unmount:/dev/sdb1"], "");
    assert_eq!(u["outcome"], "ok");
    assert_eq!(
        calls(&t),
        [
            "mount -b /dev/sdc1 --no-user-interaction",
            "unmount -b /dev/sdb1 --no-user-interaction"
        ]
    );
}

#[test]
fn a_device_that_is_not_a_removable_volume_is_refused_without_udisks() {
    let t = setup_volumes();
    for target in [
        "unmount:/dev/sdf1",    // internal SATA data disk that reports hotplug
        "eject:/dev/nvme0n1p2", // the system disk
        "mount:/dev/sdd1",      // locked LUKS container
        "mount:/dev/sda",       // card reader with no card
        "mount:/dev/sdz9",      // not there at all
    ] {
        let r = probe(&t, &["--volume", target], "");
        assert_eq!(r["outcome"], "not-removable", "{target}");
    }
    assert!(calls(&t).is_empty(), "no udisksctl call: {:?}", calls(&t));
}

#[test]
fn a_malformed_target_exits_2_and_runs_nothing() {
    let t = setup_volumes();
    for target in [
        "mount:/etc/passwd",
        "format:/dev/sdb1",
        "mount:/dev/sdb1;x",
        "mount",
    ] {
        let out = Command::new(env!("CARGO_BIN_EXE_cortetsu-hardware-runtime"))
            .args(["cortetsu-hardware-probe", "--volume", target])
            .env("HOME", t.path())
            .env(
                "PATH",
                format!("{}:/usr/bin:/bin", t.path().join("bin").display()),
            )
            .output()
            .unwrap();
        assert_eq!(out.status.code(), Some(2), "{target}");
    }
    assert!(calls(&t).is_empty());
}

#[test]
fn udisks_refusals_reach_the_view_as_outcomes() {
    let t = setup_volumes();
    let busy = probe(
        &t,
        &["--volume", "unmount:/dev/sdb1"],
        "unmount|Error unmounting: GDBus.Error:org.freedesktop.UDisks2.Error.DeviceBusy: target is busy",
    );
    assert_eq!(busy["outcome"], "busy");
    let denied = probe(
        &t,
        &["--volume", "mount:/dev/sdc1"],
        "mount|Error mounting: ...Error.NotAuthorizedCanObtain: Not authorized to perform operation",
    );
    assert_eq!(denied["outcome"], "denied");
}

#[test]
fn eject_unmounts_the_mounted_volumes_of_the_drive_then_powers_it_off() {
    let t = setup_volumes();
    let r = probe(&t, &["--volume", "eject:/dev/sdb1"], "");
    assert_eq!(r["outcome"], "ok");
    assert_eq!(
        calls(&t),
        [
            "unmount -b /dev/sdb1 --no-user-interaction",
            "power-off -b /dev/sdb --no-user-interaction"
        ]
    );
}

#[test]
fn eject_stops_at_a_busy_volume_and_never_powers_off() {
    let t = setup_volumes();
    let r = probe(
        &t,
        &["--volume", "eject:/dev/sdb1"],
        "unmount|...DeviceBusy: target is busy",
    );
    assert_eq!(r["outcome"], "busy");
    assert_eq!(calls(&t), ["unmount -b /dev/sdb1 --no-user-interaction"]);
}

#[test]
fn a_drive_that_cannot_power_off_is_reported_as_unmounted() {
    let t = setup_volumes();
    let r = probe(
        &t,
        &["--volume", "eject:/dev/sdb1"],
        "power-off|...Error.NotSupported: cannot be powered off",
    );
    assert_eq!(r["outcome"], "unmounted");
}
