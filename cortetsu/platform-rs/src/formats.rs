//! Per-format migration (plan 4.0, F2).
//!
//! Each owner registers the compatible (format, from, to) pairs it accepts.
//! A migration runs under the resource lock and is durable at every step:
//! verified backup → staging → validated conversion → PREPARED journal →
//! compare-and-promote → PROMOTED → readback → COMMITTED. A failure after
//! promotion restores the verified backup; an unverifiable restore leaves
//! RECOVERY_REQUIRED, which blocks further migrations of that resource.
//! Unknown, ambiguous or future formats are preserved untouched with a
//! diagnostic. Product SemVer and BUILD_ID never select a conversion: only the
//! format's own schema discriminator does.
//!
//! Limits: writers that skip the resource lock can still lose a write in the
//! window between the compare and the rename. RECOVERY_REQUIRED has no
//! automatic exit by design: a person reviews the file and removes the journal.
//!
//! ponytail: library-only until an owner adopts it. SYSTEM.json generations
//! are sealed and the installer already checkpoints schema 1 into schema 2
//! (`legacySourceSystem`); wiring this engine as a second SYSTEM.json writer
//! would break that. Revisit when a mutable format gains schema 2.
#![cfg_attr(not(test), allow(dead_code))]
use crate::util::*;
use serde_json::{Value, json};
use std::{
    fs,
    path::{Path, PathBuf},
};

pub struct Pair {
    pub owner: &'static str,
    pub format: &'static str,
    /// Field that carries the schema version inside the document.
    pub discriminator: &'static str,
    pub from: u64,
    pub to: u64,
    pub convert: fn(&Value, &str) -> Result<Value>,
    pub validate: fn(&Value) -> Result<()>,
}

/// SYSTEM.json 1→2: keep every original field, record the provenance of the
/// original manifest (its SHA-256), and never invent helper generations.
fn system_1_to_2(v: &Value, original_sha: &str) -> Result<Value> {
    let mut out = v.clone();
    out["schema"] = json!(2);
    out["legacySourceSystemSha256"] = json!(original_sha);
    Ok(out)
}
fn validate_system(v: &Value) -> Result<()> {
    let o = v.as_object().ok_or("SYSTEM.json must be an object")?;
    for key in ["buildId", "shellGeneration", "dotfilesGeneration"] {
        if !o.get(key).is_some_and(Value::is_string) {
            return fail(format!("SYSTEM.json missing {key}"));
        }
    }
    Ok(())
}

pub const REGISTRY: &[Pair] = &[Pair {
    owner: "platform.system",
    format: "system",
    discriminator: "schema",
    from: 1,
    to: 2,
    convert: system_1_to_2,
    validate: validate_system,
}];

#[derive(Debug, PartialEq)]
pub enum Outcome {
    Migrated {
        backup: PathBuf,
    },
    AlreadyCurrent,
    /// Not identified, future or unregistered: bytes untouched.
    Preserved {
        diagnostic: String,
    },
}

