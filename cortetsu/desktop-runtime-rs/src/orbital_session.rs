//! Orbital playback supervisor: `cortetsu-orbital session`.
//!
//! One instance per Wayland session, owned by the QML shell through a stdin/stdout
//! JSON-lines channel. It owns renderer processes, per-monitor ownership and
//! persisted preferences. Presentation is a two-phase handshake with the static
//! `cortetsu-background` surface: the cover is confirmed before a renderer starts
//! or stops, and the cover is only lifted after the renderer's own layer surface
//! is mapped on that monitor.

use crate::{
    common::{self, Result},
    orbital,
};
use nix::{
    sys::signal::{Signal, killpg},
    unistd::Pid,
};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    collections::{BTreeMap, BTreeSet},
    ffi::OsString,
    fmt,
    hash::{BuildHasher, RandomState},
    io::{self, BufRead, Read, Write},
    os::unix::process::CommandExt,
    path::{Path, PathBuf},
    process::{Child, Command, Stdio},
    sync::{
        Arc, Mutex,
        atomic::{AtomicBool, Ordering},
        mpsc,
    },
    thread,
    time::{Duration, Instant, SystemTime},
};

// Several monitors served by one renderer process (Orbital 2.2).
#[path = "orbital_group.rs"]
mod group;

const MAX_PREFERENCES_BYTES: u64 = 2 * 1024 * 1024;
const MAX_REQUEST_BYTES: usize = 65536;
const PREFERENCES_VERSION: u32 = 1;
const ALMAMU_DIR: &str = "/opt/linux-wallpaperengine";
const MESA_EGL_VENDOR: &str = "/usr/share/glvnd/egl_vendor.d/50_mesa.json";
const TRANSITION_TIMEOUT: Duration = Duration::from_secs(15);
const COVER_TIMEOUT: Duration = Duration::from_secs(3);
/// A scene maps its surface with the picture on it. A video maps it black and
/// libmpv draws 0.3-0.6 s later, without telling anybody.
// ponytail: a measured wait, test-orbital-first-frame-nested.py watches it;
// drop it if the engine ever announces its first frame.
const VIDEO_LEAD: Duration = Duration::from_millis(600);
const TICK_FAILURE_LIMIT: u32 = 3;
const HEARTBEAT_TIMEOUT: Duration = Duration::from_secs(30);
const RESTART_WINDOW: Duration = Duration::from_secs(120);
const RESTART_LIMIT: usize = 2;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(default, rename_all = "camelCase", deny_unknown_fields)]
struct Selection {
    location: String,
    backend: String,
    assets: String,
    fps: u16,
    volume: u8,
    muted: bool,
    scaling: String,
    /// "integrated" pins EGL to Mesa and requests software video decoding.
    /// libmpv can still open NVIDIA during its interop probe.
    gpu: String,
    properties: BTreeMap<String, Value>,
    pause_on_battery: bool,
    pause_fullscreen: bool,
    restore_on_start: bool,
    /// Global quality (Calidad): `--disable-particles` / `--disable-parallax`
    /// when false. Written only when off, so orbital.json keeps the shape older
    /// generations read with `deny_unknown_fields`.
    // ponytail: a rollback past this change refuses orbital.json only if one
    // of these is off; turning both back on before rolling back avoids it.
    #[serde(skip_serializing_if = "is_true")]
    particles: bool,
    #[serde(skip_serializing_if = "is_true")]
    parallax: bool,
}
fn is_true(value: &bool) -> bool {
    *value
}
impl Selection {
    fn same_renderer(&self, other: &Self) -> bool {
        self.location == other.location
            && self.backend == other.backend
            && self.assets == other.assets
            && self.fps == other.fps
            && self.volume == other.volume
            && self.muted == other.muted
            && self.scaling == other.scaling
            && self.gpu == other.gpu
            && self.properties == other.properties
            && self.pause_fullscreen == other.pause_fullscreen
            && self.particles == other.particles
            && self.parallax == other.parallax
    }
}

impl Default for Selection {
    fn default() -> Self {
        Self {
            location: String::new(),
            backend: "almamu-wayland".into(),
            assets: String::new(),
            fps: 30,
            volume: 15,
            muted: false,
            scaling: "fill".into(),
            gpu: "integrated".into(),
            properties: BTreeMap::new(),
            pause_on_battery: true,
            pause_fullscreen: true,
            restore_on_start: true,
            particles: true,
            parallax: true,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(default, rename_all = "camelCase", deny_unknown_fields)]
struct Playlist {
    entries: Vec<Selection>,
    interval: u64,
    shuffle: bool,
    enabled: bool,
}
impl Default for Playlist {
    fn default() -> Self {
        Self {
            entries: Vec::new(),
            interval: 300,
            shuffle: false,
            enabled: false,
        }
    }
}

#[derive(Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct ProfileTransfer {
    version: u32,
    name: String,
    selection: Selection,
}

impl ProfileTransfer {
    fn load(path: &Path) -> Result<Self> {
        let profile: Self = serde_json::from_str(&orbital::read_small(path)?)?;
        if profile.version != 1 || profile.name.trim().is_empty() || profile.name.len() > 80 {
            return Err(refuse(
                "invalid",
                "unsupported profile version or invalid profile name",
            ));
        }
        Ok(profile)
    }

    fn export(&self, path: &Path) -> Result<()> {
        let parent = path.parent().ok_or("profile path has no parent")?;
        let mut file = tempfile::NamedTempFile::new_in(parent)?;
        serde_json::to_writer_pretty(file.as_file_mut(), self)?;
        file.write_all(b"\n")?;
        file.as_file().sync_all()?;
        file.persist_noclobber(path)?;
        Ok(())
    }
}

/// Versioned file at `$XDG_STATE_HOME/cortetsu/orbital.json`. Static wallpaper
/// state stays in its own files; this one only records animated choices.
#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(default, rename_all = "camelCase", deny_unknown_fields)]
struct Preferences {
    version: u32,
    /// Last confirmed selection per connector.
    monitors: BTreeMap<String, Selection>,
    /// Selection replaced by the last confirmed change, for Restore.
    previous: BTreeMap<String, Selection>,
    library_roots: Vec<String>,
    favorites: Vec<String>,
    collections: BTreeMap<String, Vec<String>>,
    playlists: BTreeMap<String, Playlist>,
    profiles: BTreeMap<String, BTreeMap<String, Selection>>,
    /// Recently confirmed animated wallpapers, newest first, across monitors.
    /// Kept in `orbital-history.json`, not here: older generations read
    /// orbital.json with `deny_unknown_fields`, so a new key would break
    /// Orbital after `cortetsu rollback`.
    #[serde(skip)]
    history: Vec<String>,
}
impl Default for Preferences {
    fn default() -> Self {
        Self {
            version: PREFERENCES_VERSION,
            monitors: BTreeMap::new(),
            previous: BTreeMap::new(),
            library_roots: Vec::new(),
            favorites: Vec::new(),
            collections: BTreeMap::new(),
            playlists: BTreeMap::new(),
            profiles: BTreeMap::new(),
            history: Vec::new(),
        }
    }
}

const HISTORY_LIMIT: usize = 50;

/// Moves `location` to the front of `history`, bounded to `HISTORY_LIMIT`.
fn push_history(history: &mut Vec<String>, location: &str) {
    history.retain(|x| x != location);
    history.insert(0, location.to_string());
    history.truncate(HISTORY_LIMIT);
}

/// Structured refusal surfaced to QML as `{event:"error", code, message}`.
#[derive(Debug)]
pub(super) struct Refusal {
    code: &'static str,
    message: String,
}
impl fmt::Display for Refusal {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.message)
    }
}
impl std::error::Error for Refusal {}
fn refuse(code: &'static str, message: impl Into<String>) -> Box<dyn std::error::Error> {
    Box::new(Refusal {
        code,
        message: message.into(),
    })
}

/// A renderer that can present a Wallpaper Engine project on one monitor.
/// Adding a backend means implementing this trait and listing it in `backend`.
trait Backend: Sync {
    fn id(&self) -> &'static str;
    /// Layer-shell namespace the renderer maps; used to confirm presentation.
    fn namespace(&self) -> &'static str;
    fn available(&self) -> bool;
    /// What this backend can do for a catalog entry, without starting anything.
    fn inspect(&self, entry: &Value) -> std::result::Result<Value, Refusal>;
    /// The command, and how long after mapping its surface has a picture.
    fn prepare(&self, monitor: &str, selection: &Selection) -> Result<(Command, Duration)>;
}
fn backend(id: &str) -> Option<&'static dyn Backend> {
    static ALMAMU: Almamu = Almamu;
    match id {
        "almamu-wayland" => Some(&ALMAMU),
        _ => None,
    }
}

struct Almamu;
impl Almamu {
    fn executable() -> PathBuf {
        Path::new(ALMAMU_DIR).join("linux-wallpaperengine")
    }
}
pub(super) fn almamu_project_kind(entry: &Value) -> std::result::Result<&str, Refusal> {
    let no = |code, message: &str| {
        Err(Refusal {
            code,
            message: message.into(),
        })
    };
    if entry["compatibility"] == "read-error" {
        return no("invalid", "project.json could not be read");
    }
    let kind = entry["type"].as_str().unwrap_or("unknown");
    match kind {
        "scene" => {
            let packed = !entry["packedScene"].is_null() && !entry["entryFile"].is_null();
            if entry["entrypoint"].is_null() && !packed {
                return no(
                    "invalid",
                    "scene has neither its declared file nor scene.pkg",
                );
            }
        }
        "video" => {
            if entry["entrypoint"].is_null() {
                return no("invalid", "video file declared by the project is missing");
            }
        }
        // WebBrowserContext.cpp sets CefSettings.no_sandbox = true in the installed engine.
        "web" => {
            return no(
                "incompatible",
                "Web is disabled: the installed CEF runs without its sandbox and Orbital has no audited isolation for untrusted pages",
            );
        }
        "image" => {
            return no(
                "incompatible",
                "Image projects belong to the static library, which keeps the colour pipeline",
            );
        }
        _ => return no("incompatible", "Unknown project type; no backend claims it"),
    }
    Ok(kind)
}

