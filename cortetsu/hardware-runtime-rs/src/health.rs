// F5 H-2: disk health and failed systemd units for the Hardware Center's
// health banner. Nothing here needs root and nothing changes system state.
//
// Disks: UDisks2 on the system bus (through `busctl`, which every systemd
// machine has; no D-Bus client crate). `NVMe.Controller` properties and
// `SmartGetAttributes` are readable by the active user without polkit on this
// machine, and `Drive.Ata` carries SmartFailing for SATA. `SmartUpdate` and
// self-tests are never called: they need authorisation and spin the drive.
// When UDisks2 or busctl is missing, an NVMe controller still reports its
// temperature and the device's own limits from hwmon.
//
// Units: `systemctl --failed --output=json`, system and `--user`.
//
// Both classifiers are pure (parsed JSON in, JSON out) so the cases that
// matter are tested with captured output; the commands only fetch.
use crate::util::*;
use regex::Regex;
use serde_json::{Map, Value, json};
use std::{collections::BTreeSet, path::Path, sync::LazyLock};

const UDISKS: &str = "org.freedesktop.UDisks2";
const DRIVE_PREFIX: &str = "/org/freedesktop/UDisks2/drives/";
const NVME_IFACE: &str = "org.freedesktop.UDisks2.NVMe.Controller";
const ATA_IFACE: &str = "org.freedesktop.UDisks2.Drive.Ata";
const DRIVE_IFACE: &str = "org.freedesktop.UDisks2.Drive";

// Wear at which the drive is close to its rated endurance.
pub const WEAR_WARNING_PCT: u64 = 90;
pub const WEAR_CRITICAL_PCT: u64 = 100;
const MAX_UNITS_PER_SCOPE: usize = 50;
// SmartUpdated older than this (or 0) is not a current reading.
pub const SMART_STALE_SECS: f64 = 7.0 * 86400.0;
// The whole probe, as owner.rs does for its requests.
const PROBE_DEADLINE_MS: u64 = 20_000;

static DRIVE_ID: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"^[A-Za-z0-9_]+$").unwrap());
// What journalctl -u receives: systemd's own unit-name alphabet, never a
// leading dash, always a known suffix.
static UNIT_NAME: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"^[A-Za-z0-9_:.@\\][A-Za-z0-9_:.@\\-]{0,254}\.(service|socket|timer|mount|automount|swap|target|path|device)$",
    )
    .unwrap()
});
// Transient or per-launch units whose failure is an app that crashed or a
// one-off command, not a service of the machine:
//   run-r1a2b.service / run-u12.scope   systemd-run
//   app-*.service / app-*.scope         applications started by the session
//   *.scope                             sessions, terminals, `systemd-run --scope`
//   dbus-:1.2-org.x@0.service           D-Bus broker activations
static NOISY_UNIT: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"^(run-[ru][0-9a-f]+\.(service|scope|timer)|app-.+\.(service|scope)|.+\.scope|dbus-:.+@\d+\.service)$").unwrap()
});

// ---- busctl ----

// `busctl --json=short` wraps every value as {"type":..,"data":..}. Flatten a
// dictionary reply (a{sv}) into plain key -> value.
pub fn flatten_dict(reply: &Value) -> Map<String, Value> {
    let mut out = Map::new();
    if let Some(dict) = reply
        .get("data")
        .and_then(|d| d.get(0))
        .and_then(Value::as_object)
    {
        for (key, wrapped) in dict {
            out.insert(
                key.clone(),
                wrapped.get("data").cloned().unwrap_or(Value::Null),
            );
        }
    }
    out
}
fn busctl(args: &[&str]) -> Result<Value> {
    let mut all = vec!["--system", "--json=short"];
    all.extend_from_slice(args);
    let o = run_str("busctl", &all, 15.0)?;
    if o.code != 0 {
        return Err(o.detail());
    }
    serde_json::from_str(&o.stdout).map_err(|e| format!("busctl: {e}"))
}
fn drive_paths() -> Result<Vec<String>> {
    let o = run_str("busctl", &["--system", "--list", "tree", UDISKS], 15.0)?;
    if o.code != 0 {
        return Err(o.detail());
    }
    Ok(o.stdout
        .lines()
        .map(str::trim)
        .filter(|p| {
            p.strip_prefix(DRIVE_PREFIX)
                .is_some_and(|id| DRIVE_ID.is_match(id))
        })
        .map(String::from)
        .collect())
}
fn properties(path: &str, iface: &str) -> Option<Map<String, Value>> {
    busctl(&[
        "call",
        UDISKS,
        path,
        "org.freedesktop.DBus.Properties",
        "GetAll",
        "s",
        iface,
    ])
    .ok()
    .map(|v| flatten_dict(&v))
    // An interface the drive does not implement is an error; one that answers
    // with nothing is not a controller either. Only a non-empty answer says
    // "this drive is an NVMe / ATA one".
    .filter(|m| !m.is_empty())
}

