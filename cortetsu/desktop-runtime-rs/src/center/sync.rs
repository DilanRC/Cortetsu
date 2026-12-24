//! INT-PERS-04: `cortetsu-config-sync` seen from the Center. The script owns
//! the format, what may travel and the backups; this shows them first.
use super::{Args, Fail, Outcome, Prepared, Task, array, digest, exec, parse};
use crate::common;
use chrono::{DateTime, Local, NaiveDateTime, SecondsFormat, Utc};
use serde_json::{Map, Value, json};
use std::{
    fs,
    path::{Component, Path, PathBuf},
    process::{Command, Stdio},
    time::Duration,
};

const NAME: &str = "preferences.json";
const BUNDLE_LIMIT: u64 = 4 << 20;
/// ponytail: past this many line pairs the diff is the whole file, replaced.
const DIFF_CELLS: usize = 4_000_000;

fn folder() -> PathBuf {
    common::config().join("cortetsu")
}
fn backups_folder() -> PathBuf {
    std::env::var_os("CORTETSU_CONFIG_BACKUPS")
        .filter(|v| !v.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| common::state().join("config-backups"))
}

/// What the script printed. It works on the same files as the gate.
fn script(args: &[&str]) -> Result<String, Fail> {
    let config = folder();
    let out = exec(
        "cortetsu-config-sync",
        args,
        &[("CORTETSU_CONFIG_DIR", &config)],
        30,
    )?;
    if out.status.success() {
        return Ok(String::from_utf8_lossy(&out.stdout).into_owned());
    }
    let said = String::from_utf8_lossy(&out.stderr);
    Err(match out.status.code() {
        Some(3) => Fail::new("not_found", "La exportación no trae preferencias"),
        _ => Fail::new(
            "failed",
            said.lines().next().unwrap_or("La sincronización falló"),
        ),
    })
}

/// Absolute, without `..`, and not a link: the same care the script has.
fn path(text: &str) -> Result<PathBuf, String> {
    let path = PathBuf::from(text);
    if !path.is_absolute() || path.components().any(|c| c == Component::ParentDir) {
        return Err("la ruta tiene que ser completa y sin «..»".into());
    }
    Ok(path)
}
fn no_link(path: &Path) -> Result<(), Fail> {
    if fs::symlink_metadata(path).is_ok_and(|m| m.is_symlink()) {
        return Err(
            Fail::new("failed", "Es un enlace simbólico; elige el archivo real")
                .next("Elegir otra ruta", "choose-path"),
        );
    }
    Ok(())
}
/// A package of the user's: a regular file of a sensible size.
fn package(path: &Path) -> Result<Vec<u8>, Fail> {
    no_link(path)?;
    let meta = fs::symlink_metadata(path)
        .ok()
        .filter(|m| m.is_file())
        .ok_or_else(|| {
            Fail::new("not_found", "No existe ese paquete").next("Elegir otra ruta", "choose-path")
        })?;
    if meta.len() > BUNDLE_LIMIT {
        return Err(Fail::new(
            "failed",
            "Ese archivo es demasiado grande para ser un paquete",
        ));
    }
    fs::read(path).map_err(|_| Fail::new("failed", "No se pudo leer el paquete"))
}

fn machine() -> Result<Vec<String>, Fail> {
    let list = parse(script(&["machine"])?.as_bytes())?;
    Ok(array(&list)?
        .iter()
        .filter_map(|v| v.as_str().map(str::to_owned))
        .collect())
}

fn iso(at: std::time::SystemTime) -> String {
    DateTime::<Local>::from(at).to_rfc3339_opts(SecondsFormat::Secs, false)
}

fn files() -> Outcome {
    let path = folder().join(NAME);
    let files: Vec<Value> = fs::metadata(&path)
        .ok()
        .map(|meta| {
            json!({"path": NAME, "kind": "Preferencias", "size": meta.len(),
                   "modified": meta.modified().ok().map(iso)})
        })
        .into_iter()
        .collect();
    Ok(json!({"files": files, "excluded": [
        {"path": "keybinds.json", "why": "sus atajos ejecutan órdenes"},
        {"path": "power-auto.json", "why": "su servicio no lo relee"},
        {"path": format!("{NAME}: {}", machine()?.join(", ")),
         "why": "son de este equipo, deciden qué integraciones están activas o ejecutan órdenes"},
    ]}))
}

