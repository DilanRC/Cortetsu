mod common;
use common::*;
use serde_json::Value;
use std::{fs, path::Path, process::Command};

// What one probe tick costs: slow external tools are not spawned on every
// run, and a top-N request builds rows only for the processes it returns.
fn spawns(t: &Path) -> Vec<String> {
    fs::read_to_string(t.join("spawns.log"))
        .unwrap_or_default()
        .lines()
        .map(String::from)
        .collect()
}
fn count(t: &Path, tool: &str) -> usize {
    spawns(t).iter().filter(|s| *s == tool).count()
}
fn probe(t: &Path, proc: &Path, args: &[&str]) -> Value {
    let mut all = vec!["cortetsu-hardware-probe"];
    all.extend_from_slice(args);
    output(
        Command::new(env!("CARGO_BIN_EXE_cortetsu-hardware-runtime"))
            .args(&all)
            .env("HOME", t)
            .env("XDG_RUNTIME_DIR", t.join("run"))
            .env("CORTETSU_SYSFS_ROOT", t.join("sys"))
            .env("CORTETSU_PROCFS_ROOT", proc)
            .env("PATH", format!("{}:/usr/bin:/bin", t.join("bin").display()))
            .output()
            .unwrap(),
    )
}
fn logging_tool(t: &Path, name: &str, answer: &str) {
    exe(
        &t.join("bin").join(name),
        &format!(
            "#!/bin/sh\necho {name} >> \"{}/spawns.log\"\n{answer}\n",
            t.display()
        ),
    );
}
fn process(proc: &Path, pid: u32, name: &str, user_ticks: u64, rss_pages: u64) {
    let dir = proc.join(pid.to_string());
    fs::create_dir_all(&dir).unwrap();
    fs::write(
        dir.join("stat"),
        format!("{pid} ({name}) S 1 {pid} {pid} 0 -1 0 0 0 0 0 {user_ticks} 0 0 0 20 0 1 0 {pid}00 0 {rss_pages} 0"),
    )
    .unwrap();
    fs::write(dir.join("statm"), format!("1000 {rss_pages} 5 1 0 10 0\n")).unwrap();
    fs::write(dir.join("comm"), format!("{name}\n")).unwrap();
    fs::write(dir.join("cmdline"), format!("{name}\0-x\0")).unwrap();
}

