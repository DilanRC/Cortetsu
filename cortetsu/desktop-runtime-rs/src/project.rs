//! `cortetsu-project`: a project as one thing. `open` puts its editor, a terminal
//! in its folder and its page in a free workspace, or goes back to where they
//! already are and opens only what is missing. `sessions` lists what tmux keeps.
//!
//! Hyprland does not say which window a program will open. While something was
//! just launched (`WAIT` at most) every new window is compared with what was
//! asked for; one that nobody recognises stays where it came out. Nothing of
//! this runs afterwards.
use crate::common::{self, Result, atomic, call, emit, json_load, run, text};
use crate::waiting::{ancestors, hyprland};
use serde_json::{Map, Value, json};
use std::{
    env, fs,
    hash::{DefaultHasher, Hash, Hasher},
    io::{BufRead, BufReader},
    os::unix::{net::UnixStream, process::CommandExt},
    path::{Path, PathBuf},
    process::{Command, Stdio},
    time::{Duration, Instant},
};

const WAIT: Duration = Duration::from_secs(25);

// --- Which window is which ------------------------------------------------

/// A window and not the next one that gets its address.
fn identity(client: &Value) -> String {
    format!(
        "{} {} {}",
        text(&client["address"]),
        client["pid"],
        text(&client["stableId"])
    )
}

/// Whether a class belongs to a program known by its file or desktop name:
/// `com.visualstudio.code` is `code`, `jetbrains-idea` is
/// `intellij-idea-ultimate-edition`.
fn same_program(class: &str, program: &str) -> bool {
    let (class, program) = (class.to_lowercase(), program.to_lowercase());
    !class.is_empty()
        && (program.contains(&class)
            || program
                .split(['-', '.', '_'])
                // org.mozilla.firefox is not every window of org.kde.
                .filter(|word| !["org", "com", "net", "app", "browser"].contains(word))
                .any(|word| word.len() > 2 && class.contains(word)))
}

/// Whether an editor's title names the project as one of its parts:
/// `main.rs - tienda - Visual Studio Code`, `tienda [~/code/tienda] – main.rs`.
fn names_project(title: &str, project: &str) -> bool {
    title
        .replace(['–', '—'], "-")
        .split(" - ")
        .any(|part| part.split([' ', '\u{a0}']).next() == Some(project) || part.trim() == project)
}

struct Part {
    id: &'static str,
    program: String,
    command: Vec<String>,
}

// --- Where it goes --------------------------------------------------------

/// A workspace of this monitor with nothing in it: the one in front when it is
/// empty, or the first of those the configuration gives to the monitor.
fn free_workspace(monitors: &Value, workspaces: &Value, rules: &Value) -> Option<i64> {
    let monitors = monitors.as_array()?;
    let here = monitors.iter().find(|m| m["focused"] == true)?;
    let existing = |id: i64| {
        workspaces
            .as_array()
            .into_iter()
            .flatten()
            .find(|w| w["id"].as_i64() == Some(id))
    };
    let empty = |id: i64| existing(id).is_none_or(|w| w["windows"].as_i64() == Some(0));
    let active = here["activeWorkspace"]["id"].as_i64()?;
    if active > 0 && empty(active) {
        return Some(active);
    }
    let is = |monitor: &Value, rule: &str| {
        text(&monitor["name"]) == rule
            || rule
                .strip_prefix("desc:")
                .is_some_and(|desc| text(&monitor["description"]).starts_with(desc))
    };
    // Of the monitors that are connected: the ones of another do not count.
    let owner = |id: i64| {
        rules
            .as_array()
            .into_iter()
            .flatten()
            .find(|rule| text(&rule["workspaceString"]) == id.to_string())
            .and_then(|rule| rule["monitor"].as_str())
            .and_then(|rule| monitors.iter().find(|m| is(m, rule)))
    };
    let mine = |id: i64| owner(id).is_some_and(|m| m["name"] == here["name"]);
    let nobody =
        |id: i64| owner(id).is_none() && existing(id).is_none_or(|w| w["monitor"] == here["name"]);
    (1..=100)
        .find(|&id| mine(id) && empty(id))
        .or_else(|| (1..=100).find(|&id| nobody(id) && empty(id)))
}