fn sorted(value: &Value) -> Value {
    match value {
        Value::Object(map) => {
            let mut keys: Vec<&String> = map.keys().collect();
            keys.sort();
            Value::Object(
                keys.into_iter()
                    .map(|k| (k.clone(), sorted(&map[k])))
                    .collect::<Map<_, _>>(),
            )
        }
        Value::Array(items) => Value::Array(items.iter().map(sorted).collect()),
        other => other.clone(),
    }
}

/// A unified diff with three lines of context; empty when nothing changes.
fn unified(old: &str, new: &str, cells: usize) -> String {
    let (a, b): (Vec<&str>, Vec<&str>) = (old.lines().collect(), new.lines().collect());
    let (n, m) = (a.len(), b.len());
    // Longest common subsequence of the suffixes.
    let lcs = (n.saturating_mul(m) <= cells).then(|| {
        let mut table = vec![0u32; (n + 1) * (m + 1)];
        for i in (0..n).rev() {
            for j in (0..m).rev() {
                table[i * (m + 1) + j] = if a[i] == b[j] {
                    table[(i + 1) * (m + 1) + j + 1] + 1
                } else {
                    table[(i + 1) * (m + 1) + j].max(table[i * (m + 1) + j + 1])
                };
            }
        }
        table
    });
    // (sign, line, lines of each side before it)
    let mut ops = Vec::with_capacity(n + m);
    let (mut i, mut j) = (0, 0);
    while i < n || j < m {
        let take = |i: usize, j: usize| lcs.as_ref().map_or(0, |t| t[i * (m + 1) + j]);
        if lcs.is_some() && i < n && j < m && a[i] == b[j] {
            ops.push((' ', a[i], i, j));
            (i, j) = (i + 1, j + 1);
        } else if i < n && (j == m || lcs.is_none() || take(i + 1, j) >= take(i, j + 1)) {
            ops.push(('-', a[i], i, j));
            i += 1;
        } else {
            ops.push(('+', b[j], i, j));
            j += 1;
        }
    }
    let changed: Vec<usize> = (0..ops.len()).filter(|&k| ops[k].0 != ' ').collect();
    if changed.is_empty() {
        return String::new();
    }
    let mut out = format!("--- {NAME} (este equipo)\n+++ {NAME} (con el paquete)\n");
    let mut k = 0;
    while k < changed.len() {
        let from = changed[k].saturating_sub(3);
        let mut last = changed[k];
        while k < changed.len() && changed[k] <= last + 7 {
            last = changed[k];
            k += 1;
        }
        let hunk = &ops[from..(last + 4).min(ops.len())];
        let count = |skip: char| hunk.iter().filter(|op| op.0 != skip).count();
        let (old_count, new_count) = (count('+'), count('-'));
        let at = |line: usize, count: usize| line + usize::from(count > 0);
        out.push_str(&format!(
            "@@ -{},{old_count} +{},{new_count} @@\n",
            at(hunk[0].2, old_count),
            at(hunk[0].3, new_count)
        ));
        for (sign, line, _, _) in hunk {
            out.push(*sign);
            out.push_str(line);
            out.push('\n');
        }
    }
    out
}

struct Preview {
    current: Value,
    merged: Value,
    kept: Value,
    changed: Vec<String>,
}
/// What an import would leave, decided by the script and written nowhere.
/// `None`: the package carries no preferences.
fn preview(path: &Path) -> Result<Option<Preview>, Fail> {
    package(path)?;
    let file = path.to_str().ok_or_else(Fail::bad)?;
    let said = match script(&["preview", file]) {
        Err(e) if e.code == "not_found" => return Ok(None),
        said => said?,
    };
    let mut found = parse(said.as_bytes())?;
    let (current, merged) = (found["current"].take(), found["merged"].take());
    let (Some(old), Some(new)) = (current.as_object(), merged.as_object()) else {
        return Err(Fail::bad());
    };
    let changed = old
        .keys()
        .chain(new.keys().filter(|k| !old.contains_key(*k)))
        .filter(|k| old.get(*k) != new.get(*k))
        .cloned()
        .collect();
    Ok(Some(Preview {
        kept: found["kept"].take(),
        current,
        merged,
        changed,
    }))
}