impl Backend for Almamu {
    fn id(&self) -> &'static str {
        "almamu-wayland"
    }
    fn namespace(&self) -> &'static str {
        "linux-wallpaperengine"
    }
    fn available(&self) -> bool {
        common::executable(&Self::executable())
    }
    fn inspect(&self, entry: &Value) -> std::result::Result<Value, Refusal> {
        let kind = almamu_project_kind(entry)?;
        let properties: Vec<&String> = entry["properties"]
            .as_object()
            .map(|p| {
                p.iter()
                    .filter(|(_, d)| {
                        matches!(d["type"].as_str(), Some("bool" | "slider" | "combo"))
                    })
                    .map(|(k, _)| k)
                    .collect()
            })
            .unwrap_or_default();
        Ok(json!({
            "backend": self.id(), "type": kind, "audio": true, "fps": true, "scaling": true,
            "liveChanges": false, "properties": properties,
            "limits": if kind == "scene" {
                "Scenes are rendered by Almamu's OpenGL reimplementation: some shaders, effects, SceneScript and audio-reactive behaviour can differ from Windows."
            } else {
                "Video is decoded by libmpv; with the integrated GPU policy decoding stays in software."
            },
        }))
    }
    fn prepare(&self, monitor: &str, s: &Selection) -> Result<(Command, Duration)> {
        if s.backend != self.id() {
            return Err(refuse("incompatible", "unsupported backend"));
        }
        if !self.available() {
            return Err(refuse(
                "unavailable",
                format!(
                    "Almamu renderer not installed at {}",
                    Self::executable().display()
                ),
            ));
        }
        let root = canonical_dir(&s.location, "wallpaper directory unavailable")?;
        if s.assets.is_empty() {
            return Err(refuse(
                "unavailable",
                "Wallpaper Engine assets not found; install Wallpaper Engine in Steam",
            ));
        }
        let assets = canonical_dir(&s.assets, "Wallpaper Engine assets unavailable")?;
        let entry = orbital::item(&root, "custom");
        self.inspect(&entry)
            .map_err(|r| Box::new(r) as Box<dyn std::error::Error>)?;
        let video = entry["type"] == "video";
        if video
            && entry["entrypoint"]
                .as_str()
                .is_some_and(|p| !has_video(Path::new(p)))
        {
            return Err(refuse(
                "unreadable",
                "the file has no video that can be read; the engine would show a black screen",
            ));
        }
        let mut c = Command::new(Self::executable());
        // Same library path as the package's /usr/bin wrapper; no shell between us and the renderer.
        c.current_dir(ALMAMU_DIR)
            .env("LD_LIBRARY_PATH", Path::new(ALMAMU_DIR).join("lib"))
            .env("XDG_SESSION_TYPE", "wayland")
            .env_remove("DISPLAY")
            .env_remove("DRI_PRIME")
            .env_remove("__NV_PRIME_RENDER_OFFLOAD")
            .env_remove("__GLX_VENDOR_LIBRARY_NAME")
            .args(renderer_args(monitor, &root, &assets, s, &entry)?);
        if s.gpu == "integrated" && Path::new(MESA_EGL_VENDOR).is_file() {
            c.env("__EGL_VENDOR_LIBRARY_FILENAMES", MESA_EGL_VENDOR);
        }
        Ok((c, if video { VIDEO_LEAD } else { Duration::ZERO }))
    }
}

/// Whether a file holds a video stream. Without ffprobe, or if it takes too
/// long, nothing is known and the file is given to the engine as before.
fn has_video(path: &Path) -> bool {
    /// The files that were fine, as they were then: a login or a resume does
    /// not ask again for each monitor.
    static FINE: Mutex<BTreeSet<(PathBuf, u64, Option<SystemTime>)>> = Mutex::new(BTreeSet::new());
    let Ok(meta) = path.metadata() else {
        return false;
    };
    let key = (path.to_path_buf(), meta.len(), meta.modified().ok());
    if FINE.lock().is_ok_and(|fine| fine.contains(&key)) {
        return true;
    }
    let mut probe = Command::new("ffprobe");
    probe
        .args([
            "-v",
            "error",
            "-protocol_whitelist",
            "file",
            "-select_streams",
            "v:0",
        ])
        .args(["-show_entries", "stream=codec_name", "-of", "csv=p=0", "-i"])
        .arg(path);
    match common::run(&mut probe, None, Duration::from_secs(3)) {
        Ok(out) if !out.status.success() || out.stdout.trim_ascii().is_empty() => false,
        Ok(_) => {
            if let Ok(mut fine) = FINE.lock() {
                fine.insert(key);
            }
            true
        }
        Err(_) => true,
    }
}

fn canonical_dir(path: &str, message: &str) -> Result<PathBuf> {
    let p = Path::new(path);
    if !p.is_absolute() {
        return Err(refuse(
            "invalid",
            format!("{message}: path must be absolute"),
        ));
    }
    p.canonicalize()
        .ok()
        .filter(|p| p.is_dir())
        .ok_or_else(|| refuse("unavailable", message))
}

/// Pure argument builder. Every value is validated here and passed as its own
/// argv element; nothing from project.json reaches a shell.
fn renderer_args(
    monitor: &str,
    root: &Path,
    assets: &Path,
    s: &Selection,
    entry: &Value,
) -> Result<Vec<OsString>> {
    let invalid = |m: &str| refuse("invalid", m);
    if monitor.is_empty()
        || monitor.len() > 64
        || !monitor
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || "-_.".contains(c))
    {
        return Err(invalid("invalid monitor name"));
    }
    if !(1..=144).contains(&s.fps) {
        return Err(invalid("FPS must be between 1 and 144"));
    }
    if s.volume > 100 {
        return Err(invalid("volume must be between 0 and 100"));
    }
    if !["fill", "fit", "stretch", "default"].contains(&s.scaling.as_str()) {
        return Err(invalid("invalid scaling mode"));
    }
    if !["integrated", "system"].contains(&s.gpu.as_str()) {
        return Err(invalid("invalid GPU policy"));
    }
    if s.properties.len() > 64 {
        return Err(invalid("too many properties"));
    }
    let fps = s.fps.to_string();
    let volume = s.volume.to_string();
    // --screen-root must precede --bg and --scaling: Almamu applies them to the last screen.
    let mut a: Vec<OsString> = vec![
        "--screen-root".into(),
        monitor.into(),
        "--bg".into(),
        root.into(),
    ];
    // ponytail: the engine only accepts --hwdec auto|nvdec-copy|no. `auto`
    // wakes NVDEC on the discrete GPU, so the integrated policy pins `no`
    // (software decoding). Revisit if the engine offers VA-API on the iGPU.
    a.extend(
        [
            "--scaling",
            s.scaling.as_str(),
            "--layer",
            "background",
            "--fps",
            fps.as_str(),
            "--hwdec",
            if s.gpu == "integrated" { "no" } else { "auto" },
        ]
        .map(OsString::from),
    );
    // --volume and --silent are a mutually exclusive argparse group in Almamu.
    if s.muted {
        a.push("--silent".into());
    } else {
        a.extend(["--volume", volume.as_str()].map(OsString::from));
    }
    if !s.pause_fullscreen {
        a.push("--no-fullscreen-pause".into());
    }
    if !s.particles {
        a.push("--disable-particles".into());
    }
    if !s.parallax {
        a.push("--disable-parallax".into());
    }
    a.extend(["--disable-mouse", "--assets-dir"].map(OsString::from));
    a.push(assets.into());
    for (name, value) in &s.properties {
        if name.is_empty()
            || name.len() > 128
            || !name.chars().all(|c| c.is_ascii_alphanumeric() || c == '_')
        {
            return Err(invalid("invalid property name"));
        }
        let definition = &entry["properties"][name];
        let encoded = match definition["type"].as_str() {
            Some("bool") => match value.as_bool() {
                Some(true) => "true".to_string(),
                Some(false) => "false".to_string(),
                None => return Err(invalid("boolean property needs true or false")),
            },
            Some("slider") => {
                let n = value
                    .as_f64()
                    .filter(|n| n.is_finite())
                    .ok_or_else(|| invalid("invalid slider value"))?;
                let (min, max) = (definition["min"].as_f64(), definition["max"].as_f64());
                if min.is_none_or(|m| n < m) || max.is_none_or(|m| n > m) {
                    return Err(invalid("slider outside the author's limits"));
                }
                n.to_string()
            }
            Some("combo") => {
                let wanted = scalar(value).ok_or_else(|| invalid("invalid combo value"))?;
                let allowed = definition["options"].as_array().is_some_and(|o| {
                    o.iter()
                        .any(|o| scalar(&o["value"]).as_deref() == Some(wanted.as_str()))
                });
                if !allowed {
                    return Err(invalid("combo value is not one of the author's options"));
                }
                wanted
            }
            _ => {
                return Err(invalid(
                    "only the author's bool, slider and combo properties can be changed",
                ));
            }
        };
        if encoded.len() > 256 || encoded.contains('\0') {
            return Err(invalid("property value too long"));
        }
        a.push("--set-property".into());
        a.push(format!("{name}={encoded}").into());
    }
    Ok(a)
}
fn scalar(v: &Value) -> Option<String> {
    match v {
        Value::String(s) => Some(s.clone()),
        Value::Number(n) => Some(n.to_string()),
        _ => None,
    }
}

