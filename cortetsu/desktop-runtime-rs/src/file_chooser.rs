//! `cortetsu-file-chooser`: backend of `org.freedesktop.portal.FileChooser`
//! (`org.freedesktop.impl.portal.FileChooser`: `OpenFile`, `SaveFile`,
//! `SaveFiles`). xdg-desktop-portal 1.22 routes the portal here when the user
//! config names `cortetsu` for that interface (docs/FILE_CHOOSER.md).
//!
//! The dialog is the shell's (IPC target `filechooser`). Per request this
//! helper validates and bounds the portal options, opens a private 0600
//! socket through `shellprompt`, sends one JSON line and reads back an
//! acknowledgement and one answer line. Paths only travel over that socket;
//! logs and `qs ipc` carry none. What the shell answers is validated again
//! before it becomes `file://` URIs, so the shell can only return files that
//! exist (or, saving, a name inside an existing folder).
//!
//! One dialog at a time, FIFO, at most `MAX_QUEUE` waiting. `Request.Close`,
//! a vanished caller, a dead shell and every timeout end the call with
//! response 2; the user cancelling answers 1. The helper exits when idle.
use crate::{
    common::Result,
    shellprompt::{ShellLink, qs_ipc_to},
};
use serde_json::{Value, json};
use std::{
    collections::{HashMap, VecDeque},
    env,
    net::Shutdown,
    os::unix::net::UnixStream,
    path::{Component, Path, PathBuf},
    sync::{
        Arc, Condvar, Mutex, MutexGuard,
        atomic::{AtomicBool, AtomicU64, Ordering},
        mpsc,
    },
    thread,
    time::{Duration, Instant},
};
use zbus::{
    blocking::{connection::Builder, fdo::DBusProxy},
    fdo,
    message::Header,
    zvariant::{DeserializeDict, ObjectPath, OwnedValue, SerializeDict, Type},
};

const NAME: &str = "org.freedesktop.impl.portal.desktop.cortetsu";
const PATH: &str = "/org/freedesktop/portal/desktop";
const TARGET: &str = "filechooser";
const FALLBACK: &str = "org.freedesktop.impl.portal.desktop.gtk";
const IFACE: &str = "org.freedesktop.impl.portal.FileChooser";

const MAX_QUEUE: usize = 8;
const MAX_FILTERS: usize = 32;
const MAX_PATTERNS: usize = 128;
const MAX_PATTERN: usize = 128;
const MAX_CHOICES: usize = 16;
const MAX_OPTIONS: usize = 64;
const MAX_FILES: usize = 512;
const MAX_RESULTS: usize = 1024;
const MAX_PATH: usize = 4096;
const MAX_NAME: usize = 255;
const MAX_TEXT: usize = 256;

type Pattern = (u32, String);
type FilterTuple = (String, Vec<Pattern>);
type ChoiceTuple = (String, String, Vec<(String, String)>, String);

#[derive(Clone, Copy, PartialEq, Debug)]
enum Kind {
    Open,
    Save,
    SaveFiles,
}

/// The `a{sv}` options of all three methods; unknown keys are ignored.
#[derive(DeserializeDict, Type, Default)]
#[zvariant(signature = "a{sv}")]
struct Options {
    accept_label: Option<String>,
    modal: Option<bool>,
    multiple: Option<bool>,
    directory: Option<bool>,
    filters: Option<Vec<FilterTuple>>,
    current_filter: Option<FilterTuple>,
    choices: Option<Vec<ChoiceTuple>>,
    current_name: Option<String>,
    current_folder: Option<Vec<u8>>,
    current_file: Option<Vec<u8>>,
    files: Option<Vec<Vec<u8>>>,
}

/// The `a{sv}` results; absent keys are not sent.
#[derive(SerializeDict, Type, Default)]
#[zvariant(signature = "a{sv}")]
struct Results {
    uris: Option<Vec<String>>,
    choices: Option<Vec<(String, String)>>,
    current_filter: Option<FilterTuple>,
}