fn diff(path: PathBuf) -> Outcome {
    let Some(found) = preview(&path)? else {
        return Ok(json!({"files": [], "machine": []}));
    };
    let text = |v: &Value| serde_json::to_string_pretty(&sorted(v)).unwrap_or_default();
    let diff = unified(&text(&found.current), &text(&found.merged), DIFF_CELLS);
    let change = if diff.is_empty() { "same" } else { "modified" };
    Ok(json!({"files": [{"path": NAME, "change": change, "diff": diff}], "machine": found.kept}))
}

fn export(target: PathBuf) -> Result<Prepared, Fail> {
    no_link(&target)?;
    let refuse =
        |message: &str| Err(Fail::new("failed", message).next("Elegir otra ruta", "choose-path"));
    if fs::symlink_metadata(&target).is_ok() {
        return refuse("Ya existe un archivo con ese nombre; no lo piso");
    }
    if !target.parent().is_some_and(Path::is_dir) {
        return refuse("La carpeta de destino no existe");
    }
    let file = target.to_str().ok_or_else(Fail::bad)?.to_owned();
    let current = fs::read(folder().join(NAME)).unwrap_or_default();
    Ok(Prepared {
        title: "Exportar la configuración".into(),
        account: "local".into(),
        target: file.clone(),
        steps: vec![
            format!("Escribir las preferencias que pueden viajar en {file}"),
            "No van las claves de este equipo ni las que ejecutan órdenes".into(),
        ],
        undo: Value::Null,
        state: json!(digest(&json!(String::from_utf8_lossy(&current)))),
        apply: Box::new(move || {
            script(&["export", &file])?;
            Ok(json!({"path": file}))
        }),
    })
}

/// The shell keeps the preferences in memory and would write its copy back:
/// as `cortetsu config import` does, ask it to read the file again.
fn reload() -> bool {
    let current = std::env::var_os("CORTETSU_RUNTIME_ROOT")
        .filter(|v| !v.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| common::config().join("quickshell/cortetsu"))
        .join("current");
    // No installed shell: nothing holds the old values.
    if !current.join("shell.qml").is_file() {
        return true;
    }
    let mut command = Command::new("qs");
    command
        .arg("-p")
        .arg(&current)
        .args(["ipc", "call", "config", "reload"])
        .stderr(Stdio::null());
    common::run(&mut command, None, Duration::from_secs(10))
        .is_ok_and(|out| String::from_utf8_lossy(&out.stdout).trim() == "true")
}

/// After the script replaced the file: the copy it made, and the reload.
fn replaced(said: &str, extra: Value) -> Outcome {
    // «… (cortetsu config restore ID)» on import, «… quedó en DIR/ID» on restore.
    let last = said.trim().trim_end_matches(')');
    let id = last
        .rsplit([' ', '/'])
        .next()
        .filter(|id| created(id).is_some());
    let mut result = extra;
    result["backup"] = json!(id);
    if let Some(id) = id {
        result["undo"] =
            json!({"label": "Volver a la copia anterior", "args": ["sync", "restore", id]});
    }
    if !reload() {
        result["warning"] =
            json!("El shell no releyó las preferencias; reinícialo antes de cambiar ningún ajuste");
    }
    Ok(result)
}

fn import(source: PathBuf) -> Result<Prepared, Fail> {
    let bytes = package(&source)?;
    let found = preview(&source)?
        .ok_or_else(|| Fail::new("not_found", "La exportación no trae preferencias"))?;
    let file = source.to_str().ok_or_else(Fail::bad)?.to_owned();
    let count = found.changed.len();
    let steps = if count == 0 {
        vec!["El paquete no cambia nada".into()]
    } else {
        vec![
            format!(
                "Cambian {count} clave(s) de {NAME}: {}",
                found.changed.join(", ")
            ),
            "Antes se guarda una copia; podrás volver a ella".into(),
            "Se conserva lo propio de este equipo".into(),
        ]
    };
    Ok(Prepared {
        title: "Importar la configuración".into(),
        account: "local".into(),
        target: file.clone(),
        steps,
        undo: Value::Null,
        state: json!([String::from_utf8_lossy(&bytes), found.current]),
        apply: Box::new(move || {
            if count == 0 {
                return Ok(json!({"changed": 0, "backup": null}));
            }
            replaced(&script(&["import", &file])?, json!({"changed": count}))
        }),
    })
}