fn dispatch(action: &str) {
    let _ = call("hyprctl", &["dispatch", action], 2);
}

/// `"` and `\` never come in an address of Hyprland; anything else is refused.
fn selector(client: &Value) -> Option<String> {
    let address = text(&client["address"]);
    address
        .strip_prefix("0x")
        .is_some_and(|hex| hex.bytes().all(|b| b.is_ascii_hexdigit()))
        .then(|| format!("\"address:{address}\""))
}

// --- What is opened -------------------------------------------------------

/// The page of a repository, from the address of its remote. What an address
/// can carry besides the place (a user, a token) is left out.
fn page(remote: &str) -> Option<String> {
    let remote = remote.trim();
    let rest = match remote.split_once("://") {
        Some(("http" | "https" | "ssh" | "git", rest)) => rest.to_owned(),
        Some(_) => return None,
        // git@github.com:someone/thing.git
        None => remote
            .split_once(':')
            .filter(|(host, _)| !host.contains('/'))
            .map(|(host, path)| format!("{host}/{path}"))?,
    };
    let (host, path) = rest.split_once('/')?;
    let host = host.rsplit('@').next()?.split(':').next()?;
    let path = path.trim_matches('/').trim_end_matches(".git");
    let safe = |text: &str| {
        !text.is_empty()
            && text
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || b"-._~/".contains(&b))
    };
    (host.contains('.') && safe(host) && safe(path)).then(|| format!("https://{host}/{path}"))
}

fn said(command: &mut Command) -> Option<String> {
    let output = run(command, None, Duration::from_secs(2)).ok()?;
    let line = String::from_utf8(output.stdout).ok()?.trim().to_owned();
    (output.status.success() && !line.is_empty()).then_some(line)
}

/// The default browser: its desktop name and how it is started.
fn browser() -> Option<(String, Vec<String>)> {
    let name = said(Command::new("xdg-settings").args(["get", "default-web-browser"]))?;
    let folders =
        env::var("XDG_DATA_DIRS").unwrap_or_else(|_| "/usr/local/share:/usr/share".into());
    let entry = std::iter::once(common::xdg("XDG_DATA_HOME", ".local/share"))
        .chain(env::split_paths(&folders))
        .find_map(|folder| fs::read_to_string(folder.join("applications").join(&name)).ok())?;
    let command = entry
        .lines()
        .find_map(|line| line.strip_prefix("Exec="))?
        .split_whitespace()
        .map(|word| word.trim_matches('"').to_owned())
        // %U and the like are where the address goes: it is added at the end.
        .filter(|word| !word.starts_with('%') && !word.starts_with("@@"))
        .collect();
    Some((name.trim_end_matches(".desktop").to_owned(), command))
}

fn parts(request: &Value, folder: &Path) -> Vec<Part> {
    let words = |value: &Value| -> Vec<String> {
        value
            .as_array()
            .into_iter()
            .flatten()
            .map(|word| text(word).to_owned())
            .collect()
    };
    let program = |command: &[String]| {
        command
            .first()
            .and_then(|first| Path::new(first).file_name())
            .map(|name| name.to_string_lossy().into_owned())
            .unwrap_or_default()
    };
    let mut all = vec![Part {
        id: "editor",
        program: program(&[text(&request["editor"]).to_owned()]),
        command: vec![
            text(&request["editor"]).to_owned(),
            text(&request["path"]).to_owned(),
        ],
    }];
    let terminal = words(&request["terminal"]);
    if !terminal.is_empty() {
        all.push(Part {
            id: "terminal",
            program: program(&terminal),
            command: terminal,
        });
    }
    if request["browser"] == true
        && let Some((program, mut command)) = browser()
    {
        command.push("--new-window".into());
        command.extend(
            said(
                Command::new("git")
                    .arg("-C")
                    .arg(folder)
                    .args(["remote", "get-url", "origin"]),
            )
            .and_then(|remote| page(&remote)),
        );
        all.push(Part {
            id: "browser",
            program,
            command,
        });
    }
    all
}

