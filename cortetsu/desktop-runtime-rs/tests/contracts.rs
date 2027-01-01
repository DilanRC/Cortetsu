use fs2::FileExt;
use serde_json::{Value, json};
use std::{
    fs,
    io::Write,
    os::unix::fs::PermissionsExt,
    path::PathBuf,
    process::{Command, Stdio},
    thread,
    time::{Duration, Instant},
};
use tempfile::TempDir;

fn command(home: &TempDir, helper: &str, args: &[&str]) -> Command {
    let mut c = Command::new(env!("CARGO_BIN_EXE_cortetsu-desktop-runtime"));
    c.arg(helper)
        .args(args)
        .env("HOME", home.path())
        .env("XDG_STATE_HOME", home.path().join("state"))
        .env("XDG_CONFIG_HOME", home.path().join("config"))
        .env("XDG_CACHE_HOME", home.path().join("cache"))
        .env("XDG_DATA_HOME", home.path().join("data"))
        .env("GSETTINGS_BACKEND", "keyfile")
        .env("XDG_CONFIG_DIRS", home.path().join("system-config"))
        .env(
            "CORTETSU_REPO_ROOT",
            concat!(env!("CARGO_MANIFEST_DIR"), "/../.."),
        );
    c
}
fn payload(mut c: Command) -> Value {
    let o = c.output().unwrap();
    assert!(o.status.success(), "{}", String::from_utf8_lossy(&o.stderr));
    serde_json::from_slice(&o.stdout).unwrap()
}

#[test]
fn pomodoro_default_reset_and_state_mode() {
    let home = TempDir::new().unwrap();
    let initial = payload(command(&home, "cortetsu-pomodoro", &["status"]));
    assert_eq!(initial["phase"], "IDLE");
    assert_eq!(initial["schema"], 2);
    let path = home.path().join("state/cortetsu/pomodoro.json");
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(&path,json!({"phase":"PAUSED","pausedPhase":"LONG_BREAK","pausedRemainingMs":111,"focusMinutes":45,"completedSessions":8}).to_string()).unwrap();
    let reset = payload(command(&home, "cortetsu-pomodoro", &["reset"]));
    assert_eq!(reset["phase"], "IDLE");
    assert_eq!(reset["focusMinutes"], 45);
    assert_eq!(reset["completedSessions"], 0);
    assert_eq!(
        fs::metadata(path).unwrap().permissions().mode() & 0o777,
        0o600
    );
}

#[test]
fn free_timer_starts_cancels_and_rejects_bad_input() {
    let home = TempDir::new().unwrap();
    let started = payload(command(&home, "cortetsu-pomodoro", &["timer", "1h5m"]));
    assert_eq!(started["phase"], "TIMER");
    assert_eq!(started["timerTotalMs"], 3_900_000);
    let paused = payload(command(&home, "cortetsu-pomodoro", &["pause"]));
    assert_eq!(paused["phase"], "PAUSED");
    assert_eq!(paused["pausedPhase"], "TIMER");
    let resumed = payload(command(&home, "cortetsu-pomodoro", &["resume"]));
    assert_eq!(resumed["phase"], "TIMER");
    for bad in ["", "0", "abc", "25h", "175"] {
        let o = command(&home, "cortetsu-pomodoro", &["timer", bad])
            .output()
            .unwrap();
        assert_eq!(o.status.code(), Some(2), "{bad}");
        assert!(o.stdout.is_empty() && !o.stderr.is_empty(), "{bad}");
    }
    // the rejected input left the running timer alone
    assert_eq!(
        payload(command(&home, "cortetsu-pomodoro", &["status"]))["phase"],
        "TIMER"
    );
    let cancelled = payload(command(&home, "cortetsu-pomodoro", &["cancel"]));
    assert_eq!(cancelled["phase"], "IDLE");
    assert_eq!(cancelled["timerTotalMs"], 0);
    payload(command(&home, "cortetsu-pomodoro", &["start"]));
    let o = command(&home, "cortetsu-pomodoro", &["timer", "5m"])
        .output()
        .unwrap();
    assert_eq!(o.status.code(), Some(2));
    assert!(String::from_utf8_lossy(&o.stderr).contains("pomodoro en curso"));
    assert_eq!(
        payload(command(&home, "cortetsu-pomodoro", &["status"]))["phase"],
        "FOCUS"
    );
}

#[test]
fn expired_timer_ends_idle_and_announces_once() {
    let home = TempDir::new().unwrap();
    let dir = home.path().join("state/cortetsu");
    fs::create_dir_all(&dir).unwrap();
    fs::write(
        dir.join("pomodoro.json"),
        json!({"phase":"TIMER","timerTotalMs":60000,"targetEndTimestamp":1.0}).to_string(),
    )
    .unwrap();
    let s = payload(command(&home, "cortetsu-pomodoro", &["status"]));
    assert_eq!(s["phase"], "IDLE");
    let event: Value =
        serde_json::from_slice(&fs::read(dir.join("pomodoro-notification.json")).unwrap()).unwrap();
    assert_eq!(event["title"], "Temporizador terminado");
    let raw = fs::read(dir.join("pomodoro-notification.json")).unwrap();
    payload(command(&home, "cortetsu-pomodoro", &["status"]));
    assert_eq!(
        raw,
        fs::read(dir.join("pomodoro-notification.json")).unwrap()
    );
}

#[test]
fn expired_pomodoro_announces_only_once() {
    let home = TempDir::new().unwrap();
    let dir = home.path().join("state/cortetsu");
    fs::create_dir_all(&dir).unwrap();
    fs::write(
        dir.join("pomodoro.json"),
        r#"{"phase":"FOCUS","targetEndTimestamp":1,"completedSessions":3}"#,
    )
    .unwrap();
    assert_eq!(
        payload(command(&home, "cortetsu-pomodoro", &["status"]))["phase"],
        "LONG_BREAK"
    );
    let event = fs::read(dir.join("pomodoro-notification.json")).unwrap();
    payload(command(&home, "cortetsu-pomodoro", &["status"]));
    assert_eq!(
        event,
        fs::read(dir.join("pomodoro-notification.json")).unwrap()
    );
}

#[test]
fn calendar_selection_and_no_credentials() {
    let home = TempDir::new().unwrap();
    let v = payload(command(&home, "cortetsu-calendar", &["status"]));
    assert_eq!(v["status"], "auth_required");
    assert_eq!(v["eventCount"], 0);
    payload(command(
        &home,
        "cortetsu-calendar",
        &["set-selection", "private-id", "true"],
    ));
    let v = payload(command(
        &home,
        "cortetsu-calendar",
        &["set-selection", "z", "true"],
    ));
    assert_eq!(v["enabled"], json!(["private-id", "z"]));
    let o = command(&home, "cortetsu-calendar", &["sync"])
        .output()
        .unwrap();
    assert_eq!(o.status.code(), Some(2));
    assert_eq!(
        serde_json::from_slice::<Value>(&o.stdout).unwrap()["status"],
        "auth_required"
    );
}

#[test]
fn scheme_catalog_contains_shipped_colours() {
    let home = TempDir::new().unwrap();
    let v = payload(command(&home, "cortetsu-scheme", &["list"]));
    assert!(v.as_object().unwrap().len() > 1);
    let (name, flavours) = v.as_object().unwrap().iter().next().unwrap();
    let flavour = flavours.as_object().unwrap().keys().next().unwrap();
    assert!(
        command(&home, "cortetsu-scheme", &["set", "-n", name, flavour])
            .status()
            .unwrap()
            .success()
    );
    let state: Value =
        serde_json::from_slice(&fs::read(home.path().join("state/cortetsu/scheme.json")).unwrap())
            .unwrap();
    assert_eq!(state["colours"], flavours[flavour]);
    assert_eq!(state["schema"], 2);
    assert_eq!(state["origin"], "manual");
    assert_eq!(state["lastSelection"]["name"], name.as_str());
    assert_eq!(state["lastSelection"]["flavour"], flavour.as_str());
}

#[test]
fn explicit_scheme_choice_recovers_corrupt_state() {
    let home = TempDir::new().unwrap();
    let state = home.path().join("state/cortetsu");
    fs::create_dir_all(&state).unwrap();
    let scheme = state.join("scheme.json");
    fs::write(&scheme, b"{broken").unwrap();
    let result = command(&home, "cortetsu-scheme", &["set", "-n", "aura", "default"])
        .output()
        .unwrap();
    assert!(
        result.status.success(),
        "{}",
        String::from_utf8_lossy(&result.stderr)
    );
    let recovered: Value = serde_json::from_slice(&fs::read(scheme).unwrap()).unwrap();
    assert_eq!(recovered["schema"], 2);
    assert_eq!(recovered["origin"], "manual");
    assert_eq!(recovered["name"], "aura");
}

#[test]
fn concurrent_manual_scheme_changes_leave_hypr_projection_at_latest_choice() {
    let home = TempDir::new().unwrap();
    let config = home.path().join("config/hypr/scheme");
    fs::create_dir_all(&config).unwrap();
    fs::write(config.join("current.lua"), "return {}\n").unwrap();
    let state = home.path().join("state/cortetsu/scheme.json");
    let catalog = payload(command(&home, "cortetsu-scheme", &["list"]));
    let latest_primary = catalog["nebula"]["default"]["primary"]
        .as_str()
        .unwrap()
        .trim_start_matches('#')
        .to_owned();
    let fake_bin = home.path().join("fake-bin");
    fs::create_dir_all(&fake_bin).unwrap();
    let started = home.path().join("reload-started");
    let release = home.path().join("release-reload");
    let hyprctl = fake_bin.join("hyprctl");
    fs::write(
        &hyprctl,
        format!(
            "#!/bin/sh\nprintf started > '{}'\nwhile [ ! -e '{}' ]; do sleep 0.01; done\n",
            started.display(),
            release.display()
        ),
    )
    .unwrap();
    fs::set_permissions(&hyprctl, fs::Permissions::from_mode(0o755)).unwrap();
    let path = std::env::var_os("PATH").unwrap_or_default();
    let path = std::iter::once(fake_bin.clone())
        .chain(std::env::split_paths(&path))
        .collect::<Vec<_>>();
    let path = std::env::join_paths(path).unwrap();

    let mut first = command(&home, "cortetsu-scheme", &["set", "-n", "aura", "default"]);
    first.env("PATH", &path);
    let mut first = first.spawn().unwrap();
    let deadline = Instant::now() + Duration::from_secs(5);
    while !started.exists() && Instant::now() < deadline {
        thread::sleep(Duration::from_millis(10));
    }
    assert!(started.exists(), "first Hyprland projection did not start");

    let mut second = command(
        &home,
        "cortetsu-scheme",
        &["set", "-n", "nebula", "default"],
    );
    second.env("PATH", &path);
    let mut second = second.spawn().unwrap();
    let deadline = Instant::now() + Duration::from_secs(5);
    while Instant::now() < deadline {
        if fs::read(&state)
            .ok()
            .and_then(|bytes| serde_json::from_slice::<Value>(&bytes).ok())
            .is_some_and(|value| value["name"] == "nebula")
        {
            break;
        }
        thread::sleep(Duration::from_millis(10));
    }
    let current: Value = serde_json::from_slice(&fs::read(&state).unwrap()).unwrap();
    assert_eq!(current["name"], "nebula");
    fs::write(&release, b"go").unwrap();
    assert!(first.wait().unwrap().success());
    assert!(second.wait().unwrap().success());
    assert!(
        fs::read_to_string(config.join("current.lua"))
            .unwrap()
            .contains(&format!("primary = \"{latest_primary}\""))
    );
}