// --- validation ---------------------------------------------------------

/// Characters that break a one-line label or hide what a name says.
fn hidden(c: char) -> bool {
    c.is_control()
        || matches!(c, '\u{200b}'..='\u{200f}' | '\u{2028}'..='\u{202e}' | '\u{2066}'..='\u{2069}' | '\u{feff}')
}

fn clean(text: &str, max: usize) -> String {
    text.chars().filter(|c| !hidden(*c)).take(max).collect()
}

/// GTK mnemonics: `_X` underlines X, `__` is a literal underscore.
fn strip_mnemonic(label: &str) -> String {
    let mut out = String::new();
    let mut chars = label.chars().peekable();
    while let Some(c) = chars.next() {
        if c == '_' && chars.peek() != Some(&'_') {
            continue;
        }
        if c == '_' {
            chars.next();
        }
        out.push(c);
    }
    clean(&out, 64)
}

fn valid_app_id(id: &str) -> bool {
    !id.is_empty()
        && id.len() <= 255
        && id
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.' | b'_' | b'-'))
}

fn valid_mime(mime: &str) -> bool {
    let ok = |s: &str| {
        !s.is_empty()
            && s.bytes()
                .all(|b| b.is_ascii_alphanumeric() || b"!#$&^_.+-*".contains(&b))
    };
    mime.len() <= 127
        && mime
            .split_once('/')
            .is_some_and(|(a, b)| ok(a) && !a.contains('*') && ok(b))
}

fn valid_pattern((kind, text): &Pattern) -> bool {
    match kind {
        0 => {
            !text.is_empty()
                && text.len() <= MAX_PATTERN
                && !text.chars().any(|c| c.is_control() || c == '/')
        }
        1 => valid_mime(text),
        _ => false,
    }
}

/// A filter keeps its name as the app sent it (apps match the answer by name)
/// and only its valid patterns. None when nothing is left to match.
fn clean_filter((name, patterns): &FilterTuple) -> Option<FilterTuple> {
    let patterns: Vec<Pattern> = patterns
        .iter()
        .filter(|p| valid_pattern(p))
        .take(MAX_PATTERNS)
        .cloned()
        .collect();
    (!patterns.is_empty() && name.len() <= MAX_TEXT).then(|| (name.clone(), patterns))
}

fn filter_json((name, patterns): &FilterTuple) -> Value {
    json!({
        "name": clean(name, 128),
        "patterns": patterns.iter().map(|(kind, value)| json!({
            "kind": if *kind == 0 { "glob" } else { "mime" },
            "value": value,
        })).collect::<Vec<_>>(),
    })
}

fn clean_choice((id, label, options, initial): &ChoiceTuple) -> Option<ChoiceTuple> {
    let id_ok = |s: &str| !s.is_empty() && s.len() <= 128 && !s.chars().any(hidden);
    if !id_ok(id) || options.len() > MAX_OPTIONS || !options.iter().all(|(i, _)| id_ok(i)) {
        return None;
    }
    let initial = if options.is_empty() {
        if initial == "true" { "true" } else { "false" }.to_owned()
    } else if options.iter().any(|(i, _)| i == initial) {
        initial.clone()
    } else {
        options[0].0.clone()
    };
    Some((id.clone(), label.clone(), options.clone(), initial))
}

fn choice_json((id, label, options, initial): &ChoiceTuple) -> Value {
    json!({
        "id": id,
        "label": clean(label, 128),
        "options": options.iter().map(|(i, l)| json!({"id": i, "label": clean(l, 128)})).collect::<Vec<_>>(),
        "initial": initial,
    })
}

/// A file name the app suggests: one component, shown as it will be saved.
fn safe_name(name: &str) -> Option<String> {
    let mut out: String = name
        .chars()
        .map(|c| if hidden(c) || c == '/' { '_' } else { c })
        .collect();
    while out.len() > MAX_NAME {
        out.pop();
    }
    (!matches!(out.as_str(), "" | "." | "..")).then_some(out)
}

