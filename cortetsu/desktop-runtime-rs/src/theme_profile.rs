//! Portable visual preferences only; imports cannot replace command preferences.
use crate::common::*;
use serde_json::{Value, json};
use std::{
    fs,
    io::{Read, Write},
    os::unix::fs::OpenOptionsExt,
    path::Path,
};

const KEYS: &[&str] = &[
    "themeId",
    "themePreferences",
    "transparencyEnabled",
    "reducedMotion",
    "smartScheme",
    "themeIntegrations",
    "borderThickness",
    "motionScale",
    "windows",
    "iconTheme",
    "overview",
    "screens",
];

// Overview keys (cortetsu/modules/OverviewStyle.js) and the screen paths a
// monitor may override (ScreenPrefs.js). As with windows, ranges are the
// shell's job; an import checks names and value types.
const OVERVIEW_KEYS: &[&str] = &[
    "maxColumns",
    "cardGap",
    "cardSize",
    "sort",
    "scope",
    "previews",
    "hoverLift",
];
const SCREEN_PATHS: &[&str] = &[
    "overview.maxColumns",
    "overview.cardSize",
    "overview.previews",
    "overview.scope",
    "bottomHub.spacing",
    "bottomHub.anchor",
    "bottomHub.offset",
    "bottomHub.position",
    "bottomHub.order",
    "bottomHub.hidden",
    "hub.density",
    "hub.shape",
    "workspacesShown",
    "osd.position",
    "notifications.popups",
    "transparencyEnabled",
];

fn scalar(v: &Value) -> bool {
    v.is_boolean() || v.is_string() || v.as_f64().is_some_and(f64::is_finite)
}

fn valid_overview(value: &Value) -> bool {
    value.as_object().is_some_and(|m| {
        m.iter()
            .all(|(k, v)| OVERVIEW_KEYS.contains(&k.as_str()) && scalar(v))
    })
}

/// Which wallpapers a screen takes is about the folders of this computer: it
/// does not travel in a profile, and one that arrives leaves it as it was.
const LOCAL_SCREEN_PATH: &str = "wallpaper.list";

/// `screens` with the local exceptions of `own` and of nobody else.
fn with_local_of(screens: &Value, own: &Value) -> Value {
    let mut out = screens.as_object().cloned().unwrap_or_default();
    // One edited by hand into something else says nothing that can travel.
    out.retain(|_, entry| {
        entry
            .get_mut("overrides")
            .and_then(Value::as_object_mut)
            .is_some_and(|overrides| {
                overrides.remove(LOCAL_SCREEN_PATH);
                !overrides.is_empty()
            })
    });
    for (key, entry) in own.as_object().into_iter().flatten() {
        if let Some(list) = entry["overrides"].get(LOCAL_SCREEN_PATH) {
            let place = out.entry(key.clone()).or_insert_with(
                || json!({"label": entry["label"], "name": entry["name"], "overrides": {}}),
            );
            place["overrides"][LOCAL_SCREEN_PATH] = list.clone();
        }
    }
    Value::Object(out)
}

fn valid_screens(value: &Value) -> bool {
    value.as_object().is_some_and(|m| {
        m.len() <= 32
            && m.iter().all(|(key, entry)| {
                !key.is_empty()
                    && key.len() <= 200
                    && entry["overrides"].as_object().is_some_and(|o| {
                        o.iter()
                            .all(|(p, v)| SCREEN_PATHS.contains(&p.as_str()) && scalar(v))
                    })
            })
    })
}

fn valid_icon_theme(value: &Value) -> bool {
    value.as_str().is_some_and(|s| {
        s.len() <= 128
            && !s.starts_with('.')
            && s.bytes()
                .all(|c| c.is_ascii_alphanumeric() || b"-_+.@".contains(&c))
    })
}

// Window look keys (cortetsu/modules/WindowStyle.js). Their ranges are
// enforced where they are used: the shell sanitises them on load and
// hyprland.lua clamps them; an import only checks the shape.
const WINDOW_KEYS: &[&str] = &[
    "gapsIn",
    "gapsOut",
    "gapsWorkspaces",
    "borderSize",
    "rounding",
    "opacity",
    "blurEnabled",
    "blurSize",
    "blurPasses",
    "shadowEnabled",
    "animationsEnabled",
];

