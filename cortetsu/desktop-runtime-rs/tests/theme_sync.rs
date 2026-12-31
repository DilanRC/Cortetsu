use serde_json::{Value, json};
use std::{fs, os::unix::fs::PermissionsExt, process::Command};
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
fn effective_theme_palette_and_projection_failures_are_independent() {
    let home = TempDir::new().unwrap();
    let initial = payload(command(&home, "cortetsu-scheme", &["effective"]));
    assert_eq!(initial["themeId"], "ink");
    assert!(initial["colours"]["surface"].is_string());
    let palettes: Value =
        serde_json::from_str(include_str!("../../theme/ThemePalettes.json")).unwrap();
    let mut themes: Vec<&String> = palettes.as_object().unwrap().keys().collect();
    // Ink last: the checks below start from it.
    themes.sort_by_key(|theme| *theme == "ink");
    assert!(themes.len() >= 15);
    for theme in themes {
        payload(command(&home, "cortetsu-scheme", &["theme", theme]));
        let palette = payload(command(&home, "cortetsu-scheme", &["effective"]));
        assert_eq!(palette["themeId"], theme.as_str());
        assert_eq!(
            palette["colours"]["surface"], palettes[theme]["surface"],
            "{theme}"
        );
        if theme == "washi" {
            assert_eq!(palette["colours"]["surface"], "#F5EFE4");
        }
        if theme == "kurogane" {
            assert_eq!(palette["colours"]["surface"], "#171A1E");
        }
    }
    let result = payload(command(&home, "cortetsu-scheme", &["sync-projections"]));
    assert_eq!(result["targets"]["kitty"]["status"], "reopen");
    assert_eq!(result["targets"]["gtk"]["status"], "unavailable");
    let kitty = home.path().join("state/cortetsu/kitty-colors.conf");
    let modified = fs::metadata(&kitty).unwrap().modified().unwrap();
    payload(command(&home, "cortetsu-scheme", &["sync-projections"]));
    assert_eq!(fs::metadata(&kitty).unwrap().modified().unwrap(), modified);
    fs::remove_file(&kitty).unwrap();
    fs::create_dir(&kitty).unwrap();
    let result = payload(command(&home, "cortetsu-scheme", &["sync-projections"]));
    assert_eq!(result["targets"]["kitty"]["status"], "error");
    assert_eq!(
        payload(command(&home, "cortetsu-scheme", &["effective"]))["themeId"],
        "ink"
    );
}

#[test]
fn toolkit_projections_preserve_kde_keys_and_restore_on_disable() {
    let home = TempDir::new().unwrap();
    let cfg = home.path().join("config");
    let state = home.path().join("state/cortetsu");
    fs::create_dir_all(cfg.join("gtk-3.0")).unwrap();
    fs::create_dir_all(cfg.join("cortetsu")).unwrap();
    fs::write(
        cfg.join("gtk-3.0/cortetsu-colors.css"),
        format!(
            "@import url(\"file://{}/gtk-colors.css\");",
            state.display()
        ),
    )
    .unwrap();
    fs::write(
        cfg.join("kdeglobals"),
        "[General]\nColorScheme=Cortetsu\nfont=My Font\n[Other]\nKeep=yes\n",
    )
    .unwrap();
    let result = payload(command(&home, "cortetsu-scheme", &["sync-projections"]));
    assert_eq!(result["targets"]["gtk"]["status"], "reopen");
    assert_eq!(result["targets"]["qt"]["status"], "reopen");
    let globals = fs::read_to_string(cfg.join("kdeglobals")).unwrap();
    assert!(globals.contains("ColorScheme=CortetsuLive"));
    assert!(globals.contains("font=My Font\n[Other]\nKeep=yes"));
    assert!(
        fs::read_to_string(state.join("gtk-colors.css"))
            .unwrap()
            .contains("@define-color")
    );
    fs::write(
        cfg.join("cortetsu/preferences.json"),
        r#"{"themeIntegrations":{"gtk":false,"qt":false}}"#,
    )
    .unwrap();
    payload(command(&home, "cortetsu-scheme", &["sync-projections"]));
    assert!(
        fs::read_to_string(cfg.join("kdeglobals"))
            .unwrap()
            .contains("ColorScheme=Cortetsu\n")
    );
    assert!(
        !fs::read_to_string(state.join("gtk-colors.css"))
            .unwrap()
            .contains("@define-color")
    );
}

