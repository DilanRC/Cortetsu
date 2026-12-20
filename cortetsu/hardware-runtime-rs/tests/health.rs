mod common;
use common::*;
use serde_json::{Value, json};
use std::{fs, path::Path, process::Command};

// F5 H-2: the --health probe on captured UDisks2 and systemctl output.
// busctl and systemctl are doubles on PATH that serve files from fx/; nothing
// here talks to a real bus, drive or service manager. The NVMe fixtures are
// the real replies of a Samsung MZVL8512HFLU (serial replaced).
const DRIVE: &str = "/org/freedesktop/UDisks2/drives/SAMSUNG_MZVL8512HFLU_00BH1_TESTSERIAL0001";

fn fixture(name: &str) -> String {
    fs::read_to_string(
        Path::new(env!("CARGO_MANIFEST_DIR"))
            .join("tests/fixtures/health")
            .join(name),
    )
    .unwrap()
}
fn put(t: &tempfile::TempDir, name: &str, text: &str) {
    fs::write(t.path().join("fx").join(name), text).unwrap();
}
// Rewrites one {"type":..,"data":..} entry of an a{sv} fixture.
fn tweak(text: &str, key: &str, data: Value) -> String {
    let mut v: Value = serde_json::from_str(text).unwrap();
    v["data"][0][key]["data"] = data;
    v.to_string()
}
fn setup_health() -> tempfile::TempDir {
    let t = setup();
    fs::create_dir(t.path().join("fx")).unwrap();
    put(
        &t,
        "tree.txt",
        &format!(
            "/org/freedesktop/UDisks2\n/org/freedesktop/UDisks2/Manager\n/org/freedesktop/UDisks2/block_devices/nvme0n1\n{DRIVE}\n"
        ),
    );
    put(&t, "nvme.json", &fixture("nvme-props.json"));
    put(&t, "attrs.json", &fixture("nvme-attrs.json"));
    put(&t, "drive.json", &fixture("nvme-drive.json"));
    put(&t, "system.json", &fixture("systemctl-failed-system.json"));
    put(&t, "user.json", &fixture("systemctl-failed-user.json"));
    // Serves a file per request; a missing file is D-Bus' "no such interface"
    // (or a failed call), which is how a USB stick answers.
    exe(
        &t.path().join("bin/busctl"),
        &format!(
            "#!/bin/sh\nd='{d}/fx'\n[ -e \"$d/busctl-fails\" ] && {{ echo 'Failed to connect to bus' >&2; exit 1; }}\nout() {{ [ -f \"$d/$1\" ] && cat \"$d/$1\" || {{ echo 'Call failed: not here' >&2; exit 1; }}; }}\ncase \"$*\" in\n*'--list tree'*) cat \"$d/tree.txt\";;\n*'GetAll s org.freedesktop.UDisks2.NVMe.Controller') out nvme.json;;\n*'GetAll s org.freedesktop.UDisks2.Drive.Ata') out ata.json;;\n*'GetAll s org.freedesktop.UDisks2.Drive') out drive.json;;\n*SmartGetAttributes*) out attrs.json;;\n*) exit 1;;\nesac\n",
            d = t.path().display()
        ),
    );
    exe(
        &t.path().join("bin/systemctl"),
        &format!(
            "#!/bin/sh\nd='{d}/fx'\nfor a; do [ \"$a\" = --user ] && f=user.json; done\n[ -e \"$d/systemctl-fails\" ] && {{ echo 'Failed to connect to bus' >&2; exit 1; }}\ncat \"$d/${{f:-system.json}}\"\n",
            d = t.path().display()
        ),
    );
    t
}
fn hwmon(t: &tempfile::TempDir, input: i64, max: i64, crit: i64) {
    let c = t.path().join("sys/class/nvme/nvme0");
    fs::create_dir_all(c.join("hwmon4")).unwrap();
    fs::write(c.join("serial"), "TESTSERIAL0001\n").unwrap();
    fs::write(c.join("model"), "SAMSUNG MZVL8512HFLU-00BH1\n").unwrap();
    fs::write(c.join("hwmon4/temp1_input"), format!("{input}\n")).unwrap();
    fs::write(c.join("hwmon4/temp1_max"), format!("{max}\n")).unwrap();
    fs::write(c.join("hwmon4/temp1_crit"), format!("{crit}\n")).unwrap();
}
fn probe(t: &tempfile::TempDir) -> Value {
    output(
        Command::new(env!("CARGO_BIN_EXE_cortetsu-hardware-runtime"))
            .args(["cortetsu-hardware-probe", "--health"])
            .env("HOME", t.path())
            .env("XDG_STATE_HOME", t.path().join(".local/state"))
            .env("XDG_RUNTIME_DIR", t.path().join("run"))
            .env("CORTETSU_SYSFS_ROOT", t.path().join("sys"))
            .env(
                "PATH",
                format!("{}:/usr/bin:/bin", t.path().join("bin").display()),
            )
            .output()
            .unwrap(),
    )
}
fn kinds(disk: &Value) -> Vec<String> {
    disk["alerts"]
        .as_array()
        .unwrap()
        .iter()
        .map(|a| {
            format!(
                "{}:{}",
                a["kind"].as_str().unwrap(),
                a["severity"].as_str().unwrap()
            )
        })
        .collect()
}