fn valid_windows(value: &Value) -> bool {
    value.as_object().is_some_and(|m| {
        m.iter().all(|(k, v)| {
            WINDOW_KEYS.contains(&k.as_str())
                && (v.is_boolean() || v.as_f64().is_some_and(f64::is_finite))
        })
    })
}

pub fn run(args: &[String]) -> Result<i32> {
    if let [action] = args
        && action == "restore-last"
    {
        return restore_last();
    }
    let [action, filename] = args else {
        return Err(
            "usage: profile export|import /absolute/file.json | profile restore-last".into(),
        );
    };
    let file = Path::new(filename);
    if !file.is_absolute() || file.is_symlink() {
        return Err("profile path must be absolute and not a symlink".into());
    }
    if action == "export"
        && let Some(parent) = file.parent().and_then(|p| p.canonicalize().ok())
        && parent
            .ancestors()
            .any(|p| p.join("BUILD_ID").is_file() || p.join("MANIFEST.json").is_file())
    {
        return Err("profiles cannot be written inside sealed generations".into());
    }
    let scheme = state().join("scheme.json");
    let preferences = config().join("cortetsu/preferences.json");
    let _guard = lock(&scheme.with_file_name("scheme.lock"), false)?;
    let mut current = json_object(&scheme)?;
    let mut prefs = preferences_object(&preferences)?;
    let defaults: Value = serde_json::from_str(include_str!(
        "../../platform-rs/templates/preferences-defaults.json"
    ))?;
    match action.as_str() {
        "export" => {
            let theme = current["themeId"].as_str().unwrap_or("ink").to_owned();
            for (key, default) in [
                ("schema", json!(2)),
                ("themeId", json!(theme)),
                ("origin", json!("theme")),
                ("name", json!(theme)),
                ("flavour", json!("default")),
                ("colours", json!({})),
            ] {
                if current.get(key).is_none() {
                    current[key] = default;
                }
            }
            let mut visual = json!({});
            for key in KEYS {
                visual[*key] = prefs.get(*key).unwrap_or(&defaults[*key]).clone();
            }
            visual["screens"] = with_local_of(&visual["screens"], &Value::Null);
            let mut integrations = defaults["themeIntegrations"].clone();
            for (key, value) in visual["themeIntegrations"]
                .as_object()
                .into_iter()
                .flatten()
            {
                integrations[key] = value.clone();
            }
            visual["themeIntegrations"] = integrations;
            let payload = json!({"schema":1,"scheme":current,"preferences":visual});
            let mut output = fs::OpenOptions::new()
                .write(true)
                .create_new(true)
                .mode(0o600)
                .open(file)?;
            output.write_all(&(serde_json::to_string_pretty(&payload)? + "\n").into_bytes())?;
            output.sync_all()?;
            emit(&json!({"committed":true,"path":filename}))?;
        }
        "import" => {
            if !fs::metadata(file)?.is_file() || fs::metadata(file)?.len() > 1024 * 1024 {
                return Err("visual profile exceeds 1 MiB".into());
            }
            let mut bytes = Vec::new();
            fs::File::open(file)?
                .take(1024 * 1024 + 1)
                .read_to_end(&mut bytes)?;
            if bytes.len() > 1024 * 1024 {
                return Err("visual profile exceeds 1 MiB".into());
            }
            let imported: Value = serde_json::from_slice(&bytes)?;
            if imported["schema"] != 1 {
                return Err("unsupported visual profile schema".into());
            }
            let mut next = imported["scheme"].clone();
            validate_saved_theme_scheme(&next)?;
            if !crate::theme_sync::known(next["themeId"].as_str().unwrap_or("ink")) {
                return Err("invalid profile theme".into());
            }
            if next.get("themeProfiles").is_some_and(|v| !v.is_object()) {
                return Err("invalid saved theme profiles".into());
            }
            if next["themeProfiles"]
                .as_object()
                .is_some_and(|m| m.keys().any(|k| !crate::theme_sync::known(k)))
            {
                return Err("unknown archived theme".into());
            }
            for profile in next["themeProfiles"]
                .as_object()
                .into_iter()
                .flatten()
                .map(|(_, v)| v)
            {
                validate_saved_theme_scheme(profile)?;
            }
            let effective = crate::theme_sync::effective(&next)?;
            next["effectiveColours"] = effective["colours"].clone();
            next["mode"] = effective["mode"].clone();
            let visual = imported["preferences"]
                .as_object()
                .ok_or("missing visual preferences")?;
            for key in KEYS {
                if let Some(value) = visual.get(*key) {
                    let valid = match *key {
                        "themeId" => crate::theme_sync::known(value.as_str().unwrap_or("")),
                        "themePreferences" => valid_preferences(value),
                        "themeIntegrations" => valid_integrations(value),
                        "borderThickness" => value.as_i64().is_some_and(|n| (0..=20).contains(&n)),
                        "motionScale" => value.as_f64().is_some_and(|n| (0.5..=2.0).contains(&n)),
                        "windows" => valid_windows(value),
                        "overview" => valid_overview(value),
                        "screens" => valid_screens(value),
                        "iconTheme" => valid_icon_theme(value),
                        _ => value.is_boolean(),
                    };
                    if !valid {
                        return Err(format!("invalid visual preference {key}").into());
                    }
                    if *key == "themeIntegrations" {
                        let mut merged = defaults["themeIntegrations"].clone();
                        for current in [prefs.get(*key), Some(value)].into_iter().flatten() {
                            if !valid_integrations(current) {
                                return Err("invalid integration preferences".into());
                            }
                            for (key, value) in current.as_object().ok_or("invalid integrations")? {
                                merged[key] = value.clone();
                            }
                        }
                        prefs[*key] = merged;
                    } else if *key == "screens" {
                        prefs[*key] = with_local_of(value, &prefs[*key]);
                    } else {
                        prefs[*key] = value.clone();
                    }
                }
            }
            // The native scheme commit is the authority after an interrupted import.
            prefs["themeId"] = effective["themeId"].clone();
            let backup = state()
                .join("theme-backups")
                .join(format!("import-{}", (now() * 1000.0) as u64));
            json_save(&backup.join("scheme.json"), &current)?;
            json_save(
                &backup.join("preferences.json"),
                &json_object(&preferences)?,
            )?;
            json_save(&scheme, &next)?;
            if let Err(error) = json_save(&preferences, &prefs) {
                json_save(&scheme, &current)?;
                return Err(error);
            }
            emit(&json!({"committed":true,"preferences":prefs,"backup":backup}))?;
        }
        _ => return Err("unknown profile action".into()),
    }
    Ok(0)
}