#[test]
fn slow_tools_are_not_spawned_on_every_tick() {
    let t = setup();
    let tp = t.path();
    let proc = tp.join("proc");
    fs::create_dir_all(proc.join("net")).unwrap();
    fs::create_dir_all(proc.join("self")).unwrap();
    fs::write(
        proc.join("meminfo"),
        "MemTotal: 1000000 kB\nMemAvailable: 500000 kB\n",
    )
    .unwrap();
    fs::write(proc.join("stat"), "cpu 1 0 1 100 0 0 0 0 0 0\n").unwrap();
    fs::write(proc.join("uptime"), "1000.00 1.00\n").unwrap();
    fs::write(
        proc.join("net/route"),
        "Iface\tDestination\tGateway\tFlags\nwlan0\t00000000\t0100A8C0\t0003\n",
    )
    .unwrap();
    // Root on a btrfs subvolume: the source in mountinfo carries no [subvol].
    fs::write(
        proc.join("self/mountinfo"),
        "20 1 0:21 /@ / rw - btrfs /dev/nvme0n1p2 rw\n30 20 0:5 / /dev rw - devtmpfs dev rw\n",
    )
    .unwrap();
    let wlan = tp.join("sys/class/net/wlan0");
    fs::create_dir_all(wlan.join("statistics")).unwrap();
    fs::create_dir_all(wlan.join("wireless")).unwrap();
    fs::write(wlan.join("address"), "aa:bb:cc:dd:ee:ff\n").unwrap();
    fs::write(wlan.join("statistics/rx_bytes"), "10\n").unwrap();
    fs::write(wlan.join("statistics/tx_bytes"), "10\n").unwrap();
    let block = tp.join("sys/class/block/nvme0n1");
    fs::create_dir_all(block.join("queue")).unwrap();
    fs::write(block.join("stat"), "1 0 8 0 1 0 8 0 0 0 0\n").unwrap();
    // An AMD card whose model comes from lspci.
    let amd = tp.join("sys/class/drm/card0/device");
    fs::create_dir_all(&amd).unwrap();
    fs::write(amd.join("vendor"), "0x1002\n").unwrap();
    fs::write(amd.join("uevent"), "PCI_SLOT_NAME=0000:05:00.0\n").unwrap();
    logging_tool(tp, "findmnt", "echo /dev/wrong");
    logging_tool(
        tp,
        "ip",
        "echo '3: wlan0    inet 192.168.1.9/24 brd 192.168.1.255 scope global wlan0'",
    );
    logging_tool(
        tp,
        "iw",
        "printf 'Connected\\n\\tSSID: casa\\n\\tsignal: -50 dBm\\n'",
    );
    logging_tool(
        tp,
        "lspci",
        "echo '05:00.0 VGA compatible controller: AMD Radeon Test'",
    );
    logging_tool(tp, "nvidia-smi", "exit 9");

    let first = probe(tp, &proc, &[]);
    assert_eq!(
        first["disk_io"]["device"], "nvme0n1",
        "root found without findmnt"
    );
    assert_eq!(first["network"]["ipv4"], "192.168.1.9");
    assert_eq!(first["network"]["ssid"], "casa");
    assert_eq!(first["gpus"][0]["name"], "AMD Radeon Test");
    let again = probe(tp, &proc, &[]);
    assert_eq!(again["network"]["ssid"], "casa");
    assert_eq!(again["network"]["ipv4"], "192.168.1.9");
    assert_eq!(again["gpus"][0]["name"], "AMD Radeon Test");
    assert_eq!(count(tp, "findmnt"), 0);
    assert_eq!(count(tp, "ip"), 1, "{:?}", spawns(tp));
    assert_eq!(count(tp, "iw"), 1);
    assert_eq!(count(tp, "lspci"), 1, "a PCI name is asked for once");

    // Past the time-to-live the link is read again, so a new SSID shows.
    fs::write(proc.join("uptime"), "1011.00 1.00\n").unwrap();
    logging_tool(tp, "iw", "printf 'Connected\\n\\tSSID: oficina\\n'");
    assert_eq!(probe(tp, &proc, &[])["network"]["ssid"], "oficina");
    assert_eq!(count(tp, "ip"), 2);
    assert_eq!(count(tp, "iw"), 2);
}

#[test]
fn a_top_n_request_ranks_every_process_and_keeps_ties_for_the_name() {
    let t = setup();
    let tp = t.path();
    let proc = tp.join("proc");
    fs::create_dir_all(&proc).unwrap();
    fs::write(
        proc.join("meminfo"),
        "MemTotal: 1000000 kB\nMemAvailable: 500000 kB\n",
    )
    .unwrap();
    fs::write(proc.join("stat"), "cpu 1 0 1 100 0 0 0 0 0 0\n").unwrap();
    fs::write(proc.join("uptime"), "1000.00 1.00\n").unwrap();
    // Same CPU and RSS: the cut keeps the lowest PIDs, the name orders them.
    process(&proc, 10, "zeta", 5, 100);
    process(&proc, 11, "beta", 5, 100);
    process(&proc, 12, "alfa", 5, 100);
    process(&proc, 13, "big", 5, 900);
    let rows = |v: &Value| {
        v["processes"]
            .as_array()
            .unwrap()
            .iter()
            .map(|r| r["name"].as_str().unwrap().to_string())
            .collect::<Vec<_>>()
    };
    let full = probe(tp, &proc, &[]);
    assert_eq!(rows(&full), ["big", "alfa", "beta", "zeta"]);
    let two = probe(tp, &proc, &["--top-processes", "2"]);
    assert_eq!(
        rows(&two),
        ["big", "zeta"],
        "ties are cut by PID, not by name"
    );
    assert_eq!(
        two["process_count"], 4,
        "the count still covers every process"
    );
    assert_eq!(two["processes"][0]["command"], "big -x");
    let state: Value = serde_json::from_slice(
        &fs::read(tp.join("run/cortetsu-hardware-probe-state.json")).unwrap(),
    )
    .unwrap();
    assert_eq!(
        state["process_ticks"].as_object().unwrap().len(),
        4,
        "every process keeps its counters"
    );
    // The list still returns N rows once the lowest PID is gone.
    fs::remove_dir_all(proc.join("10")).unwrap();
    let again = probe(tp, &proc, &["--top-processes", "2"]);
    assert_eq!(rows(&again), ["big", "beta"]);
}