#[test]
fn a_healthy_nvme_reports_ok_with_its_facts_and_no_alerts() {
    let t = setup_health();
    hwmon(&t, 44850, 84850, 84850);
    let v = probe(&t);
    let disks = v["disks"].as_array().unwrap();
    assert_eq!(
        disks.len(),
        1,
        "hwmon matched by serial must not add a second disk: {disks:?}"
    );
    let d = &disks[0];
    assert_eq!(d["severity"], "ok");
    assert_eq!(d["source"], "udisks");
    assert_eq!(d["model"], "SAMSUNG MZVL8512HFLU-00BH1");
    assert_eq!(d["percent_used"], 2);
    assert_eq!(d["media_errors"], 0);
    assert_eq!(d["temperature_c"], 44.85);
    assert!(kinds(d).is_empty());
}

#[test]
fn smart_warning_wear_and_media_errors_each_raise_their_alert() {
    let t = setup_health();
    hwmon(&t, 44850, 84850, 84850);
    put(
        &t,
        "nvme.json",
        &tweak(
            &fixture("nvme-props.json"),
            "SmartCriticalWarning",
            json!(["spare", "temperature"]),
        ),
    );
    put(
        &t,
        "attrs.json",
        &tweak(
            &tweak(&fixture("nvme-attrs.json"), "percent_used", json!(93)),
            "media_errors",
            json!(3),
        ),
    );
    let d = probe(&t)["disks"][0].clone();
    assert_eq!(d["severity"], "critical");
    assert_eq!(
        kinds(&d),
        [
            "smart-warning:critical",
            "wear:warning",
            "media-errors:warning"
        ]
    );
    assert_eq!(d["alerts"][0]["value"], json!(["spare", "temperature"]));
}

#[test]
fn wear_thresholds_are_90_and_100_inclusive() {
    for (used, expected) in [
        (89, vec![]),
        (90, vec!["wear:warning"]),
        (99, vec!["wear:warning"]),
        (100, vec!["wear:critical"]),
    ] {
        let t = setup_health();
        hwmon(&t, 44850, 84850, 84850);
        put(
            &t,
            "attrs.json",
            &tweak(&fixture("nvme-attrs.json"), "percent_used", json!(used)),
        );
        assert_eq!(
            kinds(&probe(&t)["disks"][0]),
            expected,
            "percent_used={used}"
        );
    }
}