/// Absolute, without `.` or `..`, bounded. Symlinks are left alone.
fn normal(text: &str) -> Option<PathBuf> {
    let path = Path::new(text);
    if !path.is_absolute() || text.len() > MAX_PATH || text.contains('\0') {
        return None;
    }
    let mut out = PathBuf::from("/");
    for part in path.components() {
        match part {
            Component::RootDir => {}
            Component::Normal(name) => out.push(name),
            _ => return None,
        }
    }
    Some(out)
}

/// Portal paths are NUL-terminated byte arrays. A non-UTF-8 or relative path
/// cannot be shown by the shell and is treated as absent.
fn path_of(bytes: &[u8]) -> Option<String> {
    let bytes = bytes.strip_suffix(&[0]).unwrap_or(bytes);
    let text = std::str::from_utf8(bytes).ok()?;
    normal(text).map(|p| p.to_string_lossy().into_owned())
}

fn uri(path: &Path) -> Option<String> {
    url::Url::from_file_path(path).ok().map(String::from)
}

/// `name (1).ext` until neither the folder nor `taken` has it.
fn unique(folder: &Path, name: &str, taken: &[String]) -> Option<String> {
    let free =
        |n: &str| !taken.iter().any(|t| t == n) && folder.join(n).symlink_metadata().is_err();
    if free(name) {
        return Some(name.to_owned());
    }
    let (stem, ext) = match name.rfind('.') {
        Some(i) if i > 0 => name.split_at(i),
        _ => (name, ""),
    };
    (1..10_000)
        .map(|n| format!("{stem} ({n}){ext}"))
        .find(|n| n.len() <= MAX_NAME && free(n))
}

// --- request model ------------------------------------------------------

#[derive(Clone)]
struct Spec {
    kind: Kind,
    app_id: String,
    title: String,
    accept_label: String,
    modal: bool,
    multiple: bool,
    directory: bool,
    filters: Vec<FilterTuple>,
    current_filter: Option<usize>,
    choices: Vec<ChoiceTuple>,
    current_name: String,
    current_folder: String,
    current_file: String,
    files: Vec<String>,
}

impl Spec {
    /// None when the call cannot be shown at all (for example `SaveFiles`
    /// without a usable name). Anything else out of bounds is trimmed.
    fn new(kind: Kind, app_id: &str, title: &str, options: Options) -> Option<Self> {
        let mut filters: Vec<FilterTuple> = options
            .filters
            .iter()
            .flatten()
            .filter_map(clean_filter)
            .take(MAX_FILTERS)
            .collect();
        let current_filter = options.current_filter.as_ref().and_then(clean_filter);
        let current_filter = current_filter.map(|wanted| {
            filters
                .iter()
                .position(|f| *f == wanted)
                .unwrap_or_else(|| {
                    filters.push(wanted);
                    filters.len() - 1
                })
        });
        let mut choices: Vec<ChoiceTuple> = Vec::new();
        for choice in options.choices.iter().flatten().filter_map(clean_choice) {
            if choices.len() < MAX_CHOICES && !choices.iter().any(|c| c.0 == choice.0) {
                choices.push(choice);
            }
        }
        let files = match kind {
            Kind::SaveFiles => {
                let raw = options.files.unwrap_or_default();
                if raw.is_empty() || raw.len() > MAX_FILES {
                    return None;
                }
                let names: Option<Vec<String>> = raw
                    .iter()
                    .map(|b| {
                        let b = b.strip_suffix(&[0]).unwrap_or(b);
                        safe_name(std::str::from_utf8(b).ok()?)
                    })
                    .collect();
                names?
            }
            _ => Vec::new(),
        };
        let folder =
            |bytes: Option<Vec<u8>>| bytes.as_deref().and_then(path_of).unwrap_or_default();
        Some(Self {
            kind,
            app_id: if valid_app_id(app_id) {
                app_id.to_owned()
            } else {
                String::new()
            },
            title: clean(title, MAX_TEXT),
            accept_label: strip_mnemonic(options.accept_label.as_deref().unwrap_or("")),
            modal: options.modal.unwrap_or(true),
            multiple: kind == Kind::Open && options.multiple.unwrap_or(false),
            directory: kind == Kind::Open && options.directory.unwrap_or(false),
            filters: if kind == Kind::SaveFiles {
                Vec::new()
            } else {
                filters
            },
            current_filter: if kind == Kind::SaveFiles {
                None
            } else {
                current_filter
            },
            choices,
            current_name: options
                .current_name
                .as_deref()
                .and_then(safe_name)
                .unwrap_or_default(),
            current_folder: folder(options.current_folder),
            current_file: folder(options.current_file),
            files,
        })
    }