/// Puts back the scheme and the visual preferences saved before the most
/// recent import, then removes that backup so a second call goes one further
/// back. Preferences outside KEYS keep their current value.
fn restore_last() -> Result<i32> {
    let scheme = state().join("scheme.json");
    let preferences = config().join("cortetsu/preferences.json");
    let _guard = lock(&scheme.with_file_name("scheme.lock"), false)?;
    let backups = state().join("theme-backups");
    let latest = fs::read_dir(&backups)
        .ok()
        .into_iter()
        .flatten()
        .filter_map(|entry| entry.ok())
        .filter_map(|entry| {
            let name = entry.file_name().into_string().ok()?;
            let stamp: u64 = name.strip_prefix("import-")?.parse().ok()?;
            Some((stamp, entry.path()))
        })
        .max_by_key(|(stamp, _)| *stamp)
        .ok_or("no import backup to restore")?;
    let saved_scheme = json_object(&latest.1.join("scheme.json"))?;
    validate_saved_theme_scheme(&saved_scheme)?;
    let saved_prefs = json_object(&latest.1.join("preferences.json"))?;
    let current_scheme = json_object(&scheme)?;
    let mut prefs = preferences_object(&preferences)?;
    let screens = with_local_of(&saved_prefs["screens"], &prefs["screens"]);
    for key in KEYS {
        match saved_prefs.get(*key) {
            Some(value) => prefs[*key] = value.clone(),
            None => {
                if let Some(map) = prefs.as_object_mut() {
                    map.remove(*key);
                }
            }
        }
    }
    if saved_prefs.get("screens").is_some() || screens.as_object().is_some_and(|s| !s.is_empty()) {
        prefs["screens"] = screens;
    }
    let mut next = saved_scheme;
    let effective = crate::theme_sync::effective(&next)?;
    next["effectiveColours"] = effective["colours"].clone();
    next["mode"] = effective["mode"].clone();
    prefs["themeId"] = effective["themeId"].clone();
    json_save(&scheme, &next)?;
    if let Err(error) = json_save(&preferences, &prefs) {
        json_save(&scheme, &current_scheme)?;
        return Err(error);
    }
    fs::remove_dir_all(&latest.1)?;
    emit(&json!({"committed":true,"preferences":prefs,"restored":latest.1}))?;
    Ok(0)
}