/// A renderer this session started. Dropping it kills its whole process group.
struct Owned {
    child: Child,
    stderr: Arc<Mutex<Vec<u8>>>,
    /// Monitors this process was started for. Outputs share it through an
    /// `Arc`, so the process goes when the last of them lets go.
    screens: BTreeSet<String>,
}
impl Owned {
    fn spawn(command: Command, screens: BTreeSet<String>) -> Result<Self> {
        // The shim is this binary: it sets PR_SET_PDEATHSIG and execs the renderer,
        // so the renderer dies with the supervisor without unsafe pre_exec code.
        let mut shim = Command::new(std::env::current_exe()?);
        shim.args([
            "cortetsu-orbital",
            "renderer-child",
            &std::process::id().to_string(),
        ])
        .arg(command.get_program())
        .args(command.get_args())
        .current_dir(ALMAMU_DIR)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::piped())
        .process_group(0);
        for (key, value) in command.get_envs() {
            match value {
                Some(v) => {
                    shim.env(key, v);
                }
                None => {
                    shim.env_remove(key);
                }
            }
        }
        let mut child = shim.spawn()?;
        let mut pipe = child.stderr.take().ok_or("renderer stderr unavailable")?;
        let stderr = Arc::new(Mutex::new(Vec::new()));
        let tail = stderr.clone();
        thread::spawn(move || {
            let mut buffer = [0u8; 1024];
            while let Ok(n) = pipe.read(&mut buffer) {
                if n == 0 {
                    break;
                }
                if let Ok(mut tail) = tail.lock() {
                    tail.extend_from_slice(&buffer[..n]);
                    let excess = tail.len().saturating_sub(4096);
                    tail.drain(..excess);
                }
            }
        });
        Ok(Self {
            child,
            stderr,
            screens,
        })
    }
    fn pid(&self) -> u32 {
        self.child.id()
    }
    fn diagnostic(&self) -> String {
        self.stderr
            .lock()
            .map(|s| String::from_utf8_lossy(&s).trim().to_string())
            .unwrap_or_default()
    }
}
impl Drop for Owned {
    fn drop(&mut self) {
        // The unreaped leader keeps the process-group ID reserved, so this cannot hit a reused group.
        let _ = killpg(Pid::from_raw(self.child.id() as i32), Signal::SIGKILL);
        let _ = self.child.wait();
    }
}

/// `renderer-child PARENT_PID PROGRAM ARGS...`: internal exec shim used by `Owned::spawn`.
pub fn renderer_child(args: &[String]) -> Result<i32> {
    let parent: i32 = args.first().ok_or("missing parent PID")?.parse()?;
    let program = args.get(1).ok_or("missing program")?;
    if Path::new(program) != Almamu::executable() {
        return Err("renderer-child only executes registered renderers".into());
    }
    nix::sys::prctl::set_pdeathsig(Signal::SIGKILL)?;
    if nix::unistd::getppid().as_raw() != parent {
        return Err("supervisor exited before renderer launch".into());
    }
    Err(Command::new(program).args(&args[2..]).exec().into())
}

#[derive(Clone, Copy, Debug, PartialEq, Serialize)]
#[serde(rename_all = "kebab-case")]
enum Phase {
    Stopped,
    Preparing,
    Applying,
    Active,
    Paused,
    Error,
}

struct Output {
    phase: Phase,
    /// Bumped on every transition; QML acknowledgements carry it.
    generation: u64,
    child: Option<Arc<Owned>>,
    /// Which renderer processes this output may share; None when it plays sound.
    group: Option<group::Key>,
    selection: Option<Selection>,
    command: Option<Command>,
    /// Since when the renderer's surface is mapped, and how long it then takes
    /// to have a picture.
    mapped_since: Option<Instant>,
    lead: Duration,
    manual_pending: bool,
    since: Instant,
    error: Option<Value>,
    /// Every cause at once, most important first; empty while it plays.
    pause_reasons: Vec<&'static str>,
    /// QML confirmed a frame with the static cover opaque for this generation.
    covered: bool,
    restarts: Vec<Instant>,
    /// What this monitor played before the transition in flight; a failed
    /// transition goes back to it instead of leaving the static cover.
    fallback: Option<Selection>,
}
impl Default for Output {
    fn default() -> Self {
        Self {
            phase: Phase::Stopped,
            generation: 0,
            child: None,
            group: None,
            selection: None,
            command: None,
            mapped_since: None,
            lead: Duration::ZERO,
            manual_pending: false,
            since: Instant::now(),
            error: None,
            pause_reasons: Vec::new(),
            covered: true,
            restarts: Vec::new(),
            fallback: None,
        }
    }
}
impl Output {
    fn transition(&mut self, generation: u64, phase: Phase) {
        self.generation = generation;
        self.phase = phase;
        self.covered = false;
        self.command = None;
        self.mapped_since = None;
        self.since = Instant::now();
    }
    fn fail(&mut self, generation: u64, code: &str, message: impl ToString) {
        if self.phase == Phase::Error && self.error.as_ref().is_some_and(|e| e["code"] == code) {
            return;
        }
        self.transition(generation, Phase::Error);
        self.manual_pending = false;
        self.error = Some(json!({"code": code, "message": message.to_string()}));
    }
    fn playing_selection(&self) -> Option<&Selection> {
        matches!(self.phase, Phase::Active | Phase::Paused)
            .then_some(self.selection.as_ref())
            .flatten()
    }

    fn is_playing(&self, selection: &Selection) -> bool {
        self.playing_selection() == Some(selection)
    }

    fn snapshot(&self) -> Value {
        json!({"state": self.phase, "generation": self.generation, "pid": self.child.as_ref().map(|c| c.pid()),
            "owner": if matches!(self.phase, Phase::Applying | Phase::Active) { self.selection.as_ref().map(|s| s.backend.as_str()) } else { Some("cortetsu-background") },
            "reveal": matches!(self.phase, Phase::Applying | Phase::Active), "covered": self.covered,
            "error": self.error, "pauseReason": self.pause_reasons.first(), "pauseReasons": self.pause_reasons, "selection": self.selection,
            "restarts": self.restarts.len()})
    }
}

fn renderer_devices(pid: u32) -> BTreeMap<String, bool> {
    let process = PathBuf::from(format!("/proc/{pid}"));
    let mut devices = BTreeMap::new();
    let Ok(files) = std::fs::read_dir(process.join("fd")) else {
        return devices;
    };
    for file in files.flatten().take(512) {
        let Ok(device) = file.path().read_link() else {
            continue;
        };
        if device.to_string_lossy().starts_with("/dev/nvidia") {
            devices.entry("NVIDIA".into()).or_insert(false);
        }
        if !device.starts_with("/dev/dri") {
            continue;
        }
        let Ok(info) = std::fs::read_to_string(process.join("fdinfo").join(file.file_name()))
        else {
            continue;
        };
        let Some(pci) = info
            .lines()
            .find_map(|line| line.strip_prefix("drm-pdev:").map(str::trim))
        else {
            continue;
        };
        if !pci
            .bytes()
            .all(|byte| byte.is_ascii_hexdigit() || matches!(byte, b':' | b'.'))
        {
            continue;
        }
        let vendor = std::fs::read_to_string(format!("/sys/bus/pci/devices/{pci}/vendor"))
            .unwrap_or_default();
        let name = match vendor.trim() {
            "0x1002" => "Radeon",
            "0x10de" => "NVIDIA",
            "0x8086" => "Intel",
            _ => pci,
        };
        let graphics = info.lines().any(|line| {
            line.strip_prefix("drm-engine-gfx:")
                .or_else(|| line.strip_prefix("drm-engine-render:"))
                .and_then(|value| value.split_whitespace().next())
                .and_then(|value| value.parse::<u64>().ok())
                .is_some_and(|value| value > 0)
        });
        *devices.entry(name.into()).or_insert(false) |= graphics;
    }
    devices
}

#[derive(Default, Deserialize)]
#[serde(default)]
struct ContextProfiles {
    id: String,
    revision: u32,
    profiles: BTreeMap<String, String>,
    overrides: BTreeSet<String>,
}

struct Session {
    context: ContextProfiles,
    /// Selection that was playing before the first contextual override.
    /// None means that monitor was static. Both survive a disconnect.
    context_baseline: BTreeMap<String, Option<Selection>>,
    context_attempted: BTreeMap<String, Selection>,
    runtime: PathBuf,
    preview: Option<(tempfile::NamedTempFile, Instant)>,
    outputs: BTreeMap<String, Output>,
    /// What each monitor was playing when it disconnected, to play again when
    /// it comes back in this session (whatever restoreOnStart says, which is
    /// about starting the shell).
    lost: BTreeMap<String, Selection>,
    /// Hyprland queries that failed in a row; right after a resume it can
    /// take a moment to answer, so one failure is not a broken compositor.
    tick_failures: u32,
    prefs: Preferences,
    path: PathBuf,
    battery: bool,
    /// A Cortetsu context (Gaming, Battery) asked to hold animated wallpapers.
    hold: bool,
    /// Game mode is on: the card is for the game.
    game: bool,
    /// The session is locked (WlSessionLock): nobody sees the wallpaper.
    locked: bool,
    last_heartbeat: Instant,
    generation: u64,
    last_tick: f64,
    last_snapshot: String,
}

fn hypr(query: &str) -> Result<Value> {
    let output = common::call("hyprctl", &["-j", query], 2)?;
    if !output.status.success() {
        return Err(format!("Hyprland {query} query failed").into());
    }
    Ok(serde_json::from_slice(&output.stdout)?)
}
/// Layer surfaces of `monitor`, as (level, namespace, pid, mapped).
fn surfaces(layers: &Value, monitor: &str) -> Vec<(String, String, Option<u64>, bool)> {
    let Some(levels) = layers.get(monitor).and_then(|m| m["levels"].as_object()) else {
        return Vec::new();
    };
    levels
        .iter()
        .flat_map(|(level, list)| {
            list.as_array().into_iter().flatten().map(move |l| {
                (
                    level.clone(),
                    l["namespace"].as_str().unwrap_or("").to_string(),
                    l["pid"].as_u64(),
                    l["w"].as_u64().unwrap_or(0) > 0 && l["h"].as_u64().unwrap_or(0) > 0,
                )
            })
        })
        .collect()
}

impl Session {
    fn next_generation(&mut self) -> u64 {
        self.generation += 1;
        self.generation
    }
    fn remember(&mut self, monitor: &str, selection: Selection) -> Result<()> {
        let mut next = self.prefs.clone();
        if next.monitors.get(monitor) == Some(&selection) {
            return Ok(());
        }
        push_history(&mut next.history, &selection.location);
        if let Some(old) = next.monitors.insert(monitor.into(), selection) {
            next.previous.insert(monitor.into(), old);
        }
        self.save(next)
    }

