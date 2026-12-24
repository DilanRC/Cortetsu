//! The repository work done through libalpm itself (the library pacman is
//! built on), configured from pacman.conf by pacman-conf: the same
//! repositories, mirrors, signature levels, IgnorePkg, hooks and download
//! sandbox pacman would use. Questions get pacman's --noconfirm answers.

use crate::progress::{Signal, Tracker};
use alpm::{
    Alpm, AnyDownloadEvent, AnyEvent, AnyQuestion, DownloadEvent, DownloadResult, Event, HookWhen,
    LogLevel, PrepareData, Progress, Question, TransFlag, Usage,
};
use alpm_utils::configure_alpm;
use pacmanconf::Config;
use serde_json::{Value, json};
use std::{
    collections::{BTreeMap, BTreeSet},
    fs,
    os::unix::fs::symlink,
    path::{Path, PathBuf},
    sync::{Arc, Mutex},
};

/// Written by the callbacks, read by the thread that publishes the state.
pub type Shared = Arc<Mutex<Tracker>>;

/// The guarded value, even after a thread panicked while holding it: a
/// poisoned lock must not keep the run from publishing that it failed.
pub fn lock<T>(m: &Mutex<T>) -> std::sync::MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

fn config() -> Result<Config, String> {
    match crate::test_dir() {
        Some(dir) => Config::options()
            .pacman_conf(dir.join("pacman.conf").to_string_lossy())
            .read(),
        None => Config::new(),
    }
    .map_err(|e| format!("pacman-conf: {e}"))
}

/// pacman's log (LogFile), where libalpm records every transaction.
pub fn log_file() -> Result<PathBuf, String> {
    Ok(PathBuf::from(config()?.log_file))
}

/// configure_alpm with what it gets wrong for an upgrade, as pacman does it
/// (pacman/src/pacman/conf.c):
/// - set_hookdirs replaces the list, dropping the system directory libalpm
///   starts with (usr/share/libalpm/hooks: mkinitcpio, depmod, dkms…);
///   pacman adds HookDir entries after it.
/// - IgnoreGroup is never passed on.
/// - XferCommand would be silently ignored: refused instead.
pub fn configure(handle: &mut Alpm, conf: &Config) -> Result<(), String> {
    if !conf.xfer_command.is_empty() {
        return Err(
            "XferCommand en pacman.conf no está soportado; actualiza con pacman en una terminal"
                .into(),
        );
    }
    let system: Vec<String> = handle.hookdirs().iter().map(str::to_owned).collect();
    configure_alpm(handle, conf).map_err(|e| e.to_string())?;
    let mut dirs = system;
    dirs.extend(
        conf.hook_dir
            .iter()
            .filter(|d| !dirs.contains(d))
            .cloned()
            .collect::<Vec<_>>(),
    );
    handle
        .set_hookdirs(dirs.iter())
        .map_err(|e| e.to_string())?;
    handle
        .set_ignoregroups(conf.ignore_group.iter())
        .map_err(|e| e.to_string())
}

/// libalpm's lock of the real databases (DBPath/db.lck).
pub fn lock_path() -> Result<PathBuf, String> {
    Ok(PathBuf::from(config()?.db_path).join("db.lck"))
}

/// When the sync databases under `db_path` were last refreshed.
pub fn synced_at(db_path: &Path) -> Option<std::time::SystemTime> {
    fs::read_dir(db_path.join("sync"))
        .ok()?
        .flatten()
        .filter_map(|e| e.metadata().ok()?.modified().ok())
        .max()
}

/// The newer of the system databases and the private ones `plan` synced.
pub fn freshest(private_dir: Option<&Path>) -> Result<Alpm, String> {
    let system_at = synced_at(Path::new(&config()?.db_path));
    match private_dir {
        Some(dir) if synced_at(dir).is_some_and(|p| system_at.is_none_or(|s| p > s)) => {
            private(dir)
        }
        _ => system(),
    }
}

