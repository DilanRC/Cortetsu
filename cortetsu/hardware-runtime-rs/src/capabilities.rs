// What this machine can do for the shell, and what is missing for the rest:
// the program, the D-Bus name it announces, the permission, and when it was
// looked at. Asking the bus who is there starts nobody and wakes no device.
use crate::{hardware, util::*};
use serde_json::{Value, json};
use std::{collections::BTreeMap, fs::OpenOptions, path::Path};

struct Capability {
    id: &'static str,
    /// Any of them is the package.
    programs: &'static [&'static str],
    user_bus: bool,
    names: &'static [&'static str],
    unit: &'static str,
    /// The polkit action the shell needs, asked without a dialog.
    action: &'static str,
}

const ALL: [Capability; 8] = [
    Capability {
        id: "power-profiles",
        programs: &["powerprofilesctl", "tuned-adm"],
        user_bus: false,
        names: &[
            "org.freedesktop.UPower.PowerProfiles",
            "net.hadess.PowerProfiles",
        ],
        unit: "power-profiles-daemon.service",
        action: "org.freedesktop.UPower.PowerProfiles.switch-profile",
    },
    Capability {
        id: "battery",
        programs: &["upower"],
        user_bus: false,
        names: &["org.freedesktop.UPower"],
        unit: "upower.service",
        action: "",
    },
    Capability {
        id: "volumes",
        programs: &["udisksctl"],
        user_bus: false,
        names: &["org.freedesktop.UDisks2"],
        unit: "udisks2.service",
        action: "org.freedesktop.udisks2.filesystem-mount",
    },
    Capability {
        id: "network",
        programs: &["nmcli"],
        user_bus: false,
        names: &["org.freedesktop.NetworkManager"],
        unit: "NetworkManager.service",
        action: "org.freedesktop.NetworkManager.network-control",
    },
    Capability {
        id: "bluetooth",
        programs: &["bluetoothctl"],
        user_bus: false,
        names: &["org.bluez"],
        unit: "bluetooth.service",
        action: "",
    },
    Capability {
        id: "game-mode",
        programs: &["gamemoded"],
        user_bus: true,
        names: &["com.feralinteractive.GameMode"],
        unit: "gamemoded.service",
        action: "",
    },
    Capability {
        id: "external-brightness",
        programs: &["ddcutil"],
        user_bus: false,
        names: &[],
        unit: "",
        action: "",
    },
    Capability {
        id: "nvidia",
        programs: &["nvidia-smi"],
        user_bus: false,
        names: &[],
        unit: "",
        action: "",
    },
];

/// Every name of a bus and whether somebody has it now. `None`: the bus did
/// not answer, which is not the same as nobody being there.
fn bus(user: bool) -> Option<BTreeMap<String, bool>> {
    let scope = if user { "--user" } else { "--system" };
    let out = run_str("busctl", &[scope, "list", "--json=short"], 3.0).ok()?;
    let rows: Value = serde_json::from_str(&out.stdout).ok()?;
    Some(
        rows.as_array()?
            .iter()
            .map(|row| (text(row, "name", ""), row["pid"].is_number()))
            .collect(),
    )
}

/// pkcheck: 0 yes, 1 no, 2 after a password, 3 the person cancelled.
fn authorized(action: &str) -> Option<bool> {
    let me = std::process::id().to_string();
    let out = run_str("pkcheck", &["--action-id", action, "--process", &me], 3.0).ok()?;
    match out.code {
        0 | 2 => Some(true),
        1 => Some(false),
        _ => None,
    }
}

fn i2c() -> Option<bool> {
    let buses: Vec<_> = children(Path::new("/dev"))
        .into_iter()
        .filter(|path| basename(path).starts_with("i2c-"))
        .collect();
    // Opening the node talks to nobody: a monitor is asked with an ioctl.
    (!buses.is_empty()).then(|| {
        buses
            .iter()
            .any(|path| OpenOptions::new().read(true).write(true).open(path).is_ok())
    })
}

/// "ready", "on-demand" (starts when asked), "stopped", "denied", "asleep",
/// "absent" or "unknown".
fn state(
    capability: &Capability,
    installed: bool,
    names: Option<&BTreeMap<String, bool>>,
    allowed: impl Fn(&str) -> Option<bool>,
) -> &'static str {
    let Some(names) = names else {
        return if installed { "unknown" } else { "absent" };
    };
    let owned = capability
        .names
        .iter()
        .any(|name| names.get(*name) == Some(&true));
    let offered = capability
        .names
        .iter()
        .any(|name| names.contains_key(*name));
    if !owned && !offered {
        return if installed { "stopped" } else { "absent" };
    }
    if !capability.action.is_empty() {
        match allowed(capability.action) {
            Some(false) => return "denied",
            None => return "unknown",
            Some(true) => {}
        }
    }
    if owned { "ready" } else { "on-demand" }
}

pub fn probe() -> (Value, i32) {
    let (system, user) = (bus(false), bus(true));
    let rows: Vec<Value> = ALL
        .iter()
        .map(|capability| {
            let program = capability.programs.iter().find(|name| which(name).is_some());
            let state = match capability.id {
                "external-brightness" => match (program, i2c()) {
                    (None, _) => "absent",
                    (_, None) => "stopped",
                    (_, Some(false)) => "denied",
                    (_, Some(true)) => "ready",
                },
                // Its driver is not asked: that would wake the card.
                "nvidia" => match hardware::nvidia_status().as_deref() {
                    None => "absent",
                    Some("suspended" | "suspending") => "asleep",
                    Some(_) if program.is_none() => "stopped",
                    Some(_) => "ready",
                },
                _ => state(
                    capability,
                    program.is_some(),
                    if capability.user_bus { &user } else { &system }.as_ref(),
                    authorized,
                ),
            };
            json!({"id": capability.id, "state": state, "program": program, "interface": capability.names.first(),
                "unit": capability.unit, "user_unit": capability.user_bus, "action": capability.action})
        })
        .collect();
    (
        json!({"capabilities": rows, "time": now(), "simulated": hardware::simulated()}),
        0,
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn what_is_missing_is_told_apart() {
        let volumes = &ALL[2];
        let bus = |rows: &[(&str, bool)]| {
            Some(
                rows.iter()
                    .map(|(name, on)| ((*name).to_owned(), *on))
                    .collect::<BTreeMap<_, _>>(),
            )
        };
        let yes = |_: &str| Some(true);
        let name = "org.freedesktop.UDisks2";
        // The package without its service, and the service without permission.
        assert_eq!(state(volumes, true, bus(&[]).as_ref(), yes), "stopped");
        assert_eq!(
            state(volumes, true, bus(&[(name, true)]).as_ref(), |_| Some(
                false
            )),
            "denied"
        );
        assert_eq!(
            state(volumes, true, bus(&[(name, true)]).as_ref(), yes),
            "ready"
        );
        assert_eq!(
            state(volumes, true, bus(&[(name, false)]).as_ref(), yes),
            "on-demand"
        );
        assert_eq!(state(volumes, false, bus(&[]).as_ref(), yes), "absent");
        // Not asked is not absent.
        assert_eq!(state(volumes, true, None, yes), "unknown");
        assert_eq!(
            state(volumes, true, bus(&[(name, true)]).as_ref(), |_| None),
            "unknown"
        );
    }
}