    fn context_target(&self, monitor: &str) -> Option<&Selection> {
        if self.context.id.is_empty() || self.context.overrides.contains(monitor) {
            return None;
        }
        let name = self.context.profiles.get(monitor)?;
        self.prefs.profiles.get(monitor)?.get(name)
    }

    fn manually_changed(&mut self, monitor: &str) -> Result<()> {
        self.context_baseline.remove(monitor);
        self.context_attempted.remove(monitor);
        if self.context.profiles.contains_key(monitor)
            && self.context.overrides.insert(monitor.into())
        {
            return common::emit(&json!({
                "event": "context-manual", "id": self.context.id,
                "revision": self.context.revision, "monitor": monitor
            }));
        }
        Ok(())
    }

    fn use_equivalent_selection(&mut self, monitor: &str, selection: &Selection) -> bool {
        let Some(out) = self.outputs.get_mut(monitor) else {
            return false;
        };
        if out
            .playing_selection()
            .is_some_and(|current| current.same_renderer(selection))
        {
            out.selection = Some(selection.clone());
            true
        } else {
            false
        }
    }

    fn apply_manual(&mut self, monitor: &str, selection: Selection) -> Result<()> {
        if self.use_equivalent_selection(monitor, &selection) {
            self.remember(monitor, selection)?;
            return self.manually_changed(monitor);
        }
        self.begin(monitor, selection)?;
        self.outputs
            .get_mut(monitor)
            .ok_or_else(|| refuse("disconnected", "monitor disconnected"))?
            .manual_pending = true;
        Ok(())
    }

    fn begin_context(&mut self, monitor: &str, selection: Selection) -> Result<()> {
        if self.use_equivalent_selection(monitor, &selection) {
            return Ok(());
        }
        let pause = pause_reasons(
            true,
            self.locked,
            self.battery && selection.pause_on_battery,
            self.game,
            self.hold,
            false,
        );
        self.begin(monitor, selection)?;
        if !pause.is_empty()
            && let Some(out) = self.outputs.get_mut(monitor)
        {
            out.transition(out.generation, Phase::Paused);
            out.pause_reasons = pause;
        }
        Ok(())
    }

    fn reconcile_context(&mut self) -> Result<()> {
        let names: Vec<String> = self.outputs.keys().cloned().collect();
        for name in names {
            let out = &self.outputs[&name];
            if out.manual_pending || matches!(out.phase, Phase::Preparing | Phase::Applying) {
                continue;
            }
            if let Some(target) = self.context_target(&name).cloned() {
                if out.is_playing(&target) || self.context_attempted.get(&name) == Some(&target) {
                    continue;
                }
                let baseline = out.playing_selection().cloned();
                self.context_attempted.insert(name.clone(), target.clone());
                match self.begin_context(&name, target) {
                    Ok(()) => {
                        self.context_baseline.entry(name).or_insert(baseline);
                    }
                    Err(error) => {
                        common::emit(&json!({ "event": "error", "code": "context-profile",
                            "message": error.to_string(), "monitor": name }))?;
                    }
                }
            } else if let Some(baseline) = self.context_baseline.remove(&name) {
                self.context_attempted.remove(&name);
                if let Some(selection) = baseline {
                    if !out.is_playing(&selection)
                        && let Err(error) = self.begin_context(&name, selection.clone())
                    {
                        // Keep the baseline: the next context heartbeat or
                        // monitor event retries the restore (a foreign owner
                        // may have left by then) instead of forgetting it.
                        self.context_baseline.insert(name.clone(), Some(selection));
                        common::emit(&json!({ "event": "error", "code": "context-restore",
                            "message": error.to_string(), "monitor": name }))?;
                    }
                } else {
                    let generation = self.next_generation();
                    if let Some(out) = self.outputs.get_mut(&name) {
                        out.transition(generation, Phase::Stopped);
                        out.selection = None;
                        out.pause_reasons.clear();
                        out.error = None;
                    }
                }
            } else {
                self.context_attempted.remove(&name);
            }
        }
        Ok(())
    }