#[test]
fn light_mode_is_persistent_and_keeps_theme_and_variant() {
    let home = TempDir::new().unwrap();
    let result = payload(command(
        &home,
        "cortetsu-scheme",
        &["set", "--mode", "light"],
    ));
    assert_eq!(result["committed"], true);
    let palette = payload(command(&home, "cortetsu-scheme", &["effective"]));
    assert_eq!(palette["themeId"], "ink");
    assert_eq!(palette["mode"], "light");
    let bad = command(&home, "cortetsu-scheme", &["set", "--mode", "garbage"])
        .output()
        .unwrap();
    assert!(!bad.status.success());
    assert_eq!(
        payload(command(&home, "cortetsu-scheme", &["effective"])),
        palette
    );
    // Kurogane owns its steel ground: a light mode leaves it dark.
    payload(command(&home, "cortetsu-scheme", &["theme", "kurogane"]));
    payload(command(
        &home,
        "cortetsu-scheme",
        &["set", "--mode", "light"],
    ));
    let steel = payload(command(&home, "cortetsu-scheme", &["effective"]));
    assert_eq!(steel["themeId"], "kurogane");
    assert_eq!(steel["mode"], "dark");
    assert_eq!(steel["colours"]["surface"], "#171A1E");
}

fn channels(value: &Value) -> [f64; 3] {
    let hex = value.as_str().unwrap();
    [1, 3, 5].map(|i| u8::from_str_radix(&hex[i..i + 2], 16).unwrap() as f64 / 255.0)
}

fn ratio(a: &Value, b: &Value) -> f64 {
    let lum = |c: [f64; 3]| {
        let l = c.map(|v| {
            if v <= 0.03928 {
                v / 12.92
            } else {
                ((v + 0.055) / 1.055).powf(2.4)
            }
        });
        l[0] * 0.2126 + l[1] * 0.7152 + l[2] * 0.0722
    };
    let (x, y) = (lum(channels(a)), lum(channels(b)));
    (x.max(y) + 0.05) / (x.min(y) + 0.05)
}

#[test]
fn a_dark_scheme_tints_washi_without_darkening_its_paper() {
    let home = TempDir::new().unwrap();
    payload(command(&home, "cortetsu-scheme", &["theme", "washi"]));
    let path = home.path().join("state/cortetsu/scheme.json");
    let mut saved: Value = serde_json::from_slice(&fs::read(&path).unwrap()).unwrap();
    // A dark Material scheme: pastel accent, near-black ground.
    saved["colours"] = json!({
        "background": "#111318", "surface": "#111318", "surfaceContainer": "#1D2024",
        "surfaceContainerHigh": "#282A2F", "onSurface": "#E2E2E9", "onSurfaceVariant": "#C4C6D0",
        "primary": "#AAC7FF", "secondary": "#BEC6DC", "tertiary": "#DDBCE0", "inversePrimary": "#415F91",
        "outline": "#8E9099", "term0": "#111318", "term15": "#E2E2E9"
    });
    saved["mode"] = json!("dark");
    fs::write(&path, serde_json::to_vec(&saved).unwrap()).unwrap();
    let palette = payload(command(&home, "cortetsu-scheme", &["effective"]));
    let c = &palette["colours"];
    assert_eq!(palette["mode"], "light");
    assert_eq!(c["surface"], "#F5EFE4");
    assert_eq!(c["onSurface"], "#292824");
    assert_eq!(c["term0"], "#F5EFE4");
    // The accent keeps the scheme's blue but is deep enough to read on paper.
    assert_ne!(c["primary"], "#334E68");
    let p = channels(&c["primary"]);
    assert!(p[2] > p[0], "the scheme's hue survives: {}", c["primary"]);
    assert!(
        ratio(&c["primary"], &c["surface"]) >= 3.0,
        "{}",
        c["primary"]
    );
    assert!(ratio(&c["onPrimaryContainer"], &c["primaryContainer"]) >= 4.5);
    assert!(ratio(&c["onPrimary"], &c["primary"]) >= 4.5);
    // Ink still follows the scheme all the way.
    saved["themeId"] = json!("ink");
    fs::write(&path, serde_json::to_vec(&saved).unwrap()).unwrap();
    let ink = payload(command(&home, "cortetsu-scheme", &["effective"]));
    assert_eq!(ink["colours"]["surface"], "#111318");
    assert_eq!(ink["colours"]["primary"], "#AAC7FF");
}