/// Where a test can interrupt the transaction. `Crash` emulates an abrupt
/// stop (no cleanup); `Fail` is an ordinary error that triggers undo.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Step {
    BackupVerified,
    Staged,
    Prepared,
    Promoted,
    ReadBack,
}
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Fault {
    Crash,
    Fail,
}
pub type Hook<'a> = &'a dyn Fn(Step, &Path) -> Option<Fault>;
/// Stops the transaction without undo: an emulated crash, or a concurrent
/// writer whose bytes are not ours to touch. Matched by type, not by text.
#[derive(Debug)]
struct Abort(&'static str);
impl std::fmt::Display for Abort {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(self.0)
    }
}
impl std::error::Error for Abort {}
fn aborted(e: &(dyn std::error::Error + 'static)) -> bool {
    e.downcast_ref::<Abort>().is_some()
}

fn sha(b: &[u8]) -> String {
    sha256_hex(b)
}
fn mode_of(path: &Path) -> Result<u32> {
    use std::os::unix::fs::PermissionsExt;
    Ok(fs::metadata(path)?.permissions().mode() & 0o7777)
}
fn side(path: &Path, suffix: &str) -> Result<PathBuf> {
    let name = path.file_name().ok_or("no filename")?.to_string_lossy();
    Ok(path.with_file_name(format!(".{name}.{suffix}")))
}
fn journal_path(path: &Path) -> Result<PathBuf> {
    side(path, "migration-journal.json")
}
fn read_journal(path: &Path) -> Result<Option<Value>> {
    let j = journal_path(path)?;
    match fs::symlink_metadata(&j) {
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(None),
        Err(e) => Err(e.into()),
        Ok(m) if !m.is_file() => fail("migration journal must be a regular file"),
        Ok(_) => {
            let v = json(&j)?;
            if v["schema"] != 1 || !v["phase"].is_string() {
                return fail("invalid migration journal");
            }
            Ok(Some(v))
        }
    }
}
fn set_phase(path: &Path, journal: &mut Value, phase: &str) -> Result<()> {
    journal["phase"] = json!(phase);
    write_json(&journal_path(path)?, journal)
}

/// Identify a document's schema by its registered discriminator only.
pub fn identify(format: &str, bytes: &[u8]) -> std::result::Result<u64, String> {
    let disc = REGISTRY
        .iter()
        .find(|p| p.format == format)
        .map(|p| p.discriminator)
        .ok_or_else(|| format!("format {format} has no registered owner"))?;
    let v: Value = serde_json::from_slice(bytes).map_err(|e| format!("not valid JSON: {e}"))?;
    match &v[disc] {
        Value::Number(n) => n
            .as_u64()
            .filter(|s| *s > 0)
            .ok_or_else(|| format!("ambiguous {disc}: {n}")),
        Value::Null => Err(format!("missing {disc}; format is ambiguous")),
        other => Err(format!("ambiguous {disc}: {other}")),
    }
}

fn hook(h: Option<Hook>, step: Step, path: &Path) -> Result<()> {
    match h.and_then(|f| f(step, path)) {
        Some(Fault::Crash) => Err(Abort("simulated crash").into()),
        Some(Fault::Fail) => fail(format!("injected failure at {step:?}")),
        None => Ok(()),
    }
}

pub fn migrate(path: &Path, format: &str, to: u64, h: Option<Hook>) -> Result<Outcome> {
    let _lock = lock(&side(path, "migration.lock")?, false)?;
    if let Some(j) = read_journal(path)?
        && !matches!(j["phase"].as_str(), Some("COMMITTED" | "RECOVERED"))
    {
        return fail(format!(
            "migration of {} is {}; run recovery first",
            path.display(),
            j["phase"].as_str().unwrap_or("?")
        ));
    }
    if fs::symlink_metadata(path)?.file_type().is_symlink() {
        return fail("refusing to migrate through a symlink");
    }
    let original = fs::read(path)?;
    let from = match identify(format, &original) {
        Ok(s) => s,
        Err(d) => return Ok(Outcome::Preserved { diagnostic: d }),
    };
    if from == to {
        return Ok(Outcome::AlreadyCurrent);
    }
    let Some(pair) = REGISTRY
        .iter()
        .find(|p| p.format == format && p.from == from && p.to == to)
    else {
        let d = if from > to {
            format!("schema {from} is newer than {to}; preserved")
        } else {
            format!("no registered migration {format} {from}→{to}")
        };
        return Ok(Outcome::Preserved { diagnostic: d });
    };
    let original_sha = sha(&original);
    let doc: Value = serde_json::from_slice(&original)?;
    (pair.validate)(&doc)?;

    let backup_dir = path
        .parent()
        .ok_or("no parent")?
        .join(".migrations")
        .join(unique());
    let backup = backup_dir.join(path.file_name().ok_or("no filename")?);
    let staged = side(path, "migration-staged")?;
    // Before the journal nothing is promoted: an ordinary failure removes
    // its own backup and staging, so retries do not accumulate copies.
    let prepared = (|| -> Result<String> {
        atomic_write(&backup, &original, 0o600)?;
        if sha(&fs::read(&backup)?) != original_sha {
            return fail("backup verification failed");
        }
        hook(h, Step::BackupVerified, path)?;
        let converted = (pair.convert)(&doc, &original_sha)?;
        (pair.validate)(&converted)?;
        if identify(format, &serde_json::to_vec(&converted)?) != Ok(to) {
            return fail("conversion did not produce the target schema");
        }
        let mut staged_bytes = serde_json::to_vec_pretty(&converted)?;
        staged_bytes.push(b'\n');
        atomic_write(&staged, &staged_bytes, mode_of(path)?)?;
        hook(h, Step::Staged, path)?;
        Ok(sha(&staged_bytes))
    })();
    let staged_sha = match prepared {
        Ok(s) => s,
        Err(e) => {
            if !aborted(e.as_ref()) {
                let _ = fs::remove_file(&staged);
                let _ = remove_path(&backup_dir);
            }
            return Err(e);
        }
    };

    let mut journal = json!({
        "schema": 1, "owner": pair.owner, "format": format, "from": from, "to": to,
        "target": path, "backup": backup, "staged": staged,
        "originalSha256": original_sha, "stagedSha256": staged_sha,
    });
    set_phase(path, &mut journal, "PREPARED")?;
    let result = (|| -> Result<()> {
        hook(h, Step::Prepared, path)?;
        // Compare-and-promote: a concurrent writer since our read wins.
        if sha(&fs::read(path)?) != original_sha {
            remove_path(&staged)?;
            set_phase(path, &mut journal, "RECOVERED")?;
            return Err(Abort("resource changed concurrently; migration abandoned").into());
        }
        fs::rename(&staged, path)?;
        fs::File::open(path.parent().ok_or("no parent")?)?.sync_all()?;
        set_phase(path, &mut journal, "PROMOTED")?;
        hook(h, Step::Promoted, path)?;
        readback(path, pair, &staged_sha)?;
        hook(h, Step::ReadBack, path)?;
        set_phase(path, &mut journal, "COMMITTED")
    })();
    match result {
        Ok(()) => Ok(Outcome::Migrated { backup }),
        Err(e) if aborted(e.as_ref()) => Err(e),
        Err(e) => {
            undo(path, &mut journal)?;
            Err(e)
        }
    }
}

fn readback(path: &Path, pair: &Pair, staged_sha: &str) -> Result<()> {
    let bytes = fs::read(path)?;
    if sha(&bytes) != staged_sha {
        return fail("readback differs from staged document");
    }
    if identify(pair.format, &bytes) != Ok(pair.to) {
        return fail("readback schema mismatch");
    }
    (pair.validate)(&serde_json::from_slice(&bytes)?)
}

/// Undo from PREPARED or PROMOTED. Never overwrites a document that is
/// neither ours nor the original: that is an irreconcilable external change.
fn undo(path: &Path, journal: &mut Value) -> Result<()> {
    let orig = journal["originalSha256"]
        .as_str()
        .unwrap_or_default()
        .to_owned();
    let staged_sha = journal["stagedSha256"]
        .as_str()
        .unwrap_or_default()
        .to_owned();
    let backup = PathBuf::from(journal["backup"].as_str().ok_or("journal backup")?);
    // Never trust a path from the journal for deletion: recompute it.
    let _ = fs::remove_file(side(path, "migration-staged")?);
    let current = fs::read(path).ok().map(|b| sha(&b));
    // PREPARED promoted nothing: whatever is there now is not ours to undo.
    if current.as_deref() == Some(orig.as_str())
        || (journal["phase"] == "PREPARED" && current.as_deref() != Some(staged_sha.as_str()))
    {
        return set_phase(path, journal, "RECOVERED");
    }
    let backup_bytes = fs::read(&backup).ok();
    if current.as_deref() != Some(staged_sha.as_str())
        || backup_bytes.as_deref().map(sha).as_deref() != Some(orig.as_str())
    {
        set_phase(path, journal, "RECOVERY_REQUIRED")?;
        return fail("migration recovery required: cannot verify a safe restore");
    }
    atomic_write(path, backup_bytes.unwrap(), mode_of(path)?)?;
    if sha(&fs::read(path)?) != orig {
        set_phase(path, journal, "RECOVERY_REQUIRED")?;
        return fail("migration recovery required: restore readback failed");
    }
    set_phase(path, journal, "RECOVERED")
}

/// Reconcile an interrupted migration. PREPARED/PROMOTED finish forward only
/// when the promoted bytes pass readback; otherwise they restore the backup.
pub fn recover(path: &Path) -> Result<Option<String>> {
    let _lock = lock(&side(path, "migration.lock")?, false)?;
    let Some(mut j) = read_journal(path)? else {
        return Ok(None);
    };
    let phase = j["phase"].as_str().unwrap_or_default().to_owned();
    match phase.as_str() {
        "COMMITTED" | "RECOVERED" => Ok(Some(phase)),
        "RECOVERY_REQUIRED" => fail("migration recovery required: manual review"),
        "PREPARED" | "PROMOTED" => {
            let pair = REGISTRY
                .iter()
                .find(|p| j["format"] == p.format && j["from"] == p.from && j["to"] == p.to)
                .ok_or("journal names an unregistered migration")?;
            let staged_sha = j["stagedSha256"].as_str().unwrap_or_default().to_owned();
            if readback(path, pair, &staged_sha).is_ok() {
                let _ = fs::remove_file(side(path, "migration-staged")?);
                set_phase(path, &mut j, "COMMITTED")?;
                return Ok(Some("COMMITTED".into()));
            }
            undo(path, &mut j)?;
            Ok(Some("RECOVERED".into()))
        }
        other => fail(format!("unknown migration phase {other}")),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicUsize, Ordering};

    const OLD: &str = r#"{"schema":1,"buildId":"b1","builtAt":"t","shellGeneration":"/s","dotfilesGeneration":"/d"}"#;

    struct TempDir(PathBuf);
    impl Drop for TempDir {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }
    fn fixture(content: &str) -> (TempDir, PathBuf) {
        static N: AtomicUsize = AtomicUsize::new(0);
        let dir = std::env::temp_dir().join(format!(
            "ct-formats-{}-{}",
            std::process::id(),
            N.fetch_add(1, Ordering::SeqCst)
        ));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        let p = dir.join("SYSTEM.json");
        fs::write(&p, content).unwrap();
        (TempDir(dir), p)
    }
    fn phase(p: &Path) -> String {
        read_journal(p).unwrap().unwrap()["phase"]
            .as_str()
            .unwrap()
            .into()
    }
    fn schema(p: &Path) -> u64 {
        identify("system", &fs::read(p).unwrap()).unwrap()
    }

    #[test]
    fn old_fixture_migrates_with_verified_backup_and_provenance() {
        let (_d, p) = fixture(OLD);
        let Outcome::Migrated { backup } = migrate(&p, "system", 2, None).unwrap() else {
            panic!()
        };
        assert_eq!(fs::read_to_string(&backup).unwrap(), OLD);
        let v = json(&p).unwrap();
        assert_eq!(v["schema"], 2);
        assert_eq!(v["buildId"], "b1");
        assert_eq!(v["legacySourceSystemSha256"], sha(OLD.as_bytes()));
        assert_eq!(phase(&p), "COMMITTED");
        assert!(!side(&p, "migration-staged").unwrap().exists());
    }

    #[test]
    fn new_fixture_is_already_current_and_untouched() {
        let new = OLD.replace("\"schema\":1", "\"schema\":2");
        let (_d, p) = fixture(&new);
        assert_eq!(
            migrate(&p, "system", 2, None).unwrap(),
            Outcome::AlreadyCurrent
        );
        assert_eq!(fs::read_to_string(&p).unwrap(), new);
    }

    #[test]
    fn corrupt_ambiguous_and_future_are_preserved_with_diagnostic() {
        for content in [
            "{not json",
            r#"{"buildId":"b1"}"#,
            r#"{"schema":"1"}"#,
            r#"{"schema":1.5}"#,
            r#"{"schema":0}"#,
            r#"{"schema":9,"buildId":"b"}"#,
        ] {
            let (_d, p) = fixture(content);
            let out = migrate(&p, "system", 2, None).unwrap();
            assert!(
                matches!(out, Outcome::Preserved { .. }),
                "{content}: {out:?}"
            );
            assert_eq!(fs::read_to_string(&p).unwrap(), content);
            assert!(read_journal(&p).unwrap().is_none());
        }
    }

    #[test]
    fn semantically_invalid_source_is_refused_without_writing() {
        let (_d, p) = fixture(r#"{"schema":1,"buildId":"b"}"#);
        assert!(migrate(&p, "system", 2, None).is_err());
        assert_eq!(
            fs::read_to_string(&p).unwrap(),
            r#"{"schema":1,"buildId":"b"}"#
        );
        assert!(read_journal(&p).unwrap().is_none());
    }

    #[test]
    fn concurrent_writer_wins_and_migration_is_abandoned() {
        let (_d, p) = fixture(OLD);
        let external =
            r#"{"schema":1,"buildId":"external","shellGeneration":"/s","dotfilesGeneration":"/d"}"#;
        let h = |s: Step, path: &Path| {
            if s == Step::Prepared {
                fs::write(path, external).unwrap();
            }
            None
        };
        assert!(migrate(&p, "system", 2, Some(&h)).is_err());
        assert_eq!(fs::read_to_string(&p).unwrap(), external);
        assert_eq!(phase(&p), "RECOVERED");
        assert!(!side(&p, "migration-staged").unwrap().exists());
    }

    #[test]
    fn ordinary_failure_at_each_step_restores_original_bytes() {
        for step in [
            Step::BackupVerified,
            Step::Staged,
            Step::Prepared,
            Step::Promoted,
            Step::ReadBack,
        ] {
            let (_d, p) = fixture(OLD);
            let h = move |s: Step, _: &Path| (s == step).then_some(Fault::Fail);
            assert!(migrate(&p, "system", 2, Some(&h)).is_err(), "{step:?}");
            assert_eq!(fs::read_to_string(&p).unwrap(), OLD, "{step:?}");
            // Steps before the journal leave no journal and no backup copy;
            // later ones are RECOVERED and keep the verified backup.
            let backups = p.with_file_name(".migrations");
            if matches!(step, Step::BackupVerified | Step::Staged) {
                assert!(read_journal(&p).unwrap().is_none(), "{step:?}");
                assert!(
                    fs::read_dir(&backups).map_or(true, |mut d| d.next().is_none()),
                    "{step:?}"
                );
            }
            if let Some(j) = read_journal(&p).unwrap() {
                assert_eq!(j["phase"], "RECOVERED", "{step:?}");
            }
            // A retry succeeds after any ordinary failure.
            assert!(matches!(
                migrate(&p, "system", 2, None).unwrap(),
                Outcome::Migrated { .. }
            ));
        }
    }

    #[test]
    fn crash_at_each_transition_is_reconciled_by_recover() {
        for (step, expected, schema_after) in [
            (Step::Prepared, "RECOVERED", 1),
            (Step::Promoted, "COMMITTED", 2),
            (Step::ReadBack, "COMMITTED", 2),
        ] {
            let (_d, p) = fixture(OLD);
            let h = move |s: Step, _: &Path| (s == step).then_some(Fault::Crash);
            assert!(migrate(&p, "system", 2, Some(&h)).is_err());
            // Pending journal blocks a new migration until recovered.
            assert!(migrate(&p, "system", 2, None).is_err(), "{step:?}");
            assert_eq!(recover(&p).unwrap().as_deref(), Some(expected), "{step:?}");
            assert_eq!(schema(&p), schema_after, "{step:?}");
            assert_eq!(recover(&p).unwrap().as_deref(), Some(expected));
        }
        // Crashes before PREPARED leave no journal and the original bytes.
        for step in [Step::BackupVerified, Step::Staged] {
            let (_d, p) = fixture(OLD);
            let h = move |s: Step, _: &Path| (s == step).then_some(Fault::Crash);
            assert!(migrate(&p, "system", 2, Some(&h)).is_err());
            assert_eq!(recover(&p).unwrap(), None);
            assert_eq!(fs::read_to_string(&p).unwrap(), OLD);
        }
    }

    #[test]
    fn promoted_then_externally_changed_requires_recovery_and_is_not_overwritten() {
        let (_d, p) = fixture(OLD);
        let h = |s: Step, path: &Path| {
            if s == Step::Promoted {
                fs::write(path, "{corrupt").unwrap();
                return Some(Fault::Crash);
            }
            None
        };
        assert!(migrate(&p, "system", 2, Some(&h)).is_err());
        // Neither original nor ours: an irreconcilable external change.
        assert!(recover(&p).is_err());
        assert_eq!(phase(&p), "RECOVERY_REQUIRED");
        assert!(migrate(&p, "system", 2, None).is_err());
        assert_eq!(fs::read_to_string(&p).unwrap(), "{corrupt");
    }

    #[test]
    fn crash_in_prepared_then_external_write_recovers_without_touching_it() {
        let (_d, p) = fixture(OLD);
        let external =
            r#"{"schema":1,"buildId":"ext","shellGeneration":"/s","dotfilesGeneration":"/d"}"#;
        let h = |s: Step, _: &Path| (s == Step::Prepared).then_some(Fault::Crash);
        assert!(migrate(&p, "system", 2, Some(&h)).is_err());
        fs::write(&p, external).unwrap();
        assert_eq!(recover(&p).unwrap().as_deref(), Some("RECOVERED"));
        assert_eq!(fs::read_to_string(&p).unwrap(), external);
        assert!(!side(&p, "migration-staged").unwrap().exists());
    }

    #[test]
    fn tampered_backup_blocks_restore() {
        let (_d, p) = fixture(OLD);
        let h = |s: Step, path: &Path| {
            if s == Step::Promoted {
                let j = read_journal(path).unwrap().unwrap();
                fs::write(j["backup"].as_str().unwrap(), "tampered").unwrap();
                return Some(Fault::Fail);
            }
            None
        };
        assert!(migrate(&p, "system", 2, Some(&h)).is_err());
        assert_eq!(phase(&p), "RECOVERY_REQUIRED");
        assert_eq!(schema(&p), 2, "promoted bytes are kept, not overwritten");
    }

    #[test]
    fn concurrent_migrations_serialize_under_the_resource_lock() {
        let (_d, p) = fixture(OLD);
        let outcomes: Vec<_> = (0..4)
            .map(|_| {
                let p = p.clone();
                std::thread::spawn(move || migrate(&p, "system", 2, None).unwrap())
            })
            .collect::<Vec<_>>()
            .into_iter()
            .map(|t| t.join().unwrap())
            .collect();
        let migrated = outcomes
            .iter()
            .filter(|o| matches!(o, Outcome::Migrated { .. }))
            .count();
        assert_eq!(migrated, 1, "{outcomes:?}");
        assert_eq!(schema(&p), 2);
        assert_eq!(phase(&p), "COMMITTED");
    }

    #[test]
    fn symlinked_resource_is_refused() {
        let (d, p) = fixture(OLD);
        let link = d.0.join("link.json");
        std::os::unix::fs::symlink(&p, &link).unwrap();
        assert!(migrate(&link, "system", 2, None).is_err());
        assert_eq!(fs::read_to_string(&p).unwrap(), OLD);
    }
}