#[test]
fn temperature_is_judged_against_the_devices_own_limits() {
    // The Samsung declares wctemp = cctemp = 358 K = 84.85 C.
    let t = setup_health();
    hwmon(&t, 84840, 84850, 84850);
    assert!(
        kinds(&probe(&t)["disks"][0]).is_empty(),
        "just under the limit"
    );
    hwmon(&t, 84850, 84850, 84850);
    assert_eq!(kinds(&probe(&t)["disks"][0]), ["temperature:critical"]);
    // A drive with a lower warning and a higher critical limit has both bands.
    put(
        &t,
        "attrs.json",
        &tweak(
            &tweak(&fixture("nvme-attrs.json"), "wctemp", json!(343)),
            "cctemp",
            json!(358),
        ),
    );
    hwmon(&t, 70000, 70000, 85000);
    assert_eq!(kinds(&probe(&t)["disks"][0]), ["temperature:warning"]);
    hwmon(&t, 86000, 70000, 85000);
    assert_eq!(kinds(&probe(&t)["disks"][0]), ["temperature:critical"]);
    // A limit of 0 means "not reported": it must not flag every reading.
    put(
        &t,
        "attrs.json",
        &tweak(
            &tweak(&fixture("nvme-attrs.json"), "wctemp", json!(0)),
            "cctemp",
            json!(0),
        ),
    );
    hwmon(&t, 120000, 0, 0);
    assert!(kinds(&probe(&t)["disks"][0]).is_empty());
}

#[test]
fn without_udisks_a_controller_still_reports_hwmon_temperature_and_says_why() {
    let t = setup_health();
    fs::write(t.path().join("fx/busctl-fails"), "").unwrap();
    hwmon(&t, 90000, 84850, 84850);
    let v = probe(&t);
    assert!(v["errors"]["disks"].as_str().unwrap().contains("udisks2"));
    let disks = v["disks"].as_array().unwrap();
    assert_eq!(disks.len(), 1);
    assert_eq!(disks[0]["source"], "hwmon");
    assert_eq!(disks[0]["id"], "nvme0");
    assert_eq!(kinds(&disks[0]), ["temperature:critical"]);
    // And with no hwmon either there is nothing to report, with the error kept.
    fs::remove_dir_all(t.path().join("sys/class/nvme")).unwrap();
    let v = probe(&t);
    assert!(v["disks"].as_array().unwrap().is_empty());
    assert!(v["errors"]["disks"].is_string());
}

#[test]
fn unreadable_attributes_degrade_to_the_properties() {
    let t = setup_health();
    fs::remove_file(t.path().join("fx/attrs.json")).unwrap();
    let d = probe(&t)["disks"][0].clone();
    assert_eq!(d["source"], "udisks-properties");
    assert_eq!(d["temperature_c"], 44.85, "SmartTemperature 318 K");
    assert!(d["percent_used"].is_null());
    assert_eq!(d["severity"], "ok");
}

#[test]
fn a_usb_stick_with_no_smart_is_not_listed() {
    let t = setup_health();
    fs::remove_file(t.path().join("fx/nvme.json")).unwrap();
    let v = probe(&t);
    assert!(v["disks"].as_array().unwrap().is_empty());
    assert!(v["errors"].as_object().unwrap().is_empty());
}

#[test]
fn a_sata_drive_that_is_failing_is_critical() {
    let t = setup_health();
    fs::remove_file(t.path().join("fx/nvme.json")).unwrap();
    put(
        &t,
        "ata.json",
        &json!({"type":"a{sv}","data":[{
        "SmartSupported":{"type":"b","data":true},"SmartEnabled":{"type":"b","data":true},
        "SmartFailing":{"type":"b","data":true},"SmartNumAttributesFailing":{"type":"i","data":2},
        "SmartNumBadSectors":{"type":"x","data":8},"SmartTemperature":{"type":"d","data":313.15}}]})
        .to_string(),
    );
    let d = probe(&t)["disks"][0].clone();
    assert_eq!(d["kind"], "ata");
    assert_eq!(kinds(&d), ["smart-failing:critical", "bad-sectors:warning"]);
    assert_eq!(d["temperature_c"], 40.0);
    // SMART switched off says nothing either way.
    put(
        &t,
        "ata.json",
        &json!({"type":"a{sv}","data":[{
        "SmartSupported":{"type":"b","data":true},"SmartEnabled":{"type":"b","data":false},
        "SmartFailing":{"type":"b","data":true}}]})
        .to_string(),
    );
    let d = probe(&t)["disks"][0].clone();
    assert!(kinds(&d).is_empty());
    assert_eq!(d["source"], "no-smart");
}