// ---- disks ----

fn kelvin_to_c(kelvin: f64) -> f64 {
    // Hundredths: hwmon reads millidegrees, and a limit rounded coarser than
    // the reading would let a drive sit on its own limit unflagged.
    ((kelvin - 273.15) * 100.0).round() / 100.0
}
fn alert(kind: &str, severity: &str, value: Value, limit: Option<f64>) -> Value {
    json!({"kind": kind, "severity": severity, "value": value, "limit": limit})
}
fn rank(severity: &str) -> u8 {
    match severity {
        "critical" => 2,
        "warning" => 1,
        _ => 0,
    }
}
fn worst(alerts: &[Value]) -> &'static str {
    match alerts
        .iter()
        .map(|a| rank(a["severity"].as_str().unwrap_or("")))
        .max()
        .unwrap_or(0)
    {
        2 => "critical",
        1 => "warning",
        _ => "ok",
    }
}
fn get_u(map: &Map<String, Value>, key: &str) -> Option<u64> {
    map.get(key).and_then(Value::as_u64)
}
fn get_f(map: &Map<String, Value>, key: &str) -> Option<f64> {
    map.get(key).and_then(Value::as_f64)
}

// A counter that only grows over the drive's life (media errors, bad
// sectors). The first non-zero value seen warns once; after that it is
// information until it rises again. `prev` is the last value this user saw.
// "info" is not a level the banner shows: it is kept for the record.
pub fn lifetime_alert(kind: &str, value: u64, prev: Option<u64>) -> Option<Value> {
    if value == 0 {
        return None;
    }
    let severity = if prev.is_none_or(|p| value > p) {
        "warning"
    } else {
        "info"
    };
    Some(alert(
        kind,
        severity,
        json!(value),
        Some(prev.unwrap_or(0) as f64),
    ))
}
// 0 or older than a week: SMART has not been read, whatever it last said.
pub fn smart_stale(updated: Option<u64>, now: f64) -> bool {
    updated.is_none_or(|u| u == 0 || now - u as f64 > SMART_STALE_SECS)
}

// What hwmon says about one NVMe controller: the live temperature and the
// limits the device itself declares, in degrees Celsius.
#[derive(Default, Clone, Debug)]
pub struct Hwmon {
    pub temp_c: Option<f64>,
    pub warn_c: Option<f64>,
    pub crit_c: Option<f64>,
}