    /// The line the shell receives. `parent_window` is not forwarded: a
    /// Wayland handle is useless to a layer-shell dialog.
    fn to_json(&self, token: &str) -> Value {
        json!({
            "token": token,
            "method": match self.kind {
                Kind::Open => "open",
                Kind::Save => "save",
                Kind::SaveFiles => "saveFiles",
            },
            "appId": self.app_id,
            "title": self.title,
            "acceptLabel": self.accept_label,
            "modal": self.modal,
            "multiple": self.multiple,
            "directory": self.directory,
            "filters": self.filters.iter().map(filter_json).collect::<Vec<_>>(),
            "currentFilter": self.current_filter.map_or(-1, |i| i as i64),
            "choices": self.choices.iter().map(choice_json).collect::<Vec<_>>(),
            "currentName": self.current_name,
            "currentFolder": self.current_folder,
            "currentFile": self.current_file,
            "files": self.files,
        })
    }

    /// The portal answer for a shell answer: `Err(1)` the user cancelled,
    /// `Err(2)` anything the shell sent is out of bounds. Re-checks the
    /// disk, so a confused shell cannot return a file that is not there.
    fn reply(&self, answer: &Value) -> std::result::Result<Results, u32> {
        match answer["accept"].as_bool() {
            Some(true) => {}
            Some(false) => return Err(1),
            None => return Err(2),
        }
        let paths: Vec<PathBuf> = answer["paths"]
            .as_array()
            .filter(|a| (1..=MAX_RESULTS).contains(&a.len()))
            .ok_or(2u32)?
            .iter()
            .map(|p| p.as_str().and_then(normal).ok_or(2u32))
            .collect::<std::result::Result<_, _>>()?;
        let uris: Vec<String> = match self.kind {
            Kind::Open => {
                let mut seen: Vec<&PathBuf> = Vec::new();
                for path in &paths {
                    let meta = path.metadata().map_err(|_| 2u32)?;
                    if meta.is_dir() != self.directory {
                        return Err(2);
                    }
                    if !seen.contains(&path) {
                        seen.push(path);
                    }
                }
                if seen.len() > 1 && !self.multiple {
                    return Err(2);
                }
                seen.into_iter().filter_map(|p| uri(p)).collect()
            }
            Kind::Save => {
                let [path] = paths.as_slice() else {
                    return Err(2);
                };
                let name_ok = path.file_name().is_some_and(|n| n.len() <= MAX_NAME);
                let folder_ok = path.parent().is_some_and(|p| p.is_dir());
                if !name_ok || !folder_ok || path.is_dir() {
                    return Err(2);
                }
                uri(path).into_iter().collect()
            }
            Kind::SaveFiles => {
                let [folder] = paths.as_slice() else {
                    return Err(2);
                };
                if !folder.is_dir() {
                    return Err(2);
                }
                let mut names: Vec<String> = Vec::new();
                for wanted in &self.files {
                    names.push(unique(folder, wanted, &names).ok_or(2u32)?);
                }
                names.iter().filter_map(|n| uri(&folder.join(n))).collect()
            }
        };
        if uris.is_empty() {
            return Err(2);
        }
        let picked = &answer["choices"];
        let choices: Vec<(String, String)> = self
            .choices
            .iter()
            .map(|(id, _, options, initial)| {
                let chosen = picked[id.as_str()].as_str().filter(|s| {
                    if options.is_empty() {
                        matches!(*s, "true" | "false")
                    } else {
                        options.iter().any(|(i, _)| i == s)
                    }
                });
                (id.clone(), chosen.unwrap_or(initial).to_owned())
            })
            .collect();
        let filter = answer["filter"]
            .as_u64()
            .map(|i| i as usize)
            .or(self.current_filter)
            .and_then(|i| self.filters.get(i).cloned());
        Ok(Results {
            uris: Some(uris),
            choices: (!choices.is_empty()).then_some(choices),
            current_filter: filter,
        })
    }
}