    fn save(&mut self, next: Preferences) -> Result<()> {
        save_preferences(&self.path, &next)?;
        self.prefs = next;
        Ok(())
    }
    fn emit(&mut self) -> Result<()> {
        let outputs: BTreeMap<_, _> = self
            .outputs
            .iter()
            .map(|(k, v)| (k, v.snapshot()))
            .collect();
        let backends: Vec<_> = ["almamu-wayland"]
            .iter()
            .filter_map(|id| backend(id))
            .map(|b| json!({"id": b.id(), "available": b.available()}))
            .collect();
        let mut preferences = serde_json::to_value(&self.prefs)?;
        preferences["history"] = json!(self.prefs.history);
        let value = json!({"event": "snapshot", "outputs": outputs, "preferences": preferences, "backends": backends});
        let text = serde_json::to_string(&value)?;
        if text != self.last_snapshot {
            common::emit(&value)?;
            self.last_snapshot = text;
        }
        Ok(())
    }
    /// Ownership request for one monitor. Prepares and validates the renderer,
    /// rejects foreign owners, and starts the cover handshake. The current
    /// renderer keeps presenting until QML confirms the cover.
    fn begin(&mut self, monitor: &str, selection: Selection) -> Result<()> {
        let out = self
            .outputs
            .get(monitor)
            .ok_or_else(|| refuse("disconnected", "monitor disconnected"))?;
        if matches!(out.phase, Phase::Preparing | Phase::Applying) {
            return Err(refuse("busy", "this monitor is already changing wallpaper"));
        }
        let engine =
            backend(&selection.backend).ok_or_else(|| refuse("incompatible", "unknown backend"))?;
        // Only one monitor plays sound; the others start with --silent.
        let quiet;
        let effective = if owns_audio(&self.outputs, monitor, &selection) {
            &selection
        } else {
            quiet = Selection {
                muted: true,
                ..selection.clone()
            };
            &quiet
        };
        let (command, lead) = engine.prepare(monitor, effective)?;
        let group = group::key(effective);
        let own = out.child.as_ref().map(|c| c.pid() as u64);
        let ours = self.renderer_pids();
        for (level, namespace, pid, _) in surfaces(&hypr("layers")?, monitor) {
            // A process of ours still serving this monitor for a neighbour is not a foreign owner.
            if pid == own
                || pid.is_some_and(|p| ours.contains(&p))
                || namespace == "cortetsu-background"
            {
                continue;
            }
            // Level 0 is the background layer: any other client there would fight for the monitor.
            if level == "0" || namespace == engine.namespace() {
                return Err(refuse(
                    "foreign-owner",
                    format!(
                        "{namespace} (PID {}) already presents a background on {monitor}; close it first",
                        pid.map_or("?".into(), |p| p.to_string())
                    ),
                ));
            }
        }
        let generation = self.next_generation();
        let out = self
            .outputs
            .get_mut(monitor)
            .ok_or_else(|| refuse("disconnected", "monitor disconnected"))?;
        // A restore of the fallback itself has nothing playing (Error), so
        // it records none: a failing fallback cannot loop.
        let previous = out.playing_selection().cloned().filter(|p| *p != selection);
        out.fallback = previous;
        out.transition(generation, Phase::Preparing);
        out.selection = Some(selection);
        out.command = Some(command);
        out.lead = lead;
        out.group = group;
        out.error = None;
        out.pause_reasons.clear();
        Ok(())
    }
    fn stop(&mut self, monitor: &str) -> Result<()> {
        let mut next = self.prefs.clone();
        if let Some(s) = next.monitors.get_mut(monitor) {
            s.restore_on_start = false;
        }
        if let Some(p) = next.playlists.get_mut(monitor) {
            p.enabled = false;
        }
        let saved = self.save(next);
        let generation = self.next_generation();
        let out = self
            .outputs
            .get_mut(monitor)
            .ok_or_else(|| refuse("disconnected", "monitor disconnected"))?;
        out.transition(generation, Phase::Stopped);
        out.fallback = None;
        out.manual_pending = false;
        out.error = saved.err().map(|e| json!({"code": "persist", "message": format!("Stopped, but the preference could not be saved: {e}")}));
        out.pause_reasons.clear();
        Ok(())
    }
    fn request(&mut self, v: Value) -> Result<()> {
        let op = v["op"].as_str().ok_or("missing operation")?;
        let text = |key: &str, max: usize| {
            v[key]
                .as_str()
                .filter(|s| !s.is_empty() && s.len() <= max)
                .ok_or_else(|| refuse("invalid", format!("invalid {key}")))
        };
        match op {
            "heartbeat" => {
                self.last_heartbeat = Instant::now();
                self.battery = v["battery"].as_bool().unwrap_or(false);
                self.hold = v["hold"].as_bool().unwrap_or(false);
                self.game = v["game"].as_bool().unwrap_or(false);
                // Not knowing is not unlocked: what was held stays held.
                self.locked = v["locked"].as_bool().unwrap_or(self.locked);
                if let Some(context) = v.get("context") {
                    let mut next: ContextProfiles = serde_json::from_value(context.clone())?;
                    if next.id.len() > 64
                        || next.profiles.len() > 16
                        || next.overrides.len() > 16
                        || next.profiles.iter().any(|(monitor, name)| {
                            monitor.is_empty()
                                || monitor.len() > 64
                                || name.is_empty()
                                || name.len() > 320
                        })
                    {
                        return Err(refuse("invalid", "invalid context profile assignment"));
                    }
                    // A heartbeat queued before the manual acknowledgement must
                    // preserve the override until the user edits or reactivates.
                    if self.context.id == next.id && self.context.revision == next.revision {
                        next.overrides
                            .extend(self.context.overrides.iter().cloned());
                    }
                    self.context = next;
                    self.reconcile_context()?;
                }
                return Ok(());
            }
            "preview" => {
                let location = text("location", 4096)?;
                let ticket = v["ticket"].as_u64().ok_or("missing preview ticket")?;
                let root = canonical_dir(location, "wallpaper directory unavailable")?;
                let entry = orbital::item(&root, "custom");
                almamu_project_kind(&entry)?;
                let bytes = orbital::preview_gif(&root, &entry)?;
                let mut file = tempfile::Builder::new()
                    .prefix("orbital-preview-")
                    .suffix(".gif")
                    .tempfile_in(&self.runtime)?;
                file.write_all(&bytes)?;
                let path = file.path().to_path_buf();
                self.preview = Some((file, Instant::now()));
                return common::emit(
                    &json!({ "event": "preview", "ticket": ticket, "path": path }),
                );
            }
            "preview-clear" => {
                self.preview = None;
                return Ok(());
            }
            "inspect" => {
                let location = text("location", 4096)?;
                let engine = backend(v["backend"].as_str().unwrap_or("almamu-wayland"))
                    .ok_or_else(|| refuse("incompatible", "unknown backend"))?;
                let root = canonical_dir(location, "wallpaper directory unavailable")?;
                let entry = orbital::item(&root, "custom");
                let verdict = match engine.inspect(&entry) {
                    Ok(capabilities) => json!({"supported": true, "capabilities": capabilities}),
                    Err(r) => json!({"supported": false, "code": r.code, "message": r.message}),
                };
                common::emit(
                    &json!({"event": "inspection", "location": location, "backend": engine.id(), "available": engine.available(), "verdict": verdict}),
                )?;
                return Ok(());
            }
            "library" => {
                let roots: Vec<String> = serde_json::from_value(v["roots"].clone())?;
                if roots.len() > 32
                    || roots
                        .iter()
                        .any(|r| r.len() > 4096 || !Path::new(r).is_absolute())
                {
                    return Err(refuse(
                        "invalid",
                        "library folders must be absolute paths (32 at most)",
                    ));
                }
                let mut next = self.prefs.clone();
                next.library_roots = roots;
                return self.save(next);
            }
            "favorite" => {
                let id = text("location", 4096)?.to_string();
                let mut next = self.prefs.clone();
                if next.favorites.contains(&id) {
                    next.favorites.retain(|x| x != &id);
                } else if next.favorites.len() < 2000 {
                    next.favorites.push(id);
                }
                return self.save(next);
            }
            "collection" => {
                let (name, location) = (text("name", 80)?, text("location", 4096)?);
                let mut next = self.prefs.clone();
                if next.collections.len() >= 100 && !next.collections.contains_key(name) {
                    return Err(refuse("limit", "100 collections at most"));
                }
                let collection = next.collections.entry(name.into()).or_default();
                if collection.iter().any(|x| x == location) {
                    collection.retain(|x| x != location);
                } else if collection.len() < 2000 {
                    collection.push(location.into());
                }
                if collection.is_empty() {
                    next.collections.remove(name);
                }
                return self.save(next);
            }
            _ => {}
        }
        let monitor = text("monitor", 64)?.to_string();
        if !self.outputs.contains_key(&monitor) {
            return Err(refuse("disconnected", "monitor disconnected"));
        }
        match op {
            "diagnostics" => {
                let output = &self.outputs[&monitor];
                let child = output
                    .child
                    .as_ref()
                    .ok_or_else(|| refuse("inactive", "no Orbital renderer on this monitor"))?;
                let pid = child.pid();
                common::emit(
                    &json!({ "event": "diagnostics", "monitor": monitor, "pid": pid,
                    "generation": output.generation, "devices": renderer_devices(pid) }),
                )
            }
            "apply" => {
                let selection: Selection = serde_json::from_value(v["selection"].clone())
                    .map_err(|e| refuse("invalid", e.to_string()))?;
                if let Some(out) = self.outputs.get_mut(&monitor) {
                    out.restarts.clear();
                }
                self.apply_manual(&monitor, selection)
            }
            "restore" => {
                let selection = self.prefs.previous.get(&monitor).ok_or_else(|| refuse("missing", "no previous animated wallpaper on this monitor; Stop returns to the static one"))?.clone();
                self.apply_manual(&monitor, selection)
            }
            "stop" => {
                self.stop(&monitor)?;
                self.manually_changed(&monitor)
            }
            "playlist" | "playlist-collection" => {
                let playlist: Playlist = if op == "playlist-collection" {
                    let name = text("name", 80)?;
                    let assets = text("assets", 4096)?;
                    let locations = self
                        .prefs
                        .collections
                        .get(name)
                        .ok_or_else(|| refuse("missing", "collection not found"))?;
                    let current = self.outputs[&monitor]
                        .selection
                        .as_ref()
                        .filter(|_| self.outputs[&monitor].phase == Phase::Active)
                        .ok_or_else(|| {
                            refuse(
                                "inactive",
                                "collection rotation requires an active animated wallpaper",
                            )
                        })?;
                    let mut playlist = self
                        .prefs
                        .playlists
                        .get(&monitor)
                        .cloned()
                        .unwrap_or_default();
                    let previous: BTreeMap<_, _> = playlist
                        .entries
                        .iter()
                        .map(|selection| (selection.location.as_str(), selection))
                        .collect();
                    let mut entries = Vec::new();
                    for location in locations {
                        let Ok(path) = canonical_dir(location, "wallpaper directory unavailable")
                        else {
                            continue;
                        };
                        if almamu_project_kind(&orbital::item(&path, "custom")).is_err() {
                            continue;
                        }
                        let selection = if location == &current.location {
                            current.clone()
                        } else if let Some(selection) = previous.get(location.as_str()) {
                            (*selection).clone()
                        } else {
                            Selection {
                                location: location.clone(),
                                assets: assets.into(),
                                properties: BTreeMap::new(),
                                ..current.clone()
                            }
                        };
                        entries.push(selection);
                        if entries.len() > 100 {
                            break;
                        }
                    }
                    if entries.len() < 2 {
                        return Err(refuse(
                            "limit",
                            "collection rotation requires at least two compatible wallpapers",
                        ));
                    }
                    playlist.entries = entries;
                    playlist.enabled = true;
                    playlist
                } else {
                    serde_json::from_value(v["playlist"].clone())
                        .map_err(|e| refuse("invalid", e.to_string()))?
                };
                if playlist.entries.len() > 100 || !(60..=86400).contains(&playlist.interval) {
                    return Err(refuse(
                        "limit",
                        "playlists hold 100 wallpapers and rotate every 1 to 1440 minutes",
                    ));
                }
                let edit_request =
                    json!({ "op": "playlist", "monitor": monitor, "playlist": playlist });
                if serde_json::to_vec(&edit_request)?.len() >= MAX_REQUEST_BYTES {
                    return Err(refuse(
                        "limit",
                        "playlist is too large to edit; reduce its entries or settings",
                    ));
                }
                for s in &playlist.entries {
                    backend(&s.backend)
                        .ok_or_else(|| refuse("incompatible", "unknown backend"))?
                        .prepare(&monitor, s)
                        .map_err(|error| refuse("invalid", format!("{}: {error}", s.location)))?;
                }
                let mut next = self.prefs.clone();
                next.playlists.insert(monitor, playlist);
                self.save(next)
            }
            "profile-save" => {
                let name = text("name", 80)?;
                let selection = self.outputs[&monitor]
                    .playing_selection()
                    .or_else(|| self.prefs.monitors.get(&monitor))
                    .ok_or_else(|| {
                        refuse("missing", "apply a wallpaper before saving it as a profile")
                    })?
                    .clone();
                let mut next = self.prefs.clone();
                let profiles = next.profiles.entry(monitor.clone()).or_default();
                if profiles.len() >= 32 && !profiles.contains_key(name) {
                    return Err(refuse("limit", "32 profiles per monitor at most"));
                }
                profiles.insert(name.into(), selection);
                self.save(next)
            }
            "profile-export" | "profile-import" => {
                let path = Path::new(text("path", 4096)?);
                if !path.is_absolute() {
                    return Err(refuse("invalid", "profile file path must be absolute"));
                }
                let name = if op == "profile-export" {
                    let name = text("name", 80)?;
                    let selection = self
                        .prefs
                        .profiles
                        .get(&monitor)
                        .and_then(|profiles| profiles.get(name))
                        .ok_or_else(|| refuse("missing", "profile not found"))?;
                    ProfileTransfer {
                        version: 1,
                        name: name.into(),
                        selection: selection.clone(),
                    }
                    .export(path)?;
                    name.to_string()
                } else {
                    let profile = ProfileTransfer::load(path)?;
                    backend(&profile.selection.backend)
                        .ok_or_else(|| refuse("incompatible", "unknown backend"))?
                        .prepare(&monitor, &profile.selection)?;
                    let mut next = self.prefs.clone();
                    let profiles = next.profiles.entry(monitor.clone()).or_default();
                    if profiles.len() >= 32 || profiles.contains_key(&profile.name) {
                        return Err(refuse(
                            "limit",
                            "profile name already exists or monitor has 32 profiles",
                        ));
                    }
                    let name = profile.name;
                    profiles.insert(name.clone(), profile.selection);
                    self.save(next)?;
                    name
                };
                common::emit(&json!({ "event": op, "name": name }))
            }
            "profile-delete" => {
                let name = text("name", 80)?;
                let mut next = self.prefs.clone();
                if let Some(p) = next.profiles.get_mut(&monitor) {
                    p.remove(name);
                }
                self.save(next)
            }
            "profile-apply" => {
                let name = text("name", 80)?;
                let selection = self
                    .prefs
                    .profiles
                    .get(&monitor)
                    .and_then(|p| p.get(name))
                    .ok_or_else(|| refuse("missing", "profile not found"))?
                    .clone();
                self.apply_manual(&monitor, selection)
            }
            "covered" | "revealed" => self.acknowledge(&monitor, op, v["generation"].as_u64()),
            _ => Err(refuse("invalid", "unknown operation")),
        }
    }
    /// Frame acknowledgements from the static surface of `monitor`.
    fn acknowledge(&mut self, monitor: &str, op: &str, generation: Option<u64>) -> Result<()> {
        let Some(out) = self.outputs.get_mut(monitor) else {
            return Ok(());
        };
        if generation != Some(out.generation) {
            return Ok(());
        }
        if op == "covered" {
            if out.covered || matches!(out.phase, Phase::Applying | Phase::Active) {
                return Ok(());
            }
            out.covered = true;
            // The cover is on screen: this monitor lets go of the previous
            // renderer. The next one starts in `settle`, once every monitor
            // that can share it is covered too.
            out.child = None;
            return Ok(());
        }
        if out.phase != Phase::Applying {
            return Ok(());
        }
        let selection = out.selection.clone().ok_or("missing selection")?;
        let manual = std::mem::take(&mut out.manual_pending);
        let saved = if manual {
            self.remember(monitor, selection)
                .and_then(|()| self.manually_changed(monitor))
        } else if self.context_baseline.contains_key(monitor) {
            Ok(())
        } else {
            self.remember(monitor, selection)
        };
        let out = self
            .outputs
            .get_mut(monitor)
            .ok_or("monitor disconnected")?;
        out.phase = Phase::Active;
        out.since = Instant::now();
        // Confirmed: a later failure of this renderer is not a failed change.
        out.fallback = None;
        if let Err(e) = saved {
            out.error = Some(
                json!({"code": "persist", "message": format!("Playing, but the choice could not be saved: {e}")}),
            );
        }
        Ok(())
    }
    fn tick(&mut self) -> Result<()> {
        if self
            .preview
            .as_ref()
            .is_some_and(|(_, started)| started.elapsed().as_secs() >= 20)
        {
            self.preview = None;
        }
        let now = common::now();
        // CLOCK_MONOTONIC stops during suspend; wall time does not.
        let resumed = now - self.last_tick > 25.0;
        self.last_tick = now;
        let monitors = hypr("monitors")?;
        let monitors = monitors.as_array().ok_or("invalid monitor response")?;
        let names: Vec<&str> = monitors.iter().filter_map(|m| m["name"].as_str()).collect();
        // Disconnected or disabled monitors drop their renderer with their
        // Output; what one was playing waits for it in `lost`.
        let gone: Vec<String> = self
            .outputs
            .keys()
            .filter(|name| !names.contains(&name.as_str()))
            .cloned()
            .collect();
        for name in gone {
            self.context_attempted.remove(&name);
            if let Some(out) = self.outputs.remove(&name)
                && !self.context_baseline.contains_key(&name)
                && matches!(
                    out.phase,
                    Phase::Preparing | Phase::Applying | Phase::Active | Phase::Paused
                )
                && let Some(selection) = out.selection.clone()
            {
                self.lost.insert(name, selection);
            }
        }
        let mut starts: Vec<(String, Selection)> = Vec::new();
        for name in &names {
            if self.outputs.contains_key(*name) {
                continue;
            }
            self.outputs.insert((*name).into(), Output::default());
            if self.context_baseline.contains_key(*name) {
                continue;
            }
            if let Some(s) = self.lost.remove(*name) {
                starts.push(((*name).into(), s));
            } else if let Some(s) = self
                .prefs
                .monitors
                .get(*name)
                .filter(|s| s.restore_on_start)
            {
                starts.push(((*name).into(), s.clone()));
            }
        }
        let layers = hypr("layers")?;
        let contextual: BTreeSet<_> = names
            .iter()
            .filter(|name| self.context_target(name).is_some())
            .map(|name| (*name).to_owned())
            .collect();
        let mut generation = self.generation;
        for (name, out) in &mut self.outputs {
            let powered = monitors
                .iter()
                .find(|m| m["name"] == name.as_str())
                .is_some_and(|m| m["dpmsStatus"] != false);
            let reasons = pause_reasons(
                powered,
                self.locked,
                self.battery && out.selection.as_ref().is_some_and(|s| s.pause_on_battery),
                self.game,
                self.hold,
                resumed,
            );
            let running = matches!(
                out.phase,
                Phase::Preparing | Phase::Applying | Phase::Active
            );
            if !reasons.is_empty() && running {
                generation += 1;
                out.transition(generation, Phase::Paused);
                out.pause_reasons = reasons;
                continue;
            }
            // Held by something else now: say what, do not go on as before.
            let free = reasons.iter().all(|reason| *reason == "resume");
            if out.phase == Phase::Paused && !free {
                out.pause_reasons = reasons;
            }
            if out.phase == Phase::Paused
                && free
                && out.covered
                && out.child.is_none()
                && let Some(s) = &out.selection
            {
                starts.push((name.clone(), s.clone()));
            }
            if let Some(child) = &out.child {
                use nix::sys::wait::{Id, WaitPidFlag, WaitStatus, waitid};
                // WNOWAIT leaves the zombie in place so Owned::drop never signals a reused PID.
                let status = waitid(
                    Id::Pid(Pid::from_raw(child.pid() as i32)),
                    WaitPidFlag::WEXITED | WaitPidFlag::WNOHANG | WaitPidFlag::WNOWAIT,
                )?;
                if !matches!(status, WaitStatus::StillAlive) {
                    let diagnostic = child.diagnostic();
                    let was_active = out.phase == Phase::Active;
                    out.child = None;
                    out.restarts.retain(|t| t.elapsed() < RESTART_WINDOW);
                    let restart = was_active && out.restarts.len() < RESTART_LIMIT;
                    if restart && let Some(s) = out.selection.clone() {
                        out.restarts.push(Instant::now());
                        starts.push((name.clone(), s));
                    }
                    generation += 1;
                    let limit = if was_active && !restart {
                        "; restart limit reached, static wallpaper kept"
                    } else {
                        ""
                    };
                    out.fail(
                        generation,
                        "renderer-exited",
                        format!("renderer exited ({status:?}){limit}\n{diagnostic}"),
                    );
                    continue;
                }
                let mapped = surfaces(&layers, name).iter().any(|(_, ns, pid, mapped)| {
                    *mapped
                        && *pid == Some(child.pid() as u64)
                        && out
                            .selection
                            .as_ref()
                            .and_then(|s| backend(&s.backend))
                            .is_some_and(|b| b.namespace() == ns)
                });
                if matches!(out.phase, Phase::Active | Phase::Applying) && !mapped {
                    generation += 1;
                    out.fail(
                        generation,
                        "surface-lost",
                        "the renderer stopped presenting on this monitor",
                    );
                    continue;
                }
                if out.phase == Phase::Preparing
                    && out.covered
                    && mapped
                    && out.mapped_since.get_or_insert_with(Instant::now).elapsed() >= out.lead
                {
                    out.phase = Phase::Applying;
                    out.since = Instant::now();
                }
            }
            if matches!(out.phase, Phase::Preparing | Phase::Applying)
                && out.since.elapsed() > TRANSITION_TIMEOUT
            {
                let diagnostic = out
                    .child
                    .as_ref()
                    .map(|c| c.diagnostic())
                    .unwrap_or_default();
                generation += 1;
                // Applying means the surface is there and only the static
                // cover never confirmed it lifted; say which wait ran out.
                let waited = if out.phase == Phase::Applying {
                    "the renderer presents, but the static cover did not confirm it lifted within 15 seconds"
                } else {
                    "no renderer surface on this monitor after 15 seconds"
                };
                out.fail(
                    generation,
                    "transition-timeout",
                    format!("{waited}\n{diagnostic}"),
                );
                continue;
            }
            if out.phase == Phase::Active
                && !contextual.contains(name)
                && let Some(list) = self.prefs.playlists.get(name).filter(|p| {
                    p.enabled
                        && p.entries.len() > 1
                        && out.since.elapsed().as_secs() >= p.interval.max(60)
                })
            {
                let index = next_playlist_index(list, out.selection.as_ref());
                starts.push((name.clone(), list.entries[index].clone()));
            }
        }
        self.generation = generation;
        // A transition that failed goes back to what played before it, so a
        // refused manual change (or context profile) never leaves the static
        // cover in place until the context ends.
        for (name, out) in self.outputs.iter_mut() {
            if out.phase == Phase::Error
                && let Some(previous) = out.fallback.take()
                && !starts.iter().any(|(n, _)| n == name)
            {
                common::emit(
                    &json!({ "event": "error", "code": "apply-reverted", "monitor": name,
                    "message": out.error.as_ref().and_then(|e| e["message"].as_str()).unwrap_or("the new wallpaper failed") }),
                )?;
                starts.push((name.clone(), previous));
            }
        }
        for (name, selection) in starts {
            if let Err(e) = self.begin(&name, selection) {
                let g = self.next_generation();
                if let Some(out) = self.outputs.get_mut(&name) {
                    out.fail(g, "restore", e);
                }
            }
        }
        self.settle();
        self.reconcile_context()
    }
    /// A cover that QML never confirms (surface gone, shell busy) must not keep
    /// a renderer alive or block the monitor.
    fn expire_covers(&mut self) -> bool {
        let mut changed = false;
        for out in self.outputs.values_mut() {
            if !out.covered
                && matches!(out.phase, Phase::Error | Phase::Stopped | Phase::Paused)
                && out.since.elapsed() > COVER_TIMEOUT
            {
                out.child = None;
                out.covered = true;
                changed = true;
            }
        }
        changed
    }
    fn idle(&self) -> bool {
        self.preview.is_none()
            && self.lost.is_empty()
            && self.context_baseline.is_empty()
            && self.context.profiles.is_empty()
            && self.prefs.monitors.is_empty()
            && self
                .outputs
                .values()
                .all(|o| o.child.is_none() && matches!(o.phase, Phase::Stopped | Phase::Error))
    }
    fn cadence(&self) -> Duration {
        if self
            .outputs
            .values()
            .any(|o| o.phase == Phase::Preparing && o.child.is_some())
        {
            Duration::from_millis(100)
        } else if self
            .outputs
            .values()
            .any(|o| matches!(o.phase, Phase::Preparing | Phase::Applying))
        {
            Duration::from_millis(500)
        } else if self
            .outputs
            .values()
            .any(|o| o.child.is_some() || o.phase == Phase::Paused)
        {
            Duration::from_secs(3)
        } else {
            Duration::from_secs(10)
        }
    }
}

