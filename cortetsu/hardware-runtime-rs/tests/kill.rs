mod common;
use common::*;
use serde_json::Value;
use std::{
    fs,
    os::unix::process::ExitStatusExt,
    process::{Child, Command, Output, Stdio},
    thread,
    time::{Duration, Instant},
};

fn kill(args: &[&str]) -> Output {
    let t = setup();
    let mut all = vec!["cortetsu-kill"];
    all.extend_from_slice(args);
    run(&t, &all)
}
fn json(out: &Output) -> Value {
    serde_json::from_slice(&out.stdout).unwrap()
}
// A bash that waits on its input under a name of its own, once the kernel
// shows that name. Not `sleep`: a multi-call coreutils refuses other names.
fn sleeper(dir: &tempfile::TempDir, name: &str) -> Child {
    let path = dir.path().join(name);
    if !path.exists() {
        std::os::unix::fs::symlink("/usr/bin/bash", &path).unwrap();
    }
    let mut child = Command::new(&path)
        .args(["-c", "read -r -t 60 _ <&0"])
        .stdin(Stdio::piped())
        .spawn()
        .unwrap();
    // Child::wait closes the pipe it still owns, which would end the read.
    std::mem::forget(child.stdin.take());
    let comm = format!("/proc/{}/comm", child.id());
    let end = Instant::now() + Duration::from_secs(5);
    while !name.starts_with(fs::read_to_string(&comm).unwrap().trim_end()) {
        assert!(Instant::now() < end, "bash never took the name {name}");
        thread::sleep(Duration::from_millis(2));
    }
    child
}

#[test]
fn a_pid_gets_term_by_default_and_the_signal_asked_for() {
    let dir = tempfile::tempdir().unwrap();
    for (extra, number) in [(&[][..], 15), (&["--signal", "KILL"][..], 9)] {
        let mut child = sleeper(&dir, "ck-pid");
        let pid = child.id().to_string();
        let mut args = vec![pid.as_str(), "--json"];
        args.extend_from_slice(extra);
        let out = kill(&args);
        assert_eq!(out.status.code(), Some(0));
        let value = json(&out);
        assert_eq!(value["ok"], true);
        assert_eq!(value["processes"][0]["outcome"], "sent");
        assert_eq!(value["processes"][0]["via"], "direct");
        assert_eq!(child.wait().unwrap().signal(), Some(number));
        // The same PID again: nobody is there.
        let out = kill(&args);
        assert_eq!(out.status.code(), Some(1));
        assert_eq!(json(&out)["error"], "not-found");
    }
}

#[test]
fn a_name_matches_whole_and_several_need_all() {
    let dir = tempfile::tempdir().unwrap();
    let mut one = sleeper(&dir, "ck-twin");
    let mut two = sleeper(&dir, "ck-twin");
    assert_eq!(kill(&["ck-twi"]).status.code(), Some(1), "no partial match");
    let out = kill(&["ck-twin", "--json"]);
    assert_eq!(out.status.code(), Some(3));
    assert_eq!(json(&out)["matches"].as_array().unwrap().len(), 2);
    assert!(one.try_wait().unwrap().is_none() && two.try_wait().unwrap().is_none());
    let out = kill(&["ck-twin", "--all"]);
    assert_eq!(out.status.code(), Some(0));
    assert_eq!(String::from_utf8_lossy(&out.stdout).lines().count(), 2);
    assert_eq!(one.wait().unwrap().signal(), Some(15));
    assert_eq!(two.wait().unwrap().signal(), Some(15));
}

// The kernel cuts names at 15 bytes: two programs that share them differ.
#[test]
fn a_long_name_is_not_its_first_fifteen_bytes() {
    let dir = tempfile::tempdir().unwrap();
    let mut right = sleeper(&dir, "ck-long-program-name-a");
    let mut other = sleeper(&dir, "ck-long-program-name-b");
    assert_eq!(kill(&["ck-long-program-name-a"]).status.code(), Some(0));
    assert_eq!(right.wait().unwrap().signal(), Some(15));
    assert!(other.try_wait().unwrap().is_none());
    other.kill().unwrap();
    other.wait().unwrap();
}

#[test]
fn a_zombie_is_already_gone() {
    let dir = tempfile::tempdir().unwrap();
    let mut child = sleeper(&dir, "ck-zombie");
    child.kill().unwrap();
    thread::sleep(Duration::from_millis(100));
    assert_eq!(kill(&[&child.id().to_string()]).status.code(), Some(1));
    assert_eq!(kill(&["ck-zombie"]).status.code(), Some(1));
    child.wait().unwrap();
}

#[test]
fn an_unsupported_signal_is_a_usage_error() {
    let dir = tempfile::tempdir().unwrap();
    let mut child = sleeper(&dir, "ck-usage");
    let pid = child.id().to_string();
    for args in [&[pid.as_str(), "--signal", "HUP"][..], &[&pid, "-9"], &[]] {
        assert_eq!(kill(args).status.code(), Some(2), "{args:?}");
    }
    assert!(child.try_wait().unwrap().is_none());
    child.kill().unwrap();
    child.wait().unwrap();
}