// NVMe: critical warning bits, wear, media errors and temperature against the
// device's own thresholds. `props` is NVMe.Controller, `attrs` the reply of
// SmartGetAttributes when it could be read.
pub fn classify_nvme(
    props: &Map<String, Value>,
    attrs: Option<&Map<String, Value>>,
    hwmon: Option<&Hwmon>,
    prev_media_errors: Option<u64>,
    now: f64,
) -> Value {
    let mut alerts = vec![];
    let warnings: Vec<String> = props
        .get("SmartCriticalWarning")
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(String::from)
                .collect()
        })
        .unwrap_or_default();
    if !warnings.is_empty() {
        alerts.push(alert("smart-warning", "critical", json!(warnings), None));
    }
    let percent_used = attrs.and_then(|a| get_u(a, "percent_used"));
    if let Some(used) = percent_used {
        if used >= WEAR_CRITICAL_PCT {
            alerts.push(alert(
                "wear",
                "critical",
                json!(used),
                Some(WEAR_CRITICAL_PCT as f64),
            ));
        } else if used >= WEAR_WARNING_PCT {
            alerts.push(alert(
                "wear",
                "warning",
                json!(used),
                Some(WEAR_WARNING_PCT as f64),
            ));
        }
    }
    let media_errors = attrs.and_then(|a| get_u(a, "media_errors"));
    if let Some(a) = media_errors.and_then(|n| lifetime_alert("media-errors", n, prev_media_errors))
    {
        alerts.push(a);
    }
    // hwmon is live and free; SmartTemperature is as old as SmartUpdated.
    let temperature_c = hwmon.and_then(|h| h.temp_c).or_else(|| {
        get_u(props, "SmartTemperature")
            .filter(|k| *k > 0)
            .map(|k| kelvin_to_c(k as f64))
    });
    // 0 means "not reported" in the NVMe identify data.
    let kelvin = |key: &str| {
        attrs
            .and_then(|a| get_u(a, key))
            .filter(|k| *k > 0)
            .map(|k| kelvin_to_c(k as f64))
    };
    let warn = kelvin("wctemp").or_else(|| hwmon.and_then(|h| h.warn_c));
    let crit = kelvin("cctemp").or_else(|| hwmon.and_then(|h| h.crit_c));
    if let Some(temp) = temperature_c {
        if crit.is_some_and(|c| temp >= c) {
            alerts.push(alert("temperature", "critical", json!(temp), crit));
        } else if warn.is_some_and(|w| temp >= w) {
            alerts.push(alert("temperature", "warning", json!(temp), warn));
        }
    }
    let severity = worst(&alerts);
    let updated = get_u(props, "SmartUpdated");
    json!({
        "kind": "nvme",
        "smart_updated": updated,
        // Without UDisks2 there is no SMART claim to be stale.
        "smart_stale": !props.is_empty() && smart_stale(updated, now),
        "severity": severity,
        "alerts": alerts,
        "temperature_c": temperature_c,
        "percent_used": percent_used,
        "media_errors": media_errors,
        "power_on_hours": get_u(props, "SmartPowerOnHours"),
        "source": if attrs.is_some() { "udisks" } else if props.is_empty() { "hwmon" } else { "udisks-properties" },
    })
}

// SATA/ATA through UDisks2's own SMART verdict. It publishes no temperature
// limit for ATA, so temperature raises nothing here.
pub fn classify_ata(props: &Map<String, Value>, prev_bad_sectors: Option<u64>, now: f64) -> Value {
    let mut alerts = vec![];
    let supported = props.get("SmartSupported").and_then(Value::as_bool) == Some(true);
    let enabled = props.get("SmartEnabled").and_then(Value::as_bool) == Some(true);
    let failing = props.get("SmartFailing").and_then(Value::as_bool) == Some(true);
    let attributes = get_u(props, "SmartNumAttributesFailing")
        .or_else(|| get_f(props, "SmartNumAttributesFailing").map(|f| f as u64))
        .unwrap_or(0);
    let bad_sectors = props
        .get("SmartNumBadSectors")
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0) as u64;
    if supported && enabled {
        if failing || attributes > 0 {
            alerts.push(alert(
                "smart-failing",
                "critical",
                json!(attributes.max(u64::from(failing))),
                None,
            ));
        }
        if let Some(a) = lifetime_alert("bad-sectors", bad_sectors, prev_bad_sectors) {
            alerts.push(a);
        }
    }
    let severity = worst(&alerts);
    let updated = get_u(props, "SmartUpdated");
    json!({
        "kind": "ata",
        "smart_updated": updated,
        "smart_stale": supported && enabled && smart_stale(updated, now),
        "bad_sectors": bad_sectors,
        "severity": severity,
        "alerts": alerts,
        "temperature_c": get_f(props, "SmartTemperature").filter(|k| *k > 0.0).map(kelvin_to_c),
        "percent_used": Value::Null,
        "media_errors": Value::Null,
        "power_on_hours": get_u(props, "SmartPowerOnHours"),
        "source": if supported && enabled { "udisks" } else { "no-smart" },
    })
}

