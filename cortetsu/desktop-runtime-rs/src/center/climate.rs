//! INT-PERS-03: the folders `<wallpapers>/clima/<sky>[-noche]` that
//! services/WeatherWallpaperRule.js picks a wallpaper from.
use super::{Args, Fail, Outcome, Prepared, Task, clean, exec};
use crate::common::{self, now, preferences_object};
use chrono::{DateTime, Local};
use serde_json::{Value, json};
use std::{
    env,
    fs::{self, File, OpenOptions},
    io::{self, Read},
    os::unix::fs::OpenOptionsExt,
    path::{Path, PathBuf},
};

/// Folder, label, and the same at night.
const SKIES: [(&str, &str); 6] = [
    ("despejado", "Despejado"),
    ("nublado", "Nublado"),
    ("niebla", "Niebla"),
    ("lluvia", "Lluvia"),
    ("nieve", "Nieve"),
    ("tormenta", "Tormenta"),
];
/// What CortetsuWallpapers.qml lists.
const EXTENSIONS: [&str; 7] = ["jpg", "jpeg", "png", "webp", "tif", "tiff", "gif"];
const MOST_BYTES: u64 = 100 << 20;

/// (key, label, night) of the twelve folders.
fn conditions() -> impl Iterator<Item = (String, String, bool)> {
    SKIES.iter().flat_map(|(key, label)| {
        [
            (key.to_string(), label.to_string(), false),
            (format!("{key}-noche"), format!("{label}, de noche"), true),
        ]
    })
}
fn condition(key: &str) -> Option<(String, String, bool)> {
    conditions().find(|c| c.0 == key)
}

/// The same rule as CortetsuWallpapers.qml.
fn root() -> PathBuf {
    let folder = env::var("CORTETSU_WALLPAPERS_DIR")
        .ok()
        .filter(|v| !v.is_empty())
        .or_else(|| {
            preferences_object(&common::config().join("cortetsu/preferences.json"))
                .ok()?["wallpaperDirectory"]
                .as_str()
                .filter(|v| !v.is_empty())
                .map(str::to_owned)
        })
        .unwrap_or_else(|| "~/Imágenes/Wallpapers".into());
    common::expand(&folder).join("clima")
}

fn extension(name: &str) -> Option<String> {
    let extension = Path::new(name).extension()?.to_str()?.to_ascii_lowercase();
    EXTENSIONS
        .contains(&extension.as_str())
        .then_some(extension)
}

fn is_link(path: &Path) -> bool {
    fs::symlink_metadata(path).is_ok_and(|m| m.is_symlink())
}

/// Regular images only, as `find -type f` sees them.
fn images(folder: &Path) -> Vec<String> {
    if is_link(folder) {
        return Vec::new();
    }
    let mut found: Vec<String> = fs::read_dir(folder)
        .into_iter()
        .flatten()
        .flatten()
        .filter(|e| e.file_type().is_ok_and(|t| t.is_file()))
        .filter(|e| e.file_name().to_str().and_then(extension).is_some())
        .filter_map(|e| e.path().to_str().map(str::to_owned))
        // A path the answer would have to alter could not be opened.
        .filter(|path| clean(path, false) == *path)
        .collect();
    found.sort();
    found
}

/// The folder of the sky of the hour that is running, from the forecast
/// already saved. No network.
fn current() -> Option<String> {
    let data = super::cached(&["weather", "forecast"])?;
    let at = now() as i64;
    let hour = data["hourly"].as_array()?.iter().find(|hour| {
        hour["time"]
            .as_str()
            .and_then(|t| DateTime::parse_from_rfc3339(t).ok())
            .is_some_and(|t| (t.timestamp()..t.timestamp() + 3600).contains(&at))
    })?;
    let sky = match hour["code"].as_i64()? {
        0 | 1 => "despejado",
        2 | 3 => "nublado",
        45 | 48 => "niebla",
        95.. => "tormenta",
        71..=77 | 85 | 86 => "nieve",
        51..=67 | 80..=82 => "lluvia",
        _ => return None,
    };
    Some(if hour["isDay"] == false {
        format!("{sky}-noche")
    } else {
        sky.to_owned()
    })
}

