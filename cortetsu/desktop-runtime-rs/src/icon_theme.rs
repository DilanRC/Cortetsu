//! Installed icon themes and the one the desktop uses.
//!
//! `cortetsu-scheme icons list` reads the XDG icon directories and prints the
//! themes that hold application icons (cursor-only themes and the hicolor
//! fallback are left out), each with a few resolved icons for a preview.
//! `cortetsu-scheme icons apply <id>` writes the choice where toolkits read
//! it: the GNOME interface key (GTK 3/4, portals) and, when Qt uses qtengine,
//! its `theme.iconTheme`. The first value seen is kept so `restore` can put
//! it back. `catalog` and `install <package>` are the «Conseguir más» list:
//! a fixed set of icon themes from the official Arch repositories, installed
//! with pacman through pkexec (polkit asks for the password).
use crate::common::*;
use serde_json::{Value, json};
use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};

struct Source {
    package: &'static str,
    name: &'static str,
    license: &'static str,
    url: &'static str,
}

// Official `extra` packages only, with the license pacman reports. Nothing
// else can be installed from here: `install` accepts these names alone.
const CATALOG: &[Source] = &[
    Source {
        package: "papirus-icon-theme",
        name: "Papirus",
        license: "GPL-3.0",
        url: "https://github.com/PapirusDevelopmentTeam/papirus-icon-theme",
    },
    Source {
        package: "tela-circle-icon-theme-standard",
        name: "Tela circle",
        license: "GPL-3.0-or-later",
        url: "https://github.com/vinceliuice/Tela-circle-icon-theme",
    },
    Source {
        package: "breeze-icons",
        name: "Breeze (KDE)",
        license: "LGPL-3.0-or-later, LGPL-2.1-only",
        url: "https://invent.kde.org/frameworks/breeze-icons",
    },
    Source {
        package: "elementary-icon-theme",
        name: "elementary",
        license: "GPL-3.0-only",
        url: "https://github.com/elementary/icons",
    },
    Source {
        package: "adwaita-icon-theme",
        name: "Adwaita (GNOME)",
        license: "CC-BY-SA-3.0 o LGPL-3.0-only",
        url: "https://gitlab.gnome.org/GNOME/adwaita-icon-theme",
    },
];

const SCHEMA: &str = "org.gnome.desktop.interface";
const KEY: &str = "icon-theme";
// Shown in the preview, each with fallbacks for themes that name it otherwise.
const SAMPLES: &[&[&str]] = &[
    &["folder", "inode-directory"],
    &["text-x-generic", "text-plain"],
    &["utilities-terminal", "terminal", "org.gnome.Terminal"],
    &[
        "preferences-system",
        "systemsettings",
        "preferences-desktop",
    ],
    &["web-browser", "firefox", "internet-web-browser"],
    &["audio-x-generic", "audio-x-mpeg"],
];

pub fn run(args: &[String]) -> Result<i32> {
    match args
        .iter()
        .map(String::as_str)
        .collect::<Vec<_>>()
        .as_slice()
    {
        ["list"] => {
            emit(&json!({"themes": list(&roots()), "current": current()?}))?;
            Ok(0)
        }
        ["apply", id] => {
            emit(&apply(&roots(), id)?)?;
            Ok(0)
        }
        ["restore"] => {
            emit(&restore()?)?;
            Ok(0)
        }
        ["catalog"] => {
            emit(&catalog()?)?;
            Ok(0)
        }
        ["install", package] => {
            install(package)?;
            emit(&json!({"installed": package}))?;
            Ok(0)
        }
        _ => Err(
            "usage: cortetsu-scheme icons list|apply <theme>|restore|catalog|install <package>"
                .into(),
        ),
    }
}

fn catalog() -> Result<Value> {
    let pacman = which("pacman").is_some();
    let installed = if pacman {
        // Exits non-zero when any name is missing; the ones present are printed.
        let mut args = vec!["-Qq", "--"];
        args.extend(CATALOG.iter().map(|s| s.package));
        String::from_utf8(call("pacman", &args, 10)?.stdout)?
    } else {
        String::new()
    };
    let packages: Vec<Value> = CATALOG
        .iter()
        .map(|s| {
            json!({"package": s.package, "name": s.name, "license": s.license, "url": s.url,
                   "installed": installed.lines().any(|line| line == s.package)})
        })
        .collect();
    Ok(json!({"packages": packages, "canInstall": pacman && which("pkexec").is_some()}))
}

fn install_args(package: &str) -> Result<[&str; 6]> {
    if !CATALOG.iter().any(|s| s.package == package) {
        return Err(format!("package not in the icon catalog: {package}").into());
    }
    // No -y: a database refresh without a full upgrade is a partial upgrade.
    Ok([
        "/usr/bin/pacman",
        "-S",
        "--needed",
        "--noconfirm",
        "--",
        package,
    ])
}