fn read_hwmon(controller: &Path) -> Hwmon {
    let mut out = Hwmon::default();
    let Some(dir) = children(controller)
        .into_iter()
        .find(|p| basename(p).starts_with("hwmon"))
    else {
        return out;
    };
    let milli = |name: &str| number(&dir.join(name), 1000.0);
    out.temp_c = milli("temp1_input");
    // A limit of 0 is "not declared", not "flag everything".
    out.warn_c = milli("temp1_max").filter(|c| *c > 0.0);
    out.crit_c = milli("temp1_crit").filter(|c| *c > 0.0);
    out
}
fn nvme_controllers() -> Vec<std::path::PathBuf> {
    children(&sysfs().join("class/nvme"))
        .into_iter()
        .filter(|p| basename(p).starts_with("nvme"))
        .collect()
}
fn with_identity(mut disk: Value, id: &str, drive: &Map<String, Value>) -> Value {
    let model = drive
        .get("Model")
        .and_then(Value::as_str)
        .unwrap_or("")
        .trim();
    disk["id"] = json!(id);
    disk["model"] = json!(model);
    disk["size_bytes"] = drive.get("Size").cloned().unwrap_or(Value::Null);
    disk
}

// The last lifetime counters this user was told about, per drive. State, not
// configuration: it lives under XDG_STATE_HOME.
fn state_path() -> std::path::PathBuf {
    state_home().join("cortetsu/hardware-health.json")
}
fn seen(state: &Value, id: &str, key: &str) -> Option<u64> {
    state["disks"][id][key].as_u64()
}
fn remember(state: &mut Value, id: &str, key: &str, value: Option<u64>) {
    if let Some(v) = value {
        state["disks"][id][key] = json!(v);
    }
}
// The controller a UDisks2 drive is. By serial when both sides have one;
// otherwise by the controller name UDisks2 puts last in SortKey
// ("00coldplug/00fixed/nvme0"), so a drive that reports no serial is not
// listed a second time from hwmon.
fn find_controller<'a>(
    controllers: &'a [std::path::PathBuf],
    drive: &Map<String, Value>,
) -> Option<&'a std::path::PathBuf> {
    let text = |key: &str| drive.get(key).and_then(Value::as_str).unwrap_or("").trim();
    let serial = text("Serial");
    if !serial.is_empty()
        && let Some(c) = controllers
            .iter()
            .find(|c| read(&c.join("serial")).trim() == serial)
    {
        return Some(c);
    }
    let name = text("SortKey").rsplit('/').next().unwrap_or("");
    controllers
        .iter()
        .find(|c| !name.is_empty() && basename(c) == name)
}

fn collect_disks(errors: &mut Map<String, Value>, state: &mut Value) -> Vec<Value> {
    let controllers = nvme_controllers();
    let mut seen_controllers: BTreeSet<String> = BTreeSet::new();
    let mut disks = vec![];
    let now = now();
    match drive_paths() {
        Err(e) => {
            errors.insert("disks".into(), json!(format!("udisks2: {e}")));
        }
        Ok(paths) => {
            for path in paths {
                let id = path.trim_start_matches(DRIVE_PREFIX).to_string();
                let drive = properties(&path, DRIVE_IFACE).unwrap_or_default();
                if let Some(first) = properties(&path, NVME_IFACE) {
                    let controller = find_controller(&controllers, &drive);
                    if let Some(c) = controller {
                        seen_controllers.insert(basename(c));
                    }
                    let hwmon = controller.map(|c| read_hwmon(c));
                    // The live read first: it refreshes SmartUpdated, which the
                    // properties then report.
                    let attrs = busctl(&[
                        "call",
                        UDISKS,
                        &path,
                        NVME_IFACE,
                        "SmartGetAttributes",
                        "a{sv}",
                        "0",
                    ])
                    .ok()
                    .map(|v| flatten_dict(&v))
                    .filter(|a| !a.is_empty());
                    let props = properties(&path, NVME_IFACE).unwrap_or(first);
                    let mut disk = classify_nvme(
                        &props,
                        attrs.as_ref(),
                        hwmon.as_ref(),
                        seen(state, &id, "media_errors"),
                        now,
                    );
                    disk["partial"] = json!(attrs.is_none());
                    remember(state, &id, "media_errors", disk["media_errors"].as_u64());
                    disks.push(with_identity(disk, &id, &drive));
                } else if let Some(props) = properties(&path, ATA_IFACE) {
                    let disk = classify_ata(&props, seen(state, &id, "bad_sectors"), now);
                    remember(state, &id, "bad_sectors", disk["bad_sectors"].as_u64());
                    disks.push(with_identity(disk, &id, &drive));
                }
                // Anything else (a USB stick, a card reader) has no SMART.
            }
        }
    }
    // An NVMe controller UDisks2 did not describe still has hwmon.
    for c in controllers {
        let name = basename(&c);
        if seen_controllers.contains(&name) {
            continue;
        }
        let hwmon = read_hwmon(&c);
        if hwmon.temp_c.is_none() {
            continue;
        }
        let mut disk = classify_nvme(&Map::new(), None, Some(&hwmon), None, now);
        disk["id"] = json!(name);
        disk["model"] = json!(read(&c.join("model")).trim());
        disk["size_bytes"] = Value::Null;
        disk["partial"] = json!(true);
        disks.push(disk);
    }
    disks
}