/// The real handle, on the system databases (root only).
pub fn system() -> Result<Alpm, String> {
    let conf = config()?;
    let mut handle = Alpm::new(&*conf.root_dir, &*conf.db_path).map_err(|e| e.to_string())?;
    configure(&mut handle, &conf)?;
    Ok(handle)
}

/// A handle for a user: sync databases in a private directory next to the
/// real local database, like checkupdates, so nothing of the system changes
/// and no root is needed. It logs nowhere and downloads as the user.
pub fn private(dir: &Path) -> Result<Alpm, String> {
    let conf = config()?;
    fs::create_dir_all(dir).map_err(|e| format!("{}: {e}", dir.display()))?;
    let local = dir.join("local");
    if fs::symlink_metadata(&local).is_err() {
        symlink(PathBuf::from(&conf.db_path).join("local"), &local).map_err(|e| e.to_string())?;
    }
    let mut handle =
        Alpm::new(&*conf.root_dir, dir.to_string_lossy().as_ref()).map_err(|e| e.to_string())?;
    configure(&mut handle, &conf)?;
    handle.set_logfile("/dev/null").map_err(|e| e.to_string())?;
    handle
        .set_sandbox_user(None::<String>)
        .map_err(|e| e.to_string())?;
    Ok(handle)
}

/// pacman --noconfirm: replace and import keys and delete corrupted
/// downloads (default yes); never remove a conflicting or unresolvable
/// package (default no); first provider.
/// ponytail: an ignored package a dependency needs is refused, where pacman
/// --noconfirm installs it: IgnorePkg is the user's word. Revisit if that
/// blocks upgrades people expect to pass.
fn answer(question: AnyQuestion) {
    match question.question() {
        Question::Replace(q) => q.set_replace(true),
        Question::ImportKey(mut q) => q.set_import(true),
        Question::Corrupted(mut q) => q.set_remove(true),
        Question::Conflict(mut q) => q.set_remove(false),
        Question::RemovePkgs(mut q) => q.set_skip(false),
        Question::InstallIgnorepkg(mut q) => q.set_install(false),
        Question::SelectProvider(mut q) => q.set_index(0),
    }
}

fn signal(event: &AnyEvent) -> Option<Signal> {
    Some(match event.event() {
        // RetrieveStart is the databases; packages come with PkgRetrieveStart.
        Event::PkgRetrieveStart(_) => Signal::Retrieve,
        Event::KeyringStart
        | Event::IntegrityStart
        | Event::LoadStart
        | Event::FileConflictsStart
        | Event::DiskSpaceStart => Signal::Verify,
        Event::TransactionStart => Signal::Transaction,
        Event::HookStart(h) if h.when() == HookWhen::PostTransaction => Signal::Hooks,
        Event::HookRunStart(h) => Signal::Hook(
            h.desc().unwrap_or(h.name()).to_string(),
            h.position() as u32,
            h.total() as u32,
        ),
        // libalpm names the file it kept; the new one is beside it.
        Event::PacnewCreated(p) => Signal::Pacnew(format!("{}.pacnew", p.file())),
        _ => return None,
    })
}

fn operation(progress: Progress, name: &str) -> Option<String> {
    let verb = match progress {
        Progress::AddStart => "Instalando",
        Progress::UpgradeStart => "Actualizando",
        Progress::DowngradeStart => "Volviendo a la versión anterior de",
        Progress::ReinstallStart => "Reinstalando",
        Progress::RemoveStart => "Eliminando",
        _ => return None,
    };
    Some(format!("{verb} {name}"))
}