/// Whether `monitor` plays the audio of `selection`. With several audible
/// wallpapers the first monitor by name wins, so the choice is stable.
/// ponytail: decided when a renderer starts; if the owner stops later the
/// others stay silent until their next restart (the engine has no live
/// volume control). Revisit if the engine gains one.
fn owns_audio(outputs: &BTreeMap<String, Output>, monitor: &str, selection: &Selection) -> bool {
    !audible(selection)
        || !outputs.iter().any(|(name, out)| {
            name.as_str() < monitor
                && !matches!(out.phase, Phase::Stopped | Phase::Error)
                && out.selection.as_ref().is_some_and(audible)
        })
}

fn audible(s: &Selection) -> bool {
    !s.muted && s.volume > 0
}

/// Every reason why a monitor's renderer must stay stopped now, most important
/// first. Empty lets it play, once: the start leaves `Paused`. "resume" alone
/// restarts by itself on the next tick; the others hold until all are gone.
fn pause_reasons(
    powered: bool,
    locked: bool,
    battery: bool,
    game: bool,
    hold: bool,
    resumed: bool,
) -> Vec<&'static str> {
    [
        (!powered, "monitor-off"),
        (locked, "locked"),
        (battery, "battery"),
        (game, "game"),
        (hold, "context"),
        (resumed, "resume"),
    ]
    .into_iter()
    .filter_map(|(on, name)| on.then_some(name))
    .collect()
}