// ---- units ----

// `systemctl --failed --output=json` for one scope -> (failed units, how many
// transient ones were left out). Anything that is not an array of objects is
// an error, never an empty list: "0 failed" must mean systemd said so.
pub fn classify_units(stdout: &str, scope: &str) -> Result<(Vec<Value>, usize)> {
    let parsed: Value =
        serde_json::from_str(stdout.trim()).map_err(|e| format!("systemctl: {e}"))?;
    let list = parsed
        .as_array()
        .ok_or_else(|| "systemctl: unexpected output".to_string())?;
    let mut units = vec![];
    let mut ignored = 0;
    for entry in list {
        let name = entry.get("unit").and_then(Value::as_str).unwrap_or("");
        let failed = entry.get("active").and_then(Value::as_str) == Some("failed")
            || entry.get("sub").and_then(Value::as_str) == Some("failed");
        if !failed {
            continue;
        }
        if NOISY_UNIT.is_match(name) {
            ignored += 1;
            continue;
        }
        if !UNIT_NAME.is_match(name) {
            continue;
        }
        units.push(json!({
            "unit": name,
            "description": entry.get("description").and_then(Value::as_str).unwrap_or("").trim(),
            "scope": scope,
        }));
    }
    units.sort_by(|a, b| a["unit"].as_str().cmp(&b["unit"].as_str()));
    units.truncate(MAX_UNITS_PER_SCOPE);
    Ok((units, ignored))
}

fn failed_units(scope: &str, errors: &mut Map<String, Value>) -> (Vec<Value>, usize) {
    let mut args = vec!["--failed", "--output=json", "--no-pager"];
    if scope == "user" {
        args.insert(0, "--user");
    }
    let result = run_str("systemctl", &args, 15.0).and_then(|o| {
        if o.code == 0 {
            classify_units(&o.stdout, scope)
        } else {
            Err(format!("systemctl: {}", o.detail()))
        }
    });
    match result {
        Ok(r) => r,
        Err(e) => {
            errors.insert(format!("units_{scope}"), json!(e));
            (vec![], 0)
        }
    }
}

pub fn probe() -> (Value, i32) {
    // One budget for every command below: a hung bus ends the probe with
    // errors, not with a process that outlives the page.
    set_deadline(
        std::env::var("CORTETSU_HEALTH_DEADLINE_MS")
            .ok()
            .and_then(|v| v.parse().ok())
            .unwrap_or(PROBE_DEADLINE_MS),
    );
    let mut errors = Map::new();
    let path = state_path();
    let before = json_file(&path, json!({}));
    let mut state = before.clone();
    let disks = collect_disks(&mut errors, &mut state);
    if state != before {
        if let Some(dir) = path.parent() {
            let _ = std::fs::create_dir_all(dir);
        }
        if let Err(e) = atomic_json(&path, &state) {
            errors.insert("state".into(), json!(e));
        }
    }
    let (system, ignored_system) = failed_units("system", &mut errors);
    let (user, ignored_user) = failed_units("user", &mut errors);
    (
        json!({
            "time": now(),
            "disks": disks,
            "units": {"system": system, "user": user, "ignored": ignored_system + ignored_user},
            "errors": errors,
        }),
        0,
    )
}
