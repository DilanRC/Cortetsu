// Who has the NVIDIA card open, so that what keeps it awake has a name.
//
// Asking the driver wakes the card. This reads only what the kernel already
// knows (`/proc/PID/fd`, the power state and the connectors in sysfs), and
// asks `nvidia-smi` for the memory of each process when the card is awake.
use crate::{hardware, util::*};
use serde_json::{Value, json};
use std::{
    collections::{BTreeMap, BTreeSet},
    fs,
    os::unix::fs::MetadataExt,
    path::Path,
    process::Command,
};

const MAX_USERS: usize = 60;

/// The nodes of the card in /dev/dri, and the monitors it draws.
fn nodes() -> (BTreeSet<String>, Vec<String>) {
    let (mut own, mut displays) = (BTreeSet::new(), vec![]);
    let class = sysfs().join("class/drm");
    for node in children(&class) {
        let name = basename(&node);
        if read(&node.join("device/vendor")).to_lowercase() == "0x10de" {
            own.insert(format!("/dev/dri/{name}"));
        } else if let Some((card, output)) = name.split_once('-')
            && read(&class.join(card).join("device/vendor")).to_lowercase() == "0x10de"
            && read(&node.join("status")) == "connected"
            && read(&node.join("enabled")) == "enabled"
        {
            displays.push(output.to_owned());
        }
    }
    (own, displays)
}

fn opens(process: &Path, nodes: &BTreeSet<String>) -> bool {
    fs::read_dir(process.join("fd"))
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|fd| fs::read_link(fd.path()).ok())
        .any(|target| {
            let target = target.to_string_lossy();
            nodes.contains(target.as_ref())
                || target.strip_prefix("/dev/nvidia").is_some_and(|card| {
                    !card.is_empty() && card.bytes().all(|byte| byte.is_ascii_digit())
                })
        })
}

/// `nvidia-smi pmon`: PID → MiB. Its columns depend on the version.
fn memory(text: &str) -> BTreeMap<u64, Option<u64>> {
    let mut columns: Vec<&str> = vec![];
    let mut all = BTreeMap::new();
    for line in text.lines() {
        if let Some(head) = line.strip_prefix('#') {
            if columns.is_empty() {
                columns = head.split_whitespace().collect();
            }
            continue;
        }
        let fields: Vec<_> = line.split_whitespace().collect();
        let field = |name: &str| fields.get(columns.iter().position(|column| *column == name)?);
        if let Some(pid) = field("pid").and_then(|pid| pid.parse().ok()) {
            all.insert(pid, field("fb").and_then(|fb| fb.parse().ok()));
        }
    }
    all
}

/// The whole name: the kernel cuts `comm` at 15 letters.
fn name(process: &Path) -> String {
    let comm = read(&process.join("comm"));
    let program = fs::read_link(process.join("exe"))
        .map(|exe| basename(&exe))
        .unwrap_or_default();
    let name = if comm.len() >= 15 && program.starts_with(&comm) {
        program
    } else {
        comm
    };
    name.chars().filter(|c| !c.is_control()).collect()
}

pub fn users() -> (Value, i32) {
    let cards = hardware::nvidia_devices();
    let Some(card) = cards
        .iter()
        .find(|card| !hardware::asleep(card))
        .or(cards.first())
    else {
        return (json!({"card": null, "users": []}), 0);
    };
    let (nodes, displays) = nodes();
    let awake = !hardware::asleep(card);
    let held = if awake {
        // Only this one: asking a second card would wake it.
        let slot = card["slot"].as_str().unwrap_or("0");
        run_str(
            "nvidia-smi",
            &["pmon", "-i", slot, "-c", "1", "-s", "m"],
            5.0,
        )
        .map(|output| memory(&output.stdout))
        .unwrap_or_default()
    } else {
        BTreeMap::new()
    };
    let me = nix::unistd::getuid().as_raw();
    let mut users = vec![];
    for process in children(&procfs()) {
        let Ok(pid) = basename(&process).parse::<u64>() else {
            continue;
        };
        let mine = fs::metadata(&process).is_ok_and(|about| about.uid() == me);
        // Those of others do not say what they open; the driver does.
        if !held.contains_key(&pid) && !(mine && opens(&process, &nodes)) {
            continue;
        }
        users.push(json!({
            "pid": pid,
            "name": name(&process),
            "mine": mine,
            "start_ticks": mine.then(|| cortetsu_signal::start_ticks(pid as i32)).flatten(),
            "vram_mib": held.get(&pid).copied().flatten(),
        }));
    }
    users.sort_by_key(|user| {
        (
            std::cmp::Reverse(user["vram_mib"].as_u64()),
            user["pid"].as_u64(),
        )
    });
    users.truncate(MAX_USERS);
    (
        json!({"card": card["name"], "status": card["status"], "displays": displays, "users": users}),
        0,
    )
}

/// Asks Ollama to drop the models it keeps in memory. It loads them again when
/// somebody uses them. Never starts it.
pub fn free_ollama() -> (Value, i32) {
    let alive = children(&procfs())
        .iter()
        .any(|process| read(&process.join("comm")) == "ollama");
    let ask = |args: &[&str]| {
        let mut command = Command::new("ollama");
        command.args(args).env("NO_COLOR", "1");
        run_command(command, 15.0)
    };
    let list = match alive.then(|| ask(&["ps"])) {
        None => return (json!({"outcome": "none", "models": []}), 0),
        Some(Err(error)) => return (json!({"outcome": "failed", "detail": error}), 1),
        Some(Ok(output)) if output.code != 0 => {
            return (json!({"outcome": "failed", "detail": output.detail()}), 1);
        }
        Some(Ok(output)) => output.stdout,
    };
    let models: Vec<_> = list
        .lines()
        .skip(1)
        .filter_map(|line| line.split_whitespace().next())
        .filter(|model| !model.starts_with('-'))
        .collect();
    for model in &models {
        match ask(&["stop", model]) {
            Ok(output) if output.code == 0 => {}
            Ok(output) => return (json!({"outcome": "failed", "detail": output.detail()}), 1),
            Err(error) => return (json!({"outcome": "failed", "detail": error}), 1),
        }
    }
    (
        json!({"outcome": if models.is_empty() { "none" } else { "ok" }, "models": models}),
        0,
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_memory_is_read_by_the_name_of_its_column() {
        let text = "# gpu         pid   type     fb   ccpm    command \n# Idx           #    C/G     MB     MB    name \n    0       1234     G     12      0    Hyprland\n    0       77     C     900      0    python3\n    0       9     G     -      -    raro\n    0          -     -      -      -    -\n";
        assert_eq!(
            memory(text),
            BTreeMap::from([(1234, Some(12)), (77, Some(900)), (9, None)])
        );
        assert_eq!(
            memory("# gpu pid command fb\n 0 5 x 7\n"),
            BTreeMap::from([(5, Some(7))])
        );
        assert!(memory("No devices were found\n").is_empty());
    }
}