fn install(package: &str) -> Result<()> {
    let args = install_args(package)?;
    // No timeout: it waits for the password, and a running transaction must
    // not be abandoned halfway.
    // pacman writes to a file, not to a pipe of this process: if the shell
    // restarts and this process dies, a closed pipe would stop it midway.
    let log = state().join("icon-theme-install.log");
    fs::create_dir_all(state())?;
    let status = std::process::Command::new("pkexec")
        .args(args)
        .stdin(std::process::Stdio::null())
        .stdout(std::process::Stdio::null())
        .stderr(fs::File::create(&log)?)
        .status()?;
    let stderr = fs::read(&log).unwrap_or_default();
    let _ = fs::remove_file(&log);
    if status.success() {
        return Ok(());
    }
    let stderr = String::from_utf8_lossy(&stderr);
    let last = stderr.lines().rev().find(|l| !l.trim().is_empty());
    Err(match status.code() {
        Some(126) => "No se dio la autorización; no se instaló nada".into(),
        // pkexec also exits 127 when no agent answers or the program cannot run.
        Some(127) => format!(
            "No se pudo autorizar o ejecutar la instalación: {}",
            last.unwrap_or("sin detalle").trim()
        )
        .into(),
        _ => format!(
            "pacman no pudo instalar {package}: {}. Si la base de paquetes está vieja, actualiza primero en Ajustes › Actualizaciones",
            last.unwrap_or("sin detalle").trim()
        )
        .into(),
    })
}

/// Search order of the icon theme spec: user directories first.
pub fn roots() -> Vec<PathBuf> {
    let mut out = vec![
        xdg("XDG_DATA_HOME", ".local/share").join("icons"),
        home().join(".icons"),
    ];
    let dirs = std::env::var("XDG_DATA_DIRS").unwrap_or_default();
    let dirs = if dirs.is_empty() {
        "/usr/local/share:/usr/share".to_owned()
    } else {
        dirs
    };
    out.extend(
        dirs.split(':')
            .filter(|d| !d.is_empty())
            .map(|d| Path::new(d).join("icons")),
    );
    out
}

fn valid_id(id: &str) -> bool {
    !id.is_empty()
        && id.len() <= 128
        && !id.starts_with('.')
        && id
            .bytes()
            .all(|c| c.is_ascii_alphanumeric() || b"-_+.@".contains(&c))
}

struct Theme {
    dir: PathBuf,
    name: String,
    comment: String,
    inherits: Vec<String>,
    directories: Vec<String>,
}

fn ini_section(text: &str, wanted: &str) -> BTreeMap<String, String> {
    let mut out = BTreeMap::new();
    let mut active = false;
    for line in text.lines() {
        let line = line.trim();
        if line.starts_with('[') {
            active = line == format!("[{wanted}]");
        } else if active && let Some((key, value)) = line.split_once('=') {
            out.entry(key.trim().to_owned())
                .or_insert_with(|| value.trim().to_owned());
        }
    }
    out
}