// --- one dialog at a time -----------------------------------------------

/// Closing a request: from `Request.Close`, a vanished caller or a timeout.
#[derive(Default)]
struct Cancel(Mutex<State>);

type Hook = Box<dyn FnOnce() + Send>;
type State = (bool, Option<UnixStream>, Option<Hook>);

impl Cancel {
    fn state(&self) -> MutexGuard<'_, State> {
        self.0.lock().unwrap_or_else(|e| e.into_inner())
    }

    /// Closes the dialog if it is open, runs the forwarding hook and marks
    /// the request closed.
    fn close(&self) {
        let hook = {
            let mut state = self.state();
            state.0 = true;
            if let Some(stream) = state.1.take() {
                let _ = stream.shutdown(Shutdown::Both);
            }
            state.2.take()
        };
        if let Some(hook) = hook {
            hook();
        }
    }

    /// Registers what closing must also do (close the GTK request). False
    /// when the request is already closed: the hook is not kept.
    fn set_hook(&self, hook: Hook) -> bool {
        let mut state = self.state();
        if state.0 {
            return false;
        }
        state.2 = Some(hook);
        true
    }

    fn closed(&self) -> bool {
        self.state().0
    }

    /// False when the request was closed while its dialog was opening.
    fn attach(&self, stream: &UnixStream) -> bool {
        let mut state = self.state();
        if state.0 {
            return false;
        }
        state.1 = stream.try_clone().ok();
        true
    }
}

#[derive(Default)]
struct Gate {
    line: Mutex<VecDeque<u64>>,
    turn: Condvar,
}

struct Turn<'a>(&'a Gate, u64);

impl Drop for Turn<'_> {
    fn drop(&mut self) {
        let mut line = self.0.line.lock().unwrap_or_else(|e| e.into_inner());
        line.retain(|id| *id != self.1);
        self.0.turn.notify_all();
    }
}

impl Gate {
    /// Waits for this request's turn. None when too many wait or the
    /// request is closed first.
    fn enter(&self, id: u64, cancel: &Cancel) -> Option<Turn<'_>> {
        let mut line = self.line.lock().unwrap_or_else(|e| e.into_inner());
        if line.len() >= MAX_QUEUE {
            return None;
        }
        line.push_back(id);
        while line.front() != Some(&id) {
            if cancel.closed() {
                line.retain(|queued| *queued != id);
                self.turn.notify_all();
                return None;
            }
            line = self
                .turn
                .wait_timeout(line, Duration::from_millis(100))
                .unwrap_or_else(|e| e.into_inner())
                .0;
        }
        Some(Turn(self, id))
    }
}

struct Shared {
    gate: Gate,
    live: Mutex<Vec<(String, Arc<Cancel>)>>,
    last: Mutex<Instant>,
    ids: AtomicU64,
    ack: Duration,
    interaction: Duration,
}

impl Shared {
    fn live(&self) -> MutexGuard<'_, Vec<(String, Arc<Cancel>)>> {
        self.live.lock().unwrap_or_else(|e| e.into_inner())
    }

    fn idle_for(&self) -> Duration {
        if self.live().is_empty() {
            self.last
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .elapsed()
        } else {
            Duration::ZERO
        }
    }

    fn vanished(&self, owner: &str) {
        for (_, cancel) in self.live().iter().filter(|(o, _)| o == owner) {
            cancel.close();
        }
    }
}

