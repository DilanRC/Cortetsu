//! Turns a composed runtime into one whose QML Qt can cache on disk.
//!
//! `shell.qml` becomes `main.qml` behind a small stub that loads it through a
//! `file:` URL. Quickshell only synthesises module listings for `qs:` URLs, so
//! each directory also gets the `qmldir` that declares its types and singletons.
use crate::util::*;
use std::{fs, path::Path};

const STUB: &str = include_str!("../templates/cached-shell.qml");

/// Imports that work through `qs:` and break, or load a second copy of every
/// singleton, through `file:`.
fn unsupported_import(line: &str) -> bool {
    let Some(target) = line.trim_start().strip_prefix("import ") else {
        return false;
    };
    let target = target.trim_start();
    let module = target.split([' ', ';']).next().unwrap_or_default();
    module == "qs"
        || module.starts_with("qs.")
        || target
            .strip_prefix('"')
            .and_then(|rest| rest.split('"').next())
            .is_some_and(|path| path.ends_with(".qml") || path.starts_with("root:"))
}

fn is_singleton(text: &str) -> bool {
    text.lines()
        .any(|line| line.trim().trim_end_matches(';').trim_end() == "pragma Singleton")
}

fn write_qmldirs(root: &Path, dir: &Path) -> Result<usize> {
    let mut entries = fs::read_dir(dir)?.collect::<std::io::Result<Vec<_>>>()?;
    entries.sort_by_key(|entry| entry.file_name());
    let mut types = String::new();
    let mut written = 0;
    for entry in entries {
        let path = entry.path();
        if entry.file_type()?.is_dir() {
            written += write_qmldirs(root, &path)?;
            continue;
        }
        let name = entry.file_name().to_string_lossy().into_owned();
        let Some(stem) = name.strip_suffix(".qml") else {
            continue;
        };
        let text = fs::read_to_string(&path)?;
        if let Some(n) = text.lines().position(unsupported_import) {
            return fail(format!(
                "{}:{}: import the directory by relative path; `qs.` and file imports do not work through file: URLs",
                path.strip_prefix(root)?.display(),
                n + 1
            ));
        }
        if name.starts_with(|c: char| c.is_ascii_uppercase()) {
            let kind = if is_singleton(&text) {
                "singleton "
            } else {
                ""
            };
            types.push_str(&format!("{kind}{stem} 1.0 {name}\n"));
        }
    }
    let qmldir = dir.join("qmldir");
    if !types.is_empty() && !qmldir.exists() {
        atomic_write(&qmldir, types, 0o644)?;
        written += 1;
    }
    Ok(written)
}

pub fn run(args: &Args) -> Result<i32> {
    args.check(&[])?;
    let root = Path::new(args.positional.first().ok_or("runtime root required")?);
    let main = root.join("main.qml");
    if main.exists() {
        return fail("main.qml already exists: the runtime was composed before");
    }
    let shell = fs::read_to_string(root.join("shell.qml"))?;
    let (pragmas, body): (Vec<&str>, Vec<&str>) = shell
        .lines()
        .partition(|line| line.trim_start().starts_with("//@ pragma"));
    let modules = write_qmldirs(root, root)?;
    atomic_write(&main, body.join("\n") + "\n", 0o644)?;
    atomic_write(
        &root.join("shell.qml"),
        pragmas.join("\n") + "\n" + STUB,
        0o644,
    )?;
    println!("PASS: shell loads through the QML disk cache; qmldir written={modules}");
    Ok(0)
}