fn launch(part: &Part, folder: &Path) -> Result<()> {
    Command::new("cortetsu-launch-persistent")
        .args(["--label", &format!("proyecto-{}", part.id)])
        .arg("--working-directory")
        .arg(folder)
        .arg("--")
        .args(&part.command)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .process_group(0)
        .spawn()?;
    Ok(())
}

// --- Opening --------------------------------------------------------------

fn events() -> Option<BufReader<UnixStream>> {
    let socket = PathBuf::from(env::var_os("XDG_RUNTIME_DIR")?)
        .join("hypr")
        .join(env::var_os("HYPRLAND_INSTANCE_SIGNATURE")?)
        .join(".socket2.sock");
    Some(BufReader::new(UnixStream::connect(socket).ok()?))
}

/// Blocks until a window opens or changes its name; false when `until` passes.
fn window_changed(events: &mut BufReader<UnixStream>, until: Instant) -> bool {
    loop {
        let left = until.saturating_duration_since(Instant::now());
        if left.is_zero() || events.get_ref().set_read_timeout(Some(left)).is_err() {
            return false;
        }
        let mut line = vec![];
        match events.read_until(b'\n', &mut line) {
            Ok(1..) if line.starts_with(b"openwindow>>") || line.starts_with(b"windowtitle>>") => {
                return true;
            }
            Ok(1..) => {}
            _ => return false,
        }
    }
}

/// A request that can be served: its path, its folder and its name.
fn place(request: &Value) -> Result<(PathBuf, PathBuf, String)> {
    let path = PathBuf::from(text(&request["path"]));
    if !path.is_absolute() || text(&request["editor"]).is_empty() {
        return Err("falta la carpeta o el editor".into());
    }
    let workspace_file = path.extension().is_some_and(|e| e == "code-workspace");
    let folder = if workspace_file {
        path.parent().unwrap_or(&path).to_owned()
    } else {
        path.clone()
    };
    if !folder.is_dir() {
        return Err("la carpeta ya no existe".into());
    }
    let name = if workspace_file {
        path.file_stem()
    } else {
        path.file_name()
    }
    .unwrap_or_default()
    .to_string_lossy()
    .into_owned();
    Ok((path, folder, name))
}

fn state_file() -> PathBuf {
    env::var_os("XDG_RUNTIME_DIR")
        .map_or_else(env::temp_dir, PathBuf::from)
        .join("cortetsu/projects.json")
}

fn kept_windows(state: &Path) -> Map<String, Value> {
    match json_load(state, json!({})) {
        Value::Object(saved) => saved,
        _ => Map::new(),
    }
}

/// Whether the title says which project it is: a title only has its name, and
/// another project of the list can be called the same (`namesake`).
fn sure(request: &Value) -> bool {
    request["namesake"] != true
}

/// What is already there: the window that was kept or, for the editor, the
/// only one that has the project open, whoever opened it. With two that could
/// be, or a name that two projects share, none is: the editor is asked for the
/// folder, and it knows which window is whose.
fn found<'a>(
    parts: &[Part],
    clients: &'a [Value],
    saved: &Map<String, Value>,
    key: &str,
    name: &str,
    sure: bool,
) -> Vec<Option<&'a Value>> {
    let of_others: Vec<&Value> = saved
        .iter()
        .filter(|(other, _)| *other != key)
        .filter_map(|(_, windows)| windows.as_object())
        .flat_map(Map::values)
        .collect();
    parts
        .iter()
        .map(|part| {
            clients
                .iter()
                .find(|client| {
                    saved
                        .get(key)
                        .is_some_and(|s| s[part.id] == identity(client))
                })
                .or_else(|| {
                    let mut named = clients.iter().filter(|client| {
                        part.id == "editor"
                            && same_program(text(&client["class"]), &part.program)
                            && names_project(text(&client["title"]), name)
                            && !of_others.contains(&&json!(identity(client)))
                    });
                    match (named.next(), named.next()) {
                        (Some(one), None) if sure => Some(one),
                        _ => None,
                    }
                })
        })
        .collect()
}