#[test]
fn failed_units_are_listed_by_scope_without_the_transient_noise() {
    let t = setup_health();
    let v = probe(&t);
    let names = |scope: &str| -> Vec<String> {
        v["units"][scope]
            .as_array()
            .unwrap()
            .iter()
            .map(|u| u["unit"].as_str().unwrap().to_string())
            .collect()
    };
    assert_eq!(
        names("system"),
        [
            "bluetooth-mesh.service",
            "systemd-networkd-wait-online.service"
        ]
    );
    assert_eq!(
        names("user"),
        ["dev-disk-by\\x2dlabel-DATOS.device", "ydotool.service"]
    );
    assert_eq!(
        v["units"]["system"][1]["description"],
        "Wait for Network to be Configured"
    );
    assert_eq!(v["units"]["user"][1]["scope"], "user");
    // run-*, session-*.scope, app-*.service/.scope, dbus-:*@N.service
    assert_eq!(v["units"]["ignored"], 5);
    assert!(v["errors"].as_object().unwrap().is_empty());
}

#[test]
fn no_failed_units_is_an_empty_list_and_a_broken_systemctl_is_an_error() {
    let t = setup_health();
    put(&t, "system.json", &fixture("systemctl-none.json"));
    put(&t, "user.json", &fixture("systemctl-none.json"));
    let v = probe(&t);
    assert!(v["units"]["system"].as_array().unwrap().is_empty());
    assert!(v["errors"].as_object().unwrap().is_empty());
    put(&t, "system.json", "not json");
    let v = probe(&t);
    assert!(v["errors"]["units_system"].is_string());
    assert!(v["errors"]["units_user"].is_null());
    fs::write(t.path().join("fx/systemctl-fails"), "").unwrap();
    let v = probe(&t);
    assert!(v["errors"]["units_system"].is_string() && v["errors"]["units_user"].is_string());
}

fn epoch() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_secs()
}
fn fresh(t: &tempfile::TempDir, age_secs: u64) {
    put(
        t,
        "nvme.json",
        &tweak(
            &fixture("nvme-props.json"),
            "SmartUpdated",
            json!(epoch() - age_secs),
        ),
    );
}

#[test]
fn smart_updated_is_reported_and_old_or_zero_is_stale() {
    let t = setup_health();
    hwmon(&t, 44850, 84850, 84850);
    fresh(&t, 60);
    let d = probe(&t)["disks"][0].clone();
    assert_eq!(d["smart_stale"], false);
    assert!(d["smart_updated"].as_u64().unwrap() > epoch() - 120);
    fresh(&t, 6 * 86400);
    assert_eq!(
        probe(&t)["disks"][0]["smart_stale"],
        false,
        "six days is still current"
    );
    fresh(&t, 8 * 86400);
    assert_eq!(probe(&t)["disks"][0]["smart_stale"], true);
    put(
        &t,
        "nvme.json",
        &tweak(&fixture("nvme-props.json"), "SmartUpdated", json!(0)),
    );
    let d = probe(&t)["disks"][0].clone();
    assert_eq!(d["smart_stale"], true);
    assert_eq!(d["severity"], "ok", "stale is not a verdict about the disk");
}