#[test]
fn kitty_colours_stay_outside_sealed_generations() {
    use std::os::unix::fs::MetadataExt;
    let home = TempDir::new().unwrap();
    let v = payload(command(&home, "cortetsu-scheme", &["list"]));
    let (name, flavours) = v.as_object().unwrap().iter().next().unwrap();
    let flavour = flavours.as_object().unwrap().keys().next().unwrap();
    let set = |home: &TempDir| {
        assert!(
            command(home, "cortetsu-scheme", &["set", "-n", name, flavour])
                .status()
                .unwrap()
                .success()
        )
    };
    let sync = |home: &TempDir| {
        command(home, "cortetsu-scheme", &["sync-kitty"])
            .status()
            .unwrap()
    };
    // A stale symlink into a sealed generation must be replaced, never written through.
    let sealed = home.path().join("dotfiles/builds/g1/kitty.conf");
    fs::create_dir_all(sealed.parent().unwrap()).unwrap();
    fs::write(&sealed, "include cortetsu-theme.conf\n").unwrap();
    let kitty = home.path().join("state/cortetsu/kitty-colors.conf");
    fs::create_dir_all(kitty.parent().unwrap()).unwrap();
    std::os::unix::fs::symlink(&sealed, &kitty).unwrap();
    set(&home);
    assert_eq!(
        fs::read_to_string(&sealed).unwrap(),
        "include cortetsu-theme.conf\n"
    );
    assert!(!kitty.is_symlink());
    let first = fs::read_to_string(&kitty).unwrap();
    let expected = &flavours[flavour]["term15"].as_str().unwrap();
    assert!(first.contains(&format!(
        "color15 #{}",
        expected.trim_start_matches('#').to_lowercase()
    )));
    assert!(!first.contains("include"));
    let inode = fs::metadata(&kitty).unwrap().ino();
    for _ in 0..3 {
        set(&home);
        assert!(sync(&home).success());
    }
    assert_eq!(fs::read_to_string(&kitty).unwrap(), first);
    assert_eq!(
        fs::metadata(&kitty).unwrap().ino(),
        inode,
        "unchanged colours must not rewrite"
    );
    let scheme = home.path().join("state/cortetsu/scheme.json");
    let good = fs::read(&scheme).unwrap();
    fs::write(&scheme, r#"{"name":"broken","colours":{"surface":"zz"}}"#).unwrap();
    assert!(!sync(&home).success());
    assert_eq!(
        fs::read_to_string(&kitty).unwrap(),
        first,
        "a failed sync keeps the valid file"
    );
    fs::write(&scheme, good).unwrap();
    fs::remove_file(&kitty).unwrap();
    assert!(sync(&home).success());
    assert_eq!(fs::read_to_string(&kitty).unwrap(), first);
    assert_eq!(fs::metadata(&kitty).unwrap().mode() & 0o777, 0o644);
}

#[test]
fn emoji_dump_is_byte_exact() {
    let home = TempDir::new().unwrap();
    let path = home.path().join("emoji.txt");
    fs::write(&path, "😀 feliz\n¯\\_(ツ)_/¯ shrug\n").unwrap();
    let o = command(&home, "cortetsu-emoji", &[])
        .env("CORTETSU_EMOJI_DATA", &path)
        .output()
        .unwrap();
    assert!(o.status.success());
    assert_eq!(o.stdout, fs::read(path).unwrap());
}

#[test]
fn startup_toggle_preserves_desktop_file_and_has_readback() {
    let home = TempDir::new().unwrap();
    let dir = home.path().join("config/autostart");
    fs::create_dir_all(&dir).unwrap();
    let path = dir.join("example.desktop");
    fs::write(&path,"# keep me\n[Desktop Entry]\nName=Example\nExec=/bin/true\nHidden=false\n[X-Test]\nKey=Value\n").unwrap();
    let v = payload(command(
        &home,
        "cortetsu-startup",
        &["set", "xdg:example.desktop", "disable"],
    ));
    assert_eq!(v["entry"]["configured"], false);
    let t = fs::read_to_string(&path).unwrap();
    assert!(t.contains("# keep me"));
    assert!(t.contains("[X-Test]\nKey=Value"));
    assert!(t.contains("Hidden=true"));
    assert!(
        fs::read_dir(home.path().join("state/cortetsu/startup/backups"))
            .unwrap()
            .next()
            .is_some()
    );
}

#[test]
fn credential_rejects_bad_uuid_without_echoing_secret() {
    use std::io::Write;
    let home = TempDir::new().unwrap();
    let mut child = command(&home, "cortetsu-connectivity-secret", &["not-a-uuid"])
        .stdin(std::process::Stdio::piped())
        .stdout(std::process::Stdio::piped())
        .stderr(std::process::Stdio::piped())
        .spawn()
        .unwrap();
    child
        .stdin
        .take()
        .unwrap()
        .write_all(b"super-secret-value")
        .unwrap();
    let o = child.wait_with_output().unwrap();
    assert_eq!(o.status.code(), Some(2));
    assert_eq!(String::from_utf8_lossy(&o.stderr).trim(), "profile-invalid");
    assert!(o.stdout.is_empty());
}

#[test]
fn immutable_generation_resources_win_over_mutable_checkout() {
    let home = TempDir::new().unwrap();
    let resource = home.path().join("generation");
    let palette = resource.join("data/schemes/cortetsu-pack/frozen/default");
    fs::create_dir_all(&palette).unwrap();
    fs::write(
        resource.join("data/schemes/palettes.json"),
        r#"{"frozen/default":{}}"#,
    )
    .unwrap();
    fs::write(palette.join("dark.txt"), "primary 123456\n").unwrap();
    let v = payload({
        let mut c = command(&home, "cortetsu-scheme", &["list"]);
        c.env("CORTETSU_RESOURCE_ROOT", &resource);
        c
    });
    assert_eq!(v, json!({"frozen":{"default":{"primary":"123456"}}}));
    let o = command(&home, "cortetsu-scheme", &["list"])
        .env(
            "CORTETSU_RESOURCE_ROOT",
            home.path().join("missing-generation"),
        )
        .output()
        .unwrap();
    assert!(
        !o.status.success(),
        "silently fell back to mutable checkout"
    );
}

fn script(home: &TempDir, name: &str, body: &str) {
    let dir = home.path().join("bin");
    fs::create_dir_all(&dir).unwrap();
    let path = dir.join(name);
    fs::write(&path, format!("#!/bin/sh\n{body}\n")).unwrap();
    fs::set_permissions(path, fs::Permissions::from_mode(0o755)).unwrap();
}
fn isolated(home: &TempDir, helper: &str, args: &[&str]) -> Command {
    let mut c = command(home, helper, args);
    c.env(
        "PATH",
        format!("{}:/usr/bin:/bin", home.path().join("bin").display()),
    );
    c
}
struct ChildGuard(std::process::Child);
impl Drop for ChildGuard {
    fn drop(&mut self) {
        let _ = self.0.kill();
        let _ = self.0.wait();
    }
}
fn wait_until(mut check: impl FnMut() -> bool) {
    let until = std::time::Instant::now() + std::time::Duration::from_secs(5);
    while !check() {
        assert!(
            std::time::Instant::now() < until,
            "condition did not become true"
        );
        std::thread::sleep(std::time::Duration::from_millis(20));
    }
}

#[test]
fn daemon_is_idle_and_wakes_once_for_deadline() {
    let home = TempDir::new().unwrap();
    let dir = home.path().join("state/cortetsu");
    fs::create_dir_all(&dir).unwrap();
    let state = payload(command(&home, "cortetsu-pomodoro", &["reset"]));
    let daemon = ChildGuard(
        command(&home, "cortetsu-pomodoro", &["daemon"])
            .spawn()
            .unwrap(),
    );
    wait_until(|| {
        fs::read_to_string(dir.join("pomodoro-daemon.lock"))
            .is_ok_and(|v| v.trim() == daemon.0.id().to_string())
    });
    let switches = || {
        fs::read_to_string(format!("/proc/{}/status", daemon.0.id()))
            .unwrap()
            .lines()
            .find(|l| l.starts_with("voluntary_ctxt_switches:"))
            .unwrap()
            .split_whitespace()
            .last()
            .unwrap()
            .parse::<u64>()
            .unwrap()
    };
    let before = switches();
    std::thread::sleep(std::time::Duration::from_millis(500));
    assert!(switches() - before <= 1, "idle daemon polls");
    let mut expiring = state;
    expiring["phase"] = json!("FOCUS");
    expiring["targetEndTimestamp"] = json!(
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_secs_f64()
            + 0.2
    );
    fs::write(dir.join("pomodoro.json"), expiring.to_string()).unwrap();
    nix::sys::signal::kill(
        nix::unistd::Pid::from_raw(daemon.0.id() as i32),
        nix::sys::signal::Signal::SIGUSR1,
    )
    .unwrap();
    wait_until(|| {
        fs::read(dir.join("pomodoro-notification.json"))
            .ok()
            .and_then(|b| serde_json::from_slice::<Value>(&b).ok())
            .is_some_and(|v| v["title"] == "Sesión de concentración completada")
    });
    let event = fs::read(dir.join("pomodoro-notification.json")).unwrap();
    assert_eq!(
        payload(command(&home, "cortetsu-pomodoro", &["status"]))["phase"],
        "BREAK"
    );
    assert_eq!(
        event,
        fs::read(dir.join("pomodoro-notification.json")).unwrap()
    );
    let second = command(&home, "cortetsu-pomodoro", &["daemon"])
        .status()
        .unwrap();
    assert!(second.success());
}

#[test]
fn calendar_cache_force_and_invalid_desktop_client() {
    let home = TempDir::new().unwrap();
    let cfg = home.path().join("config/cortetsu");
    let cache = home.path().join("cache/cortetsu");
    fs::create_dir_all(&cfg).unwrap();
    fs::create_dir_all(&cache).unwrap();
    fs::write(
        cfg.join("calendar-client.json"),
        r#"{"web":{"client_id":"wrong-client-type"}}"#,
    )
    .unwrap();
    fs::write(cache.join("calendar-events.json"),json!({"fetchedAt":std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_secs_f64(),"events":[{"title":"kept"}]}).to_string()).unwrap();
    let v = payload(command(&home, "cortetsu-calendar", &["sync"]));
    assert_eq!(v["status"], "cached");
    assert_eq!(v["eventCount"], 1);
    let out = command(&home, "cortetsu-calendar", &["sync", "--force"])
        .output()
        .unwrap();
    assert_eq!(out.status.code(), Some(2));
    assert_eq!(
        serde_json::from_slice::<Value>(&out.stdout).unwrap()["status"],
        "credential_error"
    );
    assert!(
        fs::read_to_string(cache.join("calendar-events.json"))
            .unwrap()
            .contains("kept")
    );
}

#[test]
fn area_capture_uses_argv_and_always_removes_temporary_image() {
    let home = TempDir::new().unwrap();
    script(&home, "grim", "printf 'PNG' > \"$3\"");
    script(&home, "wl-copy", "cat > \"$HOME/copied\"");
    script(&home, "notify-send", "exit 0");
    let path = home.path().join("image ; $(touch injected).png");
    let out = isolated(
        &home,
        "cortetsu-area-capture",
        &["-10,20 100x200", path.to_str().unwrap(), "--clipboard"],
    )
    .output()
    .unwrap();
    assert!(
        out.status.success(),
        "{}",
        String::from_utf8_lossy(&out.stderr)
    );
    assert!(!path.exists());
    assert_eq!(fs::read(home.path().join("copied")).unwrap(), b"PNG");
    assert!(!home.path().join("injected").exists());
    fs::write(&path, "retain-on-invalid-request").unwrap();
    let out = isolated(
        &home,
        "cortetsu-area-capture",
        &["0,0 10x10; false", path.to_str().unwrap()],
    )
    .output()
    .unwrap();
    assert_eq!(out.status.code(), Some(2));
    assert!(path.exists());
}

#[test]
fn a_drawn_capture_goes_back_to_the_size_of_the_original() {
    let home = TempDir::new().unwrap();
    script(
        &home,
        "magick",
        "printf '%s\\n' \"$@\" > \"$HOME/args\"; for last; do :; done; cp \"$HOME/cut.png\" \"$last\"",
    );
    let png = |name: &str, width: u32, height: u32| {
        let mut bytes = b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR".to_vec();
        bytes.extend(width.to_be_bytes());
        bytes.extend(height.to_be_bytes());
        let path = home.path().join(name);
        fs::write(&path, bytes).unwrap();
        path.to_str().unwrap().to_owned()
    };
    let fit = |drawn: &str, original: &str| {
        isolated(&home, "cortetsu-area-capture", &["--fit", drawn, original])
            .status()
            .unwrap()
            .code()
    };
    let args = home.path().join("args");
    let original = png("cortetsu-shot-1.png", 602, 401);
    png("cut.png", 602, 401);

    let same = png("cortetsu-shot-1-e.png", 602, 401);
    assert_eq!(fit(&same, &original), Some(0));
    assert!(!args.exists(), "nothing to cut");

    let wide = png("cortetsu-shot-1-e.png", 603, 401);
    assert_eq!(fit(&wide, &original), Some(0));
    assert_eq!(
        fs::read_to_string(&args).unwrap(),
        format!("{wide}\n-crop\n602x401+0+0\n+repage\n{wide}\n")
    );
    // A cut that did not work is not taken for good.
    png("cut.png", 603, 401);
    let wide = png("cortetsu-shot-1-e.png", 603, 401);
    assert_eq!(fit(&wide, &original), Some(1));

    // Smaller, or much larger: it is not the capture.
    for (width, height) in [(377, 251), (601, 401), (753, 501)] {
        let other = png("cortetsu-shot-1-e.png", width, height);
        assert_eq!(fit(&other, &original), Some(1), "{width}x{height}");
    }
    let foreign = png("mine.png", 602, 401);
    assert_eq!(fit(&foreign, &original), Some(2));
    assert_eq!(fit(&same, &foreign), Some(2));
    fs::write(&same, "no").unwrap();
    assert_ne!(fit(&same, &original), Some(0));
}

#[test]
fn area_capture_keeps_the_preview_image_and_runs_its_actions() {
    let home = TempDir::new().unwrap();
    script(&home, "grim", "printf 'PNG' > \"$3\"");
    script(&home, "wl-copy", "cat > \"$HOME/copied\"");
    let pictures = home.path().join("Imágenes");
    script(
        &home,
        "xdg-user-dir",
        &format!("printf '%s\\n' '{}'", pictures.display()),
    );
    let custom_captures = home.path().join("Mis capturas");
    let config = home.path().join("config/cortetsu");
    fs::create_dir_all(&config).unwrap();
    fs::write(
        config.join("preferences.json"),
        json!({"screenSnipSavePath": custom_captures}).to_string(),
    )
    .unwrap();
    let run = |args: &[&str]| {
        isolated(&home, "cortetsu-area-capture", args)
            .output()
            .unwrap()
    };
    // The capture lands in a new private directory and stays for the preview.
    let shot = home.path().join("run/cortetsu/cortetsu-shot-1.png");
    let s = shot.to_str().unwrap();
    assert!(run(&["0,0 10x10", s]).status.success());
    assert_eq!(fs::read(&shot).unwrap(), b"PNG");
    let mode = fs::metadata(shot.parent().unwrap())
        .unwrap()
        .permissions()
        .mode();
    assert_eq!(mode & 0o777, 0o700);

    assert!(run(&["--copy", s]).status.success());
    assert_eq!(fs::read(home.path().join("copied")).unwrap(), b"PNG");

    // Reading it: one code comes as its own bytes, and of the text the lines
    // the engine is sure of.
    script(
        &home,
        "zbarimg",
        "case \"$*\" in *--xml*) printf '<symbol type=\"QR-Code\">' ;; *-Sbinary*) printf 'ma\\303\\261ana\\033[0m\\n' ;; *) printf 'ma?ana' ;; esac",
    );
    script(&home, "magick", "printf 'LARGE'");
    let words = "level\\tpage_num\\n5\\t1\\t1\\t1\\t1\\t1\\t0\\t0\\t9\\t9\\t92.5\\tHola\\n5\\t1\\t1\\t1\\t1\\t2\\t0\\t0\\t9\\t9\\t48\\t\\302\\241\\n5\\t1\\t1\\t1\\t2\\t1\\t0\\t0\\t9\\t9\\t31\\tEI%%\\n5\\t1\\t1\\t2\\t1\\t1\\t0\\t0\\t9\\t9\\t90\\tfin\\n";
    script(
        &home,
        "tesseract",
        &format!("[ \"$(cat)\" = LARGE ] && printf '{words}'"),
    );
    let said: Value = serde_json::from_slice(&run(&["--read", s]).stdout).unwrap();
    assert_eq!(
        said,
        json!({"text": "Hola ¡\n\nfin", "codes": ["mañana[0m"], "missing": []})
    );
    assert_eq!(fs::read(&shot).unwrap(), b"PNG");

    let out = run(&["--save", s]);
    assert!(out.status.success());
    let dest = PathBuf::from(String::from_utf8(out.stdout).unwrap().trim());
    assert_eq!(dest.parent().unwrap(), home.path().join("Mis capturas"));
    assert_eq!(fs::read(&dest).unwrap(), b"PNG");
    assert!(!shot.exists());

    // A second save in the same second gets its own name.
    assert!(run(&["0,0 10x10", s]).status.success());
    let again = PathBuf::from(
        String::from_utf8(run(&["--save", s]).stdout)
            .unwrap()
            .trim(),
    );
    assert_ne!(again, dest);
    assert!(again.is_file() && dest.is_file());

    // A hand-edited relative preference cannot redirect writes into an
    // unintended working directory; it falls back to the XDG Pictures path.
    fs::write(
        config.join("preferences.json"),
        json!({"screenSnipSavePath": "relative/captures"}).to_string(),
    )
    .unwrap();
    assert!(run(&["0,0 10x10", s]).status.success());
    let fallback = PathBuf::from(
        String::from_utf8(run(&["--save", s]).stdout)
            .unwrap()
            .trim(),
    );
    assert_eq!(fallback.parent().unwrap(), pictures.join("Capturas"));
    assert!(fallback.is_file());

    assert!(run(&["0,0 10x10", s]).status.success());
    assert!(run(&["--discard", s]).status.success());
    assert!(!shot.exists());

    // Actions refuse any file this helper did not capture.
    let other = home.path().join("notes.png");
    fs::write(&other, "keep").unwrap();
    for action in ["--discard", "--save", "--copy"] {
        assert_eq!(
            run(&[action, other.to_str().unwrap()]).status.code(),
            Some(2)
        );
    }
    assert_eq!(fs::read(&other).unwrap(), b"keep");

    // A failed capture leaves nothing behind.
    script(&home, "grim", "printf 'partial' > \"$3\"; exit 1");
    assert!(!run(&["0,0 10x10", s]).status.success());
    assert!(!shot.exists());
}

#[test]
fn wallpaper_watcher_only_applies_on_change_and_skips_running_engine() {
    let home = TempDir::new().unwrap();
    let state = home.path().join("state/cortetsu/wallpaper");
    fs::create_dir_all(&state).unwrap();
    let image = home.path().join("wall.png");
    fs::write(&image, "pixels").unwrap();
    fs::write(state.join("path.txt"), format!("{}\n", image.display())).unwrap();
    let bin = home.path().join(".local/bin");
    fs::create_dir_all(&bin).unwrap();
    let apply = bin.join("cortetsu-apply-wallpaper-colors");
    fs::write(
        &apply,
        "#!/bin/sh\nprintf 'apply\\n' >> \"$HOME/applied\"\n",
    )
    .unwrap();
    fs::set_permissions(&apply, fs::Permissions::from_mode(0o755)).unwrap();
    let proc = home.path().join("proc");
    fs::create_dir_all(&proc).unwrap();
    let run = || {
        command(&home, "cortetsu-wallpaper-color-daemon", &["--once"])
            .env("XDG_RUNTIME_DIR", home.path().join("runtime"))
            .env("CORTETSU_PROC_ROOT", &proc)
            .status()
            .unwrap()
    };
    assert!(run().success());
    assert!(run().success());
    assert_eq!(
        fs::read_to_string(home.path().join("applied")).unwrap(),
        "apply\n"
    );
    fs::create_dir_all(proc.join("12345")).unwrap();
    fs::write(proc.join("12345/cmdline"), b"linux-wallpaperengine\0").unwrap();
    assert!(run().success());
    assert_eq!(
        fs::read_to_string(home.path().join("applied")).unwrap(),
        "apply\n"
    );
}

#[test]
fn wallpaper_watcher_preserves_a_manual_scheme() {
    let home = TempDir::new().unwrap();
    let state = home.path().join("state/cortetsu");
    let wallpaper = state.join("wallpaper");
    fs::create_dir_all(&wallpaper).unwrap();
    let image = home.path().join("wall.png");
    fs::write(&image, "pixels").unwrap();
    fs::write(wallpaper.join("path.txt"), format!("{}\n", image.display())).unwrap();
    fs::write(
        state.join("scheme.json"),
        json!({
            "schema": 2,
            "name": "aura",
            "flavour": "default",
            "origin": "manual",
            "colours": {"primary": "#123456"}
        })
        .to_string(),
    )
    .unwrap();
    let config = home.path().join("config/cortetsu");
    fs::create_dir_all(&config).unwrap();
    fs::write(
        config.join("preferences.json"),
        r#"{"schema":1,"smartScheme":true}"#,
    )
    .unwrap();
    let bin = home.path().join(".local/bin");
    fs::create_dir_all(&bin).unwrap();
    let apply = bin.join("cortetsu-apply-wallpaper-colors");
    fs::write(
        &apply,
        "#!/bin/sh\nprintf '%s\\n' \"$1\" >> \"$HOME/applied\"\n",
    )
    .unwrap();
    fs::set_permissions(&apply, fs::Permissions::from_mode(0o755)).unwrap();
    let proc = home.path().join("proc");
    fs::create_dir_all(&proc).unwrap();

    assert!(
        command(&home, "cortetsu-wallpaper-color-daemon", &["--once"])
            .env("XDG_RUNTIME_DIR", home.path().join("runtime"))
            .env("CORTETSU_PROC_ROOT", &proc)
            .status()
            .unwrap()
            .success()
    );

    assert!(
        !home.path().join("applied").exists(),
        "a new session must not replace an explicitly selected manual scheme"
    );
    let scheme: Value =
        serde_json::from_slice(&fs::read(state.join("scheme.json")).unwrap()).unwrap();
    assert_eq!(scheme["name"], "aura");
    assert_eq!(scheme["colours"]["primary"], "#123456");

    // Upgrade-era files have no schema/origin. A named palette still means
    // that the user picked it manually and must survive the next source change.
    fs::write(
        state.join("scheme.json"),
        r##"{"name":"aura","flavour":"default","colours":{"primary":"#654321"}}"##,
    )
    .unwrap();
    fs::write(&image, "changed wallpaper pixels").unwrap();
    assert!(
        command(&home, "cortetsu-wallpaper-color-daemon", &["--once"])
            .env("XDG_RUNTIME_DIR", home.path().join("runtime"))
            .env("CORTETSU_PROC_ROOT", &proc)
            .status()
            .unwrap()
            .success()
    );
    assert!(!home.path().join("applied").exists());
    let legacy: Value =
        serde_json::from_slice(&fs::read(state.join("scheme.json")).unwrap()).unwrap();
    assert_eq!(legacy["name"], "aura");
    assert_eq!(legacy["colours"]["primary"], "#654321");
}

#[test]
fn wallpaper_palette_writer_rechecks_manual_ownership_at_commit_time() {
    let home = TempDir::new().unwrap();
    let state = home.path().join("state/cortetsu");
    fs::create_dir_all(&state).unwrap();
    let scheme_path = state.join("scheme.json");
    let manual = json!({
        "schema": 2,
        "name": "aura",
        "flavour": "default",
        "origin": "manual",
        "colours": {"primary": "#123456"}
    });
    fs::write(&scheme_path, serde_json::to_vec(&manual).unwrap()).unwrap();
    fs::create_dir_all(home.path().join("config/cortetsu")).unwrap();
    fs::write(
        home.path().join("config/cortetsu/preferences.json"),
        r#"{"smartScheme":true}"#,
    )
    .unwrap();
    let original = fs::read(&scheme_path).unwrap();
    let payload = json!({
        "name": "dynamic",
        "flavour": "default",
        "mode": "dark",
        "variant": "tonal-spot",
        "colours": {"primary": "#abcdef"}
    });
    let mut child = command(&home, "cortetsu-scheme", &["apply-wallpaper-colors"])
        .stdin(Stdio::piped())
        .spawn()
        .unwrap();
    child
        .stdin
        .take()
        .unwrap()
        .write_all(serde_json::to_string(&payload).unwrap().as_bytes())
        .unwrap();
    assert_eq!(child.wait().unwrap().code(), Some(3));
    assert_eq!(fs::read(scheme_path).unwrap(), original);
}

#[test]
fn wallpaper_watcher_respects_disabled_wallpaper_sync() {
    let home = TempDir::new().unwrap();
    let state = home.path().join("state/cortetsu");
    let wallpaper = state.join("wallpaper");
    fs::create_dir_all(&wallpaper).unwrap();
    let image = home.path().join("wall.png");
    fs::write(&image, "pixels").unwrap();
    fs::write(wallpaper.join("path.txt"), format!("{}\n", image.display())).unwrap();
    fs::write(
        state.join("scheme.json"),
        json!({
            "schema": 2,
            "name": "dynamic",
            "flavour": "default",
            "origin": "wallpaper",
            "colours": {"primary": "#123456"}
        })
        .to_string(),
    )
    .unwrap();
    let config = home.path().join("config/cortetsu");
    fs::create_dir_all(&config).unwrap();
    fs::write(
        config.join("preferences.json"),
        r#"{"schema":1,"smartScheme":false}"#,
    )
    .unwrap();
    let bin = home.path().join(".local/bin");
    fs::create_dir_all(&bin).unwrap();
    let apply = bin.join("cortetsu-apply-wallpaper-colors");
    fs::write(
        &apply,
        "#!/bin/sh\nprintf 'applied\\n' >> \"$HOME/applied\"\n",
    )
    .unwrap();
    fs::set_permissions(&apply, fs::Permissions::from_mode(0o755)).unwrap();
    let proc = home.path().join("proc");
    fs::create_dir_all(&proc).unwrap();

    let runtime = home.path().join("runtime");
    assert!(
        command(&home, "cortetsu-wallpaper-color-daemon", &["--once"])
            .env("XDG_RUNTIME_DIR", &runtime)
            .env("CORTETSU_PROC_ROOT", &proc)
            .status()
            .unwrap()
            .success()
    );
    assert!(!home.path().join("applied").exists());

    fs::write(
        config.join("preferences.json"),
        r#"{"schema":1,"smartScheme":true}"#,
    )
    .unwrap();
    assert!(
        command(&home, "cortetsu-wallpaper-color-daemon", &["--once"])
            .env("XDG_RUNTIME_DIR", runtime)
            .env("CORTETSU_PROC_ROOT", proc)
            .status()
            .unwrap()
            .success()
    );
    assert!(home.path().join("applied").exists());
}

#[test]
fn wallpaper_watcher_fails_closed_on_corrupt_persistent_state() {
    for corrupt_file in ["scheme.json", "preferences.json"] {
        let home = TempDir::new().unwrap();
        let state = home.path().join("state/cortetsu");
        let wallpaper = state.join("wallpaper");
        fs::create_dir_all(&wallpaper).unwrap();
        let image = home.path().join("wall.png");
        fs::write(&image, "pixels").unwrap();
        fs::write(wallpaper.join("path.txt"), format!("{}\n", image.display())).unwrap();
        let scheme = state.join("scheme.json");
        let config = home.path().join("config/cortetsu");
        fs::create_dir_all(&config).unwrap();
        if corrupt_file == "scheme.json" {
            fs::write(&scheme, "{broken").unwrap();
            fs::write(
                config.join("preferences.json"),
                r#"{"schema":1,"smartScheme":true}"#,
            )
            .unwrap();
        } else {
            fs::write(
                &scheme,
                json!({
                    "schema": 2,
                    "name": "dynamic",
                    "origin": "wallpaper",
                    "colours": {"primary": "#123456"}
                })
                .to_string(),
            )
            .unwrap();
            fs::write(config.join("preferences.json"), "{broken").unwrap();
        }
        let original_scheme = fs::read(&scheme).unwrap();
        let original_preferences = fs::read(config.join("preferences.json")).unwrap();
        let bin = home.path().join(".local/bin");
        fs::create_dir_all(&bin).unwrap();
        let apply = bin.join("cortetsu-apply-wallpaper-colors");
        fs::write(
            &apply,
            "#!/bin/sh\nprintf 'applied\\n' >> \"$HOME/applied\"\n",
        )
        .unwrap();
        fs::set_permissions(&apply, fs::Permissions::from_mode(0o755)).unwrap();
        let proc = home.path().join("proc");
        fs::create_dir_all(&proc).unwrap();

        assert!(
            command(&home, "cortetsu-wallpaper-color-daemon", &["--once"])
                .env("XDG_RUNTIME_DIR", home.path().join("runtime"))
                .env("CORTETSU_PROC_ROOT", &proc)
                .status()
                .unwrap()
                .success()
        );
        assert!(!home.path().join("applied").exists(), "{corrupt_file}");
        assert_eq!(fs::read(scheme).unwrap(), original_scheme, "{corrupt_file}");
        assert_eq!(
            fs::read(config.join("preferences.json")).unwrap(),
            original_preferences,
            "{corrupt_file}"
        );
    }
}

#[test]
fn wallpaper_watcher_retries_a_failed_palette_application() {
    let home = TempDir::new().unwrap();
    let state = home.path().join("state/cortetsu");
    let wallpaper = state.join("wallpaper");
    fs::create_dir_all(&wallpaper).unwrap();
    let image = home.path().join("wall.png");
    fs::write(&image, "pixels").unwrap();
    fs::write(wallpaper.join("path.txt"), format!("{}\n", image.display())).unwrap();
    fs::write(
        state.join("scheme.json"),
        json!({
            "schema": 2,
            "name": "dynamic",
            "origin": "wallpaper",
            "colours": {"primary": "#123456"}
        })
        .to_string(),
    )
    .unwrap();
    let config = home.path().join("config/cortetsu");
    fs::create_dir_all(&config).unwrap();
    fs::write(config.join("preferences.json"), r#"{"smartScheme":true}"#).unwrap();
    let bin = home.path().join(".local/bin");
    fs::create_dir_all(&bin).unwrap();
    let apply = bin.join("cortetsu-apply-wallpaper-colors");
    fs::write(
        &apply,
        "#!/bin/sh\ncount=0\n[ ! -f \"$HOME/attempt-count\" ] || count=$(cat \"$HOME/attempt-count\")\ncount=$((count + 1))\nprintf '%s\\n' \"$count\" > \"$HOME/attempt-count\"\n[ \"$count\" -ne 1 ] || exit 1\nprintf 'applied\\n' > \"$HOME/applied\"\n",
    )
    .unwrap();
    fs::set_permissions(&apply, fs::Permissions::from_mode(0o755)).unwrap();
    let proc = home.path().join("proc");
    fs::create_dir_all(&proc).unwrap();
    let runtime = home.path().join("runtime");

    let mut daemon = command(&home, "cortetsu-wallpaper-color-daemon", &["--once"]);
    daemon
        .env("XDG_RUNTIME_DIR", &runtime)
        .env("CORTETSU_PROC_ROOT", &proc);
    assert!(!daemon.status().unwrap().success());
    let failed_state: Value =
        serde_json::from_slice(&fs::read(state.join("scheme.json")).unwrap()).unwrap();
    assert_eq!(failed_state["wallpaperSync"]["status"], "error");

    let mut daemon = command(&home, "cortetsu-wallpaper-color-daemon", &["--once"]);
    daemon
        .env("XDG_RUNTIME_DIR", &runtime)
        .env("CORTETSU_PROC_ROOT", &proc);
    assert!(daemon.status().unwrap().success());

    assert_eq!(
        fs::read_to_string(home.path().join("attempt-count")).unwrap(),
        "2\n"
    );
    assert_eq!(
        fs::read_to_string(home.path().join("applied")).unwrap(),
        "applied\n"
    );
    let applied_state: Value =
        serde_json::from_slice(&fs::read(state.join("scheme.json")).unwrap()).unwrap();
    assert_eq!(applied_state["wallpaperSync"]["status"], "applied");
}

#[test]
fn wallpaper_watcher_does_not_repeat_after_palette_origin_is_written() {
    let home = TempDir::new().unwrap();
    let state = home.path().join("state/cortetsu");
    let wallpaper = state.join("wallpaper");
    fs::create_dir_all(&wallpaper).unwrap();
    let image = home.path().join("wall.png");
    fs::write(&image, "pixels").unwrap();
    fs::write(wallpaper.join("path.txt"), format!("{}\n", image.display())).unwrap();
    let config = home.path().join("config/cortetsu");
    fs::create_dir_all(&config).unwrap();
    fs::write(config.join("preferences.json"), r#"{"smartScheme":true}"#).unwrap();
    let bin = home.path().join(".local/bin");
    fs::create_dir_all(&bin).unwrap();
    let apply = bin.join("cortetsu-apply-wallpaper-colors");
    fs::write(
        &apply,
        "#!/bin/sh\nprintf 'applied\\n' >> \"$HOME/applied\"\nmkdir -p \"$XDG_STATE_HOME/cortetsu\"\nprintf '{\\\"schema\\\":2,\\\"name\\\":\\\"dynamic\\\",\\\"origin\\\":\\\"wallpaper\\\",\\\"colours\\\":{\\\"primary\\\":\\\"#123456\\\"}}\\n' > \"$XDG_STATE_HOME/cortetsu/scheme.json\"\n",
    )
    .unwrap();
    fs::set_permissions(&apply, fs::Permissions::from_mode(0o755)).unwrap();
    let proc = home.path().join("proc");
    fs::create_dir_all(&proc).unwrap();
    let runtime = home.path().join("runtime");

    for _ in 0..2 {
        assert!(
            command(&home, "cortetsu-wallpaper-color-daemon", &["--once"])
                .env("XDG_RUNTIME_DIR", &runtime)
                .env("CORTETSU_PROC_ROOT", &proc)
                .status()
                .unwrap()
                .success()
        );
    }

    assert_eq!(
        fs::read_to_string(home.path().join("applied")).unwrap(),
        "applied\n"
    );
}

#[test]
fn replay_becomes_the_recorder_and_asks_less_of_the_card_of_the_game() {
    let home = TempDir::new().unwrap();
    for (node, vendor) in [("card1-HDMI-A-1", "0x10de\n"), ("card2-eDP-1", "0x1002\n")] {
        let device = home
            .path()
            .join("sys/class/drm")
            .join(node)
            .join("device/device");
        fs::create_dir_all(&device).unwrap();
        fs::write(device.join("vendor"), vendor).unwrap();
    }
    script(
        &home,
        "gpu-screen-recorder",
        "echo \"$$\" \"$@\" > \"$HOME/args\"; echo /saved.mp4; exit 3",
    );
    for (monitor, fps) in [("HDMI-A-1", "30"), ("eDP-1", "60"), ("DP-9", "30")] {
        let child = isolated(&home, "cortetsu-record", &["replay", monitor])
            .env("CORTETSU_SYSFS_ROOT", home.path().join("sys"))
            .stdout(std::process::Stdio::piped())
            .spawn()
            .unwrap();
        let pid = child.id();
        let out = child.wait_with_output().unwrap();
        // The shell signals the process it started: it has to be this one.
        assert_eq!(out.status.code(), Some(3));
        assert_eq!(out.stdout, b"/saved.mp4\n");
        let args = fs::read_to_string(home.path().join("args")).unwrap();
        assert!(
            args.starts_with(&format!("{pid} -w {monitor} -f {fps} -k h264 ")),
            "{args}"
        );
        assert!(args.contains("-a default_output -r 30 -replay-storage ram -o "));
        assert!(!args.contains("default_input"), "never the microphone");
    }
    fs::remove_file(home.path().join("args")).unwrap();
    for monitor in ["", "-o"] {
        let status = isolated(&home, "cortetsu-record", &["replay", monitor])
            .status()
            .unwrap();
        assert_eq!(status.code(), Some(2));
    }
    assert!(!home.path().join("args").exists());
}
#[test]
fn recorder_owns_process_and_preserves_output() {
    let home = TempDir::new().unwrap();
    let recordings = home.path().join("custom recordings");
    fs::create_dir_all(home.path().join("config/cortetsu")).unwrap();
    fs::write(
        home.path().join("config/cortetsu/preferences.json"),
        json!({"screenRecordSavePath": recordings}).to_string(),
    )
    .unwrap();
    script(
        &home,
        "hyprctl",
        r#"printf '[{"name":"eDP-1","focused":true,"refreshRate":143.9}]'"#,
    );
    script(&home, "notify-send", "printf '42\\n'");
    script(
        &home,
        "gpu-screen-recorder",
        r#"
if [ "$1" = --list-monitors ]; then printf 'eDP-1|1920x1080\n'; exit 0; fi
printf '%s\n' "$@" > "$HOME/recorder-args"
while [ "$#" -gt 0 ]; do if [ "$1" = -o ]; then shift; printf 'recorded-video' > "$1"; break; fi; shift; done
trap 'exit 0' INT TERM
trap ':' USR2
while :; do sleep 0.05; done
"#,
    );
    let out = isolated(&home, "cortetsu-record", &["start", "--sound"])
        .output()
        .unwrap();
    assert!(
        out.status.success(),
        "{}",
        String::from_utf8_lossy(&out.stderr)
    );
    let s: Value = serde_json::from_slice(
        &fs::read(home.path().join("state/cortetsu/record/state.json")).unwrap(),
    )
    .unwrap();
    struct SignalCleanup(i32);
    impl Drop for SignalCleanup {
        fn drop(&mut self) {
            let _ = nix::sys::signal::kill(
                nix::unistd::Pid::from_raw(self.0),
                nix::sys::signal::Signal::SIGTERM,
            );
        }
    }
    let _cleanup = SignalCleanup(s["pid"].as_i64().unwrap() as i32);
    assert!(
        isolated(&home, "cortetsu-record", &["status"])
            .status()
            .unwrap()
            .success()
    );
    assert!(
        isolated(&home, "cortetsu-record", &["pause"])
            .status()
            .unwrap()
            .success()
    );
    // An order about another recording, that is over by now, leaves this one alone.
    let out = isolated(&home, "cortetsu-record", &["stop", "--session=2-1"])
        .output()
        .unwrap();
    assert!(out.status.success() && out.stdout.is_empty());
    assert!(
        isolated(&home, "cortetsu-record", &["status"])
            .status()
            .unwrap()
            .success()
    );
    let mine = format!("--session={}-{}", s["pid"], s["starttime"]);
    let out = isolated(&home, "cortetsu-record", &["stop", &mine])
        .output()
        .unwrap();
    assert!(
        out.status.success(),
        "{}",
        String::from_utf8_lossy(&out.stderr)
    );
    let p = String::from_utf8(out.stdout).unwrap();
    assert_eq!(fs::read(p.trim()).unwrap(), b"recorded-video");
    assert_eq!(PathBuf::from(p.trim()).parent(), Some(recordings.as_path()));
    // Empty, not gone: the shell watches this file.
    let state = fs::read(home.path().join("state/cortetsu/record/state.json")).unwrap();
    assert_eq!(serde_json::from_slice::<Value>(&state).unwrap(), json!({}));
}

#[test]
fn a_recording_that_was_cut_is_said_to_be_incomplete() {
    // `ftyp` and images, with and without the index a player needs.
    for (index, name, title) in [
        ("", "_incompleta.mp4", "Grabación incompleta"),
        (r"\000\000\000\010moov", ".mp4", "La grabación terminó sola"),
    ] {
        let home = TempDir::new().unwrap();
        script(
            &home,
            "hyprctl",
            r#"printf '[{"name":"eDP-1","focused":true,"refreshRate":60}]'"#,
        );
        script(
            &home,
            "notify-send",
            r#"printf '%s\n' "$*" >> "$HOME/notices""#,
        );
        script(
            &home,
            "gpu-screen-recorder",
            &format!(
                r#"
if [ "$1" = --list-monitors ]; then exit 0; fi
while [ "$#" -gt 0 ]; do if [ "$1" = -o ]; then shift; printf '\000\000\000\010ftyp\000\000\000\014mdatxxxx{index}' > "$1"; break; fi; shift; done
sleep 1.5
"#
            ),
        );
        let start = isolated(&home, "cortetsu-record", &["start"])
            .status()
            .unwrap();
        assert!(start.success());
        // The screen or the permission went away: nobody asked it to end.
        std::thread::sleep(std::time::Duration::from_millis(900));
        let status = isolated(&home, "cortetsu-record", &["status"]).status();
        assert_eq!(status.unwrap().code(), Some(1));
        let out = isolated(&home, "cortetsu-record", &["stop"])
            .output()
            .unwrap();
        let saved = String::from_utf8(out.stdout).unwrap();
        assert!(saved.trim().ends_with(name), "{saved}");
        assert_eq!(saved.contains("_incompleta"), index.is_empty());
        assert!(PathBuf::from(saved.trim()).is_file());
        std::thread::sleep(std::time::Duration::from_millis(200));
        let said = fs::read_to_string(home.path().join("notices")).unwrap();
        assert!(said.contains(title), "{said}");
    }
}

#[test]
fn recorder_says_at_once_that_it_records_and_a_second_press_stops_it() {
    let home = TempDir::new().unwrap();
    script(
        &home,
        "hyprctl",
        r#"printf '[{"name":"eDP-1","focused":true,"refreshRate":60}]'"#,
    );
    script(
        &home,
        "notify-send",
        r#"printf '%s\n' "$*" >> "$HOME/notices""#,
    );
    script(
        &home,
        "gpu-screen-recorder",
        r#"
if [ "$1" = --list-monitors ]; then printf 'eDP-1|1920x1080
'; exit 0; fi
echo run >> "$HOME/runs"
while [ "$#" -gt 0 ]; do if [ "$1" = -o ]; then shift; printf 'video' > "$1"; break; fi; shift; done
trap 'exit 0' INT TERM
while :; do sleep 0.05; done
"#,
    );
    let path = home.path().join("state/cortetsu/record/state.json");
    let read = || -> Value {
        fs::read(&path)
            .ok()
            .and_then(|b| serde_json::from_slice(&b).ok())
            .unwrap_or(json!({}))
    };
    // What the shell asks first leaves a file to watch.
    let status = isolated(&home, "cortetsu-record", &["status"]).status();
    assert_eq!(status.unwrap().code(), Some(1));
    assert_eq!(fs::read(&path).unwrap(), b"{}\n");

    let mut first = isolated(&home, "cortetsu-record", &["toggle"])
        .spawn()
        .unwrap();
    let begun = std::time::Instant::now();
    while read()["pid"].is_null() {
        assert!(begun.elapsed().as_millis() < 900, "said too late");
        std::thread::sleep(std::time::Duration::from_millis(10));
    }
    assert!(first.try_wait().unwrap().is_none(), "still confirming it");
    // A second press while it starts: one recording, stopped and kept.
    let second = isolated(&home, "cortetsu-record", &["toggle"])
        .output()
        .unwrap();
    assert!(first.wait().unwrap().success());
    let saved = String::from_utf8(second.stdout).unwrap();
    assert_eq!(fs::read(saved.trim()).unwrap(), b"video");
    assert_eq!(read(), json!({}));
    assert_eq!(fs::read(home.path().join("runs")).unwrap(), b"run\n");
}

#[test]
fn a_recorder_that_fails_says_why() {
    let home = TempDir::new().unwrap();
    script(
        &home,
        "hyprctl",
        r#"printf '[{"name":"eDP-1","focused":true,"refreshRate":60}]'"#,
    );
    script(
        &home,
        "notify-send",
        r#"printf '%s\n' "$*" >> "$HOME/notices""#,
    );
    script(
        &home,
        "gpu-screen-recorder",
        r#"[ "$1" = --list-monitors ] && exit 0; echo 'gsr error: no encoder' >&2; exit 7"#,
    );
    let status = isolated(&home, "cortetsu-record", &["start"]).status();
    assert_eq!(status.unwrap().code(), Some(7));
    let state = fs::read(home.path().join("state/cortetsu/record/state.json")).unwrap();
    assert_eq!(state, b"{}\n");
    let notices = home.path().join("notices");
    let begun = std::time::Instant::now();
    // The notice is not waited for, and its file exists before its text does.
    let said = loop {
        let text = fs::read_to_string(&notices).unwrap_or_default();
        if text.ends_with('\n') || begun.elapsed().as_secs() >= 3 {
            break text;
        }
        std::thread::sleep(std::time::Duration::from_millis(10));
    };
    assert!(said.contains("gsr error: no encoder"), "{said}");
}

#[test]
fn pomodoro_daemon_adopts_a_promoted_helper_on_wake() {
    use std::{
        os::unix::fs::PermissionsExt,
        thread,
        time::{Duration, Instant},
    };
    let home = TempDir::new().unwrap();
    let generation = home.path().join("helpers-new");
    fs::create_dir_all(&generation).unwrap();
    let wrapper = generation.join("cortetsu-pomodoro");
    // The "new" helper records the PID it runs as; exec keeps the daemon's PID.
    fs::write(
        &wrapper,
        "#!/bin/sh\necho $$ > \"$HOME/reexec\"\nexec sleep 30\n",
    )
    .unwrap();
    fs::set_permissions(&wrapper, fs::Permissions::from_mode(0o755)).unwrap();
    fs::create_dir_all(home.path().join(".local/bin")).unwrap();
    let mut daemon = command(&home, "cortetsu-pomodoro", &["daemon"])
        .spawn()
        .unwrap();
    let lock = home.path().join("state/cortetsu/pomodoro-daemon.lock");
    let deadline = Instant::now() + Duration::from_secs(5);
    while fs::read_to_string(&lock)
        .map(|s| s.trim().is_empty())
        .unwrap_or(true)
    {
        assert!(Instant::now() < deadline, "daemon did not start");
        thread::sleep(Duration::from_millis(20));
    }
    std::os::unix::fs::symlink(&wrapper, home.path().join(".local/bin/cortetsu-pomodoro")).unwrap();
    assert!(
        command(&home, "cortetsu-pomodoro", &["wake"])
            .status()
            .unwrap()
            .success()
    );
    let marker = home.path().join("reexec");
    while !marker.exists() {
        if Instant::now() > deadline + Duration::from_secs(5) {
            let _ = daemon.kill();
            panic!("daemon did not re-execute into the promoted helper");
        }
        thread::sleep(Duration::from_millis(20));
    }
    thread::sleep(Duration::from_millis(50));
    let pid: u32 = fs::read_to_string(&marker).unwrap().trim().parse().unwrap();
    assert_eq!(
        pid,
        daemon.id(),
        "re-exec must keep the PID owned by Quickshell"
    );
    let _ = daemon.kill();
    let _ = daemon.wait();
}

#[test]
fn product_themes_restore_scheme_variant_and_origin() {
    let home = TempDir::new().unwrap();
    let path = home.path().join("state/cortetsu/scheme.json");
    let run = |args: &[&str]| {
        let output = command(&home, "cortetsu-scheme", args)
            .env("CORTETSU_SKIP_RELOAD", "1")
            .output()
            .unwrap();
        assert!(
            output.status.success(),
            "{}",
            String::from_utf8_lossy(&output.stderr)
        );
    };
    run(&["set", "-n", "aura", "default"]);
    run(&["set", "-v", "expressive"]);
    run(&["theme", "washi"]);
    run(&["set", "-n", "nebula", "default"]);
    run(&["set", "-v", "vibrant"]);
    run(&["theme", "ink"]);
    let ink: Value = serde_json::from_slice(&fs::read(&path).unwrap()).unwrap();
    assert_eq!(ink["name"], "aura");
    assert_eq!(ink["variant"], "expressive");
    assert_eq!(ink["origin"], "manual");
    run(&["theme", "washi"]);
    let washi: Value = serde_json::from_slice(&fs::read(&path).unwrap()).unwrap();
    assert_eq!(washi["name"], "nebula");
    assert_eq!(washi["variant"], "vibrant");
    assert_eq!(washi["themeProfiles"]["ink"]["name"], "aura");
    // A theme never visited starts from its own scheme: manual choices made
    // under Ink or Washi do not leak into it.
    run(&["theme", "kurogane"]);
    let kurogane: Value = serde_json::from_slice(&fs::read(&path).unwrap()).unwrap();
    assert_eq!(kurogane["name"], "kurogane");
    assert_eq!(kurogane["origin"], "theme");
    assert_eq!(kurogane["themeProfiles"]["washi"]["name"], "nebula");
    assert_eq!(kurogane["themeProfiles"]["ink"]["name"], "aura");
    fs::write(&path, b"{broken").unwrap();
    let output = command(&home, "cortetsu-scheme", &["theme", "ink"])
        .output()
        .unwrap();
    assert!(!output.status.success());
    assert_eq!(fs::read(&path).unwrap(), b"{broken");
}

#[test]
fn theme_migrates_legacy_owner_and_rejects_stale_switches() {
    let home = TempDir::new().unwrap();
    let path = home.path().join("state/cortetsu/scheme.json");
    let run = |args: &[&str]| {
        command(&home, "cortetsu-scheme", args)
            .env("CORTETSU_SKIP_RELOAD", "1")
            .output()
            .unwrap()
    };
    assert!(run(&["set", "-n", "aura", "default"]).status.success());
    // Legacy selections predate explicit theme ownership. Modern `set` always
    // records it, so remove that field to exercise the migration boundary.
    let mut legacy: Value = serde_json::from_slice(&fs::read(&path).unwrap()).unwrap();
    legacy.as_object_mut().unwrap().remove("themeId");
    fs::write(&path, serde_json::to_vec(&legacy).unwrap()).unwrap();
    assert!(run(&["theme", "ink", "--from", "washi"]).status.success());
    let migrated: Value = serde_json::from_slice(&fs::read(&path).unwrap()).unwrap();
    assert_eq!(migrated["themeId"], "ink");
    assert_eq!(migrated["themeProfiles"]["washi"]["name"], "aura");
    let before = fs::read(&path).unwrap();
    assert!(
        !run(&["theme", "kurogane", "--from", "washi"])
            .status
            .success()
    );
    assert_eq!(before, fs::read(&path).unwrap());
}

#[test]
fn theme_commit_ack_does_not_wait_for_hyprland_projection() {
    let home = TempDir::new().unwrap();
    let state = home.path().join("state/cortetsu");
    fs::create_dir_all(&state).unwrap();
    fs::write(
        state.join("scheme.json"),
        json!({"themeId": "ink", "schema": 1, "name": "aura", "flavour": "default", "colours": {}})
            .to_string(),
    )
    .unwrap();
    let lock = fs::OpenOptions::new()
        .create(true)
        .truncate(false)
        .read(true)
        .write(true)
        .open(state.join("hypr-scheme.lock"))
        .unwrap();
    lock.lock_exclusive().unwrap();

    let output = command(
        &home,
        "cortetsu-scheme",
        &["theme", "washi", "--from", "ink", "--defer-projections"],
    )
    .env("CORTETSU_SKIP_RELOAD", "1")
    .output()
    .unwrap();
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    let acknowledged: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(acknowledged["themeId"], "washi");
    assert_eq!(acknowledged["committed"], true);
    let committed: Value =
        serde_json::from_slice(&fs::read(state.join("scheme.json")).unwrap()).unwrap();
    assert_eq!(committed["themeId"], "washi");
    FileExt::unlock(&lock).unwrap();
}

#[test]
fn theme_projection_without_a_palette_keeps_base_terminal_colours() {
    let home = TempDir::new().unwrap();
    let state = home.path().join("state/cortetsu");
    fs::create_dir_all(&state).unwrap();

    let committed = command(
        &home,
        "cortetsu-scheme",
        &["theme", "washi", "--from", "ink", "--defer-projections"],
    )
    .env("CORTETSU_SKIP_RELOAD", "1")
    .output()
    .unwrap();
    assert!(
        committed.status.success(),
        "{}",
        String::from_utf8_lossy(&committed.stderr)
    );

    let projected = command(&home, "cortetsu-scheme", &["sync-projections"])
        .env("CORTETSU_SKIP_RELOAD", "1")
        .output()
        .unwrap();
    assert!(
        projected.status.success(),
        "{}",
        String::from_utf8_lossy(&projected.stderr)
    );
    assert!(
        fs::read_to_string(state.join("kitty-colors.conf"))
            .unwrap()
            .contains("background #f5efe4")
    );
}

#[test]
fn corrupt_saved_theme_snapshot_is_rejected_without_mutation() {
    let home = TempDir::new().unwrap();
    let path = home.path().join("state/cortetsu/scheme.json");
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    let corrupt = json!({
        "themeId": "ink",
        "schema": 2,
        "origin": "manual",
        "name": "aura",
        "flavour": "default",
        "colours": {},
        "themeProfiles": {"washi": {"foo": "bar"}}
    });
    fs::write(&path, serde_json::to_vec(&corrupt).unwrap()).unwrap();
    let before = fs::read(&path).unwrap();
    let output = command(
        &home,
        "cortetsu-scheme",
        &["theme", "washi", "--from", "ink"],
    )
    .output()
    .unwrap();
    assert!(!output.status.success());
    assert_eq!(fs::read(path).unwrap(), before);
}

#[test]
fn wallpaper_updates_keep_theme_archive_and_restore_wallpaper_origin() {
    let home = TempDir::new().unwrap();
    let state = home.path().join("state/cortetsu");
    fs::create_dir_all(&state).unwrap();
    let path = state.join("scheme.json");
    let fixture: Value =
        serde_json::from_str(include_str!("fixtures/legacy-palettes.json")).unwrap();
    let mut colours = fixture["cases"][0]["colours"].clone();
    colours["primary"] = json!("123456");
    fs::write(
        &path,
        serde_json::to_vec(&json!({
            "schema": 2,
            "name": "dynamic",
            "flavour": "default",
            "variant": "tonal-spot",
            "mode": "dark",
            "origin": "wallpaper",
            "colours": colours,
            "themeId": "ink"
        }))
        .unwrap(),
    )
    .unwrap();
    fs::create_dir_all(home.path().join("config/cortetsu")).unwrap();
    fs::write(
        home.path().join("config/cortetsu/preferences.json"),
        r#"{"smartScheme":true}"#,
    )
    .unwrap();

    let output = command(
        &home,
        "cortetsu-scheme",
        &["theme", "washi", "--from", "ink"],
    )
    .env("CORTETSU_SKIP_RELOAD", "1")
    .output()
    .unwrap();
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );

    let mut updated_colours = fixture["cases"][0]["colours"].clone();
    updated_colours["primary"] = json!("abcdef");
    let update = json!({
        "name": "dynamic",
        "flavour": "default",
        "mode": "dark",
        "variant": "tonal-spot",
        "colours": updated_colours
    });
    let mut child = command(&home, "cortetsu-scheme", &["apply-wallpaper-colors"])
        .stdin(Stdio::piped())
        .spawn()
        .unwrap();
    child
        .stdin
        .take()
        .unwrap()
        .write_all(serde_json::to_string(&update).unwrap().as_bytes())
        .unwrap();
    assert_eq!(child.wait().unwrap().code(), Some(0));
    let updated: Value = serde_json::from_slice(&fs::read(&path).unwrap()).unwrap();
    assert_eq!(updated["themeId"], "washi");
    assert!(updated["themeProfiles"]["ink"].is_object());
    assert_eq!(updated["origin"], "wallpaper");
    assert_eq!(updated["colours"]["primary"], "abcdef");

    let output = command(
        &home,
        "cortetsu-scheme",
        &["theme", "ink", "--from", "washi"],
    )
    .env("CORTETSU_SKIP_RELOAD", "1")
    .output()
    .unwrap();
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    let restored: Value = serde_json::from_slice(&fs::read(&path).unwrap()).unwrap();
    assert_eq!(restored["origin"], "wallpaper");
    assert_eq!(restored["colours"]["primary"], "123456");
    assert_eq!(restored["themeId"], "ink");
}

// ---- cortetsu-alarm ------------------------------------------------------

fn alarm(home: &TempDir, args: &[&str]) -> std::process::Output {
    command(home, "cortetsu-alarm", args).output().unwrap()
}
fn alarm_ok(home: &TempDir, args: &[&str]) -> Value {
    payload(command(home, "cortetsu-alarm", args))
}
fn alarm_state_path(home: &TempDir) -> PathBuf {
    home.path().join("state/cortetsu/alarms.json")
}
fn unix_now() -> f64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_secs_f64()
}
/// An alarm whose local time passed `seconds_ago` seconds before now, armed
/// two minutes earlier than that, so one settle makes it due.
fn due_alarm(id: u32, seconds_ago: i64, days: Value) -> Value {
    let now = unix_now();
    let at = chrono::DateTime::from_timestamp((now as i64) - seconds_ago, 0)
        .unwrap()
        .with_timezone(&chrono::Local);
    json!({"id":id,"time":at.format("%H:%M").to_string(),"days":days,"label":format!("a{id}"),
        "enabled":true,"armedAt":now - seconds_ago as f64 - 120.0})
}

#[test]
fn alarm_add_list_enable_disable_remove() {
    let home = TempDir::new().unwrap();
    let empty = alarm_ok(&home, &["list"]);
    assert_eq!(empty["alarms"], json!([]));
    assert_eq!(empty["schema"], 1);
    let a = alarm_ok(
        &home,
        &["add", "7:30", "--days", "lun,vie", "--label", "Gimnasio"],
    );
    assert_eq!(a["added"], 1);
    assert_eq!(a["alarms"][0]["time"], "07:30");
    assert_eq!(a["alarms"][0]["days"], json!([1, 5]));
    assert_eq!(a["alarms"][0]["label"], "Gimnasio");
    assert!(a["alarms"][0]["nextFire"].as_f64().unwrap() > unix_now());
    let b = alarm_ok(&home, &["add", "06:00", "--once"]);
    assert_eq!(b["added"], 2);
    assert_eq!(b["alarms"][0]["time"], "06:00", "sorted by time");
    assert_eq!(b["alarms"][0]["days"], json!([]));
    let c = alarm_ok(&home, &["add", "22:15"]);
    assert_eq!(
        c["alarms"][2]["days"],
        json!([1, 2, 3, 4, 5, 6, 7]),
        "every day by default"
    );
    let off = alarm_ok(&home, &["disable", "1"]);
    let one = off["alarms"]
        .as_array()
        .unwrap()
        .iter()
        .find(|a| a["id"] == 1)
        .unwrap();
    assert_eq!(
        (one["enabled"].clone(), one["nextFire"].clone()),
        (json!(false), json!(0.0))
    );
    let on = alarm_ok(&home, &["enable", "1"]);
    assert!(
        on["alarms"]
            .as_array()
            .unwrap()
            .iter()
            .find(|a| a["id"] == 1)
            .unwrap()["nextFire"]
            .as_f64()
            .unwrap()
            > 0.0
    );
    let rest = alarm_ok(&home, &["remove", "2"]);
    assert_eq!(rest["alarms"].as_array().unwrap().len(), 2);
    // ids do not come back
    assert_eq!(alarm_ok(&home, &["add", "09:00"])["added"], 4);
    // the state file is private and equals what list prints
    assert_eq!(
        fs::metadata(alarm_state_path(&home))
            .unwrap()
            .permissions()
            .mode()
            & 0o777,
        0o600
    );
    let listed = alarm_ok(&home, &["list"]);
    let stored: Value =
        serde_json::from_slice(&fs::read(alarm_state_path(&home)).unwrap()).unwrap();
    assert_eq!(listed, stored);
}

#[test]
fn alarm_rejects_bad_input_with_exit_2_and_a_spanish_message() {
    let home = TempDir::new().unwrap();
    alarm_ok(&home, &["add", "07:00"]);
    let before = fs::read(alarm_state_path(&home)).unwrap();
    for (args, needle) in [
        (&["add", "25:00"][..], "HH:MM"),
        (&["add", "7"], "HH:MM"),
        (&["add"], "Falta la hora"),
        (&["add", "07:00", "--days", "lun,lun"], "repetido"),
        (&["add", "07:00", "--days", "otroDia"], "día válido"),
        (
            &["add", "07:00", "--once", "--days", "lun"],
            "no se pueden combinar",
        ),
        (&["add", "07:00", "--label"], "necesita un valor"),
        (&["add", "07:00", "--ruido"], "Opción desconocida"),
        (&["add", "07:00", "08:00"], "Sobra"),
        (&["remove", "9"], "No existe la alarma 9"),
        (&["remove", "x"], "número de alarma"),
        (&["remove"], "Indica el número"),
        (&["enable", "0"], "número de alarma"),
        (&["disable", "9"], "No existe"),
        (&["snooze"], "ninguna alarma sonando"),
        (&["snooze", "0"], "minutos de 1 a 120"),
        (&["snooze", "999"], "minutos de 1 a 120"),
        (&["snooze", "1", "2"], "Sobran"),
        (&["dismiss", "1"], "no admite"),
        (&["list", "x"], "no admite"),
        (&["explota"], "Orden desconocida"),
    ] {
        let o = alarm(&home, args);
        assert_eq!(o.status.code(), Some(2), "{args:?}");
        let message = String::from_utf8_lossy(&o.stderr).to_string();
        assert!(message.contains(needle), "{args:?}: {message}");
        assert!(o.stdout.is_empty(), "{args:?}");
    }
    assert_eq!(
        fs::read(alarm_state_path(&home)).unwrap(),
        before,
        "a rejected command changes nothing"
    );
    let long = "x".repeat(61);
    assert_eq!(
        alarm(&home, &["add", "07:00", "--label", &long])
            .status
            .code(),
        Some(2)
    );
}

#[test]
fn alarm_due_rings_once_and_snooze_and_dismiss_answer_it() {
    let home = TempDir::new().unwrap();
    let dir = alarm_state_path(&home);
    fs::create_dir_all(dir.parent().unwrap()).unwrap();
    let all = json!([1, 2, 3, 4, 5, 6, 7]);
    fs::write(
        &dir,
        json!({"alarms":[due_alarm(1, 20, all.clone()), due_alarm(2, 20, json!([]))]}).to_string(),
    )
    .unwrap();
    let s = alarm_ok(&home, &["list"]);
    assert_eq!(s["ringing"].as_array().unwrap().len(), 2);
    assert_eq!(s["ringing"][0]["notified"], false);
    let by_id = |s: &Value, id: u64| {
        s["alarms"]
            .as_array()
            .unwrap()
            .iter()
            .find(|a| a["id"] == id)
            .unwrap()
            .clone()
    };
    assert_eq!(
        by_id(&s, 2)["enabled"],
        false,
        "a one-time alarm turns off when it rings"
    );
    assert_eq!(by_id(&s, 1)["enabled"], true);
    // ringing once: a second look changes nothing
    assert_eq!(alarm_ok(&home, &["list"]), s);
    let snoozed = alarm_ok(&home, &["snooze", "5"]);
    assert_eq!(snoozed["ringing"], json!([]));
    let until = by_id(&snoozed, 1)["snoozeUntil"].as_f64().unwrap();
    assert!((until - unix_now() - 300.0).abs() < 5.0, "{until}");
    assert_eq!(
        by_id(&snoozed, 2)["nextFire"],
        by_id(&snoozed, 2)["snoozeUntil"],
        "a one-time alarm can be snoozed"
    );
    // disabling a snoozed alarm cancels the snooze
    let cancelled = alarm_ok(&home, &["disable", "1"]);
    assert_eq!(by_id(&cancelled, 1)["snoozeUntil"], 0.0);
    // dismiss with nothing ringing is not an error
    assert!(alarm(&home, &["dismiss"]).status.success());
    // the default snooze is nine minutes
    fs::write(&dir, json!({"alarms":[due_alarm(3, 5, all)]}).to_string()).unwrap();
    alarm_ok(&home, &["list"]);
    let nine = alarm_ok(&home, &["snooze"]);
    let until = by_id(&nine, 3)["snoozeUntil"].as_f64().unwrap();
    assert!((until - unix_now() - 540.0).abs() < 5.0, "{until}");
    // dismiss stops what rings
    fs::write(
        &dir,
        json!({"alarms":[due_alarm(4, 5, json!([1,2,3,4,5,6,7]))]}).to_string(),
    )
    .unwrap();
    assert_eq!(
        alarm_ok(&home, &["list"])["ringing"]
            .as_array()
            .unwrap()
            .len(),
        1
    );
    assert_eq!(alarm_ok(&home, &["dismiss"])["ringing"], json!([]));
}

#[test]
fn alarm_late_after_suspension_is_missed_not_ringing() {
    let home = TempDir::new().unwrap();
    let path = alarm_state_path(&home);
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    let all = json!([1, 2, 3, 4, 5, 6, 7]);
    // One alarm 9 minutes late (rings), one 11 minutes late (lost). Their times differ.
    fs::write(
        &path,
        json!({"alarms":[due_alarm(1, 9 * 60, all.clone()), due_alarm(2, 11 * 60, all)]})
            .to_string(),
    )
    .unwrap();
    let s = alarm_ok(&home, &["list"]);
    let ids = |v: &Value| {
        v.as_array()
            .unwrap()
            .iter()
            .map(|r| r["id"].as_u64().unwrap())
            .collect::<Vec<_>>()
    };
    // Minute rounding can move an alarm by under a minute, never across the 10 minute line.
    assert_eq!(ids(&s["ringing"]), vec![1]);
    assert_eq!(ids(&s["missed"]), vec![2]);
    assert_eq!(alarm_ok(&home, &["dismiss"])["missed"], json!([]));
}

#[test]
fn alarm_state_old_shape_loads_and_corrupt_file_is_set_aside() {
    let home = TempDir::new().unwrap();
    let path = alarm_state_path(&home);
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(
        &path,
        r#"{"alarms":[{"id":5,"time":"6:05","days":[5,1]},{"id":"x"}]}"#,
    )
    .unwrap();
    let s = alarm_ok(&home, &["list"]);
    assert_eq!(s["alarms"].as_array().unwrap().len(), 1);
    assert_eq!(s["alarms"][0]["time"], "06:05");
    assert_eq!(s["alarms"][0]["days"], json!([1, 5]));
    assert_eq!(s["nextId"], 6);
    assert_eq!(alarm_ok(&home, &["add", "07:00"])["added"], 6);
    // not JSON at all: kept for the user, work goes on from an empty list
    let kept = |dir: &std::path::Path| {
        let mut v: Vec<_> = fs::read_dir(dir)
            .unwrap()
            .map(|e| e.unwrap().path())
            .filter(|p| {
                p.file_name()
                    .unwrap()
                    .to_string_lossy()
                    .starts_with("alarms.json.corrupt-")
            })
            .collect();
        v.sort();
        v
    };
    fs::write(&path, b"{ this is not json").unwrap();
    let fresh = alarm_ok(&home, &["list"]);
    assert_eq!(fresh["alarms"], json!([]));
    let first = kept(path.parent().unwrap());
    assert_eq!(first.len(), 1);
    assert_eq!(fs::read(&first[0]).unwrap(), b"{ this is not json");
    // an array (valid JSON, wrong shape) is also set aside, without
    // overwriting the first one even inside the same second
    fs::write(&path, b"[1,2]").unwrap();
    assert_eq!(alarm_ok(&home, &["list"])["alarms"], json!([]));
    let both = kept(path.parent().unwrap());
    assert_eq!(both.len(), 2);
    let contents: Vec<Vec<u8>> = both.iter().map(|p| fs::read(p).unwrap()).collect();
    assert!(
        contents.contains(&b"{ this is not json".to_vec()) && contents.contains(&b"[1,2]".to_vec())
    );
}

#[test]
fn alarm_unreadable_state_is_never_overwritten() {
    let home = TempDir::new().unwrap();
    alarm_ok(&home, &["add", "07:00", "--label", "mia"]);
    let path = alarm_state_path(&home);
    fs::set_permissions(&path, fs::Permissions::from_mode(0o000)).unwrap();
    // root reads anything: nothing to check there
    if fs::read(&path).is_ok() {
        return;
    }
    let o = alarm(&home, &["list"]);
    assert!(
        !o.status.success(),
        "an unreadable file is an error, not an empty list"
    );
    assert!(String::from_utf8_lossy(&o.stderr).contains("no se pudo leer"));
    assert!(!alarm(&home, &["add", "08:00"]).status.success());
    fs::set_permissions(&path, fs::Permissions::from_mode(0o600)).unwrap();
    let back = alarm_ok(&home, &["list"]);
    assert_eq!(
        back["alarms"].as_array().unwrap().len(),
        1,
        "the alarm survived"
    );
    assert_eq!(back["alarms"][0]["label"], "mia");
    let stray = fs::read_dir(path.parent().unwrap())
        .unwrap()
        .any(|e| e.unwrap().file_name().to_string_lossy().contains("corrupt"));
    assert!(!stray, "no .corrupt copy was made");
}

#[test]
fn alarm_with_unreadable_days_is_kept_off_and_cannot_be_enabled() {
    let home = TempDir::new().unwrap();
    let path = alarm_state_path(&home);
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(
        &path,
        json!({"alarms":[{"id":1,"time":"07:00","days":"lun","label":"x"},{"id":2,"time":"08:00","days":[1]}]}).to_string(),
    )
    .unwrap();
    let s = alarm_ok(&home, &["list"]);
    let one = &s["alarms"]
        .as_array()
        .unwrap()
        .iter()
        .find(|a| a["id"] == 1)
        .unwrap()
        .clone();
    assert_eq!(
        (
            one["enabled"].clone(),
            one["damaged"].clone(),
            one["nextFire"].clone()
        ),
        (json!(false), json!(true), json!(0.0))
    );
    let o = alarm(&home, &["enable", "1"]);
    assert_eq!(o.status.code(), Some(2));
    assert!(String::from_utf8_lossy(&o.stderr).contains("dañados"));
    // the healthy one is untouched and the damaged one survives a rewrite
    let again = alarm_ok(&home, &["add", "09:00"]);
    assert_eq!(again["alarms"].as_array().unwrap().len(), 3);
    assert!(
        again["alarms"]
            .as_array()
            .unwrap()
            .iter()
            .any(|a| a["id"] == 1 && a["damaged"] == true)
    );
    assert!(
        alarm(&home, &["remove", "1"]).status.success(),
        "it can be removed"
    );
}

#[test]
fn alarm_daemon_waits_for_a_lock_that_is_about_to_be_released() {
    let home = TempDir::new().unwrap();
    let dir = home.path().join("state/cortetsu");
    fs::create_dir_all(&dir).unwrap();
    // What `wake` does for an instant, here for a second: hold the lock.
    let holder = fs::OpenOptions::new()
        .create(true)
        .write(true)
        .truncate(false)
        .open(dir.join("alarm-daemon.lock"))
        .unwrap();
    holder.lock_exclusive().unwrap();
    let daemon = ChildGuard(
        command(&home, "cortetsu-alarm", &["daemon"])
            .spawn()
            .unwrap(),
    );
    std::thread::sleep(Duration::from_millis(700));
    let mut daemon = daemon;
    assert!(
        daemon.0.try_wait().unwrap().is_none(),
        "the daemon waits instead of exiting"
    );
    holder.unlock().unwrap();
    wait_until(|| {
        fs::read_to_string(dir.join("alarm-daemon.lock"))
            .is_ok_and(|v| v.trim() == daemon.0.id().to_string())
    });
    // a daemon that really loses (the first one still runs) gives up after the wait
    let started = Instant::now();
    assert!(
        command(&home, "cortetsu-alarm", &["daemon"])
            .status()
            .unwrap()
            .success()
    );
    assert!(
        started.elapsed() >= Duration::from_secs(4),
        "{:?}",
        started.elapsed()
    );
}

#[test]
fn alarm_daemon_is_a_singleton_that_idles() {
    let home = TempDir::new().unwrap();
    let dir = home.path().join("state/cortetsu");
    let daemon = ChildGuard(
        command(&home, "cortetsu-alarm", &["daemon"])
            .spawn()
            .unwrap(),
    );
    wait_until(|| {
        fs::read_to_string(dir.join("alarm-daemon.lock"))
            .is_ok_and(|v| v.trim() == daemon.0.id().to_string())
    });
    // the second one exits at once, quietly
    assert!(
        command(&home, "cortetsu-alarm", &["daemon"])
            .status()
            .unwrap()
            .success()
    );
    let switches = || {
        fs::read_to_string(format!("/proc/{}/status", daemon.0.id()))
            .unwrap()
            .lines()
            .find(|l| l.starts_with("voluntary_ctxt_switches:"))
            .unwrap()
            .split_whitespace()
            .last()
            .unwrap()
            .parse::<u64>()
            .unwrap()
    };
    std::thread::sleep(std::time::Duration::from_millis(300));
    let before = switches();
    std::thread::sleep(std::time::Duration::from_millis(500));
    assert!(switches() - before <= 1, "idle daemon polls");
    // wake reaches it and it settles a new alarm into the file without a CLI settle
    alarm_ok(&home, &["add", "07:00"]);
    assert!(
        command(&home, "cortetsu-alarm", &["wake"])
            .status()
            .unwrap()
            .success()
    );
}

// ---- cortetsu-worldclock --------------------------------------------------

#[test]
fn worldclock_cli_reports_zones_and_rejects_bad_input() {
    let home = TempDir::new().unwrap();
    let zones = std::path::Path::new("/usr/share/zoneinfo");
    if !zones.join("Europe/Madrid").exists() {
        eprintln!("sin tzdata: se omite");
        return;
    }
    let run = |args: &[&str]| {
        let mut c = command(&home, "cortetsu-worldclock", args);
        c.env("TZ", "America/Costa_Rica")
            .env("CORTETSU_ZONEINFO", zones);
        c
    };
    // 2026-07-01 18:00 in Costa Rica: 02:00 the next day in Madrid (summer).
    let report = payload(run(&[
        "now",
        "--at",
        "1782950400",
        "Europe/Madrid",
        "No/Existe",
    ]));
    assert_eq!(report["local"]["zone"], "America/Costa_Rica");
    assert_eq!(report["zones"][0]["hour"], 2);
    assert_eq!(report["zones"][0]["diffMinutes"], 480);
    assert_eq!(report["zones"][0]["dayDelta"], 1);
    assert!(report["zones"][0]["nextChange"].is_i64());
    assert_eq!(report["zones"][1]["error"], "zona desconocida");
    // 14:00 here on the 2nd is 22:00 in Madrid.
    let converted = payload(run(&[
        "convert",
        "--at",
        "1782950400",
        "14:00",
        "Europe/Madrid",
    ]));
    assert_eq!(converted["zones"][0]["hour"], 22);
    let found = payload(run(&["search", "kolkata"]));
    assert_eq!(found["results"][0]["zone"], "Asia/Kolkata");
    assert_eq!(found["query"], "kolkata");
    for bad in [&["convert", "25:00", "UTC"][..], &["now", "--at", "x"], &[]] {
        assert_eq!(run(bad).output().unwrap().status.code(), Some(2), "{bad:?}");
    }
}

/// A clipse that writes down what reaches it, and a `config/clipse` with a history.
fn clipboard(home: &TempDir, history: &Value) -> impl Fn(&[&str]) -> Command + use<> {
    let bin = home.path().join("bin");
    fs::create_dir_all(&bin).unwrap();
    fs::create_dir_all(home.path().join("run")).unwrap();
    let fake = bin.join("clipse");
    fs::write(&fake, "#!/bin/sh\ncat >> \"$HOME/stored\"\n").unwrap();
    fs::set_permissions(&fake, fs::Permissions::from_mode(0o755)).unwrap();
    let folder = home.path().join("config/clipse");
    fs::create_dir_all(folder.join("tmp_files")).unwrap();
    fs::write(
        folder.join("clipboard_history.json"),
        json!({ "clipboardHistory": history }).to_string(),
    )
    .unwrap();
    fs::write(
        folder.join("config.json"),
        r#"{"maxHistory":100,"excludedApps":["KeePassXC"],"theme":"x"}"#,
    )
    .unwrap();
    let root = home.path().to_path_buf();
    let base = command(home, "cortetsu-privacy", &[]);
    let vars: Vec<_> = base
        .get_envs()
        .filter_map(|(k, v)| Some((k.to_owned(), v?.to_owned())))
        .collect();
    move |args| {
        let mut c = Command::new(env!("CARGO_BIN_EXE_cortetsu-desktop-runtime"));
        c.arg("cortetsu-privacy")
            .args(args)
            .envs(vars.clone())
            .env("XDG_RUNTIME_DIR", root.join("run"))
            .env(
                "PATH",
                format!("{}:/usr/bin:/bin", root.join("bin").display()),
            );
        c
    }
}
fn copy(mut c: Command, what: &str) {
    let mut child = c.stdin(Stdio::piped()).spawn().unwrap();
    child
        .stdin
        .take()
        .unwrap()
        .write_all(what.as_bytes())
        .unwrap();
    assert!(child.wait().unwrap().success());
}

#[test]
fn nothing_copied_during_a_pause_reaches_the_history() {
    let home = TempDir::new().unwrap();
    let run = clipboard(&home, &json!([]));
    let stored = || fs::read_to_string(home.path().join("stored")).unwrap_or_default();
    copy(run(&["store"]), "uno ");
    let pause = home.path().join("run/cortetsu/clipboard-pause.json");
    fs::create_dir_all(pause.parent().unwrap()).unwrap();
    fs::write(&pause, r#"{"until":0}"#).unwrap();
    copy(run(&["store"]), &"secreto ".repeat(100_000));
    assert_eq!(payload(run(&["status"]))["paused"], true);
    assert_eq!(stored(), "uno ");
    // Its time is up: it ends by itself.
    fs::write(&pause, r#"{"until":12}"#).unwrap();
    copy(run(&["store"]), "dos ");
    assert_eq!(payload(run(&["status"]))["paused"], false);
    fs::write(&pause, r#"{"until":0}"#).unwrap();
    assert_eq!(payload(run(&["resume"]))["paused"], false);
    copy(run(&["store"]), "tres");
    assert_eq!(stored(), "uno dos tres");
    for bad in ["0", "-3", "NaN", "inf", "x", "99999999"] {
        assert!(!run(&["pause", bad]).output().unwrap().status.success());
    }
}

#[test]
fn an_entry_that_expires_goes_with_its_image_and_nothing_else_does() {
    let home = TempDir::new().unwrap();
    let images = home.path().join("config/clipse/tmp_files");
    let outside = home.path().join("outside.png");
    let entry = |recorded: &str, value: &str, file: Option<&PathBuf>| json!({"recorded": recorded, "value": value, "filePath": file.map_or_else(|| "null".into(), |f| f.display().to_string()), "pinned": recorded == "3"});
    let (a, b) = (images.join("a.png"), images.join("b.png"));
    let run = clipboard(
        &home,
        &json!([
            entry("1", "clave", None),
            entry("2", "", Some(&a)),
            entry("3", "queda", None),
            entry("4", "", Some(&b)),
            entry("5", "fuera", Some(&outside))
        ]),
    );
    for (file, bytes) in [(&a, "A"), (&b, "B"), (&outside, "C")] {
        fs::write(file, bytes).unwrap();
    }
    let path = home.path().join("config/clipse/clipboard_history.json");
    let left = || -> Vec<String> {
        serde_json::from_slice::<Value>(&fs::read(&path).unwrap()).unwrap()["clipboardHistory"]
            .as_array()
            .unwrap()
            .iter()
            .map(|e| e["recorded"].as_str().unwrap().into())
            .collect()
    };
    for recorded in ["1", "2", "5"] {
        payload(run(&["expire", recorded, "10"]));
    }
    payload(run(&["expire", "3", "10"]));
    let said = payload(run(&["expire", "3", "off"]));
    let mut waiting: Vec<_> = said["expiring"].as_object().unwrap().keys().collect();
    waiting.sort();
    assert_eq!(waiting, ["1", "2", "5"]);
    // The answer and the file of deadlines carry no copied text.
    let deadlines = home.path().join("state/cortetsu/clipboard/expiry.json");
    let kept = fs::read_to_string(&deadlines).unwrap();
    assert!(!said.to_string().contains("clave") && !kept.contains("clave"));
    payload(run(&["sweep"]));
    assert_eq!(left().len(), 5, "nothing is due yet");

    // Pasted again meanwhile: recorded anew, the same content.
    let mut history: Value = serde_json::from_slice(&fs::read(&path).unwrap()).unwrap();
    history["clipboardHistory"][0]["recorded"] = json!("9");
    fs::write(&path, history.to_string()).unwrap();
    let due: serde_json::Map<String, Value> =
        serde_json::from_str::<serde_json::Map<String, Value>>(&kept)
            .unwrap()
            .into_iter()
            .map(|(key, _)| (key, json!(1)))
            .collect();
    fs::write(&deadlines, Value::Object(due).to_string()).unwrap();
    let said = payload(run(&["sweep"]));
    assert_eq!(left(), ["3", "4"]);
    assert_eq!(
        (said["count"].as_u64(), said["pinned"].as_u64()),
        (Some(2), Some(1))
    );
    assert!(!a.exists() && b.exists());
    assert!(outside.exists(), "only clipse's own images are deleted");
    assert!(!deadlines.exists());
    assert!(
        !run(&["expire", "1", "10"])
            .output()
            .unwrap()
            .status
            .success()
    );
}

/// As clipse does: the whole history is read, and written again at the end.
/// `slow` is what it takes in between.
fn rewriting_clipse(home: &TempDir, slow: &str) {
    fs::write(
        home.path().join("bin/clipse"),
        format!(
            r#"#!/usr/bin/python3
import json, os, sys, time
path = os.environ["XDG_CONFIG_HOME"] + "/clipse/clipboard_history.json"
data = json.load(open(path))
open(os.environ["HOME"] + "/reading", "a").write("x")
time.sleep({slow})
data["clipboardHistory"].insert(0, {{"value": sys.stdin.read(), "recorded": str(time.time_ns()), "filePath": "null", "pinned": False}})
json.dump(data, open(path, "w"))
"#
        ),
    )
    .unwrap();
}
fn feed(mut c: Command, what: &str) -> std::process::Child {
    let mut child = c.stdin(Stdio::piped()).spawn().unwrap();
    child
        .stdin
        .take()
        .unwrap()
        .write_all(what.as_bytes())
        .unwrap();
    child
}
fn values(home: &TempDir) -> Vec<String> {
    let path = home.path().join("config/clipse/clipboard_history.json");
    let mut all: Vec<String> =
        serde_json::from_slice::<Value>(&fs::read(path).unwrap()).unwrap()["clipboardHistory"]
            .as_array()
            .unwrap()
            .iter()
            .map(|e| e["value"].as_str().unwrap().into())
            .collect();
    all.sort();
    all
}
fn wait_for(path: &std::path::Path) {
    for _ in 0..400 {
        if path.exists() {
            return;
        }
        std::thread::sleep(std::time::Duration::from_millis(5));
    }
    panic!("{} never came", path.display());
}
fn make_due(home: &TempDir) {
    let path = home.path().join("state/cortetsu/clipboard/expiry.json");
    let map: serde_json::Map<String, Value> =
        serde_json::from_slice(&fs::read(&path).unwrap()).unwrap();
    let map: serde_json::Map<String, Value> =
        map.into_iter().map(|(key, _)| (key, json!(1))).collect();
    fs::write(&path, Value::Object(map).to_string()).unwrap();
}

#[test]
fn a_copy_and_a_sweep_at_once_lose_nothing() {
    // The sweep comes while clipse holds an old reading: it waits for it.
    let home = TempDir::new().unwrap();
    let plain = |value: &str, recorded: &str| json!({"recorded": recorded, "value": value, "filePath": "null", "pinned": false});
    let run = clipboard(&home, &json!([plain("X", "1"), plain("queda", "2")]));
    rewriting_clipse(&home, "0.3");
    payload(run(&["expire", "1", "10"]));
    make_due(&home);
    let mut one = feed(run(&["store"]), "Y");
    wait_for(&home.path().join("reading"));
    payload(run(&["sweep"]));
    assert!(one.wait().unwrap().success());
    assert_eq!(values(&home), ["Y", "queda"]);

    // The copy comes while the sweep is reading, which a big image makes long.
    let home = TempDir::new().unwrap();
    let big = home.path().join("config/clipse/tmp_files/big.png");
    let run = clipboard(
        &home,
        &json!([plain("X", "1"), {"recorded": "2", "value": "imagen", "filePath": big, "pinned": false}]),
    );
    rewriting_clipse(&home, "0");
    fs::File::create(&big).unwrap().set_len(40_000_000).unwrap();
    payload(run(&["expire", "1", "10"]));
    make_due(&home);
    let mut sweep = run(&["sweep"]).stdout(Stdio::null()).spawn().unwrap();
    std::thread::sleep(std::time::Duration::from_millis(40));
    // Two kinds at once, as the two that listen do.
    let both = [feed(run(&["store"]), "Y"), feed(run(&["store"]), "Z")];
    for mut child in both {
        assert!(child.wait().unwrap().success());
    }
    assert!(sweep.wait().unwrap().success());
    assert_eq!(values(&home), ["Y", "Z", "imagen"]);
    assert!(big.exists());
}

#[test]
fn what_the_panel_asks_for_is_done_on_what_the_history_holds_now() {
    let home = TempDir::new().unwrap();
    let images = home.path().join("config/clipse/tmp_files");
    let (a, b) = (images.join("a.png"), images.join("b.png"));
    let entry = |recorded: &str, value: &str, file: Option<&PathBuf>| json!({"recorded": recorded, "value": value, "filePath": file.map_or_else(|| "null".into(), |f| f.display().to_string()), "pinned": false, "suyo": 7});
    let run = clipboard(
        &home,
        &json!([
            entry("5", "Y", None),
            entry("4", "a", Some(&a)),
            entry("3", "a otra vez", Some(&a)),
            entry("2", "b", Some(&b)),
            entry("1", "X", None)
        ]),
    );
    for file in [&a, &b] {
        fs::write(file, "A").unwrap();
    }
    payload(run(&["forget", "4"]));
    assert!(a.exists(), "another entry uses it");
    payload(run(&["pin", "1", "on"]));
    // "5" came after the panel read: clearing what it showed leaves it.
    assert_eq!(payload(run(&["clear", "3"]))["pinned"], 1);
    assert_eq!(values(&home), ["X", "Y"]);
    assert!(!a.exists() && !b.exists());
    let path = home.path().join("config/clipse/clipboard_history.json");
    let left: Value = serde_json::from_slice(&fs::read(&path).unwrap()).unwrap();
    assert_eq!(
        left["clipboardHistory"][0]["suyo"], 7,
        "clipse's own fields stay"
    );
    assert!(!run(&["pin", "9", "on"]).output().unwrap().status.success());
    // Only the images of clipse go, and only once the history is saved.
    let foreign = home.path().join("mia.png");
    let up = images.join("../../../mia.png");
    let (folder, mode) = (path.parent().unwrap(), |bits| {
        fs::Permissions::from_mode(bits)
    });
    for file in [&foreign, &a] {
        fs::write(file, "A").unwrap();
    }
    let held = json!({"clipboardHistory": [entry("8", "suya", Some(&foreign)), entry("7", "arriba", Some(&up)), entry("6", "a", Some(&a))]});
    fs::write(&path, held.to_string()).unwrap();
    fs::set_permissions(folder, mode(0o555)).unwrap();
    let refused = run(&["clear", "8"]).output().unwrap();
    fs::set_permissions(folder, mode(0o755)).unwrap();
    if refused.status.success() {
        // Only root writes there all the same.
        assert!(!a.exists());
    } else {
        assert!(a.exists(), "its entry is still in the history");
        payload(run(&["clear", "8"]));
    }
    assert!(foreign.exists() && !a.exists());
    fs::write(&path, "{").unwrap();
    assert!(!run(&["clear", "9"]).output().unwrap().status.success());
    assert_eq!(fs::read_to_string(&path).unwrap(), "{");
}

#[test]
fn a_sweep_that_was_cut_short_is_finished_by_the_next() {
    let home = TempDir::new().unwrap();
    let images = home.path().join("config/clipse/tmp_files");
    let (a, b, link) = (
        images.join("a.png"),
        images.join("b.png"),
        images.join("l.png"),
    );
    let image = |recorded: &str, file: &PathBuf| json!({"recorded": recorded, "value": "", "filePath": file, "pinned": false});
    let run = clipboard(&home, &json!([image("1", &a), image("2", &b)]));
    let outside = home.path().join("outside.png");
    for file in [&a, &b, &outside] {
        fs::write(file, "A").unwrap();
    }
    std::os::unix::fs::symlink(&outside, &link).unwrap();
    payload(run(&["expire", "1", "10"]));
    make_due(&home);
    // As if it had stopped right after writing the history.
    let path = home.path().join("config/clipse/clipboard_history.json");
    fs::write(&path, r#"{"clipboardHistory":[]}"#).unwrap();
    payload(run(&["sweep"]));
    assert!(!a.exists() && !b.exists());
    assert!(link.symlink_metadata().is_ok() && outside.exists());
    assert!(
        !home
            .path()
            .join("state/cortetsu/clipboard/expiry.json")
            .exists()
    );
}

#[test]
fn who_does_not_know_the_lock_makes_a_sweep_wait_and_say_so() {
    let home = TempDir::new().unwrap();
    let run = clipboard(
        &home,
        &json!([{"recorded": "1", "value": "X", "filePath": "null", "pinned": false}]),
    );
    payload(run(&["expire", "1", "10"]));
    make_due(&home);
    // `exec -a` gives a process the arguments wl-paste would have.
    let listen = |kind: &str, target: &str, config: &std::path::Path| {
        let mut c = Command::new("bash");
        c.args([
            "-c",
            "exec -a wl-paste python3 -c 'import time; time.sleep(30)' --type \"$0\" --watch $1",
            kind,
            target,
        ])
        .env("XDG_CONFIG_HOME", config);
        let child = c.spawn().unwrap();
        let line = format!("/proc/{}/cmdline", child.id());
        for _ in 0..400 {
            if fs::read(&line).is_ok_and(|l| l.starts_with(b"wl-paste")) {
                break;
            }
            std::thread::sleep(std::time::Duration::from_millis(5));
        }
        child
    };
    let config = home.path().join("config");
    let said = |word: &str| payload(run(&[word]));
    assert_eq!(said("status")["watcher"], "none");
    let mut other = listen(
        "text",
        "/usr/bin/clipse -wl-store",
        std::path::Path::new("/nonexistent"),
    );
    assert_eq!(said("status")["watcher"], "none", "the one of another home");
    let mut text = listen("text", "/usr/bin/clipse -wl-store", &config);
    let mut mine = listen("image/png", "cortetsu-privacy store", &config);
    let now = said("sweep");
    assert_eq!(
        (&now["watcher"], &now["overdue"], &now["waiting"]),
        (&json!("mixed"), &json!(1), &json!("listener"))
    );
    assert_eq!(values(&home), ["X"]);
    assert!(!run(&["pause"]).output().unwrap().status.success());
    text.kill().unwrap();
    text.wait().unwrap();
    let now = said("sweep");
    assert_eq!(
        (&now["watcher"], &now["overdue"], &now["waiting"]),
        (&json!("partial"), &json!(0), &json!(""))
    );
    assert!(values(&home).is_empty());
    for child in [&mut other, &mut mine] {
        child.kill().unwrap();
        child.wait().unwrap();
    }
}

/// The turn, as a sweep that takes long would have it.
fn hold(home: &TempDir) -> fs::File {
    let path = home.path().join("state/cortetsu/clipboard/history.lock");
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    let file = fs::File::create(path).unwrap();
    file.lock().unwrap();
    file
}
fn of_kind(mut c: Command, kind: &str) -> Command {
    c.env("CORTETSU_CLIPBOARD_KIND", kind);
    c
}

#[test]
fn a_copy_waits_for_its_turn_and_never_writes_without_it() {
    let home = TempDir::new().unwrap();
    let run = clipboard(&home, &json!([]));
    rewriting_clipse(&home, "0");
    let started = home.path().join("reading");
    // Longer than the three seconds it once waited before writing anyway.
    let held = hold(&home);
    let mut waiting = [
        feed(of_kind(run(&["store"]), "text"), "Y"),
        feed(of_kind(run(&["store"]), "image/png"), "Z"),
    ];
    std::thread::sleep(std::time::Duration::from_millis(3500));
    assert!(!started.exists(), "clipse ran while another had the turn");
    drop(held);
    for child in &mut waiting {
        assert!(child.wait().unwrap().success());
    }
    assert_eq!(values(&home), ["Y", "Z"]);
    assert_eq!(payload(run(&["status"]))["lost"], json!({}));

    // No turn in time: nothing is written, and it is said without the text.
    let held = hold(&home);
    let begun = std::time::Instant::now();
    let mut late = feed(of_kind(run(&["store"]), "text"), "secreto");
    assert!(!late.wait().unwrap().success());
    let took = begun.elapsed().as_secs_f64();
    assert!((4.9..7.0).contains(&took), "{took}");
    drop(held);
    assert_eq!(values(&home), ["Y", "Z"]);
    assert_eq!(fs::read_to_string(&started).unwrap(), "xx");
    let said = payload(run(&["status"]));
    assert_eq!(said["lost"]["text"]["reason"], "busy");
    assert_eq!(said["lost"]["text"]["count"], 1);
    let kept = fs::read_to_string(home.path().join("run/cortetsu/clipboard-store.json")).unwrap();
    assert!(!kept.contains("secreto"));
    // One of the other kind says nothing of it; the next text does.
    copy(of_kind(run(&["store"]), "image/png"), "W");
    assert_eq!(payload(run(&["status"]))["lost"]["text"]["count"], 1);
    copy(of_kind(run(&["store"]), "text"), "V");
    assert_eq!(payload(run(&["status"]))["lost"], json!({}));
}

#[test]
fn a_turn_that_cannot_be_asked_for_is_refused_at_once() {
    let home = TempDir::new().unwrap();
    let run = clipboard(&home, &json!([]));
    let folder = home.path().join("state/cortetsu/clipboard");
    fs::create_dir_all(&folder).unwrap();
    // The lock is never opened through a link, whoever runs this.
    std::os::unix::fs::symlink("/dev/null", folder.join("history.lock")).unwrap();
    let begun = std::time::Instant::now();
    let mut child = feed(run(&["store"]), &"z".repeat(300_000));
    assert!(!child.wait().unwrap().success());
    assert!(begun.elapsed().as_secs() < 2, "waiting would not help");
    assert!(!home.path().join("stored").exists());
    assert_eq!(payload(run(&["status"]))["lost"]["copy"]["reason"], "lock");
}

#[test]
fn a_pause_says_when_a_copy_may_still_enter() {
    let home = TempDir::new().unwrap();
    let run = clipboard(&home, &json!([]));
    let _held = hold(&home);
    let out = run(&["pause"]).output().unwrap();
    assert!(!out.status.success());
    assert!(String::from_utf8_lossy(&out.stderr).contains("aún puede entrar"));
    assert!(
        home.path()
            .join("run/cortetsu/clipboard-pause.json")
            .exists()
    );
}

#[test]
fn a_pause_reaches_the_copies_that_were_waiting() {
    let home = TempDir::new().unwrap();
    let run = clipboard(&home, &json!([]));
    let held = hold(&home);
    let mut waiting = feed(run(&["store"]), "secreto");
    std::thread::sleep(std::time::Duration::from_millis(200));
    let pause = home.path().join("run/cortetsu/clipboard-pause.json");
    fs::create_dir_all(pause.parent().unwrap()).unwrap();
    fs::write(&pause, r#"{"until":0}"#).unwrap();
    assert!(waiting.wait().unwrap().success());
    drop(held);
    payload(run(&["resume"]));
    copy(run(&["store"]), "dos");
    assert_eq!(
        fs::read_to_string(home.path().join("stored")).unwrap(),
        "dos"
    );
    assert_eq!(payload(run(&["status"]))["lost"], json!({}));
}

#[test]
fn a_big_image_does_not_stop_who_copied_it_and_arrives_whole() {
    let home = TempDir::new().unwrap();
    let run = clipboard(&home, &json!([]));
    let held = hold(&home);
    let big: String = (0..40_000_000u32)
        .map(|n| char::from(b'a' + (n % 23) as u8))
        .collect();
    let begun = std::time::Instant::now();
    let mut child = feed(run(&["store"]), &big);
    assert!(
        begun.elapsed().as_secs_f64() < 2.5,
        "whoever copied waited {:?}",
        begun.elapsed()
    );
    assert!(!home.path().join("stored").exists());
    drop(held);
    assert!(child.wait().unwrap().success());
    assert!(fs::read_to_string(home.path().join("stored")).unwrap() == big);
}

#[test]
fn a_clipse_that_fails_is_asked_what_it_did_and_not_run_again() {
    let home = TempDir::new().unwrap();
    let old = json!([{"recorded": "1", "value": "X", "filePath": "null", "pinned": true}]);
    let run = clipboard(&home, &old);
    let script = |last: &str| {
        fs::write(
            home.path().join("bin/clipse"),
            format!(
                "#!/bin/sh\necho x >> \"$HOME/runs\"\ncat > /dev/null\nh=\"$XDG_CONFIG_HOME/clipse/clipboard_history.json\"\n{last}\n"
            ),
        )
        .unwrap();
    };
    // Cut in the middle of writing: what was there before comes back.
    script(r#"printf '{"clipboardHi' > "$h"; kill -9 $$"#);
    assert!(!feed(run(&["store"]), "Y").wait().unwrap().success());
    assert_eq!(values(&home), ["X"]);
    assert_eq!(
        payload(run(&["status"]))["lost"]["copy"]["reason"],
        "clipse"
    );
    // Saved and then failed: it is in, so nothing was lost.
    script(
        r#"printf '{"clipboardHistory":[{"recorded":"2","value":"Y","filePath":"null"}]}' > "$h"; exit 3"#,
    );
    assert!(!feed(run(&["store"]), "Y").wait().unwrap().success());
    assert_eq!(values(&home), ["Y"]);
    assert_eq!(payload(run(&["status"]))["lost"], json!({}));
    assert_eq!(
        fs::read_to_string(home.path().join("runs")).unwrap(),
        "x\nx\n",
        "once each"
    );
}

#[test]
fn a_hundred_copies_at_once_are_all_accounted_for() {
    let home = TempDir::new().unwrap();
    let run = clipboard(&home, &json!([]));
    rewriting_clipse(&home, "0.01");
    let mut all: Vec<_> = (0..100)
        .map(|n| feed(run(&["store"]), &format!("{n:03}")))
        .collect();
    let accepted = all
        .iter_mut()
        .map(|child| child.wait().unwrap().success())
        .collect::<Vec<_>>();
    let expected: Vec<String> = (0..100)
        .filter(|n| accepted[*n])
        .map(|n| format!("{n:03}"))
        .collect();
    assert_eq!(values(&home), expected, "each one accepted is in, once");
    // With none in flight, those lost are the rest. One kept clears the count.
    let lost = payload(run(&["status"]))["lost"]["copy"]["count"]
        .as_u64()
        .unwrap_or(0) as usize;
    assert!(expected.len() + lost <= 100 && !expected.is_empty());
    println!(
        "aceptadas {} rechazadas {}",
        expected.len(),
        100 - expected.len()
    );
}

#[test]
fn an_image_that_cannot_be_read_now_keeps_its_deadline() {
    let home = TempDir::new().unwrap();
    let images = home.path().join("config/clipse/tmp_files");
    let a = images.join("a.png");
    let run = clipboard(
        &home,
        &json!([
            {"recorded": "1", "value": "", "filePath": a, "pinned": false},
            {"recorded": "2", "value": "queda", "filePath": "null", "pinned": false}
        ]),
    );
    fs::write(&a, "A").unwrap();
    payload(run(&["expire", "1", "10"]));
    make_due(&home);
    // Its folder is away for a while, as on a disk that is not mounted yet.
    let away = home.path().join("away");
    fs::rename(&images, &away).unwrap();
    let said = payload(run(&["sweep"]));
    assert_eq!(
        (&said["overdue"], &said["waiting"], &said["count"]),
        (&json!(1), &json!("unreadable"), &json!(2))
    );
    assert!(
        !run(&["expire", "1", "5"])
            .output()
            .unwrap()
            .status
            .success()
    );
    fs::rename(&away, &images).unwrap();
    let said = payload(run(&["sweep"]));
    assert_eq!(
        (&said["overdue"], &said["waiting"]),
        (&json!(0), &json!(""))
    );
    assert_eq!(values(&home), ["queda"]);
    assert!(!a.exists());
    // Gone for good is another thing: nothing is left waiting for it.
    let run = clipboard(
        &home,
        &json!([{"recorded": "1", "value": "", "filePath": a, "pinned": false}]),
    );
    fs::write(&a, "A").unwrap();
    payload(run(&["expire", "1", "10"]));
    fs::remove_file(&a).unwrap();
    payload(run(&["sweep"]));
    assert!(
        !home
            .path()
            .join("state/cortetsu/clipboard/expiry.json")
            .exists()
    );
}

#[test]
fn a_damaged_list_of_deadlines_is_said_and_set_aside() {
    let home = TempDir::new().unwrap();
    let run = clipboard(
        &home,
        &json!([{"recorded": "1", "value": "X", "filePath": "null", "pinned": false}]),
    );
    let path = home.path().join("state/cortetsu/clipboard/expiry.json");
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    for bad in ["{\"t:1", "[]", "null"] {
        fs::write(&path, bad).unwrap();
        assert!(!run(&["sweep"]).output().unwrap().status.success());
        assert_eq!(payload(run(&["status"]))["waiting"], "damaged");
        assert_eq!(fs::read_to_string(&path).unwrap(), bad);
    }
    let said = payload(run(&["expire", "1", "10"]));
    assert_eq!(said["waiting"], "");
    assert!(said["expiring"]["1"].is_number());
    assert_eq!(
        fs::read_to_string(path.with_extension("json.damaged")).unwrap(),
        "null"
    );
}

#[test]
fn two_that_start_at_once_listen_once_to_each_kind() {
    let home = TempDir::new().unwrap();
    let run = clipboard(&home, &json!([]));
    let fake = home.path().join("bin/wl-paste");
    fs::write(
        &fake,
        "#!/bin/sh\necho \"$2 $CORTETSU_CLIPBOARD_KIND\" >> \"$HOME/listening\"\nsleep 2\n",
    )
    .unwrap();
    fs::set_permissions(&fake, fs::Permissions::from_mode(0o755)).unwrap();
    let all: Vec<_> = (0..6)
        .map(|_| run(&["watch"]).stderr(Stdio::null()).spawn().unwrap())
        .collect();
    std::thread::sleep(std::time::Duration::from_millis(1200));
    let said = payload(run(&["status"]));
    assert_eq!(said["watcher"], "cortetsu");
    assert_eq!(
        said["kinds"],
        json!({"text": "cortetsu", "image": "cortetsu"})
    );
    for mut child in all {
        child.wait().unwrap();
    }
    let mut kinds: Vec<String> = fs::read_to_string(home.path().join("listening"))
        .unwrap()
        .lines()
        .map(Into::into)
        .collect();
    kinds.sort();
    assert_eq!(kinds, ["image/png image/png", "text text"]);
}

#[test]
fn excluding_an_application_keeps_the_rest_of_the_settings_of_clipse() {
    let home = TempDir::new().unwrap();
    let run = clipboard(&home, &json!([]));
    let said = payload(run(&["exclude", "org.mozilla.firefox", "on"]));
    assert_eq!(
        said["excluded"],
        json!(["KeePassXC", "org.mozilla.firefox"])
    );
    payload(run(&["exclude", "ORG.mozilla.firefox", "on"]));
    let said = payload(run(&["exclude", "org.mozilla.firefox", "off"]));
    assert_eq!(said["excluded"], json!(["KeePassXC"]));
    let config: Value =
        serde_json::from_slice(&fs::read(home.path().join("config/clipse/config.json")).unwrap())
            .unwrap();
    assert_eq!(
        (&config["theme"], &config["maxHistory"]),
        (&json!("x"), &json!(100))
    );
    // One letter would match nearly every window.
    for bad in ["", "a", "a\nb"] {
        assert!(
            !run(&["exclude", bad, "on"])
                .output()
                .unwrap()
                .status
                .success()
        );
    }
}

#[test]
fn without_a_portal_its_permissions_are_unknown_not_empty() {
    let home = TempDir::new().unwrap();
    let mut run = command(&home, "cortetsu-privacy", &["permissions"]);
    run.env("DBUS_SESSION_BUS_ADDRESS", "unix:path=/nonexistent");
    assert_eq!(payload(run)["known"], false);
}