/// A request in flight: counts against idling and can be closed by owner.
struct Live {
    shared: Arc<Shared>,
    cancel: Arc<Cancel>,
}

impl Live {
    fn new(shared: &Arc<Shared>, owner: String) -> Self {
        let cancel = Arc::new(Cancel::default());
        shared.live().push((owner, cancel.clone()));
        Self {
            shared: shared.clone(),
            cancel,
        }
    }
}

impl Drop for Live {
    fn drop(&mut self) {
        self.shared
            .live()
            .retain(|(_, c)| !Arc::ptr_eq(c, &self.cancel));
        *self.shared.last.lock().unwrap_or_else(|e| e.into_inner()) = Instant::now();
    }
}

/// Why a dialog did not produce an answer: `Fallback` when the shell never
/// took the request (no shell, no `filechooser` target, no `shown` in time),
/// so GTK can still serve it; `Code` when the call ends here.
enum Fail {
    Fallback,
    Code(u32),
}

impl From<u32> for Fail {
    fn from(code: u32) -> Self {
        Self::Code(code)
    }
}

/// Shows the dialog and waits for its answer. The shell has 3 s to answer
/// `ping`; opening the link waits on it for up to 10 s more; the shell then
/// has `ack` to say it shows the dialog and `interaction` for the user.
fn dialog(shared: &Shared, cancel: &Cancel, spec: &Spec) -> std::result::Result<Value, Fail> {
    let id = shared.ids.fetch_add(1, Ordering::Relaxed);
    let _turn = shared.gate.enter(id, cancel).ok_or(2u32)?;
    if cancel.closed() {
        return Err(2.into());
    }
    // A shell without the `filechooser` target prints "Target not found." and
    // exits 0: ask first, so a missing shell fails now and not after 5 s.
    if qs_ipc_to(TARGET, &["ping".as_ref()], Duration::from_secs(3)).as_deref() != Some("ok") {
        eprintln!("cortetsu-file-chooser: no shell answers");
        return Err(Fail::Fallback);
    }
    let (tx, rx) = mpsc::channel();
    let link = ShellLink::open_to(TARGET, "chooser", move |_, answer| {
        let _ = tx.send(answer);
    });
    let mut link = link
        .inspect_err(|e| eprintln!("cortetsu-file-chooser: {e}"))
        .map_err(|_| Fail::Fallback)?;
    if !cancel.attach(&link.stream) {
        return Err(2.into());
    }
    if !link.send(&spec.to_json(&link.token)) {
        return Err(Fail::Fallback);
    }
    let mut deadline = Instant::now() + shared.ack;
    let mut shown = false;
    loop {
        // Until `shown`, a shell that stays silent or hangs up lets GTK serve.
        let lost = |shown: bool| {
            if shown || cancel.closed() {
                Fail::Code(2)
            } else {
                Fail::Fallback
            }
        };
        let wait = deadline.saturating_duration_since(Instant::now());
        let line = rx
            .recv_timeout(wait)
            .ok()
            .flatten()
            .ok_or_else(|| lost(shown))?;
        if line["token"].as_str() != Some(link.token.as_str()) {
            return Err(2.into());
        }
        match line["event"].as_str() {
            Some("shown") if !shown => {
                shown = true;
                deadline = Instant::now() + shared.interaction;
            }
            Some("done") => return Ok(line),
            _ => return Err(2.into()),
        }
    }
}

// --- D-Bus --------------------------------------------------------------

/// `org.freedesktop.impl.portal.Request`, exported at the call's handle for
/// as long as the dialog lives.
struct Request(Arc<Cancel>);

#[zbus::interface(name = "org.freedesktop.impl.portal.Request")]
impl Request {
    fn close(&self) {
        self.0.close();
    }
}

struct FileChooser(Arc<Shared>);

type Dict = HashMap<String, OwnedValue>;
type Reply = fdo::Result<(u32, Dict)>;