/// Feeds every callback into `tracker` and every log line into `log`.
pub fn watch(handle: &Alpm, tracker: &Shared, log: fn(&str)) {
    handle.set_question_cb((), |q, _| answer(q));
    handle.set_event_cb(Arc::clone(tracker), |e, t| {
        if let Some(s) = signal(&e) {
            lock(t).feed(s);
        }
    });
    handle.set_progress_cb(Arc::clone(tracker), |p, name, _pct, howmany, current, t| {
        if let Some(what) = operation(p, name) {
            lock(t).feed(Signal::Operation(what, current as u32, howmany as u32));
        }
    });
    handle.set_dl_cb(Arc::clone(tracker), |file, e: AnyDownloadEvent, t| {
        let bytes = match e.event() {
            DownloadEvent::Progress(p) => p.downloaded,
            DownloadEvent::Completed(c) if c.result == DownloadResult::Success => c.total,
            _ => return,
        };
        lock(t).feed(Signal::Downloaded(file.to_string(), bytes.max(0) as u64));
    });
    handle.set_log_cb((Arc::clone(tracker), log), |level, line, (t, log)| {
        // libalpm passes every level, debug included (a line per extracted
        // file); pacman keeps errors and warnings, so does this log.
        if !level.intersects(LogLevel::ERROR | LogLevel::WARNING) {
            return;
        }
        let line = line.trim();
        log(line);
        if level.contains(LogLevel::ERROR) {
            lock(t).feed(Signal::Error(line.to_string()));
        }
    });
}

pub fn sync(handle: &mut Alpm) -> Result<(), String> {
    // All at once, so they download in parallel as with pacman -Sy.
    handle
        .syncdbs_mut()
        .update(false)
        .map(|_| ())
        .map_err(|e| e.to_string())
}

/// Removes the `*.part` files in the package caches. `prepare` calls it once
/// trans_init took libalpm's lock (never for a NO_LOCK plan), so no download owns them; they
/// are left by an earlier run that failed. Resuming one is not worth it: a
/// mirror that served different bytes leaves a .part every other mirror
/// answers with 416, and libalpm then reports the package missing from the
/// cache on every retry. Before sysupgrade, since libalpm subtracts a .part
/// from the download size.
fn drop_partial_downloads(handle: &Alpm) {
    for dir in handle.cachedirs() {
        let Ok(entries) = std::fs::read_dir(dir) else {
            continue;
        };
        for path in entries.flatten().map(|e| e.path()) {
            if path.extension().is_some_and(|e| e == "part")
                && path.is_file()
                && std::fs::remove_file(&path).is_ok()
            {
                eprintln!("removed partial download {}", path.display());
            }
        }
    }
}

/// Prepares the full upgrade (sysupgrade) and lists it: name, installed
/// version, new version, download size. The transaction stays open for
/// `commit`; `release` closes it.
pub fn prepare(handle: &mut Alpm, flags: TransFlag) -> Result<Vec<Value>, String> {
    handle.trans_init(flags).map_err(|e| e.to_string())?;
    if !flags.contains(TransFlag::NO_LOCK) {
        drop_partial_downloads(handle);
    }
    let prepared = handle
        .sync_sysupgrade(false)
        .map_err(|e| e.to_string())
        .and_then(|()| handle.trans_prepare().map_err(|e| prepare_error(&e)));
    if let Err(e) = prepared {
        let _ = handle.trans_release();
        return Err(e);
    }
    let local = handle.localdb();
    Ok(handle
        .trans_add()
        .iter()
        .map(|p| {
            let from = local.pkg(p.name()).map(|l| l.version().to_string()).unwrap_or_default();
            let db = p.db().map(|db| db.name().to_owned());
            json!({"name": p.name(), "from": from, "to": p.version().to_string(), "size": p.download_size().max(0), "repo": db})
        })
        .collect())
}

fn prepare_error(e: &alpm::PrepareError) -> String {
    let detail: Vec<String> = match e.data() {
        Some(PrepareData::UnsatisfiedDeps(list)) => list
            .iter()
            .map(|m| format!("{} necesita {}", m.target(), m.depend()))
            .collect(),
        Some(PrepareData::ConflictingDeps(list)) => list
            .iter()
            .map(|c| format!("{} choca con {}", c.package1().name(), c.package2().name()))
            .collect(),
        Some(PrepareData::PkgInvalidArch(list)) => list
            .iter()
            .map(|p| format!("{}: arquitectura no válida", p.name()))
            .collect(),
        None => vec![],
    };
    if detail.is_empty() {
        e.to_string()
    } else {
        format!("{e}: {}", detail.join("; "))
    }
}