#[test]
fn a_lifetime_counter_warns_once_then_only_when_it_rises() {
    let t = setup_health();
    hwmon(&t, 44850, 84850, 84850);
    let with = |n: u64| {
        put(
            &t,
            "attrs.json",
            &tweak(&fixture("nvme-attrs.json"), "media_errors", json!(n)),
        )
    };
    with(3);
    assert_eq!(
        kinds(&probe(&t)["disks"][0]),
        ["media-errors:warning"],
        "first sight"
    );
    let d = probe(&t)["disks"][0].clone();
    assert_eq!(
        kinds(&d),
        ["media-errors:info"],
        "same value: information only"
    );
    assert_eq!(d["severity"], "ok");
    with(4);
    assert_eq!(
        kinds(&probe(&t)["disks"][0]),
        ["media-errors:warning"],
        "it rose"
    );
    with(2);
    assert_eq!(
        kinds(&probe(&t)["disks"][0]),
        ["media-errors:info"],
        "a lower value (replaced drive) never warns"
    );
    with(0);
    assert!(kinds(&probe(&t)["disks"][0]).is_empty());
    let state =
        fs::read_to_string(t.path().join(".local/state/cortetsu/hardware-health.json")).unwrap();
    assert!(state.contains("\"media_errors\":0"), "{state}");
}

#[test]
fn an_interface_that_answers_with_nothing_is_not_an_nvme() {
    let t = setup_health();
    put(&t, "nvme.json", r#"{"type":"a{sv}","data":[{}]}"#);
    let v = probe(&t);
    assert!(v["disks"].as_array().unwrap().is_empty(), "{v}");
    // ...and then the ATA interface decides.
    put(
        &t,
        "ata.json",
        &json!({"type":"a{sv}","data":[{
        "SmartSupported":{"type":"b","data":true},"SmartEnabled":{"type":"b","data":true},
        "SmartFailing":{"type":"b","data":false},"SmartUpdated":{"type":"t","data":epoch()}}]})
        .to_string(),
    );
    let d = probe(&t)["disks"][0].clone();
    assert_eq!(d["kind"], "ata");
    assert_eq!(d["smart_stale"], false);
}

#[test]
fn a_drive_without_a_serial_is_paired_with_hwmon_by_controller_name() {
    let t = setup_health();
    hwmon(&t, 44850, 84850, 84850);
    let mut drive: Value = serde_json::from_str(&fixture("nvme-drive.json")).unwrap();
    drive["data"][0]["Serial"]["data"] = json!("");
    put(&t, "drive.json", &drive.to_string());
    let v = probe(&t);
    assert_eq!(
        v["disks"].as_array().unwrap().len(),
        1,
        "no second entry from hwmon: {v}"
    );
    assert_eq!(v["disks"][0]["source"], "udisks");
}

#[test]
fn a_missing_live_read_is_marked_partial_and_a_complete_one_is_not() {
    let t = setup_health();
    assert_eq!(probe(&t)["disks"][0]["partial"], false);
    fs::remove_file(t.path().join("fx/attrs.json")).unwrap();
    assert_eq!(probe(&t)["disks"][0]["partial"], true);
}

#[test]
fn a_hung_bus_ends_the_probe_at_its_deadline_with_the_error_kept() {
    let t = setup_health();
    exe(&t.path().join("bin/busctl"), "#!/bin/sh\nsleep 20\n");
    let started = std::time::Instant::now();
    let out = Command::new(env!("CARGO_BIN_EXE_cortetsu-hardware-runtime"))
        .args(["cortetsu-hardware-probe", "--health"])
        .env("HOME", t.path())
        .env("XDG_STATE_HOME", t.path().join(".local/state"))
        .env("CORTETSU_HEALTH_DEADLINE_MS", "600")
        .env("CORTETSU_SYSFS_ROOT", t.path().join("sys"))
        .env(
            "PATH",
            format!("{}:/usr/bin:/bin", t.path().join("bin").display()),
        )
        .output()
        .unwrap();
    let v = output(out);
    assert!(
        started.elapsed().as_secs() < 8,
        "took {:?}",
        started.elapsed()
    );
    assert!(v["errors"]["disks"].is_string());
    assert!(v["disks"].as_array().unwrap().is_empty());
}