/// One portal call as it arrived, kept whole so GTK can be handed the same.
struct Call {
    kind: Kind,
    app_id: String,
    parent_window: String,
    title: String,
    options: Dict,
}

impl Kind {
    fn method(self) -> &'static str {
        match self {
            Kind::Open => "OpenFile",
            Kind::Save => "SaveFile",
            Kind::SaveFiles => "SaveFiles",
        }
    }
}

impl Call {
    fn new(kind: Kind, app_id: &str, parent_window: &str, title: &str, options: Dict) -> Self {
        Self {
            kind,
            app_id: app_id.to_owned(),
            parent_window: parent_window.to_owned(),
            title: title.to_owned(),
            options,
        }
    }
}

fn options_of(options: &Dict) -> Option<Options> {
    let ctx = zbus::zvariant::serialized::Context::new_dbus(zbus::zvariant::LE, 0);
    let bytes = zbus::zvariant::to_bytes(ctx, options).ok()?;
    bytes.deserialize::<Options>().ok().map(|(o, _)| o)
}

fn dict(results: &Results) -> Dict {
    let ctx = zbus::zvariant::serialized::Context::new_dbus(zbus::zvariant::LE, 0);
    zbus::zvariant::to_bytes(ctx, results)
        .and_then(|bytes| bytes.deserialize::<Dict>().map(|(map, _)| map))
        .unwrap_or_default()
}

/// Hands the call to the GTK backend and returns its answer; `Close` reaches
/// the GTK request too. None when GTK is not available.
async fn forward(
    conn: &zbus::Connection,
    handle: &ObjectPath<'_>,
    call: &Call,
    cancel: &Arc<Cancel>,
) -> Option<(u32, Dict)> {
    let finished = Arc::new(AtomicBool::new(false));
    let hook = {
        let (conn, handle, finished) = (conn.clone(), handle.to_owned(), finished.clone());
        move || {
            // The GTK request may not exist yet: retry for a moment.
            thread::spawn(move || {
                for _ in 0..30 {
                    if finished.load(Ordering::Relaxed) {
                        return;
                    }
                    let sent = zbus::block_on(conn.call_method(
                        Some(FALLBACK),
                        &handle,
                        Some("org.freedesktop.impl.portal.Request"),
                        "Close",
                        &(),
                    ));
                    if sent.is_ok() {
                        return;
                    }
                    thread::sleep(Duration::from_millis(100));
                }
            });
        }
    };
    if !cancel.set_hook(Box::new(hook)) {
        return None;
    }
    eprintln!("cortetsu-file-chooser: handing the call to GTK");
    let reply = conn
        .call_method(
            Some(FALLBACK),
            PATH,
            Some(IFACE),
            call.kind.method(),
            &(
                handle,
                &call.app_id,
                &call.parent_window,
                &call.title,
                &call.options,
            ),
        )
        .await;
    finished.store(true, Ordering::Relaxed);
    reply.ok()?.body().deserialize::<(u32, Dict)>().ok()
}

impl FileChooser {
    async fn run(
        &self,
        conn: &zbus::Connection,
        header: &Header<'_>,
        handle: ObjectPath<'_>,
        call: Call,
    ) -> Reply {
        let owner = header.sender().map(|s| s.to_string()).unwrap_or_default();
        let live = Live::new(&self.0, owner);
        let server = conn.object_server();
        let handle = handle.into_owned();
        if !server.at(&handle, Request(live.cancel.clone())).await? {
            return Ok((2, Dict::new()));
        }
        let spec = options_of(&call.options)
            .and_then(|options| Spec::new(call.kind, &call.app_id, &call.title, options));
        let outcome = match &spec {
            Some(spec) => {
                let (shared, cancel, spec) = (self.0.clone(), live.cancel.clone(), spec.clone());
                blocking::unblock(move || {
                    dialog(&shared, &cancel, &spec)
                        .and_then(|answer| spec.reply(&answer).map_err(Fail::Code))
                })
                .await
            }
            None => Err(Fail::Code(2)),
        };
        let reply = match outcome {
            Ok(results) => (0, dict(&results)),
            Err(Fail::Code(code)) => (code, Dict::new()),
            Err(Fail::Fallback) => forward(conn, &handle, &call, &live.cancel)
                .await
                .unwrap_or((2, Dict::new())),
        };
        let _ = server.remove::<Request, _>(&handle).await;
        Ok(reply)
    }
}

