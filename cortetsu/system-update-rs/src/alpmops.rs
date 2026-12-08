//! The repository work done through libalpm itself (the library pacman is
//! built on), configured from pacman.conf by pacman-conf: the same
//! repositories, mirrors, signature levels, IgnorePkg, hooks and download
//! sandbox pacman would use. Questions get pacman's --noconfirm answers.

use crate::progress::{Signal, Tracker};
use alpm::{
    Alpm, AnyDownloadEvent, AnyEvent, AnyQuestion, DownloadEvent, DownloadResult, Event, HookWhen,
    LogLevel, PrepareData, Progress, Question, TransFlag,
};
use alpm_utils::configure_alpm;
use pacmanconf::Config;
use serde_json::{Value, json};
use std::{
    collections::BTreeMap,
    fs,
    os::unix::fs::symlink,
    path::{Path, PathBuf},
    sync::{Arc, Mutex},
};

/// Written by the callbacks, read by the thread that publishes the state.
pub type Shared = Arc<Mutex<Tracker>>;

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

/// The real handle, on the system databases (root only).
pub fn system() -> Result<Alpm, String> {
    let conf = config()?;
    let mut handle = Alpm::new(&*conf.root_dir, &*conf.db_path).map_err(|e| e.to_string())?;
    configure_alpm(&mut handle, &conf).map_err(|e| e.to_string())?;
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
    let mut handle = Alpm::new(&*conf.root_dir, dir.to_string_lossy().as_ref()).map_err(|e| e.to_string())?;
    configure_alpm(&mut handle, &conf).map_err(|e| e.to_string())?;
    handle.set_logfile("/dev/null").map_err(|e| e.to_string())?;
    handle.set_sandbox_user(None::<String>).map_err(|e| e.to_string())?;
    Ok(handle)
}

/// pacman --noconfirm: replace and import keys and delete corrupted
/// downloads (default yes); never remove a conflicting or unresolvable
/// package nor install an ignored one (default no); first provider.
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
        Event::RetrieveStart => Signal::Retrieve,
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
            t.lock().unwrap().feed(s);
        }
    });
    handle.set_progress_cb(Arc::clone(tracker), |p, name, _pct, howmany, current, t| {
        if let Some(what) = operation(p, name) {
            t.lock().unwrap().feed(Signal::Operation(what, current as u32, howmany as u32));
        }
    });
    handle.set_dl_cb(Arc::clone(tracker), |file, e: AnyDownloadEvent, t| {
        let bytes = match e.event() {
            DownloadEvent::Progress(p) => p.downloaded,
            DownloadEvent::Completed(c) if c.result == DownloadResult::Success => c.total,
            _ => return,
        };
        t.lock().unwrap().feed(Signal::Downloaded(file.to_string(), bytes.max(0) as u64));
    });
    handle.set_log_cb((Arc::clone(tracker), log), |level, line, (t, log)| {
        let line = line.trim();
        log(line);
        if level.contains(LogLevel::ERROR) {
            t.lock().unwrap().feed(Signal::Error(line.to_string()));
        }
    });
}

pub fn sync(handle: &mut Alpm) -> Result<(), String> {
    // All at once, so they download in parallel as with pacman -Sy.
    handle.syncdbs_mut().update(false).map(|_| ()).map_err(|e| e.to_string())
}

/// Prepares the full upgrade (sysupgrade) and lists it: name, installed
/// version, new version, download size. The transaction stays open for
/// `commit`; `release` closes it.
pub fn prepare(handle: &mut Alpm, flags: TransFlag) -> Result<Vec<Value>, String> {
    handle.trans_init(flags).map_err(|e| e.to_string())?;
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
            json!({"name": p.name(), "from": from, "to": p.version().to_string(), "size": p.download_size().max(0)})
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
pub fn pending(handle: &Alpm) -> Vec<String> {
    let ignored: Vec<&str> = handle.ignorepkgs().iter().collect();
    let groups: Vec<&str> = handle.ignoregroups().iter().collect();
    handle
        .localdb()
        .pkgs()
        .iter()
        .filter(|p| p.sync_new_version(handle.syncdbs()).is_some())
        .filter(|p| !ignored.contains(&p.name()) && !p.groups().iter().any(|g| groups.contains(&g)))
        .map(|p| p.name().to_string())
        .collect()
}

/// Installed versions, and the newest version the sync databases carry.
pub fn versions(handle: &Alpm) -> (BTreeMap<String, String>, BTreeMap<String, String>) {
    let installed = handle
        .localdb()
        .pkgs()
        .iter()
        .map(|p| (p.name().to_string(), p.version().to_string()))
        .collect();
    let mut repo: BTreeMap<String, String> = BTreeMap::new();
    for db in handle.syncdbs() {
        for p in db.pkgs() {
            let newer = repo
                .get(p.name())
                .is_none_or(|v| alpm::vercmp(p.version().as_str(), v.as_str()) == std::cmp::Ordering::Greater);
            if newer {
                repo.insert(p.name().to_string(), p.version().to_string());
            }
        }
    }
    (installed, repo)
}