/// "20261224T101500Z[-PID]" as ISO 8601.
fn created(id: &str) -> Option<String> {
    let (stamp, rest) = id.split_at_checked(16)?;
    let suffix = rest.is_empty()
        || rest
            .strip_prefix('-')
            .is_some_and(|p| !p.is_empty() && p.bytes().all(|b| b.is_ascii_digit()));
    let at = NaiveDateTime::parse_from_str(stamp, "%Y%m%dT%H%M%SZ").ok()?;
    suffix.then(|| {
        at.and_local_timezone(Utc)
            .unwrap()
            .to_rfc3339_opts(SecondsFormat::Secs, true)
    })
}

fn saved() -> Result<Vec<Value>, Fail> {
    Ok(script(&["backups"])?
        .lines()
        .filter_map(|id| {
            let created = created(id)?;
            let files: Vec<&str> = backups_folder()
                .join(id)
                .join(NAME)
                .is_file()
                .then_some(NAME)
                .into_iter()
                .collect();
            Some(json!({"id": id, "created": created, "files": files}))
        })
        .collect())
}

fn restore(id: String) -> Result<Prepared, Fail> {
    let found = saved()?
        .into_iter()
        .find(|b| b["id"] == id.as_str())
        .ok_or_else(|| Fail::new("not_found", "No hay ninguna copia con ese nombre"))?;
    let current = fs::read(folder().join(NAME)).unwrap_or_default();
    let empty = found["files"].as_array().is_some_and(Vec::is_empty);
    Ok(Prepared {
        title: format!("Restaurar la copia {id}"),
        account: "local".into(),
        target: NAME.into(),
        steps: vec![
            if empty {
                format!("Entonces no había {NAME}: se quitará el actual")
            } else {
                format!("Volver a poner el {NAME} de esa copia")
            },
            "Antes se guarda una copia del actual".into(),
        ],
        undo: Value::Null,
        state: json!([id, String::from_utf8_lossy(&current)]),
        apply: Box::new(move || replaced(&script(&["restore", &id])?, json!({"restored": id}))),
    })
}

fn local(run: impl FnOnce() -> Outcome + 'static) -> Task {
    Task::Read {
        cache: false,
        run: Box::new(run),
    }
}

pub fn task(verb: &str, args: &Args) -> Result<Task, String> {
    let one = || -> Result<PathBuf, String> { path(args.positional::<1>()?[0]) };
    Ok(match verb {
        "files" => {
            args.positional::<0>()?;
            local(files)
        }
        "backups" => {
            args.positional::<0>()?;
            local(|| Ok(json!({"backups": saved()?})))
        }
        "diff" => {
            let source = one()?;
            local(move || diff(source))
        }
        "export" => {
            let target = one()?;
            Task::write(move || export(target))
        }
        "import" => {
            let source = one()?;
            Task::write(move || import(source))
        }
        "restore" => {
            let id = args.positional::<1>()?[0].to_owned();
            if created(&id).is_none() {
                return Err("identificador de copia no válido".into());
            }
            Task::write(move || restore(id))
        }
        _ => return Err(format!("verbo de sync desconocido: «{verb}»")),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_what_changes_is_shown_with_its_context() {
        let old: String = (1..=20).map(|n| format!("{n}\n")).collect();
        let new = old.replace("\n10\n", "\ndiez\n");
        let diff = unified(&old, &new, DIFF_CELLS);
        let body: Vec<&str> = diff.lines().skip(2).collect();
        assert_eq!(
            body,
            [
                "@@ -7,7 +7,7 @@",
                " 7",
                " 8",
                " 9",
                "-10",
                "+diez",
                " 11",
                " 12",
                " 13"
            ]
        );
        assert_eq!(unified(&old, &old, DIFF_CELLS), "");
        // Too big to compare line by line: all out, all in.
        let whole = unified("a\nb\n", "a\nc\n", 0);
        assert!(
            whole.ends_with("@@ -1,2 +1,2 @@\n-a\n-b\n+a\n+c\n"),
            "{whole}"
        );
    }

    #[test]
    fn a_backup_id_says_when_it_was_made() {
        assert_eq!(created("20261224T101500Z").unwrap(), "2026-12-24T10:15:00Z");
        assert!(created("20261224T101500Z-42").is_some());
        for bad in [
            "..",
            "20261224T101500Z-",
            "20261224T101500Z/x",
            "x",
            "20261340T101500Z",
        ] {
            assert!(created(bad).is_none(), "{bad}");
        }
    }
}