#[test]
fn theme_preview_does_not_commit_and_source_is_explicit() {
    let home = TempDir::new().unwrap();
    let preview = payload(command(
        &home,
        "cortetsu-scheme",
        &["preview-theme", "washi"],
    ));
    assert_eq!(preview["colours"]["surface"], "#F5EFE4");
    assert!(!home.path().join("state/cortetsu/scheme.json").exists());
    payload(command(&home, "cortetsu-scheme", &["source", "manual"]));
    let path = home.path().join("state/cortetsu/scheme.json");
    assert_eq!(
        serde_json::from_slice::<Value>(&fs::read(&path).unwrap()).unwrap()["origin"],
        "manual"
    );
    payload(command(&home, "cortetsu-scheme", &["source", "auto"]));
    let preferences: Value = serde_json::from_slice(
        &fs::read(home.path().join("config/cortetsu/preferences.json")).unwrap(),
    )
    .unwrap();
    assert_eq!(preferences["smartScheme"], true);
    // Written here for the first time: no integration is on, and the mark
    // keeps the shell from taking it for a file from before the switches.
    assert_eq!(preferences["enabledIntegrations"], serde_json::json!([]));
    assert_eq!(preferences["integrationsRevision"], 2);
    assert_eq!(
        serde_json::from_slice::<Value>(&fs::read(&path).unwrap()).unwrap()["origin"],
        "wallpaper"
    );
}

#[test]
fn visual_profile_export_import_preserves_unrelated_preferences() {
    let home = TempDir::new().unwrap();
    payload(command(&home, "cortetsu-scheme", &["theme", "washi"]));
    let config = home.path().join("config/cortetsu/preferences.json");
    fs::create_dir_all(config.parent().unwrap()).unwrap();
    fs::write(
        &config,
        r#"{"themeId":"washi","transparencyEnabled":true,"borderThickness":3,"terminalCommand":["kitty"]}"#,
    )
    .unwrap();
    let profile = home.path().join("visual.json");
    payload(command(
        &home,
        "cortetsu-scheme",
        &["profile", "export", profile.to_str().unwrap()],
    ));
    payload(command(&home, "cortetsu-scheme", &["theme", "kurogane"]));
    fs::write(
        &config,
        r#"{"themeId":"kurogane","transparencyEnabled":false,"terminalCommand":["custom"]}"#,
    )
    .unwrap();
    payload(command(
        &home,
        "cortetsu-scheme",
        &["profile", "import", profile.to_str().unwrap()],
    ));
    let prefs: Value = serde_json::from_slice(&fs::read(&config).unwrap()).unwrap();
    assert_eq!(prefs["transparencyEnabled"], true);
    assert_eq!(prefs["borderThickness"], 3);
    assert_eq!(prefs["terminalCommand"], json!(["custom"]));
    assert_eq!(
        payload(command(&home, "cortetsu-scheme", &["effective"]))["themeId"],
        "washi"
    );
    let mut partial: Value = serde_json::from_slice(&fs::read(&profile).unwrap()).unwrap();
    partial["preferences"]["themeIntegrations"] = json!({"kitty":false});
    let mut existing = prefs.clone();
    existing["themeIntegrations"] = json!({"gtk":false,"kitty":true});
    fs::write(&config, serde_json::to_vec(&existing).unwrap()).unwrap();
    fs::write(&profile, serde_json::to_vec(&partial).unwrap()).unwrap();
    payload(command(
        &home,
        "cortetsu-scheme",
        &["profile", "import", profile.to_str().unwrap()],
    ));
    let prefs: Value = serde_json::from_slice(&fs::read(&config).unwrap()).unwrap();
    assert_eq!(
        prefs["themeIntegrations"],
        json!({"gtk":false,"kitty":false,"qt":true,"hyprland":true})
    );
    fs::write(&profile, "invalid").unwrap();
    assert!(
        !command(
            &home,
            "cortetsu-scheme",
            &["profile", "import", profile.to_str().unwrap()]
        )
        .output()
        .unwrap()
        .status
        .success()
    );
    assert_eq!(
        prefs,
        serde_json::from_slice::<Value>(&fs::read(&config).unwrap()).unwrap()
    );
}