/// Whether the program of a part can be started.
fn startable(part: &Part) -> bool {
    part.command.first().is_some_and(|program| {
        if program.contains('/') {
            common::executable(Path::new(program))
        } else {
            common::which(program).is_some()
        }
    })
}

fn here(client: &Value) -> Option<i64> {
    client["workspace"]["id"].as_i64().filter(|id| *id > 0)
}

/// What `open` would do, without doing any of it.
fn plan(request: &Value) -> Result<Value> {
    let (path, folder, name) = place(request)?;
    // Enter waits for this: what does not depend on the rest is asked at once.
    let (clients, mut parts, monitors, workspaces, rules) = std::thread::scope(|scope| {
        let parts = scope.spawn(|| parts(request, &folder));
        let monitors = scope.spawn(|| hyprland("monitors"));
        let workspaces = scope.spawn(|| hyprland("workspaces"));
        let rules = scope.spawn(|| hyprland("workspacerules"));
        (
            hyprland("clients"),
            parts.join().unwrap_or_default(),
            monitors.join().unwrap_or_default(),
            workspaces.join().unwrap_or_default(),
            rules.join().unwrap_or_default(),
        )
    });
    let clients: Vec<Value> = clients.as_array().cloned().unwrap_or_default();
    if request["browser"] == true && !parts.iter().any(|part| part.id == "browser") {
        parts.push(Part {
            id: "browser",
            program: String::new(),
            command: vec![],
        });
    }
    let found = found(
        &parts,
        &clients,
        &kept_windows(&state_file()),
        &path.to_string_lossy(),
        &name,
        sure(request),
    );
    let workspace = match found
        .iter()
        .flatten()
        .min_by_key(|c| c["focusHistoryID"].as_i64())
    {
        Some(client) => here(client),
        None => free_workspace(&monitors, &workspaces, &rules),
    };
    let states: Vec<Value> = parts
        .iter()
        .zip(&found)
        .map(|(part, window)| {
            let state = match window {
                Some(_) => "open",
                None if startable(part) => "launch",
                None => "missing",
            };
            json!({"id": part.id, "state": state})
        })
        .collect();
    Ok(json!({"parts": states, "workspace": workspace}))
}