#[zbus::interface(name = "org.freedesktop.impl.portal.FileChooser")]
impl FileChooser {
    #[allow(clippy::too_many_arguments)]
    async fn open_file(
        &self,
        #[zbus(connection)] conn: &zbus::Connection,
        #[zbus(header)] header: Header<'_>,
        handle: ObjectPath<'_>,
        app_id: &str,
        parent_window: &str,
        title: &str,
        options: Dict,
    ) -> fdo::Result<(u32, Dict)> {
        let call = Call::new(Kind::Open, app_id, parent_window, title, options);
        self.run(conn, &header, handle, call).await
    }

    #[allow(clippy::too_many_arguments)]
    async fn save_file(
        &self,
        #[zbus(connection)] conn: &zbus::Connection,
        #[zbus(header)] header: Header<'_>,
        handle: ObjectPath<'_>,
        app_id: &str,
        parent_window: &str,
        title: &str,
        options: Dict,
    ) -> fdo::Result<(u32, Dict)> {
        let call = Call::new(Kind::Save, app_id, parent_window, title, options);
        self.run(conn, &header, handle, call).await
    }

    #[allow(clippy::too_many_arguments)]
    async fn save_files(
        &self,
        #[zbus(connection)] conn: &zbus::Connection,
        #[zbus(header)] header: Header<'_>,
        handle: ObjectPath<'_>,
        app_id: &str,
        parent_window: &str,
        title: &str,
        options: Dict,
    ) -> fdo::Result<(u32, Dict)> {
        let call = Call::new(Kind::SaveFiles, app_id, parent_window, title, options);
        self.run(conn, &header, handle, call).await
    }
}

fn millis(var: &str, default: u64) -> Duration {
    Duration::from_millis(
        env::var(var)
            .ok()
            .and_then(|v| v.parse().ok())
            .unwrap_or(default),
    )
}

pub fn main(_args: &[String]) -> Result<i32> {
    let shared = Arc::new(Shared {
        gate: Gate::default(),
        live: Mutex::default(),
        last: Mutex::new(Instant::now()),
        ids: AtomicU64::new(1),
        ack: millis("CORTETSU_FILE_CHOOSER_ACK_MS", 5_000),
        interaction: millis("CORTETSU_FILE_CHOOSER_TIMEOUT_MS", 30 * 60_000),
    });
    let idle = millis("CORTETSU_FILE_CHOOSER_IDLE_MS", 30_000);
    let conn = Builder::session()?
        .serve_at(PATH, FileChooser(shared.clone()))?
        .name(NAME)?
        .build()?;
    // A caller that leaves (xdg-desktop-portal restarting) closes its dialogs.
    let watcher = DBusProxy::new(&conn)?;
    let watched = shared.clone();
    thread::spawn(move || {
        let Ok(signals) = watcher.receive_name_owner_changed() else {
            return;
        };
        for signal in signals {
            if let Ok(args) = signal.args()
                && args.new_owner().is_none()
            {
                watched.vanished(&args.name().to_string());
            }
        }
        // The stream ends with the bus connection: the session is over.
        std::process::exit(0);
    });
    // Keep the connection (and the name) for the life of the loop.
    let _conn = conn;
    // Activity moves the deadline, so sleep what is left and look again:
    // one wakeup per stretch of quiet, not five a second.
    while shared.idle_for() < idle {
        thread::sleep(
            idle.saturating_sub(shared.idle_for())
                .max(Duration::from_millis(10)),
        );
    }
    Ok(0)
}

#[cfg(test)]
mod tests;