/// The list of wallpapers of a screen names folders of this computer.
#[test]
fn visual_profile_leaves_the_wallpaper_list_of_each_screen_at_home() {
    let home = TempDir::new().unwrap();
    payload(command(&home, "cortetsu-scheme", &["theme", "washi"]));
    let config = home.path().join("config/cortetsu/preferences.json");
    fs::create_dir_all(config.parent().unwrap()).unwrap();
    let write = |screens: Value| {
        fs::write(
            &config,
            serde_json::to_vec(&json!({"themeId": "washi", "screens": screens})).unwrap(),
        )
        .unwrap();
    };
    let read = |path: &std::path::Path| -> Value {
        serde_json::from_slice(&fs::read(path).unwrap()).unwrap()
    };
    let screen = |overrides: Value| json!({"label": "A", "name": "DP-1", "overrides": overrides});
    write(json!({
        "A": screen(json!({"hub.density": "compact", "wallpaper.list": "folder:privada"})),
        "B": screen(json!({"wallpaper.list": "label:otra"}))
    }));
    let profile = home.path().join("visual.json");
    let run = |action: &[&str]| payload(command(&home, "cortetsu-scheme", action));
    run(&["profile", "export", profile.to_str().unwrap()]);
    let raw = fs::read_to_string(&profile).unwrap();
    assert!(!raw.contains("privada") && !raw.contains("otra"), "{raw}");
    assert_eq!(
        read(&profile)["preferences"]["screens"],
        json!({"A": screen(json!({"hub.density": "compact"}))})
    );
    // One edited by hand into something else neither stops it nor travels.
    write(json!({
        "A": screen(json!({"hub.density": "compact"})),
        "B": "texto",
        "C": {"label": "C", "name": "DP-2"}
    }));
    let by_hand = home.path().join("by-hand.json");
    run(&["profile", "export", by_hand.to_str().unwrap()]);
    assert_eq!(
        read(&by_hand)["preferences"]["screens"],
        json!({"A": screen(json!({"hub.density": "compact"}))})
    );
    // One that arrives brings its density and leaves the lists alone.
    let here =
        json!({"A": screen(json!({"hub.density": "standard", "wallpaper.list": "folder:mia"}))});
    write(here.clone());
    run(&["profile", "import", profile.to_str().unwrap()]);
    assert_eq!(
        read(&config)["screens"],
        json!({"A": screen(json!({"hub.density": "compact", "wallpaper.list": "folder:mia"}))})
    );
    run(&["profile", "restore-last"]);
    assert_eq!(read(&config)["screens"], here);
}