fn open(request: &Value) -> Result<i32> {
    let (path, folder, name) = place(request)?;
    let folder = folder.as_path();
    let state = state_file();
    let key = path.to_string_lossy().into_owned();
    let mut hash = DefaultHasher::new();
    key.hash(&mut hash);
    let own = state.with_extension(format!("{:x}.lock", hash.finish()));
    // Asked again while it is still opening: the first one goes on.
    let Ok(_own) = common::lock(&own, true) else {
        return Ok(0);
    };
    // One at a time, or two that share an editor would take each other's window.
    let _turn = common::lock(&state.with_extension("lock"), false)?;
    let mut events = events();
    let mut saved = kept_windows(&state);
    let clients = hyprland("clients");
    let clients: Vec<Value> = clients.as_array().cloned().unwrap_or_default();
    let parts = parts(request, folder);
    let found = found(&parts, &clients, &saved, &key, &name, sure(request));
    // Something is not installed: the rest is opened only when that was accepted.
    let accepted = |id: &str| {
        request["accepted"]
            .as_array()
            .is_none_or(|accepted| accepted.iter().any(|part| part == id))
    };
    if let Some((part, _)) = parts
        .iter()
        .zip(&found)
        .find(|(part, window)| window.is_none() && !startable(part) && !accepted(part.id))
    {
        return Err(format!("falta un programa: {}", part.id).into());
    }
    let mut kept = Map::new();
    for (part, client) in parts.iter().zip(&found) {
        if let Some(client) = client {
            kept.insert(part.id.into(), json!(identity(client)));
        }
    }
    let target = match found
        .iter()
        .flatten()
        .min_by_key(|client| client["focusHistoryID"].as_i64())
    {
        Some(client) => {
            if let Some(window) = selector(client) {
                dispatch(&format!("hl.dsp.focus({{ window = {window} }})"));
            }
            here(client)
        }
        None => {
            let free = free_workspace(
                &hyprland("monitors"),
                &hyprland("workspaces"),
                &hyprland("workspacerules"),
            );
            if let Some(id) = free {
                dispatch(&format!("hl.dsp.focus({{ workspace = {id} }})"));
            }
            free
        }
    };
    let mut missing: Vec<&Part> = vec![];
    for (part, _) in parts.iter().zip(&found).filter(|(_, c)| c.is_none()) {
        if !startable(part) {
            eprintln!("cortetsu-project: {}: no está instalado", part.id);
            continue;
        }
        match launch(part, folder) {
            Ok(()) => missing.push(part),
            Err(error) => eprintln!("cortetsu-project: {}: {error}", part.id),
        }
    }
    let save = |saved: &mut Map<String, Value>, kept: &Map<String, Value>| -> Result<()> {
        saved.insert(key.clone(), Value::Object(kept.clone()));
        atomic(&state, &serde_json::to_vec(saved)?, 0o600)?;
        Ok(())
    };
    // Windows of projects that were closed are not kept for ever.
    let open: Vec<String> = clients.iter().map(identity).collect();
    saved.retain(|_, windows| {
        windows
            .as_object()
            .is_some_and(|w| w.values().any(|v| open.iter().any(|id| v == id)))
    });
    save(&mut saved, &kept)?;
    let until = Instant::now() + WAIT;
    while !missing.is_empty()
        && let Some(events) = &mut events
        && window_changed(events, until)
    {
        let now = hyprland("clients");
        for client in now.as_array().into_iter().flatten() {
            let id = identity(client);
            // An empty window of the editor can take the project instead.
            let reused = same_program(text(&client["class"]), &parts[0].program)
                && names_project(text(&client["title"]), &name);
            if (open.contains(&id) && !reused) || kept.values().any(|taken| taken == &json!(id)) {
                continue;
            }
            let Some(at) = missing
                .iter()
                .position(|part| same_program(text(&client["class"]), &part.program))
            else {
                continue;
            };
            kept.insert(missing.remove(at).id.into(), json!(id));
            if let (Some(target), Some(window)) = (target, selector(client))
                && client["workspace"]["id"].as_i64() != Some(target)
            {
                dispatch(&format!(
                    "hl.dsp.window.move({{ window = {window}, workspace = {target}, follow = false }})"
                ));
            }
        }
        save(&mut saved, &kept)?;
    }
    Ok(0)
}

// --- tmux -----------------------------------------------------------------