fn split(value: Option<&String>) -> Vec<String> {
    value
        .map(|v| {
            v.split(',')
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

fn read_theme(dir: &Path) -> Option<Theme> {
    let text = fs::read_to_string(dir.join("index.theme")).ok()?;
    let section = ini_section(&text, "Icon Theme");
    let directories = {
        let mut d = split(section.get("Directories"));
        d.extend(split(section.get("ScaledDirectories")));
        d
    };
    Some(Theme {
        dir: dir.to_owned(),
        name: section.get("Name").cloned().unwrap_or_default(),
        comment: section.get("Comment").cloned().unwrap_or_default(),
        inherits: split(section.get("Inherits")),
        directories,
    })
}

/// First directory per id wins, like the lookup itself.
fn find(roots: &[PathBuf], id: &str) -> Option<Theme> {
    roots
        .iter()
        .map(|r| r.join(id))
        .find_map(|dir| read_theme(&dir))
}

fn rank(dir: &str) -> u32 {
    if dir.contains("scalable") {
        0
    } else if dir.contains("48") {
        1
    } else if dir.contains("64") || dir.contains("32") {
        2
    } else {
        3
    }
}

fn resolve(roots: &[PathBuf], theme: &Theme, names: &[&str], depth: u32) -> Option<String> {
    let mut dirs: Vec<&String> = theme.directories.iter().collect();
    dirs.sort_by_key(|d| rank(d));
    for name in names {
        for dir in &dirs {
            for ext in ["svg", "png"] {
                let path = theme.dir.join(dir).join(format!("{name}.{ext}"));
                if path.is_file() {
                    return Some(path.to_string_lossy().into_owned());
                }
            }
        }
    }
    if depth >= 3 {
        return None;
    }
    theme
        .inherits
        .iter()
        .filter(|id| id.as_str() != "hicolor")
        .filter_map(|id| find(roots, id))
        .find_map(|parent| resolve(roots, &parent, names, depth + 1))
}

pub fn list(roots: &[PathBuf]) -> Vec<Value> {
    let mut seen = BTreeMap::new();
    for root in roots {
        let Ok(entries) = fs::read_dir(root) else {
            continue;
        };
        for entry in entries.flatten() {
            let id = entry.file_name().to_string_lossy().into_owned();
            if !valid_id(&id)
                || ["hicolor", "default"].contains(&id.as_str())
                || seen.contains_key(&id)
            {
                continue;
            }
            let Some(theme) = read_theme(&entry.path()) else {
                continue;
            };
            // A theme without icon directories is a cursor theme.
            if theme.directories.is_empty() {
                continue;
            }
            let samples: Vec<Value> = SAMPLES
                .iter()
                .map(|names| resolve(roots, &theme, names, 0).map_or(Value::Null, Value::from))
                .collect();
            if samples.iter().all(Value::is_null) {
                continue;
            }
            let name = if theme.name.is_empty() {
                id.clone()
            } else {
                theme.name.clone()
            };
            seen.insert(
                id.clone(),
                json!({"id": id, "name": name, "comment": theme.comment,
                       "path": theme.dir.to_string_lossy(), "samples": samples}),
            );
        }
    }
    let mut out: Vec<Value> = seen.into_values().collect();
    out.sort_by_key(|t| text(&t["name"]).to_lowercase());
    out
}

fn gsettings_get() -> Result<Option<String>> {
    if which("gsettings").is_none() {
        return Ok(None);
    }
    let result = call("gsettings", &["get", SCHEMA, KEY], 5)?;
    if !result.status.success() {
        return Ok(None);
    }
    let value = String::from_utf8(result.stdout)?
        .trim()
        .trim_matches('\'')
        .to_owned();
    Ok(Some(value))
}

fn qtengine_path() -> Option<PathBuf> {
    let path = config().join("qtengine/config.json");
    (std::env::var("QT_QPA_PLATFORMTHEME").unwrap_or_default() == "qtengine"
        && path.is_file()
        && !path.is_symlink())
    .then_some(path)
}

fn qtengine_get() -> Option<String> {
    let path = qtengine_path()?;
    let settings: Value = serde_json::from_slice(&fs::read(path).ok()?).ok()?;
    settings["theme"]["iconTheme"].as_str().map(str::to_owned)
}

fn current() -> Result<Value> {
    Ok(json!({"gtk": gsettings_get()?, "qt": qtengine_get()}))
}

fn backup_path() -> PathBuf {
    state().join("theme-backups/icon-theme.json")
}

fn remember(gtk: Option<&str>, qt: Option<&str>) -> Result<()> {
    let path = backup_path();
    if path.exists() {
        return Ok(());
    }
    atomic(
        &path,
        &serde_json::to_vec_pretty(&json!({"gtk": gtk, "qt": qt}))?,
        0o600,
    )?;
    Ok(())
}

fn set_gtk(id: &str) -> Result<Value> {
    if which("gsettings").is_none() {
        return Ok(json!("unavailable"));
    }
    let result = call("gsettings", &["set", SCHEMA, KEY, id], 5)?;
    if !result.status.success() || gsettings_get()?.as_deref() != Some(id) {
        return Err("GTK icon theme did not confirm its value".into());
    }
    Ok(json!("applied"))
}

fn set_qt(id: &str) -> Result<Value> {
    let Some(path) = qtengine_path() else {
        return Ok(json!("unavailable"));
    };
    let mut settings: Value = serde_json::from_slice(&fs::read(&path)?)?;
    if !settings["theme"].is_object() {
        return Ok(json!("unavailable"));
    }
    if settings["theme"]["iconTheme"] == json!(id) {
        return Ok(json!("applied"));
    }
    settings["theme"]["iconTheme"] = json!(id);
    atomic(
        &path,
        (serde_json::to_string_pretty(&settings)? + "\n").as_bytes(),
        0o600,
    )?;
    Ok(json!("reopen"))
}

pub fn apply(roots: &[PathBuf], id: &str) -> Result<Value> {
    if !valid_id(id) || !list(roots).iter().any(|t| t["id"] == json!(id)) {
        return Err(format!("icon theme not installed: {id}").into());
    }
    let gtk = gsettings_get()?;
    let qt = qtengine_get();
    remember(gtk.as_deref(), qt.as_deref())?;
    let gtk_status = set_gtk(id)?;
    let qt_status = match set_qt(id) {
        Ok(status) => status,
        Err(error) => {
            // Leave the pair consistent: GTK goes back to what it had.
            if let Some(previous) = gtk.as_deref() {
                let _ = set_gtk(previous);
            }
            return Err(error);
        }
    };
    Ok(json!({"theme": id, "gtk": gtk_status, "qt": qt_status}))
}

pub fn restore() -> Result<Value> {
    let path = backup_path();
    if !path.is_file() {
        return Ok(json!({"restored": false}));
    }
    let record = json_object(&path)?;
    if let Some(gtk) = record["gtk"].as_str() {
        set_gtk(gtk)?;
    }
    if let Some(qt) = record["qt"].as_str() {
        set_qt(qt)?;
    }
    fs::remove_file(&path)?;
    Ok(json!({"restored": true, "gtk": record["gtk"], "qt": record["qt"]}))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn theme(root: &Path, id: &str, index: &str, icons: &[&str]) {
        let dir = root.join(id);
        fs::create_dir_all(&dir).unwrap();
        fs::write(dir.join("index.theme"), index).unwrap();
        for icon in icons {
            let path = dir.join(icon);
            fs::create_dir_all(path.parent().unwrap()).unwrap();
            fs::write(path, "<svg/>").unwrap();
        }
    }

    #[test]
    fn lists_icon_themes_and_skips_cursors_hicolor_and_bad_ids() {
        let tmp = std::env::temp_dir().join(format!("cortetsu-icons-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        theme(
            &tmp,
            "Base",
            "[Icon Theme]\nName=Base\nDirectories=48x48/places,scalable/apps\n",
            &[
                "48x48/places/folder.png",
                "scalable/apps/utilities-terminal.svg",
            ],
        );
        theme(
            &tmp,
            "Child",
            "[Icon Theme]\nName=Child Dark\nInherits=Base,hicolor\nDirectories=16x16/mimes\n",
            &["16x16/mimes/text-x-generic.svg"],
        );
        theme(
            &tmp,
            "Cursor",
            "[Icon Theme]\nName=Cursor\n",
            &["cursors/left_ptr"],
        );
        theme(
            &tmp,
            "hicolor",
            "[Icon Theme]\nName=Hicolor\nDirectories=48x48/apps\n",
            &["48x48/apps/folder.png"],
        );
        theme(
            &tmp,
            "Empty",
            "[Icon Theme]\nName=Empty\nDirectories=48x48/apps\n",
            &[],
        );
        let roots = vec![tmp.clone()];
        let themes = list(&roots);
        let ids: Vec<&str> = themes.iter().map(|t| text(&t["id"])).collect();
        assert_eq!(ids, ["Base", "Child"]);
        let child = &themes[1];
        assert_eq!(child["name"], "Child Dark");
        // Own icon, then two found through Inherits.
        assert!(text(&child["samples"][1]).ends_with("Child/16x16/mimes/text-x-generic.svg"));
        assert!(text(&child["samples"][0]).ends_with("Base/48x48/places/folder.png"));
        assert!(text(&child["samples"][2]).ends_with("Base/scalable/apps/utilities-terminal.svg"));
        assert!(child["samples"][3].is_null());
        assert!(apply(&roots, "Cursor").is_err());
        assert!(apply(&roots, "../Base").is_err());
        fs::remove_dir_all(&tmp).unwrap();
    }

    #[test]
    fn installs_only_catalog_packages() {
        assert_eq!(
            install_args("papirus-icon-theme").unwrap(),
            [
                "/usr/bin/pacman",
                "-S",
                "--needed",
                "--noconfirm",
                "--",
                "papirus-icon-theme"
            ]
        );
        for bad in ["firefox", "-Syu", "papirus-icon-theme firefox", ""] {
            assert!(install_args(bad).is_err(), "{bad}");
        }
    }

    #[test]
    fn earlier_root_wins() {
        let tmp = std::env::temp_dir().join(format!("cortetsu-icons-roots-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        theme(
            &tmp.join("user"),
            "Same",
            "[Icon Theme]\nName=User copy\nDirectories=a\n",
            &["a/folder.svg"],
        );
        theme(
            &tmp.join("system"),
            "Same",
            "[Icon Theme]\nName=System copy\nDirectories=a\n",
            &["a/folder.svg"],
        );
        let themes = list(&[tmp.join("user"), tmp.join("system")]);
        assert_eq!(themes.len(), 1);
        assert_eq!(themes[0]["name"], "User copy");
        fs::remove_dir_all(&tmp).unwrap();
    }
}