fn next_playlist_index(list: &Playlist, current: Option<&Selection>) -> usize {
    let current = list
        .entries
        .iter()
        .position(|selection| Some(selection) == current);
    if list.shuffle {
        let count = list.entries.len() - usize::from(current.is_some());
        let random = RandomState::new().hash_one(Instant::now()) as usize % count;
        current.map_or(random, |index| (index + 1 + random) % list.entries.len())
    } else {
        current.map_or(0, |index| (index + 1) % list.entries.len())
    }
}

fn save_preferences(path: &Path, prefs: &Preferences) -> Result<()> {
    let mut bytes = serde_json::to_vec_pretty(prefs)?;
    bytes.push(b'\n');
    if bytes.len() as u64 > MAX_PREFERENCES_BYTES {
        return Err(refuse("limit", "Orbital preferences exceed 2 MiB"));
    }
    common::atomic(path, &bytes, 0o600)?;
    let history = serde_json::to_vec(&prefs.history)?;
    common::atomic(&history_path(path), &history, 0o600)?;
    Ok(())
}

fn history_path(preferences: &Path) -> PathBuf {
    preferences.with_file_name("orbital-history.json")
}

/// History is a convenience: a missing or damaged file starts empty.
fn load_history(preferences: &Path) -> Vec<String> {
    std::fs::read(history_path(preferences))
        .ok()
        .and_then(|bytes| serde_json::from_slice::<Vec<String>>(&bytes).ok())
        .map(|mut h| {
            h.truncate(HISTORY_LIMIT);
            h
        })
        .unwrap_or_default()
}

fn read_request(
    input: &mut impl BufRead,
) -> io::Result<Option<std::result::Result<Value, String>>> {
    let mut line = Vec::new();
    let count = input
        .take((MAX_REQUEST_BYTES + 1) as u64)
        .read_until(b'\n', &mut line)?;
    if count == 0 {
        return Ok(None);
    }
    if count > MAX_REQUEST_BYTES {
        if !line.ends_with(b"\n") {
            input.skip_until(b'\n')?;
        }
        return Ok(Some(Err("Orbital request exceeds 64 KiB".into())));
    }
    Ok(Some(
        serde_json::from_slice(&line).map_err(|error| error.to_string()),
    ))
}

fn load_preferences(path: &Path) -> Result<Preferences> {
    if !path.exists() {
        return Ok(Preferences::default());
    }
    let file = std::fs::File::open(path)?;
    let mut prefs: Preferences = serde_json::from_reader(file.take(MAX_PREFERENCES_BYTES))
        .map_err(|e| {
            format!(
                "{} is not valid Orbital preferences ({e}); file preserved",
                path.display()
            )
        })?;
    if prefs.version != PREFERENCES_VERSION {
        return Err(format!(
            "unsupported Orbital preferences version {}; file preserved",
            prefs.version
        )
        .into());
    }
    prefs.history = load_history(path);
    Ok(prefs)
}