/// Sessions of a server that is already running: asking does not start one.
fn sessions() -> Result<Value> {
    let ask = |what: &str, format: &str| -> Vec<Vec<String>> {
        call("tmux", &[what, "-F", format], 2)
            .ok()
            .filter(|output| output.status.success())
            .map(|output| {
                String::from_utf8_lossy(&output.stdout)
                    .lines()
                    .map(|line| line.split('\t').map(str::to_owned).collect())
                    .collect()
            })
            .unwrap_or_default()
    };
    let mut list = ask(
        "list-sessions",
        "#{session_activity}\t#{session_id}\t#{session_windows}\t#{session_path}\t#{session_name}",
    );
    if list.is_empty() {
        return Ok(json!([]));
    }
    list.sort_by(|a, b| b[0].cmp(&a[0]));
    let clients = ask(
        "list-clients",
        "#{client_activity}\t#{session_id}\t#{client_pid}",
    );
    let windows = if clients.is_empty() {
        Value::Null
    } else {
        hyprland("clients")
    };
    let window = |session: &str| {
        let mut here: Vec<&Vec<String>> = clients.iter().filter(|c| c[1] == session).collect();
        here.sort_by(|a, b| b[0].cmp(&a[0]));
        here.iter().find_map(|client| {
            ancestors(client[2].parse().ok()?).iter().find_map(|pid| {
                windows
                    .as_array()?
                    .iter()
                    .find(|window| window["pid"].as_u64() == Some(u64::from(*pid)))
                    .map(|window| text(&window["address"]).to_owned())
            })
        })
    };
    Ok(list
        .iter()
        .filter(|row| row.len() >= 5)
        .map(|row| {
            json!({
                "id": row[1], "name": row[4..].join("\t"), "windows": row[2].parse::<u32>().unwrap_or(0),
                "directory": row[3], "attached": clients.iter().any(|c| c[1] == row[1]), "window": window(&row[1]),
            })
        })
        .collect())
}