fn list() -> Outcome {
    let root = root();
    let list: Vec<Value> = conditions()
        .map(|(key, label, night)| {
            let files = if is_link(&root) {
                Vec::new()
            } else {
                images(&root.join(&key))
            };
            json!({"key": key, "label": label, "night": night, "files": files})
        })
        .collect();
    Ok(json!({"folder": root, "current": current(), "conditions": list}))
}

/// `clima` and the sky's folder, which may not exist yet; never through a link.
fn folder(key: &str) -> Result<PathBuf, Fail> {
    let root = root();
    let folder = root.join(key);
    if is_link(&root) || is_link(&folder) {
        return Err(Fail::new(
            "failed",
            "La carpeta de ese clima es un enlace simbólico; no escribo a través de él",
        ));
    }
    Ok(folder)
}

/// A regular image of at most 100 MB, by name and by its first bytes.
fn image(path: &Path) -> Result<fs::Metadata, Fail> {
    let refuse = |message: &str| Err(Fail::new("failed", message));
    let Ok(meta) = fs::symlink_metadata(path) else {
        return Err(Fail::new("not_found", "No existe ese archivo"));
    };
    if !meta.is_file() {
        return refuse("No es un archivo normal (los enlaces simbólicos no se admiten)");
    }
    if meta.len() > MOST_BYTES {
        return refuse("La imagen pasa de 100 MB");
    }
    let Some(kind) = path
        .file_name()
        .and_then(|n| n.to_str())
        .and_then(extension)
    else {
        return refuse("No es una imagen admitida (jpg, png, webp, tif o gif)");
    };
    let mut head = [0u8; 12];
    let read = File::open(path).and_then(|mut f| f.read(&mut head));
    let head = &head[..read.unwrap_or(0)];
    let ok = match kind.as_str() {
        "jpg" | "jpeg" => head.starts_with(&[0xff, 0xd8, 0xff]),
        "png" => head.starts_with(b"\x89PNG\r\n\x1a\n"),
        "webp" => head.starts_with(b"RIFF") && head.get(8..12) == Some(b"WEBP"),
        "gif" => head.starts_with(b"GIF87a") || head.starts_with(b"GIF89a"),
        _ => head.starts_with(b"II*\0") || head.starts_with(b"MM\0*"),
    };
    if ok {
        Ok(meta)
    } else {
        refuse("El contenido no es el de una imagen de ese tipo")
    }
}

/// A name of its own in `folder`: «fondo.png», «fondo-2.png»…
fn free_name(folder: &Path, name: &str) -> String {
    // Undo passes it back as an argument: no control character, no leading dash.
    let name = clean(name, false);
    let name = name.trim_start_matches('-');
    let (stem, kind) = name.rsplit_once('.').unwrap_or((name, ""));
    let stem = if stem.is_empty() { "fondo" } else { stem };
    (1..)
        .map(|n| match n {
            1 => format!("{stem}.{kind}"),
            _ => format!("{stem}-{n}.{kind}"),
        })
        .find(|name| fs::symlink_metadata(folder.join(name)).is_err())
        .unwrap_or_default()
}

/// Whole or not at all, and never over another file.
fn copy(source: &Path, target: &Path) -> io::Result<()> {
    let mut from = OpenOptions::new()
        .read(true)
        .custom_flags(nix::libc::O_NOFOLLOW)
        .open(source)?;
    let part = target.with_extension(format!("part{}", std::process::id()));
    let result = OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(&part)
        .and_then(|mut to| io::copy(&mut (&mut from).take(MOST_BYTES), &mut to))
        .and_then(|_| match fs::hard_link(&part, target) {
            Err(e) if e.kind() != io::ErrorKind::AlreadyExists => {
                // A filesystem without hard links.
                if fs::symlink_metadata(target).is_ok() {
                    Err(io::ErrorKind::AlreadyExists.into())
                } else {
                    fs::rename(&part, target)
                }
            }
            result => result,
        });
    let _ = fs::remove_file(&part);
    result
}