pub(crate) fn valid_integrations(value: &Value) -> bool {
    value.as_object().is_some_and(|m| {
        m.iter().all(|(k, v)| {
            ["hyprland", "kitty", "gtk", "qt"].contains(&k.as_str()) && v.is_boolean()
        })
    })
}
fn valid_preferences(value: &Value) -> bool {
    let metadata: Value = serde_json::from_str(include_str!(
        "../../platform-rs/templates/theme-metadata.json"
    ))
    .expect("theme metadata");
    value.as_object().is_some_and(|profiles| {
        profiles.iter().all(|(id, profile)| {
            crate::theme_sync::known(id)
                && profile.as_object().is_some_and(|p| {
                    p.iter().all(|(key, value)| match key.as_str() {
                        "borderThickness" => value.as_i64().is_some_and(|n| (0..=20).contains(&n)),
                        "transparencyEnabled" | "reducedMotion" | "smartScheme" => {
                            value.is_boolean()
                        }
                        "tokens" => value.as_object().is_some_and(|tokens| {
                            tokens.iter().all(|(token, value)| {
                                let limits = &metadata["TOKEN_LIMITS"][token];
                                if metadata["FONT_TOKENS"]
                                    .as_array()
                                    .is_some_and(|v| v.iter().any(|v| v == token))
                                {
                                    return value.as_str().is_some_and(|s| {
                                        !s.trim().is_empty()
                                            && s.encode_utf16().count() <= 128
                                            && !s.chars().any(char::is_control)
                                    });
                                }
                                value.as_f64().is_some_and(|n| {
                                    limits[0]
                                        .as_f64()
                                        .zip(limits[1].as_f64())
                                        .is_some_and(|(min, max)| n >= min && n <= max)
                                })
                            })
                        }),
                        _ => false,
                    })
                })
        })
    })
}

pub(crate) fn validate_saved_theme_scheme(value: &Value) -> Result<()> {
    let object = value.as_object().ok_or("invalid saved theme scheme")?;
    if !["schema", "origin", "name", "flavour", "variant", "colours"]
        .iter()
        .any(|key| object.contains_key(*key))
    {
        return Err("saved theme scheme has no recognised fields".into());
    }
    for key in ["origin", "name", "flavour", "variant", "mode", "seed"] {
        if value.get(key).is_some_and(|field| !field.is_string()) {
            return Err(format!("invalid saved theme scheme {key}").into());
        }
    }
    if value
        .get("mode")
        .is_some_and(|v| !matches!(v.as_str(), Some("dark" | "light")))
    {
        return Err("invalid saved colour mode".into());
    }
    if value
        .get("origin")
        .is_some_and(|v| !matches!(v.as_str(), Some("manual" | "wallpaper" | "theme")))
    {
        return Err("invalid saved colour origin".into());
    }
    if let Some(seed) = value.get("seed") {
        crate::theme_sync::hex(seed)?;
    }
    if value.get("colours").is_some_and(|field| !field.is_object()) {
        return Err("invalid saved theme scheme colours".into());
    }
    if value["schema"] == 2
        && (!matches!(
            value["origin"].as_str(),
            Some("manual" | "wallpaper" | "theme")
        ) || !value["name"].is_string()
            || !value["flavour"].is_string()
            || !value["colours"].is_object())
    {
        return Err("invalid saved theme scheme metadata".into());
    }
    if value["colours"]
        .as_object()
        .is_some_and(|colours| !colours.is_empty())
    {
        for colour in value["colours"]
            .as_object()
            .ok_or("invalid colours")?
            .values()
        {
            crate::theme_sync::hex(colour)?;
        }
    }
    Ok(())
}