#[test]
fn visual_profile_carries_window_look_and_last_import_can_be_undone() {
    let home = TempDir::new().unwrap();
    payload(command(&home, "cortetsu-scheme", &["theme", "washi"]));
    let config = home.path().join("config/cortetsu/preferences.json");
    fs::create_dir_all(config.parent().unwrap()).unwrap();
    fs::write(
        &config,
        r#"{"themeId":"washi","motionScale":1.5,"windows":{"rounding":4,"blurEnabled":false},"terminalCommand":["kitty"]}"#,
    )
    .unwrap();
    let profile = home.path().join("visual.json");
    payload(command(
        &home,
        "cortetsu-scheme",
        &["profile", "export", profile.to_str().unwrap()],
    ));
    let exported: Value = serde_json::from_slice(&fs::read(&profile).unwrap()).unwrap();
    assert_eq!(exported["preferences"]["motionScale"], 1.5);
    assert_eq!(
        exported["preferences"]["windows"],
        json!({"rounding":4,"blurEnabled":false})
    );

    payload(command(&home, "cortetsu-scheme", &["theme", "kurogane"]));
    let before = r#"{"themeId":"kurogane","motionScale":0.5,"terminalCommand":["custom"]}"#;
    fs::write(&config, before).unwrap();
    payload(command(
        &home,
        "cortetsu-scheme",
        &["profile", "import", profile.to_str().unwrap()],
    ));
    let prefs: Value = serde_json::from_slice(&fs::read(&config).unwrap()).unwrap();
    assert_eq!(prefs["motionScale"], 1.5);
    assert_eq!(prefs["windows"]["rounding"], 4);

    // A change made after the import, outside the visual keys, survives
    // the undo; the visual keys and the theme go back.
    let mut later = prefs.clone();
    later["terminalCommand"] = json!(["later"]);
    fs::write(&config, serde_json::to_vec(&later).unwrap()).unwrap();
    let undone = payload(command(
        &home,
        "cortetsu-scheme",
        &["profile", "restore-last"],
    ));
    assert_eq!(undone["committed"], true);
    let prefs: Value = serde_json::from_slice(&fs::read(&config).unwrap()).unwrap();
    assert_eq!(prefs["motionScale"], 0.5);
    assert!(prefs.get("windows").is_none());
    assert_eq!(prefs["terminalCommand"], json!(["later"]));
    assert_eq!(
        payload(command(&home, "cortetsu-scheme", &["effective"]))["themeId"],
        "kurogane"
    );
    // The backup was used up: nothing left to restore.
    assert!(
        !command(&home, "cortetsu-scheme", &["profile", "restore-last"])
            .output()
            .unwrap()
            .status
            .success()
    );

    let mut bad = exported.clone();
    bad["preferences"]["windows"] = json!({"rounding":"round"});
    fs::write(&profile, serde_json::to_vec(&bad).unwrap()).unwrap();
    assert!(
        !command(
            &home,
            "cortetsu-scheme",
            &["profile", "import", profile.to_str().unwrap()]
        )
        .output()
        .unwrap()
        .status
        .success()
    );
    bad["preferences"]["windows"] = json!({});
    bad["preferences"]["motionScale"] = json!(9);
    fs::write(&profile, serde_json::to_vec(&bad).unwrap()).unwrap();
    assert!(
        !command(
            &home,
            "cortetsu-scheme",
            &["profile", "import", profile.to_str().unwrap()]
        )
        .output()
        .unwrap()
        .status
        .success()
    );
}