pub fn commit(handle: &mut Alpm) -> Result<(), String> {
    let result = handle.trans_commit().map_err(|e| e.to_string());
    let _ = handle.trans_release();
    result
}

pub fn release(handle: &mut Alpm) {
    let _ = handle.trans_release();
}

/// Installed packages that still have a newer version in the sync
/// databases, leaving out IgnorePkg and IgnoreGroup.
/// libalpm decides what is ignored (fnmatch patterns, groups), as in
/// sysupgrade itself.
pub fn pending(handle: &Alpm) -> Vec<String> {
    handle
        .localdb()
        .pkgs()
        .iter()
        .filter(|p| {
            // As libalpm's sysupgrade: the first repository with `Usage =
            // Upgrade` that has the package decides, newer or not.
            handle
                .syncdbs()
                .iter()
                .filter(|db| db.usage().is_ok_and(|u| u.contains(Usage::UPGRADE)))
                .find_map(|db| db.pkg(p.name()).ok())
                .is_some_and(|new| {
                    new.version() > p.version() && !new.should_ignore() && !p.should_ignore()
                })
        })
        .map(|p| p.name().to_string())
        .collect()
}

/// The names of the installed packages.
pub fn installed() -> Result<BTreeSet<String>, String> {
    let handle = system()?;
    Ok(handle
        .localdb()
        .pkgs()
        .iter()
        .map(|p| p.name().to_string())
        .collect())
}

/// Installed versions, and the version the sync databases would install.
pub fn versions(handle: &Alpm) -> (BTreeMap<String, String>, BTreeMap<String, String>) {
    let installed = handle
        .localdb()
        .pkgs()
        .iter()
        .map(|p| (p.name().to_string(), p.version().to_string()))
        .collect();
    // The first repository that has a package wins, as in libalpm.
    let mut repo: BTreeMap<String, String> = BTreeMap::new();
    for db in handle.syncdbs() {
        for p in db.pkgs() {
            repo.entry(p.name().to_string())
                .or_insert_with(|| p.version().to_string());
        }
    }
    (installed, repo)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn handle_for(extra: &str) -> Result<Alpm, String> {
        let dir = tempfile::tempdir().unwrap().keep();
        let db = dir.join("db");
        fs::create_dir_all(db.join("local")).unwrap();
        let conf = dir.join("pacman.conf");
        fs::write(
            &conf,
            format!(
                "[options]\nRootDir = {r}/\nDBPath = {r}/db/\nHookDir = {r}/myhooks/\nSigLevel = Never\n{extra}\n",
                r = dir.display()
            ),
        )
        .unwrap();
        let conf = Config::options()
            .pacman_conf(conf.to_string_lossy())
            .read()
            .unwrap();
        let mut handle = Alpm::new(&*conf.root_dir, &*conf.db_path).unwrap();
        configure(&mut handle, &conf).map(|()| handle)
    }

    #[test]
    fn keeps_the_system_hook_directory_before_the_user_ones() {
        let handle = handle_for("IgnoreGroup = gnome\nIgnorePkg = linux*").unwrap();
        let dirs: Vec<&str> = handle.hookdirs().iter().collect();
        assert_eq!(dirs.len(), 2, "{dirs:?}");
        assert!(dirs[0].ends_with("/usr/share/libalpm/hooks/"), "{dirs:?}");
        assert!(dirs[1].ends_with("/myhooks/"), "{dirs:?}");
        assert_eq!(handle.ignoregroups().iter().collect::<Vec<_>>(), ["gnome"]);
        assert_eq!(handle.ignorepkgs().iter().collect::<Vec<_>>(), ["linux*"]);
    }

    #[test]
    fn refuses_a_custom_download_command() {
        let error = handle_for("XferCommand = /usr/bin/curl -o %o %u")
            .err()
            .unwrap();
        assert!(error.contains("XferCommand"), "{error}");
    }
}