pub fn main() -> Result<i32> {
    if std::env::var("WAYLAND_DISPLAY")
        .unwrap_or_default()
        .is_empty()
    {
        return Err("Wayland session required".into());
    }
    let runtime =
        PathBuf::from(std::env::var_os("XDG_RUNTIME_DIR").ok_or("XDG_RUNTIME_DIR missing")?);
    let _session_lock = common::lock(&runtime.join("cortetsu/orbital.lock"), true)
        .map_err(|e| format!("another Orbital supervisor owns this session ({e})"))?;
    let path = common::state().join("orbital.json");
    let prefs = load_preferences(&path)?;
    let quit = Arc::new(AtomicBool::new(false));
    for signal in [
        signal_hook::consts::SIGTERM,
        signal_hook::consts::SIGINT,
        signal_hook::consts::SIGHUP,
    ] {
        signal_hook::flag::register(signal, quit.clone())?;
    }
    let (tx, rx) = mpsc::sync_channel(32);
    thread::spawn(move || {
        let mut input = io::stdin().lock();
        while let Ok(Some(request)) = read_request(&mut input) {
            if tx.send(request).is_err() {
                break;
            }
        }
    });
    let mut session = Session {
        context: ContextProfiles::default(),
        context_baseline: BTreeMap::new(),
        context_attempted: BTreeMap::new(),
        runtime: runtime.join("cortetsu"),
        preview: None,
        outputs: BTreeMap::new(),
        lost: BTreeMap::new(),
        tick_failures: 0,
        prefs,
        path,
        battery: false,
        hold: false,
        game: false,
        locked: false,
        last_heartbeat: Instant::now(),
        generation: 0,
        last_tick: common::now(),
        last_snapshot: String::new(),
    };
    session.tick()?;
    session.emit()?;
    let mut tick = Instant::now();
    // Leaving this loop drops every Output, which kills every renderer group.
    while !quit.load(Ordering::Relaxed) && session.last_heartbeat.elapsed() < HEARTBEAT_TIMEOUT {
        let mut changed = session.expire_covers();
        match rx.recv_timeout(Duration::from_millis(100)) {
            Ok(frame) => {
                if let Ok(request) = &frame
                    && request["op"] == "idle-exit"
                {
                    if session.idle() {
                        break;
                    }
                    continue;
                }
                changed = true;
                let result = frame
                    .map_err(|e| refuse("invalid", e))
                    .and_then(|v| session.request(v));
                if let Err(e) = result {
                    let code = e.downcast_ref::<Refusal>().map_or("request", |r| r.code);
                    common::emit(
                        &json!({"event": "error", "code": code, "message": e.to_string()}),
                    )?;
                }
                session.settle();
            }
            Err(mpsc::RecvTimeoutError::Disconnected) => break,
            Err(mpsc::RecvTimeoutError::Timeout) => {}
        }
        if tick.elapsed() >= session.cadence() {
            match session.tick() {
                Ok(()) => session.tick_failures = 0,
                // Three failures in a row (a few seconds) before giving up:
                // after a resume Hyprland may not answer at once.
                Err(e) => {
                    session.tick_failures += 1;
                    if session.tick_failures >= TICK_FAILURE_LIMIT {
                        let g = session.next_generation();
                        for out in session.outputs.values_mut() {
                            if matches!(
                                out.phase,
                                Phase::Preparing | Phase::Applying | Phase::Active
                            ) {
                                out.fail(g, "compositor", &e);
                            }
                        }
                    }
                }
            }
            tick = Instant::now();
            changed = true;
        }
        if changed {
            session.emit()?;
        }
    }
    Ok(0)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn entry(properties: Value) -> Value {
        json!({"type": "scene", "entrypoint": "/w/scene.json", "properties": properties})
    }
    fn args(s: &Selection, e: &Value) -> Result<Vec<String>> {
        Ok(
            renderer_args("eDP-1", Path::new("/w"), Path::new("/a"), s, e)?
                .into_iter()
                .map(|a| a.into_string().unwrap())
                .collect(),
        )
    }

    #[test]
    fn quality_switches_reach_the_engine_and_stay_out_of_saved_defaults() {
        let mut s = Selection::default();
        let a = args(&s, &entry(json!({}))).unwrap();
        assert!(
            !a.contains(&"--disable-particles".into()) && !a.contains(&"--disable-parallax".into())
        );
        // Older generations read orbital.json with deny_unknown_fields.
        let saved = serde_json::to_value(&s).unwrap();
        assert!(saved.get("particles").is_none() && saved.get("parallax").is_none());
        s.particles = false;
        s.parallax = false;
        let a = args(&s, &entry(json!({}))).unwrap();
        assert!(
            a.contains(&"--disable-particles".into()) && a.contains(&"--disable-parallax".into())
        );
        assert!(!s.same_renderer(&Selection::default()));
        let back: Selection = serde_json::from_value(serde_json::to_value(&s).unwrap()).unwrap();
        assert!(!back.particles && !back.parallax);
    }

    #[test]
    fn silent_replaces_volume() {
        let mut s = Selection::default();
        assert!(
            args(&s, &entry(json!({})))
                .unwrap()
                .windows(2)
                .any(|w| w == ["--volume", "15"])
        );
        s.muted = true;
        let a = args(&s, &entry(json!({}))).unwrap();
        assert!(a.contains(&"--silent".into()) && !a.contains(&"--volume".into()));
    }

    #[test]
    fn only_the_first_audible_monitor_keeps_the_sound() {
        let playing = |s: Selection| {
            let mut out = Output::default();
            out.transition(1, Phase::Active);
            out.selection = Some(s);
            out
        };
        let loud = Selection::default();
        let outputs = BTreeMap::from([
            ("DP-1".to_string(), playing(loud.clone())),
            ("eDP-1".to_string(), playing(loud.clone())),
        ]);
        assert!(owns_audio(&outputs, "DP-1", &loud));
        assert!(!owns_audio(&outputs, "eDP-1", &loud));
        // The loser starts with --silent, the owner keeps --volume.
        let mut quiet = loud.clone();
        quiet.muted = true;
        let a = args(&quiet, &entry(json!({}))).unwrap();
        assert!(a.contains(&"--silent".into()) && !a.contains(&"--volume".into()));
        // A muted or zero-volume neighbour does not take the sound.
        let mut mute = loud.clone();
        mute.muted = true;
        let mut zero = loud.clone();
        zero.volume = 0;
        for other in [mute, zero] {
            let outputs = BTreeMap::from([
                ("DP-1".to_string(), playing(other)),
                ("eDP-1".to_string(), Output::default()),
            ]);
            assert!(owns_audio(&outputs, "eDP-1", &loud));
        }
        // A stopped neighbour does not either.
        let mut stopped = playing(loud.clone());
        stopped.transition(2, Phase::Stopped);
        let outputs = BTreeMap::from([("DP-1".to_string(), stopped)]);
        assert!(owns_audio(&outputs, "eDP-1", &loud));
    }

    #[test]
    fn screen_root_precedes_per_screen_options() {
        let a = args(&Selection::default(), &entry(json!({}))).unwrap();
        assert_eq!(&a[..4], ["--screen-root", "eDP-1", "--bg", "/w"]);
        assert!(a.windows(2).any(|w| w == ["--layer", "background"]));
        assert!(a.windows(2).any(|w| w == ["--hwdec", "no"]));
    }

    #[test]
    fn properties_follow_author_definitions() {
        let e = entry(json!({
            "bloom": {"type": "bool", "value": true},
            "speed": {"type": "slider", "min": 0, "max": 2, "value": 1},
            "mode": {"type": "combo", "options": [{"label": "A", "value": 1}, {"label": "B", "value": "two"}]},
            "tint": {"type": "color", "value": "1 1 1"},
        }));
        let s = Selection {
            properties: BTreeMap::from([
                ("bloom".into(), json!(false)),
                ("speed".into(), json!(1.5)),
                ("mode".into(), json!("two")),
            ]),
            ..Selection::default()
        };
        let a = args(&s, &e).unwrap();
        for expected in ["bloom=false", "speed=1.5", "mode=two"] {
            assert!(a.contains(&expected.into()), "{expected}");
        }
        for (name, value) in [
            ("speed", json!(3)),
            ("mode", json!("three")),
            ("tint", json!("0 0 0")),
            ("absent", json!(true)),
            ("bad name", json!(true)),
        ] {
            let mut s = Selection::default();
            s.properties.insert(name.into(), value);
            assert!(args(&s, &e).is_err(), "{name}");
        }
    }

    #[test]
    fn rejects_out_of_range_values() {
        let changes: [fn(&mut Selection); 4] = [
            |s| s.fps = 0,
            |s| s.volume = 101,
            |s| s.scaling = "zoom".into(),
            |s| s.gpu = "nvidia".into(),
        ];
        for change in changes {
            let mut s = Selection::default();
            change(&mut s);
            assert!(args(&s, &entry(json!({}))).is_err());
        }
        assert!(
            renderer_args(
                "eDP-1;rm",
                Path::new("/w"),
                Path::new("/a"),
                &Selection::default(),
                &entry(json!({}))
            )
            .is_err()
        );
    }

    #[test]
    fn oversized_request_keeps_following_heartbeat() {
        let mut line = vec![b'x'; MAX_REQUEST_BYTES + 1];
        line.extend(b"\n{\"op\":\"heartbeat\"}\n");
        let mut input = io::Cursor::new(line);
        assert!(read_request(&mut input).unwrap().unwrap().is_err());
        assert_eq!(
            read_request(&mut input).unwrap().unwrap().unwrap()["op"],
            "heartbeat"
        );
    }

    #[test]
    fn oversized_preferences_leave_the_previous_file_readable() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("orbital.json");
        let mut prefs = Preferences::default();
        save_preferences(&path, &prefs).unwrap();
        prefs
            .favorites
            .push("x".repeat(MAX_PREFERENCES_BYTES as usize));
        assert!(save_preferences(&path, &prefs).is_err());
        assert!(load_preferences(&path).unwrap().favorites.is_empty());
    }

    #[test]
    fn ordered_rotation_starts_at_the_first_entry_from_an_unrelated_wallpaper() {
        let list = Playlist {
            entries: vec![
                Selection {
                    location: "one".into(),
                    ..Selection::default()
                },
                Selection::default(),
            ],
            ..Playlist::default()
        };
        assert_eq!(next_playlist_index(&list, None), 0);
        assert_eq!(next_playlist_index(&list, Some(&list.entries[0])), 1);
    }

    #[test]
    fn profile_transfer_preserves_existing_files_and_checks_version() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("profile.json");
        let mut profile = ProfileTransfer {
            version: 1,
            name: "Studio".into(),
            selection: Selection::default(),
        };
        profile.export(&path).unwrap();
        profile.name = "Conflict".into();
        assert!(profile.export(&path).is_err());
        assert_eq!(ProfileTransfer::load(&path).unwrap().name, "Studio");
        let future = dir.path().join("future.json");
        profile.version = 2;
        profile.export(&future).unwrap();
        assert!(ProfileTransfer::load(&future).is_err());
    }

    #[test]
    fn inspection_is_conservative() {
        let a = Almamu;
        assert!(
            a.inspect(&json!({"type": "web", "entrypoint": "/w/index.html"}))
                .is_err_and(|r| r.code == "incompatible")
        );
        assert!(
            a.inspect(&json!({"type": "image", "entrypoint": "/w/a.png"}))
                .is_err()
        );
        assert!(
            a.inspect(&json!({"type": "video", "entrypoint": null}))
                .is_err_and(|r| r.code == "invalid")
        );
        assert!(a.inspect(&json!({"type": "scene", "entrypoint": null, "packedScene": "/w/scene.pkg", "entryFile": "scene.json"})).is_ok());
        assert!(
            a.inspect(&json!({"type": "scene", "compatibility": "read-error"}))
                .is_err()
        );
    }

    #[test]
    fn preferences_are_versioned_and_strict() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("orbital.json");
        assert_eq!(
            load_preferences(&path).unwrap().version,
            PREFERENCES_VERSION
        );
        std::fs::write(&path, r#"{"version":2}"#).unwrap();
        assert!(load_preferences(&path).is_err());
        std::fs::write(&path, r#"{"version":1,"unknown":true}"#).unwrap();
        assert!(load_preferences(&path).is_err());
        std::fs::write(
            &path,
            r#"{"version":1,"monitors":{"HDMI-A-1":{"location":"/w","fps":24}}}"#,
        )
        .unwrap();
        let prefs = load_preferences(&path).unwrap();
        let s = &prefs.monitors["HDMI-A-1"];
        assert_eq!(
            (s.fps, s.restore_on_start, s.gpu.as_str()),
            (24, true, "integrated")
        );
    }

    #[test]
    fn a_refused_context_restore_keeps_its_baseline_for_a_retry() {
        let dir = std::env::temp_dir().join(format!("orbital-ctx-{}", std::process::id()));
        let previous = Selection {
            location: "/nonexistent/previous".into(),
            backend: "scene".into(),
            ..Default::default()
        };
        let context = Selection {
            location: "/nonexistent/context".into(),
            backend: "scene".into(),
            ..Default::default()
        };
        let mut out = Output::default();
        out.transition(1, Phase::Active);
        out.selection = Some(context);
        let mut session = Session {
            context: ContextProfiles::default(),
            context_baseline: BTreeMap::from([("eDP-1".to_string(), Some(previous.clone()))]),
            context_attempted: BTreeMap::new(),
            runtime: dir.clone(),
            preview: None,
            outputs: BTreeMap::from([("eDP-1".to_string(), out)]),
            lost: BTreeMap::new(),
            tick_failures: 0,
            prefs: Preferences::default(),
            path: dir.join("orbital.json"),
            battery: false,
            hold: false,
            game: false,
            locked: false,
            last_heartbeat: Instant::now(),
            generation: 1,
            last_tick: common::now(),
            last_snapshot: String::new(),
        };
        // The context ended; the previous wallpaper cannot start (its project
        // does not exist), so the baseline must survive for the next heartbeat.
        session.reconcile_context().unwrap();
        assert_eq!(session.context_baseline.get("eDP-1"), Some(&Some(previous)));
        assert!(
            !dir.join("orbital.json").exists(),
            "a refused restore wrote preferences"
        );
    }

    #[test]
    fn pause_reasons_are_a_set() {
        let none: Vec<&str> = Vec::new();
        assert_eq!(pause_reasons(true, false, false, false, false, false), none);
        assert_eq!(
            pause_reasons(false, true, true, true, true, true),
            [
                "monitor-off",
                "locked",
                "battery",
                "game",
                "context",
                "resume"
            ]
        );
        // Locked during a game, then unlocked: the game still holds it.
        assert_eq!(
            pause_reasons(true, true, false, true, false, false),
            ["locked", "game"]
        );
        assert_eq!(
            pause_reasons(true, false, false, true, false, false),
            ["game"]
        );
        assert_eq!(
            pause_reasons(true, false, false, false, false, true),
            ["resume"]
        );
    }

    #[test]
    fn history_is_most_recent_first_unique_and_bounded() {
        let mut h = Vec::new();
        for i in 0..60 {
            push_history(&mut h, &format!("/w/{i}"));
        }
        push_history(&mut h, "/w/30");
        assert_eq!(h.len(), HISTORY_LIMIT);
        assert_eq!(h[0], "/w/30");
        assert_eq!(h.iter().filter(|x| *x == "/w/30").count(), 1);
        assert_eq!(h[1], "/w/59");
    }

    #[test]
    fn history_lives_outside_orbital_json_for_rollback() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("orbital.json");
        let mut prefs = Preferences::default();
        push_history(&mut prefs.history, "/w/a");
        save_preferences(&path, &prefs).unwrap();
        let raw = std::fs::read_to_string(&path).unwrap();
        assert!(!raw.contains("history"), "{raw}");
        assert_eq!(load_preferences(&path).unwrap().history, vec!["/w/a"]);
        std::fs::write(history_path(&path), b"{broken").unwrap();
        assert!(load_preferences(&path).unwrap().history.is_empty());
    }
}