#[test]
fn invalid_visual_profiles_and_preferences_fail_closed() {
    let home = TempDir::new().unwrap();
    let profile = home.path().join("profile.json");
    payload(command(
        &home,
        "cortetsu-scheme",
        &["profile", "export", profile.to_str().unwrap()],
    ));
    payload(command(
        &home,
        "cortetsu-scheme",
        &["profile", "import", profile.to_str().unwrap()],
    ));
    let valid: Value = serde_json::from_slice(&fs::read(&profile).unwrap()).unwrap();
    let state = home.path().join("state/cortetsu/scheme.json");
    let before = fs::read(&state).unwrap();
    for (field, value) in [
        ("archive", json!("invalid")),
        ("integrations", json!({"gtk":"disabled"})),
        ("tokens", json!({"ink":{"tokens":{"radiusSurface":"wide"}}})),
    ] {
        let mut invalid = valid.clone();
        match field {
            "archive" => invalid["scheme"]["themeProfiles"] = value,
            "integrations" => invalid["preferences"]["themeIntegrations"] = value,
            _ => invalid["preferences"]["themePreferences"] = value,
        }
        fs::write(&profile, serde_json::to_vec(&invalid).unwrap()).unwrap();
        assert!(
            !command(
                &home,
                "cortetsu-scheme",
                &["profile", "import", profile.to_str().unwrap()]
            )
            .output()
            .unwrap()
            .status
            .success()
        );
        assert_eq!(fs::read(&state).unwrap(), before);
    }
    assert!(
        !command(
            &home,
            "cortetsu-scheme",
            &["profile", "import", "/dev/zero"]
        )
        .output()
        .unwrap()
        .status
        .success()
    );
    let preferences = home.path().join("config/cortetsu/preferences.json");
    fs::write(&preferences, "{broken").unwrap();
    let result = payload(command(&home, "cortetsu-scheme", &["sync-projections"]));
    assert_eq!(result["targets"]["state"]["status"], "error");
    assert!(
        !home
            .path()
            .join("state/cortetsu/kitty-colors.conf")
            .exists()
    );
}

#[test]
fn hyprland_reload_retries_and_restoration_reloads() {
    let home = TempDir::new().unwrap();
    let cfg = home.path().join("config/hypr/scheme");
    fs::create_dir_all(&cfg).unwrap();
    fs::write(cfg.join("current.lua"), "return {}\n").unwrap();
    let bin = home.path().join("bin");
    fs::create_dir(&bin).unwrap();
    let calls = home.path().join("reloads");
    let success = home.path().join("success");
    fs::write(
        bin.join("hyprctl"),
        format!(
            "#!/bin/sh\necho reload >> '{}'\n[ -f '{}' ]\n",
            calls.display(),
            success.display()
        ),
    )
    .unwrap();
    fs::set_permissions(bin.join("hyprctl"), fs::Permissions::from_mode(0o755)).unwrap();
    let path = std::env::join_paths(std::iter::once(bin).chain(std::env::split_paths(
        &std::env::var_os("PATH").unwrap_or_default(),
    )))
    .unwrap();
    let sync = || {
        let mut c = command(&home, "cortetsu-scheme", &["sync-projections"]);
        c.env("PATH", &path).env_remove("CORTETSU_SKIP_RELOAD");
        payload(c)
    };
    assert_eq!(sync()["targets"]["hyprland"]["status"], "error");
    assert_eq!(sync()["targets"]["hyprland"]["status"], "error");
    fs::write(&success, "").unwrap();
    assert_eq!(sync()["targets"]["hyprland"]["status"], "applied");
    fs::create_dir_all(home.path().join("config/cortetsu")).unwrap();
    fs::write(
        home.path().join("config/cortetsu/preferences.json"),
        r#"{"themeIntegrations":{"hyprland":false}}"#,
    )
    .unwrap();
    assert_eq!(sync()["targets"]["hyprland"]["status"], "disabled");
    assert_eq!(
        fs::read_to_string(cfg.join("current.lua")).unwrap(),
        "return {}\n"
    );
    assert_eq!(fs::read_to_string(calls).unwrap().lines().count(), 4);
}

