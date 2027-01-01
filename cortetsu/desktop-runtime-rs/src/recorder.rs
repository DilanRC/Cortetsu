use crate::common::*;
use chrono::Local;
use nix::{
    sys::signal::{Signal, kill},
    unistd::Pid,
};
use serde_json::{Value, json};
use std::{
    fs,
    io::Write,
    os::unix::{fs::OpenOptionsExt, process::CommandExt},
    path::PathBuf,
    process::{Command, Stdio},
    thread,
    time::{Duration, Instant},
};

const RECORDER: &str = "gpu-screen-recorder";
#[derive(Default)]
struct Options {
    action: String,
    region: Option<String>,
    sound: bool,
    pause: bool,
    clipboard: bool,
    self_test: bool,
    /// The recording that was meant, as `pid-starttime`; empty is whichever runs.
    session: String,
}
fn options(args: &[String]) -> Option<Options> {
    let mut o = Options {
        action: "status".into(),
        ..Default::default()
    };
    let mut action = false;
    let mut iter = args.iter().peekable();
    while let Some(a) = iter.next() {
        match a.as_str() {
            "-s" | "--sound" => o.sound = true,
            "-p" | "--pause" => o.pause = true,
            "-c" | "--clipboard" => o.clipboard = true,
            "--self-test" => o.self_test = true,
            a if a.starts_with("--session=") => o.session = a[10..].into(),
            "-r" | "--region" => {
                o.region = Some(if iter.peek().is_some_and(|n| !n.starts_with('-')) {
                    iter.next()?.clone()
                } else {
                    "slurp".into()
                });
            }
            "status" | "start" | "stop" | "pause" | "toggle" if !action => {
                o.action = a.clone();
                action = true;
            }
            a if a.starts_with("--region=") => o.region = Some(a[9..].into()),
            _ => return None,
        }
    }
    Some(o)
}
fn directory() -> PathBuf {
    state().join("record")
}
fn recordings_directory() -> PathBuf {
    if let Some(path) =
        std::env::var_os("CORTETSU_RECORDINGS_DIR").filter(|value| !value.is_empty())
    {
        return PathBuf::from(path);
    }
    let preferences = json_load(&config().join("cortetsu/preferences.json"), json!({}));
    if let Some(path) = preferences
        .get("screenRecordSavePath")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|path| !path.is_empty())
    {
        let path = expand(path);
        if path.is_absolute() {
            return path;
        }
    }
    xdg("XDG_VIDEOS_DIR", "Vídeos").join("Recordings")
}
fn state_path() -> PathBuf {
    directory().join("state.json")
}
fn load() -> Value {
    let v = json_load(&state_path(), json!({}));
    if v.is_object() { v } else { json!({}) }
}
fn starttime(pid: u32) -> Option<u64> {
    let text = fs::read_to_string(format!("/proc/{pid}/stat")).ok()?;
    text.rsplit_once(')')?
        .1
        .split_whitespace()
        .nth(19)?
        .parse()
        .ok()
}
fn ours(state: &Value) -> bool {
    let Some(pid) = state["pid"]
        .as_u64()
        .filter(|p| *p > 1 && *p <= i32::MAX as u64)
        .map(|p| p as u32)
    else {
        return false;
    };
    let Some(start) = starttime(pid) else {
        return false;
    };
    if state["starttime"].as_u64() != Some(start) {
        return false;
    }
    fs::read(format!("/proc/{pid}/cmdline")).is_ok_and(|raw| {
        raw.split(|c| *c == 0)
            .filter_map(|s| std::str::from_utf8(s).ok())
            .any(|arg| {
                std::path::Path::new(arg)
                    .file_name()
                    .is_some_and(|n| n == RECORDER)
            })
    })
}
/// Nothing recording. The file stays: the shell watches it, and cannot watch one
/// that is not there.
fn clear() -> Result<()> {
    json_save(&state_path(), &json!({}))
}
/// The last thing the recorder said, for the notice of a failure.
fn reason(log: &std::path::Path) -> String {
    fs::read(log)
        .ok()
        .and_then(|bytes| {
            String::from_utf8_lossy(&bytes)
                .lines()
                .rev()
                .map(str::trim)
                .find(|line| !line.is_empty())
                .map(|line| line.chars().take(160).collect())
        })
        .unwrap_or_default()
}
/// Whether an MP4 has its index: a recorder that was killed leaves the images
/// without the `moov` box, and no player opens that. Another container
/// (`record.extraArgs`) is taken as it is.
fn has_index(path: &std::path::Path) -> bool {
    use std::io::{Read, Seek, SeekFrom};
    let Ok(mut file) = fs::File::open(path) else {
        return false;
    };
    let length = file.metadata().map(|m| m.len()).unwrap_or(0);
    let mut at = 0u64;
    if length > 0 && length < 8 {
        return true;
    }
    let mut head = [0u8; 16];
    while at + 8 <= length {
        let wanted = 16.min(length - at) as usize;
        if file.seek(SeekFrom::Start(at)).is_err() || file.read_exact(&mut head[..wanted]).is_err()
        {
            return false;
        }
        let size = match u32::from_be_bytes([head[0], head[1], head[2], head[3]]) {
            0 => length - at,
            1 if wanted == 16 => u64::from_be_bytes(head[8..16].try_into().unwrap_or_default()),
            size => size.into(),
        };
        if at == 0 && &head[4..8] != b"ftyp" {
            return true;
        }
        // The box itself must be whole.
        if size < 8 || at.checked_add(size).is_none_or(|end| end > length) {
            return false;
        }
        if &head[4..8] == b"moov" {
            return true;
        }
        at += size;
    }
    false
}
/// The logical size of a monitor: regions come in logical pixels, and a scaled
/// or rotated screen reports its own.
fn logical(monitor: &Value) -> (f64, f64) {
    let scale = match number(&monitor["scale"]) {
        scale if scale > 0. => scale,
        _ => 1.,
    };
    let (w, h) = (
        number(&monitor["width"]) / scale,
        number(&monitor["height"]) / scale,
    );
    if number(&monitor["transform"]) as i64 % 2 == 1 {
        (h, w)
    } else {
        (w, h)
    }
}
fn session(state: &Value) -> String {
    format!("{}-{}", state["pid"], state["starttime"])
}
fn owned() -> Value {
    let s = load();
    if ours(&s) { s } else { json!({}) }
}
fn signal(s: &Value, signal: Signal) {
    if let Some(pid) = s["pid"]
        .as_i64()
        .filter(|p| *p > 1 && *p <= i32::MAX as i64)
    {
        let _ = kill(Pid::from_raw(pid as i32), signal);
    }
}
fn notify(args: &[&str], wait: bool) -> String {
    let mut cmd = Command::new("notify-send");
    cmd.args(["-a", "cortetsu"]).args(args);
    if wait {
        run(&mut cmd, None, Duration::from_secs(10))
            .ok()
            .filter(|o| o.status.success())
            .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_owned())
            .unwrap_or_default()
    } else {
        let _ = cmd
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .process_group(0)
            .spawn();
        String::new()
    }
}
fn intersects(a: (f64, f64, f64, f64), b: (f64, f64, f64, f64)) -> bool {
    a.0 < b.0 + b.2 && a.0 + a.2 > b.0 && a.1 < b.1 + b.3 && a.1 + a.3 > b.1
}
fn start_args(o: &Options) -> Result<Vec<String>> {
    let output = call("hyprctl", &["monitors", "-j"], 5)?;
    if !output.status.success() {
        return Err("monitor query failed".into());
    }
    let monitors: Value = serde_json::from_slice(&output.stdout)?;
    let monitors = monitors.as_array().ok_or("invalid monitor snapshot")?;
    let mut command = vec!["-w".into()];
    if let Some(region) = &o.region {
        let region = if region == "slurp" {
            let out = call("slurp", &["-f", "%wx%h+%x+%y"], 300)?;
            if !out.status.success() {
                return Err("region selection cancelled".into());
            }
            String::from_utf8(out.stdout)?.trim().to_owned()
        } else {
            region.trim().to_owned()
        };
        let re = regex::Regex::new(r"^(\d+)x(\d+)\+(-?\d+)\+(-?\d+)$")?;
        let c = re
            .captures(&region)
            .ok_or_else(|| format!("Invalid region: {region}"))?;
        let values: Vec<f64> = (1..=4)
            .map(|i| c[i].parse())
            .collect::<std::result::Result<_, _>>()?;
        let selected = (values[2], values[3], values[0], values[1]);
        let fps = monitors
            .iter()
            .filter(|m| {
                let (w, h) = logical(m);
                intersects((number(&m["x"]), number(&m["y"]), w, h), selected)
            })
            .map(|m| number(&m["refreshRate"]).round_ties_even() as i64)
            .max()
            .unwrap_or(60);
        command.extend([
            "region".into(),
            "-region".into(),
            region,
            "-f".into(),
            fps.to_string(),
        ]);
    } else {
        let focused = monitors
            .iter()
            .find(|m| m["focused"] == true)
            .ok_or("no focused monitor")?;
        let listed = call(RECORDER, &["--list-monitors"], 10)?;
        let out = format!(
            "{}{}",
            String::from_utf8_lossy(&listed.stdout),
            String::from_utf8_lossy(&listed.stderr)
        );
        let focused_name = text(&focused["name"]);
        let available = out
            .lines()
            .filter(|l| !l.trim().is_empty())
            .any(|l| l.split('|').next().unwrap_or("").trim() == focused_name);
        command.extend([
            if available {
                focused_name.into()
            } else {
                "screen".into()
            },
            "-f".into(),
            (number(&focused["refreshRate"]).round_ties_even() as i64).to_string(),
        ]);
    }
    if o.sound {
        command.extend([
            "-a".into(),
            "default_output".into(),
            "-a".into(),
            "default_input".into(),
        ]);
    }
    let config = json_load(&config().join("cortetsu/cli.json"), json!({}));
    if let Some(extra) = config.get("record").and_then(|c| c.get("extraArgs")) {
        let extra = extra
            .as_array()
            .ok_or("Config option 'record.extraArgs' should be an array")?;
        for value in extra {
            command.push(
                value
                    .as_str()
                    .map(str::to_owned)
                    .unwrap_or_else(|| match value {
                        Value::Bool(true) => "True".into(),
                        Value::Bool(false) => "False".into(),
                        Value::Null => "None".into(),
                        _ => value.to_string(),
                    }),
            );
        }
    }
    Ok(command)
}
fn start(o: &Options) -> Result<i32> {
    let _guard = lock(&directory().join("lock"), true)?;
    if !owned().as_object().is_none_or(|m| m.is_empty()) {
        return Ok(0);
    }
    let output = directory().join(format!(
        "recording-{}-{}.mp4",
        std::process::id(),
        now() as u64
    ));
    let log = directory().join("recorder.log");
    let mut process = Command::new(RECORDER)
        .args(start_args(o)?)
        .arg("-o")
        .arg(&output)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(fs::File::create(&log)?)
        .process_group(0)
        .spawn()?;
    // Written at once: whoever pressed the button sees it, and a second press
    // stops this recording instead of asking for another.
    let mut s = json!({"pid":process.id(),"starttime":starttime(process.id()),"mode":if o.region.is_some(){"region"}else{"fullscreen"},"sound":o.sound,"region":o.region.as_deref().unwrap_or(""),"paused":false,"startedAt":Local::now().to_rfc3339(),"outputTempPath":output,"notificationId":""});
    if let Err(e) = json_save(&state_path(), &s) {
        signal(&s, Signal::SIGINT);
        return Err(e);
    }
    let start = Instant::now();
    while start.elapsed() < Duration::from_secs(1) {
        if let Some(status) = process.try_wait()? {
            let code = status.code().unwrap_or(1);
            clear()?;
            let said = reason(&log);
            notify(
                &[
                    "No se pudo grabar",
                    &if said.is_empty() {
                        format!("El grabador terminó con el código {code}")
                    } else {
                        said
                    },
                ],
                false,
            );
            return Ok(if code == 0 { 1 } else { code });
        }
        thread::sleep(Duration::from_millis(20));
    }
    s["notificationId"] = json!(notify(
        &[
            "-p",
            "Grabando la pantalla",
            "Detén la grabación desde el centro de control o el lanzador",
        ],
        true,
    ));
    json_save(&state_path(), &s)?;
    Ok(0)
}
fn stop(o: &Options) -> Result<i32> {
    if load().as_object().is_none_or(|m| m.is_empty()) {
        return Ok(0);
    }
    // Waits for a start that is still confirming its recorder.
    let _guard = lock(&directory().join("lock"), false)?;
    let s = load();
    if s.as_object().is_none_or(|m| m.is_empty()) {
        return Ok(0);
    }
    // Asked about one that is over, answered when another has begun.
    if !o.session.is_empty() && o.session != session(&s) {
        return Ok(0);
    }
    // It ended without being asked. Nothing says whether the screen went away,
    // the disk filled up or somebody stopped it, so no cause is given.
    let early = !ours(&s);
    if !early {
        signal(&s, Signal::SIGINT);
    }
    let start = Instant::now();
    while ours(&s) && start.elapsed() < Duration::from_secs(5) {
        thread::sleep(Duration::from_millis(100));
    }
    if ours(&s) {
        notify(
            &[
                "La grabación sigue en marcha",
                "El grabador no respondió. Vuelve a detenerla",
            ],
            false,
        );
        return Err("recorder did not stop; recording state retained".into());
    }
    let path = PathBuf::from(
        s["outputTempPath"]
            .as_str()
            .ok_or("missing recorder output path")?,
    );
    if path.parent() != Some(directory().as_path()) || path.is_symlink() {
        return Err("recording output is outside the owned state directory".into());
    }
    if !path.is_file() {
        clear()?;
        let said = reason(&directory().join("recorder.log"));
        notify(
            &[
                "No se pudo grabar",
                &if said.is_empty() {
                    format!("No se escribió la grabación temporal en {}", path.display())
                } else {
                    said
                },
            ],
            false,
        );
        return Ok(1);
    }
    let recordings = recordings_directory();
    fs::create_dir_all(&recordings)?;
    let whole = has_index(&path);
    let target = recordings.join(format!(
        "recording_{}{}.mp4",
        Local::now().format("%Y%m%d_%H-%M-%S"),
        if whole { "" } else { "_incompleta" }
    ));
    if target.exists() {
        return Err("recording destination already exists; temporary recording retained".into());
    }
    match fs::rename(&path, &target) {
        Ok(()) => {}
        Err(e) if e.raw_os_error() == Some(nix::libc::EXDEV) => {
            let mut source = fs::File::open(&path)?;
            let mut dest = fs::OpenOptions::new()
                .write(true)
                .create_new(true)
                .open(&target)?;
            std::io::copy(&mut source, &mut dest)?;
            dest.sync_all()?;
            fs::remove_file(&path)?;
        }
        Err(e) => return Err(e.into()),
    }
    let id = text(&s["notificationId"]);
    let (title, message) = if !whole {
        (
            "Grabación incompleta",
            format!(
                "Se cortó antes de cerrar el archivo y puede no abrirse: {}",
                target.display()
            ),
        )
    } else if early {
        (
            "La grabación terminó sola",
            format!("Lo grabado hasta ese momento está en {}", target.display()),
        )
    } else {
        (
            "Grabación terminada",
            format!("Grabación guardada en {}", target.display()),
        )
    };
    if !id.is_empty() {
        notify(&["-r", id, "-t", "5000", title, &message], false);
    } else {
        notify(&[title, &message], false);
    }
    clear()?;
    if o.clipboard && whole {
        let uri = url::Url::from_file_path(fs::canonicalize(&target)?)
            .map_err(|_| "invalid recording URI")?;
        let _ = run(
            Command::new("wl-copy").args(["--type", "text/uri-list"]),
            Some(format!("{uri}\n").as_bytes()),
            Duration::from_secs(5),
        );
    }
    println!("{}", target.display());
    Ok(0)
}
/// Whether the NVIDIA card draws this monitor, or nothing says which one does.
fn drawn_by_nvidia(monitor: &str) -> bool {
    let root = std::env::var_os("CORTETSU_SYSFS_ROOT").unwrap_or_else(|| "/sys".into());
    fs::read_dir(PathBuf::from(root).join("class/drm"))
        .into_iter()
        .flatten()
        .flatten()
        .find(|node| {
            let name = node.file_name();
            name.to_str()
                .and_then(|name| name.split_once('-'))
                .is_some_and(|(_, output)| output == monitor)
        })
        .and_then(|node| fs::read_to_string(node.path().join("device/device/vendor")).ok())
        .is_none_or(|vendor| vendor.trim() == "0x10de")
}
/// Becomes a recorder that keeps the last 30 seconds in memory: SIGUSR1 writes
/// them, SIGTERM leaves without writing. The card that draws the monitor also
/// encodes: on the NVIDIA one, where the game runs, 60 images per second cost it
/// more than 3 % of its own (docs/GAME_MODE.md) and 30 do not.
fn replay(monitor: &str) -> Result<i32> {
    if monitor.is_empty() || monitor.starts_with('-') {
        return Ok(2);
    }
    let folder = recordings_directory();
    fs::create_dir_all(&folder)?;
    // Without the shell nobody could stop it.
    nix::sys::prctl::set_pdeathsig(Signal::SIGTERM)?;
    let fps = if drawn_by_nvidia(monitor) { "30" } else { "60" };
    Err(Command::new(RECORDER)
        .args(["-w", monitor, "-f", fps, "-k", "h264", "-c", "mp4"])
        .args(["-a", "default_output", "-r", "30", "-replay-storage", "ram"])
        .arg("-o")
        .arg(folder)
        .stderr(Stdio::null())
        .exec()
        .into())
}
pub fn main(args: &[String]) -> Result<i32> {
    if let [action, monitor] = args
        && action == "replay"
    {
        return replay(monitor);
    }
    let Some(o) = options(args) else { return Ok(2) };
    if o.self_test {
        assert!(!ours(&json!({"pid":std::process::id()})));
        assert!(intersects((0., 0., 10., 10.), (5., 5., 20., 20.)));
        assert_eq!(
            logical(&json!({"width":1920,"height":1080,"scale":1.25,"transform":1})),
            (864., 1536.)
        );
        return Ok(0);
    }
    let result = (|| {
        if o.pause || o.action == "pause" {
            let _guard = lock(&directory().join("lock"), true)?;
            let mut s = owned();
            if !s.as_object().is_none_or(|m| m.is_empty()) {
                signal(&s, Signal::SIGUSR2);
                s["paused"] = json!(!s["paused"].as_bool().unwrap_or(false));
                json_save(&state_path(), &s)?;
            }
            return Ok(0);
        }
        match o.action.as_str() {
            "status" => {
                // Only if missing, and without the lock: a start may hold it.
                fs::create_dir_all(directory())?;
                if let Ok(mut file) = fs::OpenOptions::new()
                    .write(true)
                    .create_new(true)
                    .mode(0o600)
                    .open(state_path())
                {
                    file.write_all(b"{}\n")?;
                }
                Ok(if owned().as_object().is_some_and(|m| !m.is_empty()) {
                    0
                } else {
                    1
                })
            }
            "stop" => stop(&o),
            "toggle" if load().as_object().is_some_and(|m| !m.is_empty()) => stop(&o),
            _ => start(&o),
        }
    })();
    match result {
        Err(e)
            if e.downcast_ref::<std::io::Error>()
                .is_some_and(|e| e.kind() == std::io::ErrorKind::WouldBlock) =>
        {
            eprintln!("busy: another Cortetsu recording operation is active");
            Ok(75)
        }
        result => result,
    }
}