pub fn main(args: &[String]) -> Result<i32> {
    match args.iter().map(String::as_str).collect::<Vec<_>>()[..] {
        ["open", request] => open(&serde_json::from_str(request)?).inspect_err(|error| {
            // The launcher is closed by now: nobody else would say it.
            let _ = Command::new("notify-send")
                .args(["-a", "cortetsu", "No se abrió el proyecto"])
                .arg(error.to_string())
                .status();
        }),
        ["plan", request] => {
            emit(&plan(&serde_json::from_str(request)?)?)?;
            Ok(0)
        }
        ["sessions"] => {
            emit(&sessions()?)?;
            Ok(0)
        }
        _ => {
            eprintln!("usage: cortetsu-project open JSON | plan JSON | sessions");
            Ok(2)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_class_is_known_by_the_program_behind_it() {
        for (class, program) in [
            ("Code", "code"),
            ("com.visualstudio.code", "code"),
            ("code-oss", "code-oss"),
            ("codium", "vscodium"),
            ("jetbrains-idea", "intellij-idea-ultimate-edition"),
            ("jetbrains-pycharm", "pycharm-professional"),
            ("com.mitchellh.ghostty", "ghostty"),
            ("brave-browser", "brave-browser"),
            ("firefox", "org.mozilla.firefox"),
        ] {
            assert!(same_program(class, program), "{class} {program}");
        }
        for (class, program) in [
            ("kitty", "code"),
            ("codium", "code"),
            ("", "code"),
            ("org.kde.dolphin", "org.mozilla.firefox"),
            ("tor-browser", "brave-browser"),
        ] {
            assert!(!same_program(class, program), "{class} {program}");
        }
    }

    #[test]
    fn a_title_names_a_project_only_as_a_whole_part() {
        for title in [
            "main.rs - tienda - Visual Studio Code",
            "tienda - Visual Studio Code",
            "● main.rs - tienda (Workspace) - Visual Studio Code",
            "tienda – main.rs",
            "tienda [~/code/tienda] – main.rs",
        ] {
            assert!(names_project(title, "tienda"), "{title}");
        }
        for title in [
            "main.rs - mi-tienda - Visual Studio Code",
            "tienda.rs - otra - Visual Studio Code",
            "",
        ] {
            assert!(!names_project(title, "tienda"), "{title}");
        }
        assert!(names_project("a - mi tienda - Code", "mi tienda"));
    }

    #[test]
    fn a_window_is_taken_only_when_it_can_be_no_other() {
        let window = |address: &str, title: &str| json!({"address": address, "pid": 7, "stableId": address, "class": "Code", "title": title});
        let parts = [Part {
            id: "editor",
            program: "code".into(),
            command: vec![],
        }];
        let one = [
            window("0x1", "a.rs - tienda - Visual Studio Code"),
            window("0x2", "b.rs - otra - Visual Studio Code"),
        ];
        let two = [
            window("0x1", "a.rs - tienda - Visual Studio Code"),
            window("0x3", "c.rs - tienda - Visual Studio Code"),
        ];
        let nothing = Map::new();
        let taken = |clients: &[Value], saved: &Map<String, Value>, sure| {
            found(&parts, clients, saved, "/a/tienda", "tienda", sure)[0]
                .map(|c| text(&c["address"]).to_owned())
        };
        assert_eq!(taken(&one, &nothing, true).as_deref(), Some("0x1"));
        // A name two projects share, and two windows that say the same.
        assert_eq!(taken(&one, &nothing, false), None);
        assert_eq!(taken(&two, &nothing, true), None);
        // The one that was kept is known, whatever the titles say.
        let mut kept = Map::new();
        kept.insert("/a/tienda".into(), json!({"editor": identity(&two[1])}));
        assert_eq!(taken(&two, &kept, false).as_deref(), Some("0x3"));
        // The other project's window is not this one's.
        let mut others = Map::new();
        others.insert("/b/tienda".into(), json!({"editor": identity(&one[0])}));
        assert_eq!(taken(&one, &others, true), None);
    }

    #[test]
    fn the_page_of_a_repository_carries_no_credentials() {
        let page = |remote| page(remote).unwrap_or_default();
        for remote in [
            "git@github.com:yo/tienda.git",
            "https://github.com/yo/tienda.git",
            "https://yo:ghp_secreto@github.com/yo/tienda",
            "ssh://git@github.com:22/yo/tienda.git",
        ] {
            assert_eq!(page(remote), "https://github.com/yo/tienda", "{remote}");
        }
        for remote in [
            "/srv/git/tienda.git",
            "file:///srv/x",
            "../otra",
            "ext::sh -c x",
            "",
        ] {
            assert_eq!(page(remote), "", "{remote}");
        }
    }

    #[test]
    fn the_free_workspace_is_of_the_focused_monitor() {
        let monitors = |focused: &str, active: i64| {
            json!([
                {"name": "eDP-1", "description": "Laptop", "focused": focused == "eDP-1", "activeWorkspace": {"id": if focused == "eDP-1" { active } else { 1 }}},
                {"name": "HDMI-A-1", "description": "Tele", "focused": focused == "HDMI-A-1", "activeWorkspace": {"id": if focused == "HDMI-A-1" { active } else { 11 }}},
            ])
        };
        let workspace = |id: i64, monitor: &str, windows: i64| json!({"id": id, "monitor": monitor, "windows": windows});
        let rules: Value = (1..=20)
            .map(|id| json!({"workspaceString": id.to_string(), "monitor": if id <= 10 { "eDP-1" } else { "desc:Tele" }}))
            .collect();
        let busy = json!([
            workspace(1, "eDP-1", 2),
            workspace(2, "eDP-1", 1),
            workspace(3, "eDP-1", 0),
            workspace(11, "HDMI-A-1", 1)
        ]);
        assert_eq!(
            free_workspace(&monitors("eDP-1", 1), &busy, &rules),
            Some(3)
        );
        assert_eq!(
            free_workspace(&monitors("HDMI-A-1", 11), &busy, &rules),
            Some(12)
        );
        // The one in front, when it is empty.
        assert_eq!(
            free_workspace(&monitors("eDP-1", 7), &busy, &rules),
            Some(7)
        );
        // Without rules: the first that is not on the other monitor.
        assert_eq!(
            free_workspace(&monitors("HDMI-A-1", 11), &busy, &json!([])),
            Some(4)
        );
        // The rules of a monitor that was unplugged are nobody's; its own go first.
        let alone = json!([{"name": "eDP-1", "focused": true, "activeWorkspace": {"id": 1}}]);
        let full: Value = (1..=10).map(|id| workspace(id, "eDP-1", 1)).collect();
        assert_eq!(free_workspace(&alone, &full, &rules), Some(11));
    }
}