#[test]
fn qtengine_updates_only_its_palette_and_restores_it() {
    let home = TempDir::new().unwrap();
    let path = home.path().join("config/qtengine/config.json");
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    let original = json!({"theme":{"colorScheme":"~/old.colors","style":"Fusion","font":{"family":"Test"}},"misc":{"menusHaveIcons":true}});
    fs::write(&path, serde_json::to_vec(&original).unwrap()).unwrap();
    let sync = || {
        let mut c = command(&home, "cortetsu-scheme", &["sync-projections"]);
        c.env("QT_QPA_PLATFORMTHEME", "qtengine");
        payload(c)
    };
    assert_eq!(sync()["targets"]["qt"]["status"], "reopen");
    let changed: Value = serde_json::from_slice(&fs::read(&path).unwrap()).unwrap();
    assert_eq!(changed["misc"], original["misc"]);
    assert_eq!(changed["theme"]["font"], original["theme"]["font"]);
    assert_eq!(changed["theme"]["style"], "Fusion");
    fs::create_dir_all(home.path().join("config/cortetsu")).unwrap();
    fs::write(
        home.path().join("config/cortetsu/preferences.json"),
        r#"{"themeIntegrations":{"qt":false}}"#,
    )
    .unwrap();
    sync();
    assert_eq!(
        serde_json::from_slice::<Value>(&fs::read(&path).unwrap()).unwrap(),
        original
    );
}

#[test]
fn visual_profile_carries_overview_icons_and_screens_and_old_profiles_keep_them() {
    let home = TempDir::new().unwrap();
    payload(command(&home, "cortetsu-scheme", &["theme", "ink"]));
    let config = home.path().join("config/cortetsu/preferences.json");
    fs::create_dir_all(config.parent().unwrap()).unwrap();
    let screens = json!({"DELL U2720Q 7XQ": {"label": "DELL U2720Q", "name": "HDMI-A-1",
        "overrides": {"overview.maxColumns": 2, "bottomHub.spacing": "airy"}}});
    fs::write(
        &config,
        serde_json::to_vec(&json!({"themeId": "ink", "iconTheme": "Papirus-Dark",
            "overview": {"sort": "recent", "previews": "live"}, "screens": screens}))
        .unwrap(),
    )
    .unwrap();
    let profile = home.path().join("visual.json");
    payload(command(
        &home,
        "cortetsu-scheme",
        &["profile", "export", profile.to_str().unwrap()],
    ));
    let exported: Value = serde_json::from_slice(&fs::read(&profile).unwrap()).unwrap();
    assert_eq!(exported["preferences"]["iconTheme"], "Papirus-Dark");
    assert_eq!(exported["preferences"]["overview"]["sort"], "recent");
    assert_eq!(exported["preferences"]["screens"], screens);

    // A profile written before these keys existed leaves them as they are.
    let mut old = exported.clone();
    for key in ["iconTheme", "overview", "screens"] {
        old["preferences"].as_object_mut().unwrap().remove(key);
    }
    fs::write(&profile, serde_json::to_vec(&old).unwrap()).unwrap();
    fs::write(
        &config,
        serde_json::to_vec(&json!({"themeId": "ink", "iconTheme": "breeze",
            "overview": {"scope": "monitor"}, "screens": {}}))
        .unwrap(),
    )
    .unwrap();
    payload(command(
        &home,
        "cortetsu-scheme",
        &["profile", "import", profile.to_str().unwrap()],
    ));
    let prefs: Value = serde_json::from_slice(&fs::read(&config).unwrap()).unwrap();
    assert_eq!(prefs["iconTheme"], "breeze");
    assert_eq!(prefs["overview"], json!({"scope": "monitor"}));

    for (key, bad) in [
        ("iconTheme", json!("../../etc")),
        ("overview", json!({"columns": 3})),
        ("screens", json!({"X": {"overrides": {"themeId": "washi"}}})),
        (
            "screens",
            json!({"X": {"overrides": {"workspacesShown": [1]}}}),
        ),
    ] {
        let mut wrong = exported.clone();
        wrong["preferences"][key] = bad;
        fs::write(&profile, serde_json::to_vec(&wrong).unwrap()).unwrap();
        assert!(
            !command(
                &home,
                "cortetsu-scheme",
                &["profile", "import", profile.to_str().unwrap()]
            )
            .output()
            .unwrap()
            .status
            .success(),
            "{key} accepted"
        );
    }
}