fn add(key: String, label: String, source: PathBuf) -> Result<Prepared, Fail> {
    let meta = image(&source)?;
    let folder = folder(&key)?;
    let original = source.file_name().and_then(|n| n.to_str()).unwrap_or("");
    let name = free_name(&folder, original);
    let target = folder.join(&name);
    let mut steps = vec![format!(
        "Copiar {} a {}",
        source.display(),
        target.display()
    )];
    if name != original {
        steps.push(format!("Ya hay un «{original}»: se guardará como «{name}»"));
    }
    steps.push("Se puede deshacer: irá a la papelera".into());
    Ok(Prepared {
        title: format!("Añadir un fondo a «{label}»"),
        account: "local".into(),
        target: folder.display().to_string(),
        steps,
        undo: json!({"label": "Quitar el fondo añadido", "args": ["climate", "remove", key, name]}),
        state: json!({"source": source, "size": meta.len(),
                      "modified": meta.modified().ok().map(DateTime::<Local>::from).map(|t| t.to_rfc3339()),
                      "name": name}),
        apply: Box::new(move || {
            fs::create_dir_all(&folder)
                .and_then(|()| copy(&source, &target))
                .map_err(|e| Fail::new("failed", format!("No se pudo copiar la imagen: {e}")))?;
            Ok(json!({"path": target}))
        }),
    })
}

fn remove(key: String, label: String, name: String) -> Result<Prepared, Fail> {
    let folder = folder(&key)?;
    let path = folder.join(&name);
    let meta = fs::symlink_metadata(&path)
        .ok()
        .filter(|m| m.is_file() && extension(&name).is_some())
        .ok_or_else(|| Fail::new("not_found", "Ese fondo no está en la carpeta"))?;
    Ok(Prepared {
        title: format!("Quitar «{name}» de «{label}»"),
        account: "local".into(),
        target: folder.display().to_string(),
        steps: vec![format!("Enviar a la papelera {}", path.display())],
        undo: Value::Null,
        state: json!({"size": meta.len(),
                      "modified": meta.modified().ok().map(DateTime::<Local>::from).map(|t| t.to_rfc3339())}),
        apply: Box::new(move || {
            let file = path.to_str().ok_or_else(Fail::bad)?;
            let out = exec("gio", &["trash", "--", file], &[], 30)?;
            if !out.status.success() {
                return Err(Fail::new(
                    "failed",
                    "No se pudo enviar a la papelera; el archivo sigue ahí",
                ));
            }
            Ok(json!({"removed": true}))
        }),
    })
}

pub fn task(verb: &str, args: &Args) -> Result<Task, String> {
    let pick = |key: &str| condition(key).ok_or("clima desconocido".to_owned());
    Ok(match verb {
        "list" => {
            args.positional::<0>()?;
            Task::Read {
                cache: false,
                run: Box::new(list),
            }
        }
        "add" => {
            let [key, file] = args.positional()?;
            let (key, label, _) = pick(key)?;
            let file = PathBuf::from(file);
            if !file.is_absolute() {
                return Err("la imagen se indica con su ruta completa".into());
            }
            Task::write(move || add(key, label, file))
        }
        "remove" => {
            let [key, name] = args.positional()?;
            let (key, label, _) = pick(key)?;
            if name.contains('/') || name == "." || name == ".." {
                return Err("es el nombre del archivo, sin ruta".into());
            }
            let name = name.to_owned();
            Task::write(move || remove(key, label, name))
        }
        _ => return Err(format!("verbo de climate desconocido: «{verb}»")),
    })
}
