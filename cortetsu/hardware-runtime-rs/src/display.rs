use crate::util::*;
use regex::Regex;
use serde_json::{Map, Value, json};
use sha2::{Digest, Sha256};
use std::{
    collections::{BTreeSet, HashMap},
    fs,
    os::unix::process::CommandExt,
    path::PathBuf,
    process::{Command, Stdio},
    thread,
    time::Duration,
};
const MARKER: &str = "-- CORTETSU_DISPLAY_MANAGED";
const BEGIN: &str = "-- CORTETSU_WORKSPACE_POLICY_BEGIN";
const END: &str = "-- CORTETSU_WORKSPACE_POLICY_END";
const ALLOWED_CM: [&str; 9] = [
    "auto", "srgb", "dcip3", "dp3", "adobe", "wide", "edid", "hdr", "hdredid",
];
fn cfg() -> PathBuf {
    home().join(".config/hypr/hypr-user.lua")
}
fn saved() -> PathBuf {
    home().join(".config/cortetsu/display-persisted.json")
}
fn workspace_state() -> PathBuf {
    home().join(".config/cortetsu/display-workspaces.json")
}
fn preview_state() -> PathBuf {
    runtime().join("cortetsu-display-preview.json")
}
fn command_lock() -> Result<fs::File> {
    lock(&runtime().join("cortetsu-display.lock"))
}
fn depth(m: &Value) -> i64 {
    let fmt = crate::util::text(m, "current_format", "").to_uppercase();
    if fmt.contains("2101010") || fmt.contains("101010") {
        10
    } else {
        8
    }
}
fn monitors(v: &Value) -> Vec<Value> {
    v["hyprland"].as_array().cloned().unwrap_or_default()
}
#[derive(Clone)]
struct Block {
    start: usize,
    end: usize,
    name: String,
    text: String,
    marker: Option<usize>,
}
fn blocks(text: &str) -> Vec<Block> {
    let mut out = vec![];
    let needle = "hl.monitor({";
    let mut pos = 0;
    let re = Regex::new(r#"(?m)^\s*output\s*=\s*"([^"]+)"\s*,?"#).unwrap();
    while let Some(offset) = text[pos..].find(needle) {
        let start = pos + offset;
        let mut nesting = 0;
        let mut quote = None;
        let mut escaped = false;
        let mut end = None;
        for (i, c) in text[start..].char_indices() {
            if let Some(q) = quote {
                if escaped {
                    escaped = false
                } else if c == '\\' {
                    escaped = true
                } else if c == q {
                    quote = None
                }
                continue;
            }
            if c == '"' || c == '\'' {
                quote = Some(c);
                continue;
            }
            if c == '{' {
                nesting += 1
            } else if c == '}' {
                nesting -= 1;
                if nesting == 0 {
                    if let Some(close) = text[start + i..].find(')') {
                        end = Some(start + i + close + 1)
                    }
                    break;
                }
            }
        }
        let Some(end) = end else { break };
        let body = &text[start..end];
        if let Some(c) = re.captures(body) {
            let marker = text[..start]
                .rfind(MARKER)
                .filter(|i| text[*i + MARKER.len()..start].trim().is_empty());
            out.push(Block {
                start,
                end,
                name: c[1].into(),
                text: body.into(),
                marker,
            });
        }
        pos = end;
    }
    out
}
fn configured() -> HashMap<String, Value> {
    let mut out = HashMap::new();
    let re_cm = Regex::new(r#"(?m)^\s*cm\s*=\s*"([^"]+)"\s*,?"#).unwrap();
    let re_position = Regex::new(r#"(?m)^\s*position\s*=\s*"(-?\d+)x(-?\d+)"\s*,?"#).unwrap();
    for b in blocks(&fs::read_to_string(cfg()).unwrap_or_default()) {
        let mut m = Map::new();
        for key in ["bitdepth", "vrr"] {
            let re = Regex::new(&format!(r"(?m)^\s*{key}\s*=\s*(\d+)\s*,?")).unwrap();
            if let Some(c) = re.captures(&b.text)
                && let Ok(n) = c[1].parse::<i64>()
            {
                m.insert(key.into(), json!(n));
            }
        }
        if let Some(c) = re_cm.captures(&b.text) {
            m.insert("cm".into(), json!(&c[1]));
        }
        if let Some(c) = re_position.captures(&b.text)
            && let (Ok(x), Ok(y)) = (c[1].parse::<i64>(), c[2].parse::<i64>())
        {
            m.insert("position".into(), json!([x, y]));
        }
        out.insert(b.name, Value::Object(m));
    }
    out
}
// Hyprland 0.57 reports `mirrorOf` as the id of the source output ("none" when
// the output does not mirror), while the `mirror` rule key takes its name.
fn mirror_source(listing: &[Value], m: &Value) -> String {
    let id = match &m["mirrorOf"] {
        Value::String(s) => s.trim().to_string(),
        Value::Number(n) => n.to_string(),
        _ => String::new(),
    };
    if id.is_empty() || id == "none" || id == "-1" {
        return String::new();
    }
    listing
        .iter()
        .find(|o| match &o["id"] {
            Value::Number(n) => n.to_string() == id,
            Value::String(s) => *s == id,
            _ => false,
        })
        .map(|o| crate::util::text(o, "name", ""))
        .unwrap_or_default()
}
// A mirroring output reports the position of its source, not the one in its
// rule. execute() keeps the rule position here so the probe, and with it the
// next proposal and a later «stop duplicating», still know where the output
// goes back to. Runtime state: it does not outlive the Hyprland session.
fn mirror_state() -> PathBuf {
    runtime().join("cortetsu-display-mirror.json")
}
// Where the rule of a duplicating output puts it: what execute() kept, else the
// `position` of its block in hypr-user.lua (after a session restart there is no
// kept state, but a saved duplicate has its position in the file). Pure.
fn kept_position(
    state: &Value,
    configs: &HashMap<String, Value>,
    name: &str,
    mirror: &str,
) -> Option<(Value, Value)> {
    let kept = &state["outputs"][name];
    if state.get("instance").is_none_or(|i| i == &session()) && kept["mirror"] == mirror {
        return Some((kept["x"].clone(), kept["y"].clone()));
    }
    let at = configs.get(name)?["position"].as_array()?;
    Some((at.first()?.clone(), at.get(1)?.clone()))
}
// Runs after lid_overlay: an output the lid turned off already carries its own
// saved rule position and is left alone.
fn mirror_overlay(outputs: &mut [Value], state: &Value, configs: &HashMap<String, Value>) {
    for m in outputs.iter_mut().filter(|m| m["disabled_by_lid"] != true) {
        let mirror = crate::util::text(m, "mirror_of", "");
        if mirror.is_empty() {
            continue;
        }
        if let Some((x, y)) =
            kept_position(state, configs, &crate::util::text(m, "name", ""), &mirror)
        {
            m["x"] = x;
            m["y"] = y;
        }
    }
}
// Keeps what earlier plans remembered for outputs this plan does not name (a
// partial candidate must not forget a live duplicate); an output it names is
// set or dropped. A write that fails is an error: the preview then reverts.
fn remember_mirrors(plan: &Value) -> Result<()> {
    let old = json_file(&mirror_state(), json!({}));
    let mut kept = if old.get("instance").is_none_or(|i| i == &session()) {
        old["outputs"].as_object().cloned().unwrap_or_default()
    } else {
        Map::new()
    };
    for m in plan["candidate"]["outputs"]
        .as_array()
        .into_iter()
        .flatten()
    {
        let name = crate::util::text(m, "name", "");
        match m["mirror"].as_str().filter(|s| !s.is_empty()) {
            Some(src) => {
                kept.insert(name, json!({"mirror":src,"x":m["x"],"y":m["y"]}));
            }
            None => {
                kept.remove(&name);
            }
        }
    }
    if kept.is_empty() {
        remove(&mirror_state())
    } else {
        atomic_json(
            &mirror_state(),
            &json!({"instance":session(),"outputs":kept}),
        )
    }
}
pub fn probe() -> Value {
    let root = sysfs().join("class/drm");
    let mut drm = vec![];
    for path in children(&root) {
        let name = basename(&path);
        let Some((card, output)) = name.split_once('-') else {
            continue;
        };
        if !card
            .strip_prefix("card")
            .is_some_and(|c| !c.is_empty() && c.chars().all(|c| c.is_ascii_digit()))
            || output.starts_with("Writeback-")
            || !path.join("status").exists()
        {
            continue;
        }
        let vendor = read(&root.join(card).join("device/vendor")).to_lowercase();
        let vendor = match vendor.as_str() {
            "0x1002" => "AMD",
            "0x10de" => "NVIDIA",
            "0x8086" => "Intel",
            "" => "unknown",
            _ => &vendor,
        };
        let edid = path.join("edid");
        let edid_bytes = fs::metadata(&edid).map(|m| m.len()).unwrap_or(0);
        let mut hdr = Value::Null;
        let mut wide = Value::Null;
        if edid_bytes > 0
            && which("edid-decode").is_some()
            && let Ok(r) = run_str("edid-decode", &[&edid.to_string_lossy()], 3.)
            && r.code == 0
        {
            let text = r.stdout.to_lowercase();
            hdr = json!(
                text.contains("hdr static metadata")
                    || text.contains("smpte st 2084")
                    || text.contains("hybrid log-gamma")
            );
            wide = json!(
                text.contains("bt2020") || text.contains("display p3") || text.contains("dci-p3")
            );
        }
        drm.push(json!({"connector":name,"output_name":output,"card":card,"gpu_vendor":vendor,"status":read_default(&path.join("status"),"unknown"),"enabled":read_default(&path.join("enabled"),"unknown"),"modes":read(&path.join("modes")).lines().filter(|s|!s.is_empty()).collect::<Vec<_>>(),"vrr_capable":integer(&path.join("vrr_capable")),"max_bpc":integer(&path.join("max_bpc")),"edid_bytes":edid_bytes,"hdr_capable":hdr,"wide_color_capable":wide}));
    }
    let configs = configured();
    let raw = hypr_json(&["-j", "monitors", "all"]);
    let mut hypr = vec![];
    let listing = raw.as_array().cloned().unwrap_or_default();
    for m in listing.iter().filter(|m| m.is_object()) {
        let name = crate::util::text(m, "name", "");
        let d = drm
            .iter()
            .find(|d| d["output_name"] == name)
            .cloned()
            .unwrap_or(json!({}));
        let config = configs.get(&name).cloned().unwrap_or(json!({}));
        let mut v = json!({"id":m["id"],"name":name,"description":m.get("description").unwrap_or(&json!("")),"make":m.get("make").unwrap_or(&json!("")),"model":m.get("model").unwrap_or(&json!("")),"serial":m.get("serial").unwrap_or(&json!("")),"width":m["width"],"height":m["height"],"refresh_hz":m["refreshRate"],"x":m["x"],"y":m["y"],"scale":m["scale"],"transform":m["transform"],"focused":truth(&m["focused"]),"disabled":truth(&m["disabled"]),"dpms":m["dpmsStatus"],"vrr":m["vrr"],"current_format":m["currentFormat"],"available_modes":m["availableModes"].as_array().cloned().unwrap_or_default(),"workspace":m.get("activeWorkspace").unwrap_or(&json!({})),"special_workspace":m.get("specialWorkspace").unwrap_or(&json!({})),"gpu_vendor":d.get("gpu_vendor").unwrap_or(&json!("unknown")),"drm_card":d.get("card").unwrap_or(&json!("")),"drm_connector":d.get("connector").unwrap_or(&json!("")),"drm_status":d.get("status").unwrap_or(&json!("unknown")),"edid_bytes":d.get("edid_bytes").unwrap_or(&json!(0)),"configured_bitdepth":config["bitdepth"],"configured_cm":config["cm"],"configured_vrr":config["vrr"]});
        v["mirror_of"] = json!(mirror_source(&listing, m));
        v["color_management_preset"] = m["colorManagementPreset"].clone();
        for key in [
            "vrr_capable",
            "max_bpc",
            "hdr_capable",
            "wide_color_capable",
        ] {
            v[key] = d[key].clone()
        }
        hypr.push(v)
    }
    lid_overlay(&mut hypr, &json_file(&lid_state(), json!({})));
    mirror_overlay(&mut hypr, &json_file(&mirror_state(), json!({})), &configs);
    let raw = hypr_json(&["-j", "workspaces"]);
    let workspaces=raw.as_array().into_iter().flatten().filter(|v|v.is_object()).map(|v|json!({"id":v["id"],"name":v.get("name").unwrap_or(&json!("")),"monitor":v.get("monitor").unwrap_or(&json!("")),"monitor_id":v["monitorID"],"windows":v.get("windows").unwrap_or(&json!(0)),"last_window":v.get("lastwindow").unwrap_or(&json!("")),"last_window_title":v.get("lastwindowtitle").unwrap_or(&json!(""))})).collect::<Vec<_>>();
    let vendors = hypr
        .iter()
        .map(|m| crate::util::text(m, "gpu_vendor", "unknown"))
        .collect::<BTreeSet<_>>();
    json!({"hyprland":hypr,"drm":drm,"workspaces":workspaces,"summary":{"connected":hypr.iter().filter(|m|!truth(&m["disabled"])).count(),"focused":hypr.iter().find(|m|truth(&m["focused"])).map(|m|crate::util::text(m,"name","")).unwrap_or_default(),"gpu_vendors":vendors},"write_capability":false,"planner_capability":true,"capability_policy":"HDR/wide-color are reported only when edid-decode can establish support; unknown remains null. VRR/max_bpc come from DRM sysfs when exposed.","rollback_policy":"configured cm/bitdepth/vrr are read from hypr-user.lua when present so preview rollback can restore color policy as well as geometry","safety":"probe is read-only; monitor writes require the preview/confirm/persist workflow"})
}
fn dimensions(mode: &str) -> Option<(f64, f64)> {
    let head = mode.split('@').next()?;
    let (a, b) = head.split_once('x')?;
    Some((a.parse::<f64>().ok()?, b.parse::<f64>().ok()?))
}
fn scale_text(scale: f64) -> String {
    if scale.fract() == 0. {
        format!("{scale:.1}")
    } else {
        scale.to_string()
    }
}
pub fn plan(candidate: &Value, snapshot: &Value) -> Result<Value> {
    if !candidate.is_object() {
        return Err("candidate root must be an object".into());
    }
    let outputs = candidate["outputs"]
        .as_array()
        .ok_or("candidate.outputs must be an array")?;
    let current = monitors(snapshot);
    let mut errors = vec![];
    let mut warnings = vec![];
    let mut normalized = vec![];
    let mut seen = BTreeSet::new();
    for (index, raw) in outputs.iter().enumerate() {
        if !raw.is_object() {
            errors.push(format!("outputs[{index}] must be an object"));
            continue;
        }
        let name = crate::util::text(raw, "name", "").trim().to_string();
        if name.is_empty() {
            errors.push(format!("outputs[{index}] has no name"));
            continue;
        }
        if name.chars().any(|c| c.is_control() || c == ',') {
            errors.push(format!("{name}: invalid output name"));
            continue;
        }
        if !seen.insert(name.clone()) {
            errors.push(format!("duplicate output {name}"));
            continue;
        }
        let Some(monitor) = current.iter().find(|m| m["name"] == name) else {
            errors.push(format!("output {name} is not currently known to Hyprland"));
            continue;
        };
        // A key says what is wanted («» stops duplicating); a candidate without
        // it (a colour profile, a partial preview) keeps what the output does now.
        let mirror = match raw.get("mirror") {
            Some(_) => crate::util::text(raw, "mirror", "").trim().to_string(),
            None => crate::util::text(monitor, "mirror_of", ""),
        };
        if mirror.chars().any(|c| c.is_control() || c == ',') {
            errors.push(format!("{name}: invalid mirror source"));
            continue;
        }
        if !raw.get("enabled").map(truth).unwrap_or(true) {
            if raw.get("mirror").is_some() && !mirror.is_empty() {
                errors.push(format!(
                    "{name}: an output that is off cannot mirror {mirror}"
                ));
            }
            normalized.push(json!({"name":name,"enabled":false}));
            continue;
        }
        let mut mode = crate::util::text(raw, "mode", "").trim().to_string();
        if mode.is_empty() {
            let (w, h, r) = (
                i(monitor, "width", 0),
                i(monitor, "height", 0),
                f(monitor, "refresh_hz", 0.),
            );
            mode = if w != 0 && h != 0 && r != 0. {
                format!("{w}x{h}@{r:.2}Hz")
            } else {
                "preferred".into()
            };
        }
        let allowed = monitor["available_modes"]
            .as_array()
            .cloned()
            .unwrap_or_default();
        if !["preferred", "highrr", "highres"].contains(&mode.as_str())
            && !allowed.is_empty()
            && !allowed.iter().any(|m| s(m) == mode)
        {
            errors.push(format!(
                "{name}: mode {mode} is not in Hyprland availableModes"
            ));
        }
        if mode.contains(',') || mode.chars().any(char::is_control) {
            errors.push(format!("{name}: invalid mode"));
        }
        let scale_valid = raw
            .get("scale")
            .or_else(|| monitor.get("scale"))
            .map(as_f)
            .unwrap_or(Some(1.))
            .is_some();
        let scale = raw
            .get("scale")
            .or_else(|| monitor.get("scale"))
            .map(|v| as_f(v).unwrap_or(-1.))
            .unwrap_or(1.);
        if !(0.5..=3.).contains(&scale) || !scale.is_finite() {
            errors.push(format!(
                "{name}: scale {} outside safe range 0.5..3.0",
                if scale_valid {
                    scale_text(scale)
                } else {
                    "-1".into()
                }
            ));
        }
        let nums = [
            ("x", 0),
            ("y", 0),
            ("transform", 0),
            ("bitdepth", depth(monitor)),
            ("vrr", if truth(&monitor["vrr"]) { 1 } else { 0 }),
        ]
        .iter()
        .map(|(key, default)| {
            raw.get(*key)
                .or_else(|| {
                    if ["x", "y", "transform"].contains(key) {
                        monitor.get(*key)
                    } else {
                        None
                    }
                })
                .map(as_i)
                .unwrap_or(Some(*default))
        })
        .collect::<Option<Vec<_>>>();
        let Some(nums) = nums else {
            errors.push(format!(
                "{name}: x/y/transform/bitdepth/vrr must be numeric"
            ));
            continue;
        };
        let (x, y, transform, bitdepth, vrr) = (nums[0], nums[1], nums[2], nums[3], nums[4]);
        if !(0..=7).contains(&transform) {
            errors.push(format!(
                "{name}: transform {transform} outside Hyprland range 0..7"
            ))
        }
        if ![8, 10].contains(&bitdepth) {
            errors.push(format!("{name}: bitdepth must be 8 or 10"))
        }
        if bitdepth == 10 && !(i(monitor, "max_bpc", 0) >= 10 || depth(monitor) == 10) {
            errors.push(format!(
                "{name}: 10-bit was requested but support is not established by DRM/current format"
            ))
        }
        if !(0..=3).contains(&vrr) {
            errors.push(format!("{name}: vrr {vrr} outside Hyprland range 0..3"))
        }
        if vrr > 0 && !truth(&monitor["vrr_capable"]) {
            errors.push(format!(
                "{name}: VRR was requested but DRM does not report VRR capability"
            ))
        }
        let cm = crate::util::text(raw, "cm", "srgb").trim().to_lowercase();
        let cm = if cm.is_empty() {
            "srgb".to_string()
        } else {
            cm
        };
        if !ALLOWED_CM.contains(&cm.as_str()) {
            errors.push(format!("{name}: unsupported color-management preset {cm}"))
        }
        if ["wide", "hdr", "hdredid"].contains(&cm.as_str()) && bitdepth != 10 {
            errors.push(format!(
                "{name}: {cm} requires 10-bit in Cortetsu safety policy"
            ))
        }
        if ["hdr", "hdredid"].contains(&cm.as_str()) && monitor["hdr_capable"] != true {
            errors.push(format!(
                "{name}: HDR requested but EDID support is not established"
            ))
        }
        if cm == "wide" && monitor["wide_color_capable"] != true {
            errors.push(format!(
                "{name}: wide color requested but EDID support is not established"
            ))
        }
        if cm == "auto" && bitdepth == 10 && monitor["wide_color_capable"] != true {
            warnings.push(format!(
                "{name}: 10-bit auto color mode has no established wide-color EDID capability"
            ))
        }
        let mut item = json!({"name":name,"enabled":true,"mode":mode,"x":x,"y":y,"scale":if scale_valid {round(scale,3)} else {json!(-1)},"transform":transform,"bitdepth":bitdepth,"cm":cm,"vrr":vrr});
        if !mirror.is_empty() {
            item["mirror"] = json!(mirror);
        }
        normalized.push(item);
    }
    errors.extend(mirror_errors(&normalized, &current));
    if normalized.is_empty() {
        errors.push("candidate contains no valid outputs".into())
    } else if !normalized.iter().any(|m| m["enabled"] == true) {
        errors.push("candidate disables every output".into())
    }
    let enabled = normalized
        .iter()
        .filter(|m| m["enabled"] == true)
        .collect::<Vec<_>>();
    for (a, left) in enabled.iter().enumerate() {
        let Some((lw, lh)) = dimensions(&crate::util::text(left, "mode", "")) else {
            continue;
        };
        let (lw, lh) = (
            lw / f(left, "scale", 1.).max(0.5),
            lh / f(left, "scale", 1.).max(0.5),
        );
        for right in &enabled[a + 1..] {
            // An explicit duplicate is meant to cover its source: no warning.
            if left["mirror"] == right["name"] || right["mirror"] == left["name"] {
                continue;
            }
            let Some((rw, rh)) = dimensions(&crate::util::text(right, "mode", "")) else {
                continue;
            };
            let (rw, rh) = (
                rw / f(right, "scale", 1.).max(0.5),
                rh / f(right, "scale", 1.).max(0.5),
            );
            let overlap = !(f(left, "x", 0.) + lw <= f(right, "x", 0.)
                || f(right, "x", 0.) + rw <= f(left, "x", 0.)
                || f(left, "y", 0.) + lh <= f(right, "y", 0.)
                || f(right, "y", 0.) + rh <= f(left, "y", 0.));
            if overlap {
                warnings.push(format!(
                    "{} and {} overlap; this may be intentional for mirroring",
                    s(&left["name"]),
                    s(&right["name"])
                ));
            }
        }
    }
    let mut commands = vec![];
    let mut lines = vec![];
    if errors.is_empty() {
        for m in &normalized {
            let value = if m["enabled"] != true {
                format!("{},disable", s(&m["name"]))
            } else {
                format!(
                    "{},{},{}x{},{},transform,{},bitdepth,{},cm,{},vrr,{}",
                    s(&m["name"]),
                    s(&m["mode"]),
                    m["x"],
                    m["y"],
                    scale_text(f(m, "scale", 1.)),
                    m["transform"],
                    m["bitdepth"],
                    s(&m["cm"]),
                    m["vrr"]
                )
            };
            let live_mirror = current
                .iter()
                .find(|c| c["name"] == m["name"])
                .map(|c| crate::util::text(c, "mirror_of", ""))
                .unwrap_or_default();
            let value = match m["mirror"].as_str() {
                Some(src) if m["enabled"] == true => format!("{value},mirror,{src}"),
                // Omitting the key keeps the old mirror: stopping must be explicit.
                _ if m["enabled"] == true && !live_mirror.is_empty() => format!("{value},mirror,"),
                _ => value,
            };
            commands.push(json!(["hyprctl", "keyword", "monitor", value]));
            lines.push(format!("monitor = {value}"));
        }
    }
    Ok(
        json!({"ok":errors.is_empty(),"errors":errors,"warnings":warnings,"candidate":{"outputs":normalized},"commands":commands,"hypr_lines":lines,"applied":false,"safety":"dry-run only; 10-bit/VRR/HDR require established capability; no hyprctl write command was executed"}),
    )
}
// Control rojo: a duplicate is rejected before anything is applied when its
// source is missing, is itself, is off or is itself a duplicate (a chain, which
// also covers A mirroring B while B mirrors A). Outputs the candidate does not
// list keep what Hyprland reports.
fn mirror_errors(normalized: &[Value], current: &[Value]) -> Vec<String> {
    let mut errors = vec![];
    let state = |name: &str| -> (bool, String) {
        if let Some(m) = normalized.iter().find(|m| m["name"] == name) {
            return (m["enabled"] == true, crate::util::text(m, "mirror", ""));
        }
        current
            .iter()
            .find(|m| m["name"] == name)
            .map(|m| {
                (
                    !truth(&m["disabled"]),
                    crate::util::text(m, "mirror_of", ""),
                )
            })
            .unwrap_or((false, String::new()))
    };
    for m in normalized {
        let (name, src) = (
            crate::util::text(m, "name", ""),
            crate::util::text(m, "mirror", ""),
        );
        if src.is_empty() {
            continue;
        }
        if src == name {
            errors.push(format!("{name}: an output cannot duplicate itself"));
        } else if !current.iter().any(|c| c["name"] == src.as_str()) {
            errors.push(format!(
                "{name}: mirror source {src} is not currently known to Hyprland"
            ));
        } else {
            let (on, chained) = state(&src);
            if !on {
                errors.push(format!("{name}: mirror source {src} is off"));
            } else if !chained.is_empty() {
                errors.push(format!("{name}: mirror source {src} already duplicates {chained}; chains are not allowed"));
            }
        }
    }
    // The other direction: an output that is a source cannot become a duplicate.
    for m in current {
        let name = crate::util::text(m, "name", "");
        let (_, src) = state(&name);
        if src.is_empty() || normalized.iter().any(|n| n["name"] == name.as_str()) {
            continue;
        }
        let (on, chained) = state(&src);
        if !on {
            errors.push(format!("{name}: mirror source {src} is off"));
        } else if !chained.is_empty() {
            errors.push(format!(
                "{name}: mirror source {src} already duplicates {chained}; chains are not allowed"
            ));
        }
    }
    errors
}
fn checked_plan(c: &Value) -> Result<Value> {
    let p = plan(c, &probe())?;
    if p["ok"] != true {
        return Err(format!("candidate validation failed: {}", p["errors"]));
    }
    Ok(p)
}
fn mode_for(m: &Value) -> String {
    let modes = m["available_modes"].as_array().cloned().unwrap_or_default();
    let mut best = None;
    for mode in &modes {
        let text = s(mode);
        if let Some((dim, hz)) = text.split_once('@')
            && let Some((w, h)) = dimensions(dim)
            && w as i64 == i(m, "width", 0)
            && h as i64 == i(m, "height", 0)
            && let Ok(hz) = hz.trim_end_matches("Hz").parse::<f64>()
        {
            let delta = (hz - f(m, "refresh_hz", 0.)).abs();
            if best.as_ref().is_none_or(|(d, _)| delta < *d) {
                best = Some((delta, text));
            }
        }
    }
    best.map(|(_, s)| s).unwrap_or_else(|| {
        let (width, height, hz) = (i(m, "width", 0), i(m, "height", 0), f(m, "refresh_hz", 0.));
        if width > 0 && height > 0 && hz > 0. {
            format!("{width}x{height}@{hz:.2}Hz")
        } else {
            "preferred".into()
        }
    })
}
fn candidate_from_snapshot(snap: &Value) -> Value {
    let outputs = monitors(snap)
        .iter()
        .filter(|m| m.is_object())
        .map(|m| {
            let bitdepth = m["configured_bitdepth"]
                .as_i64()
                .filter(|n| [8, 10].contains(n))
                .unwrap_or_else(|| depth(m));
            let vrr = m["configured_vrr"]
                .as_i64()
                .filter(|n| (0..=3).contains(n))
                .unwrap_or_else(|| if truth(&m["vrr"]) { 1 } else { 0 });
            let cm = m["configured_cm"]
                .as_str()
                .filter(|s| !s.trim().is_empty())
                .unwrap_or("srgb");
            let mut item = json!({"name":text(m,"name",""),"enabled":!truth(&m["disabled"]),
            "mode":mode_for(m),"x":i(m,"x",0),"y":i(m,"y",0),
            "scale":f(m,"scale",1.),"transform":i(m,"transform",0),
            "bitdepth":bitdepth,"cm":cm,"vrr":vrr,
            "observed_cm":m["color_management_preset"],"observed_bitdepth":depth(m),
            "observed_vrr":m["vrr"]});
            // Always explicit: restoring this snapshot must clear a duplicate made since.
            let mirror = text(m, "mirror_of", "");
            item["mirror"] = json!(if truth(&m["disabled"]) {
                String::new()
            } else {
                mirror
            });
            item
        })
        .collect::<Vec<_>>();
    json!({"outputs":outputs})
}
fn lua_command(command: &Value) -> Result<String> {
    let a = command
        .as_array()
        .ok_or("planner returned an unexpected command")?;
    if a.len() != 4 || a[0] != "hyprctl" || a[1] != "keyword" || a[2] != "monitor" {
        return Err("planner returned an unexpected command".into());
    }
    let fields = a[3]
        .as_str()
        .ok_or("invalid monitor command")?
        .split(',')
        .collect::<Vec<_>>();
    if fields.len() < 2 || fields[0].is_empty() {
        return Err("planner returned an invalid monitor command".into());
    }
    if fields.len() == 2 && fields[1] == "disable" {
        // Hyprland keeps the hidden mirror of an output that goes off and brings it
        // back on the next enable (measured): going off always clears it.
        return Ok(format!(
            "hl.monitor({{ output = {}, disabled = true, mirror = \"\" }})",
            lua_string(fields[0])
        ));
    }
    if fields.len() < 4 {
        return Err("planner returned an incomplete monitor command".into());
    }
    let mut fieldsmap = HashMap::from([
        ("mode", fields[1]),
        ("position", fields[2]),
        ("scale", fields[3]),
    ]);
    for pair in fields[4..].as_chunks::<2>().0 {
        fieldsmap.insert(pair[0], pair[1]);
    }
    // A rule alone does not wake an output that was disabled: it needs the
    // explicit disabled = false (Hyprland 0.56, measured in a nested session).
    let mut lua = vec![
        format!("output = {}", lua_string(fields[0])),
        "disabled = false".to_string(),
    ];
    for key in [
        "mode",
        "position",
        "scale",
        "transform",
        "bitdepth",
        "cm",
        "vrr",
        "mirror",
    ] {
        if let Some(raw) = fieldsmap.get(key) {
            let value = match key {
                "scale" => raw.parse::<f64>().map_err(|e| e.to_string())?.to_string(),
                "transform" | "bitdepth" | "vrr" => {
                    raw.parse::<i64>().map_err(|e| e.to_string())?.to_string()
                }
                _ => lua_string(raw),
            };
            lua.push(format!("{key} = {value}"));
        }
    }
    Ok(format!("hl.monitor({{{}}})", lua.join(", ")))
}
// Hyprland re-arranges the layout after every `hyprctl eval`, so a plan sent
// one monitor per eval passes through states that overlap (HDMI still 1920
// logical wide while eDP already sits at 1280) and Hyprland leaves a lasting
// «monitor overlaps» notice. One batch holds every monitor rule: the layout is
// arranged once, from the final state, whatever the order of the commands.
fn eval_batches(plan: &Value) -> Result<Vec<String>> {
    if plan["ok"] != true {
        return Err("candidate plan is not valid".into());
    }
    let lua = plan["commands"]
        .as_array()
        .ok_or("planner returned unexpected commands")?
        .iter()
        .map(lua_command)
        .collect::<Result<Vec<_>>>()?;
    Ok(if lua.is_empty() {
        vec![]
    } else {
        vec![lua.join("\n")]
    })
}
fn execute(plan: &Value) -> Result<()> {
    for batch in eval_batches(plan)? {
        hypr_eval(&batch, 6.)?;
    }
    remember_mirrors(plan)
}
fn verify(candidate: &Value, color: bool) -> Result<()> {
    let live = probe();
    let current = monitors(&live);
    for item in candidate["outputs"].as_array().into_iter().flatten() {
        let name = crate::util::text(item, "name", "");
        let m = current.iter().find(|m| m["name"] == name);
        if item["enabled"] == false {
            if m.is_some_and(|m| m["disabled"] != true) {
                return Err(format!("{name} remained enabled after persistence"));
            }
            continue;
        }
        let m = m
            .filter(|m| m["disabled"] != true)
            .ok_or_else(|| format!("{name} is not active after display change"))?;
        let mode = crate::util::text(item, "mode", "");
        if let Some((width, height)) = dimensions(&mode)
            && ((f(m, "width", 0.) - width).abs() > 1. || (f(m, "height", 0.) - height).abs() > 1.)
        {
            return Err(format!("{name} mode did not match preview"));
        }
        if let Some((_, refresh)) = mode.split_once('@')
            && let Ok(hz) = refresh.trim_end_matches("Hz").parse::<f64>()
            && (f(m, "refresh_hz", 0.) - hz).abs() > 0.1
        {
            return Err(format!("{name} refresh rate did not match preview"));
        }
        if i(m, "transform", 0) != i(item, "transform", 0) {
            return Err(format!("{name} transform did not match preview"));
        }
        if (f(m, "scale", 1.) - f(item, "scale", 1.)).abs() > 0.03 {
            return Err(format!("{name} scale did not match preview"));
        }
        // A mirroring output reports its source's position, not its own.
        let mirror = crate::util::text(item, "mirror", "");
        if crate::util::text(m, "mirror_of", "") != mirror {
            return Err(if mirror.is_empty() {
                format!("{name} is still duplicating another output")
            } else {
                format!("{name} did not duplicate {mirror}")
            });
        }
        for key in ["x", "y"] {
            if mirror.is_empty() && (i(m, key, 0) - i(item, key, 0)).abs() > 2 {
                return Err(format!("{name} {key} position did not match preview"));
            }
        }
        if color && depth(m) != i(item, "bitdepth", 8) {
            return Err(format!("{name} bit depth did not match preview"));
        }
        if color && let Some(actual) = m["color_management_preset"].as_str() {
            let expected = item["cm"].as_str().unwrap_or("srgb");
            let alias = |s: &str| {
                if s == "dcip3" {
                    "dp3".to_string()
                } else {
                    s.to_string()
                }
            };
            if expected != "auto" && alias(expected) != alias(actual) {
                return Err(format!("{name} color management did not match preview"));
            }
        }
        if color && i(item, "vrr", 0) == 0 && truth(&m["vrr"]) {
            return Err(format!("{name} VRR remained enabled after display change"));
        }
        if color && i(item, "vrr", 0) == 1 && !truth(&m["vrr"]) {
            return Err(format!("{name} always-on VRR did not become active"));
        }
    }
    Ok(())
}
fn restore_original(original: &Value) -> Result<()> {
    let p = checked_plan(original).map_err(|e| format!("could not plan original layout: {e}"))?;
    execute(&p)?;
    thread::sleep(Duration::from_millis(700));
    verify(original, true)
}
fn session() -> String {
    std::env::var("HYPRLAND_INSTANCE_SIGNATURE").unwrap_or_default()
}
fn load_preview() -> Result<Value> {
    let path = preview_state();
    if !path.exists() {
        return Ok(json!({}));
    }
    let raw = fs::read(&path).map_err(|e| e.to_string())?;
    let v: Value =
        serde_json::from_slice(&raw).map_err(|_| "display journal is corrupt; left untouched")?;
    if !v.is_object() {
        return Err("display journal is not an object; left untouched".into());
    }
    if v.get("instance").is_some_and(|i| i != &session()) {
        return Err("display preview belongs to another Hyprland session".into());
    }
    Ok(v)
}
fn configuration_fingerprint() -> String {
    format!("{:x}", Sha256::digest(fs::read(cfg()).unwrap_or_default()))
}
fn same_observation(a: &Value, b: &Value) -> bool {
    if let (Some(a), Some(b)) = (a.as_f64(), b.as_f64()) {
        a == b
    } else {
        a == b
    }
}
fn guarded_rollback(state: &Value) -> Result<Value> {
    if state
        .get("configuration_fingerprint")
        .is_some_and(|fp| fp != &configuration_fingerprint())
    {
        return Err(
            "configuration changed externally during preview; rollback left pending".into(),
        );
    }
    let live = candidate_from_snapshot(&probe());
    let expected = state.get("applied").unwrap_or(&state["candidate"]);
    let mut restore = Vec::new();
    for target in state["candidate"]["outputs"]
        .as_array()
        .ok_or("invalid preview candidate")?
    {
        let name = &target["name"];
        let original = state["original"]["outputs"]
            .as_array()
            .and_then(|a| a.iter().find(|o| &o["name"] == name))
            .ok_or("original output missing; rollback left pending")?;
        let applied = expected["outputs"]
            .as_array()
            .and_then(|a| a.iter().find(|o| &o["name"] == name))
            .unwrap_or(target);
        let current = live["outputs"]
            .as_array()
            .and_then(|a| a.iter().find(|o| &o["name"] == name))
            .ok_or("output disconnected; rollback left pending")?;
        for key in [
            "enabled",
            "mode",
            "x",
            "y",
            "scale",
            "transform",
            "bitdepth",
            "vrr",
            "mirror",
        ] {
            if !same_observation(&current[key], &applied[key])
                && !same_observation(&current[key], &original[key])
            {
                return Err(format!(
                    "{} {key} changed externally; rollback left pending",
                    s(name)
                ));
            }
        }
        // Configuration describes desired policy, while these fields describe
        // what the compositor actually did. Preserve direct external changes
        // even when nobody edited the saved configuration file.
        for key in ["observed_cm", "observed_bitdepth", "observed_vrr"] {
            if original.get(key).is_some_and(|v| !v.is_null())
                && applied.get(key).is_some_and(|v| !v.is_null())
                && !same_observation(&current[key], &applied[key])
                && !same_observation(&current[key], &original[key])
            {
                return Err(format!(
                    "{} {key} changed externally; rollback left pending",
                    s(name)
                ));
            }
        }
        restore.push(original.clone());
    }
    Ok(json!({"outputs":restore}))
}

fn revert_internal(token: Option<&str>) -> (Value, i32) {
    let mut state = match load_preview() {
        Ok(x) => x,
        Err(e) => return json_error(e),
    };
    if state["active"] != true {
        return (
            json!({"ok":true,"reverted":false,"reason":"no active preview"}),
            0,
        );
    }
    if token.is_some_and(|t| state["token"] != t) {
        return (json!({"ok":false,"error":"preview token mismatch"}), 3);
    }
    match guarded_rollback(&state).and_then(|original| restore_original(&original)) {
        Ok(()) => match remove(&preview_state()) {
            Ok(()) => (
                json!({"ok":true,"reverted":true,"error":"","restored_color_policy":true}),
                0,
            ),
            Err(e) => json_error(e),
        },
        Err(e) => {
            state["recovery_required"] = json!(true);
            state["last_error"] = json!(e);
            let _ = atomic_json(&preview_state(), &state);
            (
                json!({"ok":false,"reverted":false,"error":e,"restored_color_policy":false,"recovery_required":true}),
                5,
            )
        }
    }
}
fn preview(candidate: &Value, timeout: i64) -> (Value, i32) {
    let existing = match load_preview() {
        Ok(v) => v,
        Err(e) => return json_error(e),
    };
    if existing["active"] == true {
        return (
            json!({"ok":false,"error":"a display preview is already active","state":existing}),
            4,
        );
    }
    let plan = match checked_plan(candidate) {
        Ok(p) => p,
        Err(e) => return json_error(e),
    };
    let original = candidate_from_snapshot(&probe());
    if let Err(e) = checked_plan(&original) {
        return json_error(format!("could not snapshot current layout: {e}"));
    }
    let token = nonce();
    let started = now();
    let normalized = plan["candidate"].clone();
    let mut state = json!({"active":true,"token":token,"started":started as i64,"deadline":started+timeout as f64,"timeout_seconds":timeout,"original":original,"candidate":normalized,"confirmed":false,"instance":session(),"configuration_fingerprint":configuration_fingerprint()});
    if let Err(e) = atomic_json(&preview_state(), &state) {
        return json_error(e);
    }
    let watcher = std::env::current_exe()
        .map_err(|e| e.to_string())
        .and_then(|exe| {
            Command::new(exe)
                .args(["cortetsu-display-transaction", "watch", "--token", &token])
                .stdin(Stdio::null())
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .process_group(0)
                .spawn()
                .map_err(|e| e.to_string())
        });
    if let Err(e) = watcher {
        let _ = remove(&preview_state());
        return json_error(format!("cannot start display rollback watcher: {e}"));
    }
    let applied = execute(&plan);
    if applied.is_ok() {
        thread::sleep(Duration::from_millis(700))
    }
    let result = applied.and_then(|_| verify(&normalized, true));
    if let Err(e) = result {
        let (rollback, code) = revert_internal(Some(&token));
        return (
            json!({"ok":false,"error":e,"reverted":rollback["reverted"],"recovery_required":code!=0,"rollback":rollback}),
            5,
        );
    }
    state["applied"] = candidate_from_snapshot(&probe());
    if let Err(e) = atomic_json(&preview_state(), &state) {
        return json_error(e);
    }
    (
        json!({"ok":true,"preview":true,"deadline":state["deadline"],"timeout_seconds":timeout,"token":token,"candidate":normalized,"rollback_captures_color_policy":true}),
        0,
    )
}
pub fn transaction(args: &[String]) -> (Value, i32) {
    let action = args.first().map(String::as_str).unwrap_or("");
    if action == "watch" {
        let Some(token) = flag(args, "--token") else {
            return json_error("missing --token".into());
        };
        loop {
            let state = match load_preview() {
                Ok(v) => v,
                Err(e) => return json_error(e),
            };
            if state["token"] != token || state["active"] != true {
                return (Value::Null, 0);
            }
            let remaining = f(&state, "deadline", 0.) - now();
            if remaining <= 0. {
                let _owner_lock = match crate::owner::domain_lock("display") {
                    Ok(l) => l,
                    Err(e) => return json_error(e),
                };
                let _lock = match command_lock() {
                    Ok(l) => l,
                    Err(e) => return json_error(e),
                };
                let result = revert_internal(Some(token));
                return (Value::Null, result.1);
            }
            if !wait_interruptible(remaining.clamp(0.1, 0.5)) {
                return (Value::Null, 130);
            }
        }
    }
    let _lock = match command_lock() {
        Ok(l) => l,
        Err(e) => return json_error(e),
    };
    match action {
        "status" => match load_preview() {
            Ok(v) if v["active"] == true => (
                json!({"active":true,"token":v["token"],"started":v["started"],"deadline":v["deadline"],"remaining_seconds":round((f(&v,"deadline",0.)-now()).max(0.),1),"candidate":v["candidate"],"rollback":v["original"]}),
                0,
            ),
            Ok(_) => (json!({"active":false}), 0),
            Err(e) => json_error(e),
        },
        "preview" => {
            let Some(raw) = flag(args, "--candidate") else {
                return json_error("missing --candidate".into());
            };
            let candidate = match serde_json::from_str(raw) {
                Ok(c) => c,
                Err(e) => return json_error(e.to_string()),
            };
            match flag(args, "--timeout").unwrap_or("15").parse::<i64>() {
                Ok(timeout) => preview(&candidate, timeout.clamp(8, 30)),
                Err(e) => json_error(e.to_string()),
            }
        }
        "revert" | "recover" => revert_internal(None),
        "confirm" => {
            let mut state = match load_preview() {
                Ok(v) => v,
                Err(e) => return json_error(e),
            };
            if state["active"] != true {
                return (json!({"ok":false,"error":"no active preview"}), 2);
            }
            if f(&state, "deadline", 0.) <= now() {
                return revert_internal(None);
            }
            if let Err(e) = verify(&state["candidate"], true) {
                return json_error(format!("preview readback failed: {e}"));
            }
            state["confirmed"] = json!(true);
            state["active"] = json!(false);
            if let Err(e) = atomic_json(&preview_state(), &state).and_then(|_| remove(&preview_state())) {
                return json_error(e);
            }
            (
                json!({"ok":true,"confirmed":true,"persistent":false,"candidate":state["candidate"],"note":"layout kept for this Hyprland session; persistence is a separate step"}),
                0,
            )
        }
        "lid" => lid(args),
        _ => json_error("usage: preview --candidate JSON [--timeout N] | confirm | revert | status | lid [--policy on|off] | watch --token TOKEN".into()),
    }
}

fn set_field(block: &str, key: &str, value: &str) -> Result<String> {
    let p = Regex::new(&format!(
        r"(?m)^([ \t]*){}\s*=\s*[^\n]*$",
        regex::escape(key)
    ))
    .map_err(|e| e.to_string())?;
    if let Some(c) = p.captures(block) {
        let m = c.get(0).unwrap();
        return Ok(format!(
            "{}{}{key} = {value},{}",
            &block[..m.start()],
            &c[1],
            &block[m.end()..]
        ));
    }
    let close = block
        .rfind("})")
        .ok_or_else(|| format!("malformed hl.monitor block while adding {key}"))?;
    Ok(format!(
        "{}\n    {key} = {value},\n{}",
        block[..close].trim_end(),
        &block[close..]
    ))
}
fn remove_field(block: &str, key: &str) -> String {
    let p = Regex::new(&format!(
        r"(?m)^[ \t]*{}\s*=\s*[^\n]*\n?",
        regex::escape(key)
    ))
    .unwrap();
    p.replace(block, "").to_string()
}
fn render_block(item: &Value, existing: Option<&str>) -> Result<String> {
    let name = crate::util::text(item, "name", "");
    if name.is_empty() {
        return Err("cannot persist unnamed output".into());
    }
    let mut block = existing
        .map(str::to_string)
        .unwrap_or_else(|| format!("hl.monitor({{\n    output = {},\n}})", json!(name)));
    if item["enabled"] != false {
        block = remove_field(&remove_field(&block, "disabled"), "disable");
        for (key, value) in [
            (
                "mode",
                json!(crate::util::text(item, "mode", "preferred")).to_string(),
            ),
            (
                "position",
                json!(format!("{}x{}", i(item, "x", 0), i(item, "y", 0))).to_string(),
            ),
            ("scale", f(item, "scale", 1.).to_string()),
            ("transform", i(item, "transform", 0).to_string()),
        ] {
            block = set_field(&block, key, &value)?
        }
        // Saved with the rest so a duplicate survives a reload; stopping it
        // removes the key (an absent key keeps nothing: the file is the rule).
        block = match item["mirror"].as_str().filter(|s| !s.is_empty()) {
            Some(src) => set_field(&block, "mirror", &json!(src).to_string())?,
            None => remove_field(&block, "mirror"),
        };
    } else {
        // The rule of an output that is off never duplicates (same as the live clear).
        block = remove_field(&set_field(&block, "disabled", "true")?, "mirror")
    }
    Ok(format!("{MARKER}\n{block}"))
}
fn rewrite_config(text: &str, candidate: &Value) -> Result<(String, Vec<String>)> {
    let bs = blocks(text);
    let mut replacements = vec![];
    let mut additions = vec![];
    let mut managed = vec![];
    for item in candidate["outputs"].as_array().into_iter().flatten() {
        let name = crate::util::text(item, "name", "");
        if name.is_empty() {
            continue;
        }
        let existing = bs.iter().rev().find(|b| b.name == name);
        let rendered = render_block(item, existing.map(|b| b.text.as_str()))?;
        managed.push(name);
        if let Some(b) = existing {
            replacements.push((b.marker.unwrap_or(b.start), b.end, rendered))
        } else {
            additions.push(rendered)
        }
    }
    let mut updated = text.to_string();
    replacements.sort_by_key(|r| std::cmp::Reverse(r.0));
    for (start, end, rendered) in replacements {
        updated.replace_range(start..end, &rendered)
    }
    if !additions.is_empty() {
        let payload = format!("\n\n{}\n\n", additions.join("\n\n"));
        let anchor = "-- ============================================================\n-- APLICACIONES PERSONALIZADAS";
        if let Some(i) = updated.find(anchor) {
            updated.insert_str(i, &payload)
        } else {
            updated = format!("{}{payload}\n", updated.trim_end())
        }
    }
    Ok((updated, managed))
}
fn workspace_policy(candidate: &Value) -> Result<(String, String, String)> {
    let outputs = candidate["outputs"]
        .as_array()
        .ok_or("invalid outputs")?
        .iter()
        .filter(|m| m["enabled"] != false)
        .collect::<Vec<_>>();
    let primary = outputs
        .iter()
        .find(|m| crate::util::text(m, "name", "").starts_with("eDP-"))
        .or_else(|| outputs.first())
        .ok_or("no enabled output")?;
    let m1 = crate::util::text(primary, "name", "");
    let m2 = outputs
        .iter()
        .find(|m| m["name"] != m1 && !crate::util::text(m, "name", "").starts_with("eDP-"))
        .map(|m| crate::util::text(m, "name", ""))
        .unwrap_or_else(|| m1.clone());
    let block = format!(
        "{BEGIN}\n-- Managed by Display Manager. 1-10 follow the internal/primary output;\n-- 11-20 follow the selected external output and fall back to the primary output.\nfor i = 1, 10 do\n    hl.workspace_rule({{\n        workspace = tostring(i),\n        monitor = {},\n        default = i == 1,\n        persistent = true,\n    }})\n\n    hl.workspace_rule({{\n        workspace = tostring(i + 10),\n        monitor = {},\n        default = i == 1,\n        persistent = true,\n    }})\nend\n{END}",
        json!(m1),
        json!(m2)
    );
    Ok((block, m1, m2))
}
fn rewrite_workspace(text: &str, block: &str) -> String {
    if let Some(a) = text.find(BEGIN)
        && let Some(b) = text[a..].find(END)
    {
        return format!("{}{}{}", &text[..a], block, &text[a + b + END.len()..]);
    }
    let anchor = "-- ============================================================\n-- TECLADO";
    let payload = format!("\n\n{block}\n\n");
    if let Some(i) = text.find(anchor) {
        format!("{}{payload}{}", &text[..i], &text[i..])
    } else {
        format!("{}{payload}\n", text.trim_end())
    }
}
fn output_policy(text: &str, candidate: &Value) -> Result<(String, Vec<String>)> {
    let mut updates = vec![];
    let mut changed = vec![];
    for b in blocks(text) {
        if b.marker.is_none() {
            continue;
        }
        let Some(m) = candidate["outputs"]
            .as_array()
            .into_iter()
            .flatten()
            .find(|m| m["name"] == b.name && m["enabled"] != false)
        else {
            continue;
        };
        let mut body = b.text.clone();
        for (key, value) in [
            ("bitdepth", i(m, "bitdepth", 8).to_string()),
            ("cm", json!(crate::util::text(m, "cm", "srgb")).to_string()),
            ("vrr", i(m, "vrr", 0).to_string()),
        ] {
            body = set_field(&body, key, &value)?
        }
        if body != b.text {
            updates.push((b.start, b.end, body));
            changed.push(b.name)
        }
    }
    let mut updated = text.to_string();
    updates.sort_by_key(|x| std::cmp::Reverse(x.0));
    for (start, end, body) in updates {
        updated.replace_range(start..end, &body)
    }
    Ok((updated, changed))
}
fn backup(prefix: &str, original: &str) -> Result<PathBuf> {
    let path = home()
        .join(".local/share/cortetsu/upstream/snapshots")
        .join(format!("{prefix}-{}-{}", timestamp(), &nonce()[..8]))
        .join("hypr-user.lua");
    atomic(&path, original.as_bytes())?;
    Ok(path)
}
fn reload() -> Result<()> {
    let r = hypr(&["reload"], 10.)?;
    if r.code == 0 { Ok(()) } else { Err(r.detail()) }
}
fn restore_file(original: &str, expected: &str, live: Option<&Value>) -> Result<()> {
    let current = fs::read_to_string(cfg()).map_err(|e| e.to_string())?;
    if current != expected {
        return Err(
            "configuration changed externally; backup preserved, automatic overwrite refused"
                .into(),
        );
    }
    atomic(&cfg(), original.as_bytes())?;
    reload()?;
    if let Some(c) = live {
        restore_original(c)?
    }
    Ok(())
}
fn sync_inner(candidate: &Value) -> Result<(Value, i32)> {
    if !cfg().is_file() {
        return Ok((
            json!({"ok":false,"error":format!("missing {}",cfg().display())}),
            2,
        ));
    }
    let plan = checked_plan(candidate)?;
    let normalized = plan["candidate"].clone();
    // What is live now, including a duplicate nobody saved: a reload re-reads
    // the rules and drops it (measured), so it is applied again afterwards.
    let live_before = candidate_from_snapshot(&probe());
    let (block, m1, m2) = workspace_policy(&normalized)?;
    let original = fs::read_to_string(cfg()).map_err(|e| e.to_string())?;
    let (updated, color) = output_policy(&original, &normalized)?;
    let updated = rewrite_workspace(&updated, &block);
    let backup = backup("display-workspaces", &original)?;
    if fs::read_to_string(cfg()).map_err(|e| e.to_string())? != original {
        return Err("configuration changed externally before persistence".into());
    }
    atomic(&cfg(), updated.as_bytes())?;
    let applied = reload().and_then(|_| {
        execute(&plan)?;
        thread::sleep(Duration::from_millis(700));
        verify(&normalized, true)
    });
    if let Err(e) = applied {
        let rollback = restore_file(&original, &updated, Some(&live_before));
        return Ok((
            json!({"ok":false,"error":e,"rolled_back":rollback.is_ok(),"rollback_error":rollback.err(),"backup":backup}),
            4,
        ));
    }
    let state = json!({"version":2,"primary":m1,"secondary":m2,"saved_at":now()as i64,"backup":backup,"output_policy":color});
    atomic_json(&workspace_state(), &state)?;
    Ok((
        json!({"ok":true,"synced":true,"primary":m1,"secondary":m2,"output_policy":color,"backup":backup}),
        0,
    ))
}
pub fn workspaces(args: &[String]) -> (Value, i32) {
    if args.first().map(String::as_str) == Some("status") {
        let text = fs::read_to_string(cfg()).unwrap_or_default();
        return (
            json!({"ok":true,"managed":text.contains(BEGIN),"display_policy_managed":text.contains(MARKER),"state":json_file(&workspace_state(),json!({}))}),
            0,
        );
    }
    if args.first().map(String::as_str) != Some("sync") {
        return json_error("usage: sync --candidate JSON | status".into());
    }
    let _lock = match command_lock() {
        Ok(l) => l,
        Err(e) => return json_error(e),
    };
    let result = flag(args, "--candidate")
        .ok_or("missing --candidate".to_string())
        .and_then(|raw| serde_json::from_str(raw).map_err(|e| e.to_string()))
        .and_then(|c| sync_inner(&c));
    result.unwrap_or_else(json_error)
}
fn persist_inner(candidate: &Value) -> Result<(Value, i32)> {
    if !cfg().is_file() {
        return Ok((
            json!({"ok":false,"error":format!("missing {}",cfg().display())}),
            2,
        ));
    }
    if load_preview()?["active"] == true {
        return Err("confirm or revert the active display preview before saving".into());
    }
    let plan = checked_plan(candidate)?;
    let normalized = &plan["candidate"];
    let original_live = candidate_from_snapshot(&probe());
    checked_plan(&original_live)?;
    let original = fs::read_to_string(cfg()).map_err(|e| e.to_string())?;
    let (updated, managed) = rewrite_config(&original, normalized)?;
    let (updated, color) = output_policy(&updated, normalized)?;
    let (block, m1, m2) = workspace_policy(normalized)?;
    let updated = rewrite_workspace(&updated, &block);
    let backup = backup("display-persist", &original)?;
    if fs::read_to_string(cfg()).map_err(|e| e.to_string())? != original {
        return Err("configuration changed externally before persistence".into());
    }
    let changed = updated != original;
    if changed {
        atomic(&cfg(), updated.as_bytes())?;
        let result = reload().and_then(|_| {
            thread::sleep(Duration::from_millis(800));
            verify(normalized, true)
        });
        if let Err(e) = result {
            let rollback = restore_file(&original, &updated, Some(&original_live));
            return Ok((
                json!({"ok":false,"error":e,"rolled_back":rollback.is_ok(),"rollback_error":rollback.err(),"backup":backup}),
                6,
            ));
        }
    }
    let policy = json!({"ok":true,"synced":true,"primary":m1,"secondary":m2,"output_policy":color,"backup":backup});
    let policy_state = json!({"version":2,"primary":m1,"secondary":m2,"saved_at":now()as i64,"backup":backup,"output_policy":color});
    let state = json!({"version":2,"saved_at":now()as i64,"outputs":normalized["outputs"],"managed_outputs":managed,"workspace_policy":policy,"backup":backup});
    // Both JSON files change together: if the second write fails, the first
    // goes back to what it held.
    let previous_policy = FileSnapshot::take(&workspace_state());
    if let Err(e) =
        atomic_json(&workspace_state(), &policy_state).and_then(|_| atomic_json(&saved(), &state))
    {
        let _ = previous_policy.restore(&workspace_state());
        let rollback = restore_file(&original, &updated, Some(&original_live));
        return Ok((
            json!({"ok":false,"error":e,"rolled_back":rollback.is_ok(),"rollback_error":rollback.err(),"backup":backup}),
            7,
        ));
    }
    Ok((
        json!({"ok":true,"persisted":true,"changed":changed,"outputs":managed,"workspace_policy":policy,"backup":backup,"atomic":true}),
        0,
    ))
}
pub fn persist(args: &[String]) -> (Value, i32) {
    if args.first().map(String::as_str) == Some("status") {
        let text = fs::read_to_string(cfg()).unwrap_or_default();
        return (
            json!({"available":cfg().is_file(),"managed":text.contains(MARKER),"state":json_file(&saved(),json!({})),"config":cfg(),"atomic_scope":"geometry + color/bitdepth/vrr + workspace ranges"}),
            0,
        );
    }
    if args.first().map(String::as_str) != Some("persist") {
        return json_error("usage: persist --candidate JSON | status".into());
    }
    let _lock = match command_lock() {
        Ok(l) => l,
        Err(e) => return json_error(e),
    };
    let result = flag(args, "--candidate")
        .ok_or("missing --candidate".to_string())
        .and_then(|raw| serde_json::from_str(raw).map_err(|e| e.to_string()))
        .and_then(|c| persist_inner(&c));
    result.unwrap_or_else(json_error)
}
pub fn planner(args: &[String]) -> (Value, i32) {
    let p = flag(args, "--candidate")
        .ok_or("missing --candidate".to_string())
        .and_then(|raw| serde_json::from_str(raw).map_err(|e| e.to_string()))
        .and_then(|c| plan(&c, &probe()));
    match p {
        Ok(p) => {
            let code = if p["ok"] == true { 0 } else { 3 };
            (p, code)
        }
        Err(e) => (
            json!({"ok":false,"errors":[e],"warnings":[],"commands":[],"hypr_lines":[]}),
            2,
        ),
    }
}

pub fn owner_snapshot() -> Result<Value> {
    let live = probe();
    let mut outputs = candidate_from_snapshot(&live)["outputs"].clone();
    for output in outputs.as_array_mut().into_iter().flatten() {
        if let Some(fields) = output.as_object_mut() {
            for key in ["observed_cm", "observed_bitdepth", "observed_vrr"] {
                fields.remove(key);
            }
        }
        if let Some(actual) = monitors(&live)
            .into_iter()
            .find(|m| m["name"] == output["name"])
        {
            output["current_cm"] = actual["color_management_preset"].clone();
            output["current_bitdepth"] = json!(depth(&actual));
            output["active_vrr"] = actual["vrr"].clone();
        }
    }
    if outputs.as_array().is_none_or(Vec::is_empty) {
        return Err("OWNER_UNAVAILABLE".into());
    }
    let journal = load_preview()?;
    let preview = if journal["active"] == true {
        json!({"active":true,"token":journal["token"],"candidate":journal["candidate"],"recovery_required":truth(&journal["recovery_required"])})
    } else {
        json!({"active":false})
    };
    Ok(json!({"outputs":outputs,"preview":preview}))
}
pub fn profile_candidate(monitor: &str, profile: &str) -> Result<Value> {
    let presets = json_file(
        &home().join(".config/cortetsu/display-presets.json"),
        json!({}),
    );
    let candidate = &presets["presets"][profile]["candidate"];
    let Some(outputs) = candidate["outputs"].as_array() else {
        return Err("saved display profile not found".into());
    };
    if outputs.len() != 1 || outputs[0]["name"] != monitor {
        return Err("saved display profile conflicts with requested monitor".into());
    }
    let live = probe();
    let known = monitors(&live)
        .into_iter()
        .find(|m| m["name"] == monitor)
        .is_some_and(|m| {
            m["color_management_preset"]
                .as_str()
                .is_some_and(|s| ALLOWED_CM.contains(&s))
        });
    if !known {
        return Err("UNSUPPORTED_CAPABILITY".into());
    }
    Ok(candidate.clone())
}
pub fn preview_profile(monitor: &str, profile: &str) -> (Value, i32) {
    let candidate = match profile_candidate(monitor, profile) {
        Ok(c) => c,
        Err(e) => return json_error(e),
    };
    transaction(&[
        "preview".into(),
        "--candidate".into(),
        candidate.to_string(),
    ])
}

// ---- Lid with an external monitor --------------------------------------
// logind keeps the machine awake when the lid closes on a dock
// (HandleLidSwitchDocked=ignore) but the internal panel stays an active output:
// its workspace keeps the focus behind a closed lid. `lid` is idempotent: it
// compares the lid, the policy and the outputs and does only what is missing.
fn lid_state() -> PathBuf {
    runtime().join("cortetsu-display-lid.json")
}
// ponytail: the same internal-panel test as IdleMonitors.hasExternalScreen.
fn internal_output(name: &str) -> bool {
    ["eDP-", "LVDS-", "DSI-"]
        .iter()
        .any(|p| name.starts_with(p))
}
// Outputs nobody looks at: Hyprland's own FALLBACK, headless and nested
// (Wayland, X11) ones. They never count as a monitor that takes over.
fn virtual_output(name: &str) -> bool {
    name == "FALLBACK"
        || ["HEADLESS-", "WL-", "X11-", "WAYLAND-"]
            .iter()
            .any(|p| name.starts_with(p))
}
// None when logind does not answer: nothing is disabled on a guess.
fn lid_closed() -> Option<bool> {
    let r = run_str(
        "busctl",
        &[
            "--timeout=3",
            "--json=short",
            "get-property",
            "org.freedesktop.login1",
            "/org/freedesktop/login1",
            "org.freedesktop.login1.Manager",
            "LidClosed",
        ],
        5.,
    )
    .ok()
    .filter(|r| r.code == 0)?;
    serde_json::from_str::<Value>(&r.stdout).ok()?["data"].as_bool()
}
// What it takes to wake the output as it was, from Hyprland's own listing and
// the colour policy kept in hypr-user.lua.
fn lid_rule(m: &Value, listing: &[Value]) -> Value {
    lid_rule_with(
        m,
        listing,
        &json_file(&mirror_state(), json!({})),
        &configured(),
    )
}
fn lid_rule_with(
    m: &Value,
    listing: &[Value],
    mirrors: &Value,
    configs: &HashMap<String, Value>,
) -> Value {
    let name = crate::util::text(m, "name", "");
    let (w, h, r) = (i(m, "width", 0), i(m, "height", 0), f(m, "refreshRate", 0.));
    let mode = if w > 0 && h > 0 && r > 0. {
        format!("{w}x{h}@{r:.2}Hz")
    } else {
        "preferred".into()
    };
    let mut rule = json!({"name":name,"mode":mode,"x":i(m,"x",0),"y":i(m,"y",0),
        "scale":f(m,"scale",1.),"transform":i(m,"transform",0)});
    let mirror = mirror_source(listing, m);
    if !mirror.is_empty() {
        // Listed position is the source's: the rule's own is kept elsewhere.
        if let Some((x, y)) = kept_position(mirrors, configs, &name, &mirror) {
            rule["x"] = x;
            rule["y"] = y;
        }
        rule["mirror"] = json!(mirror);
    }
    if let Some(kept) = configs.get(&name) {
        for key in ["bitdepth", "vrr", "cm"] {
            if let Some(v) = kept.get(key) {
                rule[key] = v.clone();
            }
        }
    }
    rule
}
// One builder for hl.monitor: the planner's own lua_command, so enabling here
// and in a display plan cannot drift apart.
fn lid_enable_lua(rule: &Value) -> Result<String> {
    let mut fields = format!(
        "{},{},{}x{},{},transform,{}",
        crate::util::text(rule, "name", ""),
        crate::util::text(rule, "mode", "preferred"),
        i(rule, "x", 0),
        i(rule, "y", 0),
        scale_text(f(rule, "scale", 1.)),
        i(rule, "transform", 0)
    );
    for key in ["bitdepth", "vrr"] {
        if let Some(n) = rule[key].as_i64() {
            fields.push_str(&format!(",{key},{n}"));
        }
    }
    if let Some(cm) = rule["cm"].as_str() {
        fields.push_str(&format!(",cm,{cm}"));
    }
    if let Some(src) = rule["mirror"].as_str() {
        fields.push_str(&format!(",mirror,{src}"));
    }
    lua_command(&json!(["hyprctl", "keyword", "monitor", fields]))
}
fn lid_disable_lua(name: &str) -> Result<String> {
    lua_command(&json!([
        "hyprctl",
        "keyword",
        "monitor",
        format!("{name},disable")
    ]))
}
#[derive(Debug, PartialEq)]
enum LidAction {
    None(&'static str),
    Disable(String),
    Wake,
}
// What the lid, the outputs and the saved state call for. Pure: no I/O.
fn decide(listing: &[Value], closed: bool, state: &Value) -> LidAction {
    let live = |m: &&Value| !truth(&m["disabled"]);
    let name = |m: &Value| crate::util::text(m, "name", "");
    let external = listing
        .iter()
        .filter(live)
        .any(|m| !internal_output(&name(m)) && !virtual_output(&name(m)));
    if closed && external {
        // An output that duplicates the panel would be left showing nothing.
        let panel_names = listing
            .iter()
            .filter(live)
            .filter(|m| internal_output(&name(m)))
            .map(name)
            .collect::<Vec<_>>();
        if listing
            .iter()
            .filter(live)
            .any(|m| panel_names.contains(&mirror_source(listing, m)))
        {
            return LidAction::None("an output duplicates the internal panel");
        }
        return match listing
            .iter()
            .filter(live)
            .find(|m| internal_output(&name(m)))
        {
            Some(panel) => LidAction::Disable(name(panel)),
            None => LidAction::None("internal output already off"),
        };
    }
    if state["output"].is_string() {
        return LidAction::Wake;
    }
    LidAction::None(if closed {
        "no external output"
    } else {
        "lid open or policy off"
    })
}
// The saved internal panel as the probe reports it: still on, with its rule.
// Without this a display change made while the lid is closed would read the
// panel as disabled and persist `disabled = true` into hypr-user.lua.
fn lid_overlay(outputs: &mut [Value], state: &Value) {
    if !state["output"].is_string() || state.get("instance").is_some_and(|i| i != &session()) {
        return;
    }
    let rule = &state["rule"];
    for m in outputs
        .iter_mut()
        .filter(|m| m["name"] == state["output"] && truth(&m["disabled"]))
    {
        let mode = crate::util::text(rule, "mode", "");
        if let Some((w, h)) = dimensions(&mode) {
            m["width"] = json!(w as i64);
            m["height"] = json!(h as i64);
        }
        if let Some((_, hz)) = mode.split_once('@')
            && let Ok(hz) = hz.trim_end_matches("Hz").parse::<f64>()
        {
            m["refresh_hz"] = json!(hz);
        }
        for key in ["x", "y", "scale", "transform"] {
            m[key] = rule[key].clone();
        }
        for key in ["bitdepth", "vrr", "cm"] {
            if !rule[key].is_null() {
                m[format!("configured_{key}")] = rule[key].clone();
            }
        }
        m["mirror_of"] = json!(crate::util::text(rule, "mirror", ""));
        m["disabled"] = json!(false);
        m["disabled_by_lid"] = json!(true);
    }
}
fn lid_listing() -> Result<Vec<Value>> {
    hypr_json(&["monitors", "all", "-j"])
        .as_array()
        .cloned()
        .ok_or_else(|| "Hyprland did not list the outputs".to_string())
}
// Waits for Hyprland to report the output in the wanted state.
fn lid_settled(name: &str, disabled: bool) -> bool {
    for _ in 0..20 {
        if lid_listing().is_ok_and(|l| {
            l.iter()
                .any(|m| m["name"] == name && truth(&m["disabled"]) == disabled)
        }) {
            return true;
        }
        thread::sleep(Duration::from_millis(100));
    }
    false
}
fn lid_wake(state: &Value) -> (Value, i32) {
    let name = crate::util::text(state, "output", "");
    let mut rule = state["rule"].clone();
    // The panel duplicated an output that may be gone by now: wake it on its own.
    if let Some(src) = rule["mirror"].as_str() {
        let alive = lid_listing()
            .is_ok_and(|l| l.iter().any(|m| m["name"] == src && !truth(&m["disabled"])));
        if !alive {
            rule["mirror"] = json!("");
        }
    }
    if let Err(e) = lid_enable_lua(&rule).and_then(|lua| hypr_eval(&lua, 6.)) {
        return json_error(e);
    }
    if !lid_settled(&name, false) {
        return json_error(format!("{name} did not come back; the saved rule is kept"));
    }
    match remove(&lid_state()) {
        Ok(()) => (json!({"ok":true,"action":"enabled","output":name}), 0),
        Err(e) => json_error(e),
    }
}
fn lid(args: &[String]) -> (Value, i32) {
    let wanted = match flag(args, "--policy") {
        None | Some("on") => true,
        Some("off") => false,
        Some(other) => return json_error(format!("--policy takes on or off, not {other}")),
    };
    let listing = match lid_listing() {
        Ok(l) => l,
        Err(e) => return json_error(e),
    };
    let mut state = json_file(&lid_state(), json!({}));
    if state.get("instance").is_some_and(|i| i != &session()) {
        // Left by another Hyprland: that compositor read the config afresh.
        let _ = remove(&lid_state());
        state = json!({});
    }
    let closed = wanted && lid_closed() == Some(true);
    match decide(&listing, closed, &state) {
        LidAction::None(reason) => (json!({"ok":true,"action":"none","reason":reason}), 0),
        // Waking never waits for a display preview or a readable journal: an
        // output on is worth more than a preview's bookkeeping.
        LidAction::Wake => lid_wake(&state),
        LidAction::Disable(name) => {
            match load_preview() {
                Ok(v) if v["active"] == true => {
                    return (
                        json!({"ok":true,"action":"none","reason":"display preview active"}),
                        0,
                    );
                }
                Err(e) => return json_error(e),
                _ => {}
            }
            let Some(panel) = listing.iter().find(|m| m["name"] == name.as_str()) else {
                return json_error(format!("{name} vanished from the listing"));
            };
            // The rule is read again every time: a reload may have changed
            // the panel since the state was written.
            state = json!({"instance":session(),"output":name,"rule":lid_rule(panel, &listing)});
            if let Err(e) = atomic_json(&lid_state(), &state) {
                return json_error(e);
            }
            if let Err(e) = lid_disable_lua(&name).and_then(|lua| hypr_eval(&lua, 6.)) {
                let _ = remove(&lid_state());
                return json_error(e);
            }
            if lid_settled(&name, true) {
                return (json!({"ok":true,"action":"disabled","output":name}), 0);
            }
            // Never leave the machine on a state that was not read back.
            let woken = lid_wake(&state);
            (
                json!({"ok":false,"error":format!("{name} did not turn off"),"restored":woken.0["ok"]}),
                5,
            )
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn planner_matches_legacy_golden_cases() {
        let fixtures: Value =
            serde_json::from_str(include_str!("../tests/fixtures/display-planner.json")).unwrap();
        for (index, case) in fixtures.as_array().unwrap().iter().enumerate() {
            assert_eq!(
                plan(&case["candidate"], &case["snapshot"]).unwrap(),
                case["expected"],
                "case {index}: {}",
                case["candidate"]
            );
        }
    }
    #[test]
    fn lua_monitor_command_never_uses_legacy_keyword_parser() {
        let cmd = json!([
            "hyprctl",
            "keyword",
            "monitor",
            "eDP-1,1920x1080@60Hz,0x0,1,transform,0,bitdepth,8,cm,srgb,vrr,0"
        ]);
        assert_eq!(
            lua_command(&cmd).unwrap(),
            r#"hl.monitor({output = "eDP-1", disabled = false, mode = "1920x1080@60Hz", position = "0x0", scale = 1, transform = 0, bitdepth = 8, cm = "srgb", vrr = 0})"#
        );
        assert_eq!(
            lua_command(&json!(["hyprctl", "keyword", "monitor", "eDP-1,disable"])).unwrap(),
            r#"hl.monitor({ output = "eDP-1", disabled = true, mirror = "" })"#
        );
        assert!(lua_command(&json!(["sh", "-c", "whoami"])).is_err());
    }
    #[test]
    fn lid_wakes_the_internal_panel_with_an_explicit_enable() {
        assert!(
            internal_output("eDP-1") && internal_output("LVDS-1") && !internal_output("HDMI-A-1")
        );
        let rule = json!({"name":"eDP-1","mode":"1920x1080@60.00Hz","x":0,"y":0,"scale":1.0,"transform":0,"bitdepth":10,"cm":"srgb"});
        assert_eq!(
            lid_enable_lua(&rule).unwrap(),
            r#"hl.monitor({output = "eDP-1", disabled = false, mode = "1920x1080@60.00Hz", position = "0x0", scale = 1, transform = 0, bitdepth = 10, cm = "srgb"})"#
        );
        assert_eq!(
            lid_disable_lua("eDP-1").unwrap(),
            r#"hl.monitor({ output = "eDP-1", disabled = true, mirror = "" })"#
        );
    }
    fn out(name: &str, disabled: bool) -> Value {
        json!({"name":name,"disabled":disabled,"width":1920,"height":1080,"refresh_hz":60.0,"x":0,"y":0,"scale":1.0,"transform":0})
    }
    #[test]
    fn lid_decides_from_the_lid_the_outputs_and_the_saved_state() {
        let saved = json!({"output":"eDP-1"});
        let none = json!({});
        let both = [out("eDP-1", false), out("HDMI-A-1", false)];
        assert_eq!(
            decide(&both, true, &none),
            LidAction::Disable("eDP-1".into())
        );
        assert_eq!(
            decide(&both, false, &none),
            LidAction::None("lid open or policy off")
        );
        assert_eq!(decide(&both, false, &saved), LidAction::Wake);
        // The external one left while the panel is off: wake, whatever else is going on.
        assert_eq!(
            decide(&[out("eDP-1", true), out("FALLBACK", false)], true, &saved),
            LidAction::Wake
        );
        assert_eq!(
            decide(&[out("eDP-1", true), out("HDMI-A-1", true)], true, &saved),
            LidAction::Wake
        );
        // Not outputs anybody looks at.
        for name in ["HEADLESS-1", "WL-1", "X11-1", "WAYLAND-1", "FALLBACK"] {
            assert_eq!(
                decide(&[out("eDP-1", false), out(name, false)], true, &none),
                LidAction::None("no external output"),
                "{name}"
            );
        }
        // Closed, external on, panel already off: nothing more to turn off.
        assert_eq!(
            decide(&[out("eDP-1", true), out("HDMI-A-1", false)], true, &saved),
            LidAction::None("internal output already off")
        );
        assert_eq!(
            decide(&[out("eDP-1", false)], true, &none),
            LidAction::None("no external output")
        );
    }
    #[test]
    fn a_panel_the_lid_turned_off_is_never_persisted_as_disabled() {
        let state = json!({"instance":session(),"output":"eDP-1","rule":{"name":"eDP-1","mode":"2560x1600@165.00Hz","x":0,"y":0,"scale":1.25,"transform":0,"bitdepth":10}});
        let mut listing = vec![out("eDP-1", true), out("HDMI-A-1", false)];
        lid_overlay(&mut listing, &state);
        let candidate = candidate_from_snapshot(&json!({"hyprland":listing}));
        let panel = &candidate["outputs"][0];
        assert_eq!(panel["enabled"], true, "{panel}");
        assert_eq!(
            (panel["scale"].as_f64(), panel["bitdepth"].as_i64()),
            (Some(1.25), Some(10))
        );
        assert_eq!(panel["mode"], "2560x1600@165.00Hz");
        // A user's own disabled output (no lid state) stays disabled; another instance's state is ignored.
        let mut own = vec![out("eDP-1", true)];
        lid_overlay(&mut own, &json!({}));
        assert_eq!(
            candidate_from_snapshot(&json!({"hyprland":own}))["outputs"][0]["enabled"],
            false
        );
        lid_overlay(
            &mut own,
            &json!({"instance":"another","output":"eDP-1","rule":state["rule"]}),
        );
        assert_eq!(own[0]["disabled"], true);
    }
    // ---- Explicit duplicate (I-3) ----
    fn two(mirror_of: &str) -> Value {
        let mut s = snapshot(1., 1920, 0);
        if !mirror_of.is_empty() {
            s["hyprland"][0]["mirror_of"] = json!(mirror_of);
        }
        s
    }
    fn dup(edp: Value, hdmi: Value) -> Value {
        let mut a = json!({"name":"eDP-1","mode":"1920x1080@60Hz","x":1920,"y":0,"scale":1.0});
        let mut b = json!({"name":"HDMI-A-1","mode":"1920x1080@60Hz","x":0,"y":0,"scale":1.0});
        for (o, extra) in [(&mut a, edp), (&mut b, hdmi)] {
            for (k, v) in extra.as_object().into_iter().flatten() {
                o[k] = v.clone();
            }
        }
        json!({"outputs":[a, b]})
    }
    fn errors(p: &Value) -> String {
        p["errors"].to_string()
    }
    #[test]
    fn an_explicit_duplicate_is_planned_in_one_batch_without_an_overlap_warning() {
        // eDP-1 shows HDMI-A-1: the rule carries `mirror`, at the same position as the source.
        let p = plan(
            &dup(json!({"mirror":"HDMI-A-1","x":0}), json!({})),
            &two(""),
        )
        .unwrap();
        assert_eq!(p["ok"], true, "{p}");
        assert!(p["warnings"].as_array().unwrap().is_empty(), "{p}");
        assert_eq!(p["candidate"]["outputs"][0]["mirror"], "HDMI-A-1");
        assert!(p["candidate"]["outputs"][1].get("mirror").is_none());
        let batches = eval_batches(&p).unwrap();
        assert_eq!(batches.len(), 1);
        assert!(
            batches[0].contains(r#"output = "eDP-1", disabled = false"#)
                && batches[0].contains(r#"mirror = "HDMI-A-1""#),
            "{}",
            batches[0]
        );
        assert_eq!(
            batches[0].matches("mirror").count(),
            1,
            "the source carries no mirror key: {}",
            batches[0]
        );
        // The same overlap without saying so stays a warning.
        let accidental = plan(&dup(json!({"x":0}), json!({})), &two("")).unwrap();
        assert!(
            errors(&accidental).len() == 2 && accidental["warnings"].as_array().unwrap().len() == 1,
            "{accidental}"
        );
    }
    #[test]
    fn stopping_a_duplicate_sends_an_explicit_empty_mirror() {
        // Hyprland keeps the old mirror when the key is absent: revert must clear it.
        let p = plan(&dup(json!({"mirror":""}), json!({})), &two("HDMI-A-1")).unwrap();
        assert_eq!(p["ok"], true, "{p}");
        let lua = eval_batches(&p).unwrap().join("\n");
        assert!(
            lua.contains(r#"output = "eDP-1", disabled = false"#) && lua.contains(r#"mirror = """#),
            "{lua}"
        );
        assert_eq!(lua.matches("mirror").count(), 1, "{lua}");
        // Nothing mirrors and nothing is asked: no mirror key at all (the legacy shape).
        let plain = plan(&dup(json!({}), json!({})), &two("")).unwrap();
        assert!(!eval_batches(&plain).unwrap().join("").contains("mirror"));
    }
    #[test]
    fn a_duplicate_that_cannot_work_is_rejected_before_applying() {
        let cases = [
            (
                dup(json!({"mirror":"HDMI-9"}), json!({})),
                "not currently known",
            ),
            (
                dup(json!({"mirror":"eDP-1"}), json!({})),
                "cannot duplicate itself",
            ),
            (
                dup(json!({"mirror":"HDMI-A-1"}), json!({"mirror":"eDP-1"})),
                "chains are not allowed",
            ),
            (
                dup(json!({"mirror":"HDMI-A-1"}), json!({"enabled":false})),
                "is off",
            ),
            (
                dup(json!({"mirror":"HDMI-A-1,x"}), json!({})),
                "invalid mirror source",
            ),
            (
                dup(json!({"enabled":false,"mirror":"HDMI-A-1"}), json!({})),
                "cannot mirror",
            ),
        ];
        for (candidate, expected) in cases {
            let p = plan(&candidate, &two("")).unwrap();
            assert_eq!(p["ok"], false, "{candidate}");
            assert!(errors(&p).contains(expected), "{expected}: {p}");
            assert!(p["commands"].as_array().unwrap().is_empty());
            assert!(eval_batches(&p).is_err(), "no eval for a rejected plan");
        }
        // A duplicate of an output the candidate leaves alone, but which already duplicates.
        let only = json!({"outputs":[{"name":"HDMI-A-1","mode":"1920x1080@60Hz","x":0,"y":0,"scale":1.0,"mirror":"eDP-1"}]});
        let p = plan(&only, &two("HDMI-A-1")).unwrap();
        assert!(errors(&p).contains("chains are not allowed"), "{p}");
    }
    #[test]
    fn a_duplicate_is_read_back_by_name_and_keeps_its_rule_position() {
        let live = two("HDMI-A-1");
        let candidate = candidate_from_snapshot(&live);
        assert_eq!(candidate["outputs"][0]["mirror"], "HDMI-A-1");
        assert_eq!(candidate["outputs"][1]["mirror"], "");
        // hyprctl reports the source's id; the probe turns it into the name.
        let listing = [
            json!({"id":0,"name":"eDP-1","mirrorOf":"none"}),
            json!({"id":3,"name":"HDMI-A-1","mirrorOf":"none"}),
        ];
        assert_eq!(
            mirror_source(&listing, &json!({"name":"eDP-1","mirrorOf":"3"})),
            "HDMI-A-1"
        );
        assert_eq!(mirror_source(&listing, &listing[0]), "");
        assert_eq!(mirror_source(&listing, &json!({"mirrorOf":"9"})), "");
        // The output reports its source's position (0,0); the saved rule position wins.
        let mut shown = vec![
            json!({"name":"eDP-1","x":0,"y":0,"mirror_of":"HDMI-A-1"}),
            json!({"name":"HDMI-A-1","x":0,"y":0,"mirror_of":""}),
        ];
        let state =
            json!({"instance":session(),"outputs":{"eDP-1":{"mirror":"HDMI-A-1","x":1920,"y":0}}});
        mirror_overlay(&mut shown, &state, &HashMap::new());
        assert_eq!(
            (shown[0]["x"].as_i64(), shown[1]["x"].as_i64()),
            (Some(1920), Some(0))
        );
        // A rule that no longer matches what Hyprland reports is ignored.
        let mut stale = vec![json!({"name":"eDP-1","x":0,"y":0,"mirror_of":""})];
        mirror_overlay(&mut stale, &state, &HashMap::new());
        assert_eq!(stale[0]["x"], 0);
    }
    #[test]
    fn an_output_that_duplicates_the_panel_keeps_the_panel_on_when_the_lid_closes() {
        let mut listing = vec![
            json!({"id":0,"name":"eDP-1","disabled":false,"mirrorOf":"none"}),
            json!({"id":1,"name":"HDMI-A-1","disabled":false,"mirrorOf":"0"}),
        ];
        assert_eq!(
            decide(&listing, true, &json!({})),
            LidAction::None("an output duplicates the internal panel")
        );
        // The panel duplicating the external one (the usual direction) is switched off as before.
        listing = vec![
            json!({"id":0,"name":"eDP-1","disabled":false,"mirrorOf":"1"}),
            json!({"id":1,"name":"HDMI-A-1","disabled":false,"mirrorOf":"none"}),
        ];
        assert_eq!(
            decide(&listing, true, &json!({})),
            LidAction::Disable("eDP-1".into())
        );
        // Waking the panel brings its duplicate back.
        let rule = lid_rule(&listing[0], &listing);
        assert_eq!(rule["mirror"], "HDMI-A-1");
        assert!(
            lid_enable_lua(&rule)
                .unwrap()
                .ends_with(r#"mirror = "HDMI-A-1"})"#)
        );
    }
    #[test]
    fn the_mirror_key_is_written_to_the_rule_and_saved_with_the_layout() {
        assert_eq!(
            lua_command(&json!([
                "hyprctl",
                "keyword",
                "monitor",
                "eDP-1,1920x1080@60Hz,0x0,1,transform,0,bitdepth,8,cm,srgb,vrr,0,mirror,HDMI-A-1"
            ]))
            .unwrap(),
            r#"hl.monitor({output = "eDP-1", disabled = false, mode = "1920x1080@60Hz", position = "0x0", scale = 1, transform = 0, bitdepth = 8, cm = "srgb", vrr = 0, mirror = "HDMI-A-1"})"#
        );
        let item = json!({"name":"eDP-1","enabled":true,"mode":"1920x1080@60Hz","x":1920,"y":0,"scale":1.0,"transform":0,"mirror":"HDMI-A-1"});
        let on = render_block(&item, None).unwrap();
        assert!(on.contains(r#"mirror = "HDMI-A-1","#), "{on}");
        let off = render_block(&json!({"name":"eDP-1","enabled":true,"mode":"1920x1080@60Hz","x":1920,"y":0,"scale":1.0,"transform":0}), Some(&on["-- CORTETSU_DISPLAY_MANAGED\n".len()..])).unwrap();
        assert!(!off.contains("mirror"), "{off}");
    }
    #[test]
    fn saving_a_duplicate_rewrites_only_that_output_and_stopping_it_removes_the_key() {
        let file = "hl.monitor({\n    output = \"eDP-1\",\n    mode = \"preferred\",\n})\n";
        let on = json!({"outputs":[{"name":"eDP-1","enabled":true,"mode":"1920x1080@60Hz","x":1920,"y":0,"scale":1.0,"transform":0,"mirror":"HDMI-A-1"}]});
        let (saved, managed) = rewrite_config(file, &on).unwrap();
        assert_eq!(managed, ["eDP-1"]);
        assert!(
            saved.contains(r#"mirror = "HDMI-A-1","#) && saved.contains(r#"position = "1920x0""#),
            "{saved}"
        );
        let off = json!({"outputs":[{"name":"eDP-1","enabled":true,"mode":"1920x1080@60Hz","x":1920,"y":0,"scale":1.0,"transform":0}]});
        let (cleared, _) = rewrite_config(&saved, &off).unwrap();
        assert!(!cleared.contains("mirror"), "{cleared}");
    }
    #[test]
    fn a_candidate_without_the_mirror_key_keeps_the_live_duplicate() {
        // A colour profile or a partial preview names no mirror: it must not cut it.
        let partial =
            json!({"outputs":[{"name":"eDP-1","mode":"1920x1080@60Hz","x":1920,"cm":"srgb"}]});
        let p = plan(&partial, &two("HDMI-A-1")).unwrap();
        assert_eq!(p["ok"], true, "{p}");
        assert_eq!(p["candidate"]["outputs"][0]["mirror"], "HDMI-A-1");
        let lua = eval_batches(&p).unwrap().join("\n");
        assert!(
            lua.contains(r#"mirror = "HDMI-A-1""#) && !lua.contains(r#"mirror = """#),
            "{lua}"
        );
        // Saying so explicitly is what stops it.
        let stop = plan(
            &json!({"outputs":[{"name":"eDP-1","mode":"1920x1080@60Hz","mirror":""}]}),
            &two("HDMI-A-1"),
        )
        .unwrap();
        assert!(stop["candidate"]["outputs"][0].get("mirror").is_none());
        assert!(
            eval_batches(&stop)
                .unwrap()
                .join("")
                .contains(r#"mirror = """#)
        );
        // A snapshot is always explicit, so restoring it clears a duplicate made since.
        let snap = candidate_from_snapshot(&two(""));
        assert_eq!(snap["outputs"][0]["mirror"], "");
        let back = plan(&snap, &two("HDMI-A-1")).unwrap();
        assert!(
            eval_batches(&back)
                .unwrap()
                .join("")
                .contains(r#"mirror = """#),
            "{back}"
        );
    }
    #[test]
    fn turning_an_output_off_clears_its_duplicate_and_a_dead_source_is_refused() {
        let off = plan(&dup(json!({"enabled":false}), json!({})), &two("HDMI-A-1")).unwrap();
        assert_eq!(off["ok"], true, "{off}");
        assert_eq!(
            off["commands"][0][3], "eDP-1,disable",
            "the command keeps the legacy shape"
        );
        assert!(
            eval_batches(&off).unwrap()[0]
                .contains(r#"output = "eDP-1", disabled = true, mirror = """#)
        );
        // Persisted: the rule of an output that is off carries no mirror.
        let block = "hl.monitor({\n    output = \"eDP-1\",\n    mirror = \"HDMI-A-1\",\n})";
        let saved = render_block(&json!({"name":"eDP-1","enabled":false}), Some(block)).unwrap();
        assert!(
            saved.contains("disabled = true") && !saved.contains("mirror"),
            "{saved}"
        );
        // An output the candidate leaves alone that duplicates an output it turns off.
        let p = plan(&json!({"outputs":[{"name":"HDMI-A-1","enabled":false},{"name":"eDP-1","enabled":true,"mode":"1920x1080@60Hz","mirror":""}]}), &two("")).unwrap();
        assert_eq!(p["ok"], true);
        let mut live = two("HDMI-A-1");
        live["hyprland"][1]["mirror_of"] = json!("");
        let p = plan(
            &json!({"outputs":[{"name":"HDMI-A-1","enabled":false}]}),
            &live,
        )
        .unwrap();
        assert!(errors(&p).contains("is off"), "{p}");
    }
    #[test]
    fn a_duplicate_keeps_its_rule_position_from_the_state_or_the_saved_file() {
        let state =
            json!({"instance":session(),"outputs":{"eDP-1":{"mirror":"HDMI-A-1","x":1920,"y":0}}});
        let saved = HashMap::from([("eDP-1".to_string(), json!({"position":[300,40]}))]);
        let none = HashMap::new();
        let at = |s: &Value, c: &HashMap<String, Value>, m: &str| {
            kept_position(s, c, "eDP-1", m).map(|(x, y)| (x.as_i64().unwrap(), y.as_i64().unwrap()))
        };
        assert_eq!(at(&state, &none, "HDMI-A-1"), Some((1920, 0)));
        // After a restart there is no state: hypr-user.lua says where the rule puts it.
        assert_eq!(at(&json!({}), &saved, "HDMI-A-1"), Some((300, 40)));
        assert_eq!(
            at(&state, &none, "DP-1"),
            None,
            "a state for another source is not used"
        );
        assert_eq!(
            at(
                &json!({"instance":"another","outputs":state["outputs"]}),
                &none,
                "HDMI-A-1"
            ),
            None
        );
        // The panel the lid saves for waking has the rule's place, not the source's.
        let listing = [
            json!({"id":0,"name":"eDP-1","mirrorOf":"1","x":0,"y":0,"width":1920,"height":1080,"refreshRate":60.0,"scale":1.0,"transform":0}),
            json!({"id":1,"name":"HDMI-A-1","mirrorOf":"none"}),
        ];
        let rule = lid_rule_with(&listing[0], &listing, &json!({}), &saved);
        assert_eq!(
            (
                rule["x"].as_i64(),
                rule["y"].as_i64(),
                rule["mirror"].as_str()
            ),
            (Some(300), Some(40), Some("HDMI-A-1"))
        );
        let rule = lid_rule_with(&listing[0], &listing, &state, &none);
        assert_eq!(
            (rule["x"].as_i64(), rule["y"].as_i64()),
            (Some(1920), Some(0))
        );
        assert!(
            lid_enable_lua(&rule)
                .unwrap()
                .contains(r#"position = "1920x0""#)
        );
        let text = "hl.monitor({\n    output = \"eDP-1\",\n    position = \"-1920x40\",\n})";
        assert_eq!(blocks(text).len(), 1);
        assert!(
            Regex::new(r#"(?m)^\s*position\s*=\s*"(-?\d+)x(-?\d+)""#)
                .unwrap()
                .is_match(text)
        );
    }
    // Layout Hyprland holds after each eval: (name, x, y, logical w, logical h).
    fn after_batches(start: &[(&str, f64, f64, f64, f64)], batches: &[String]) -> Vec<Vec<String>> {
        let mut layout: Vec<(String, f64, f64, f64, f64)> = start
            .iter()
            .map(|(n, x, y, w, h)| (n.to_string(), *x, *y, *w, *h))
            .collect();
        let field = |line: &str, key: &str| -> String {
            let at = line.find(&format!("{key} = ")).unwrap() + key.len() + 3;
            line[at..]
                .trim_start_matches('"')
                .split(['"', ',', '}'])
                .next()
                .unwrap()
                .trim()
                .to_string()
        };
        let mut overlaps = vec![];
        for batch in batches {
            for line in batch.lines() {
                let name = field(line, "output");
                let (w, h) = dimensions(&field(line, "mode")).unwrap();
                let scale: f64 = field(line, "scale").parse().unwrap();
                let (x, y) = field(line, "position")
                    .split_once('x')
                    .map(|(a, b)| (a.parse().unwrap(), b.parse().unwrap()))
                    .unwrap();
                let entry = layout.iter_mut().find(|m| m.0 == name).unwrap();
                *entry = (name, x, y, w / scale, h / scale);
            }
            let mut found = vec![];
            for (a, l) in layout.iter().enumerate() {
                for r in &layout[a + 1..] {
                    if !(l.1 + l.3 <= r.1
                        || r.1 + r.3 <= l.1
                        || l.2 + l.4 <= r.2
                        || r.2 + r.4 <= l.2)
                    {
                        found.push(format!("{} / {}", l.0, r.0));
                    }
                }
            }
            overlaps.push(found);
        }
        overlaps
    }
    fn snapshot(scale: f64, edp_x: i64, hdmi_x: i64) -> Value {
        let mon = |name: &str, x: i64, scale: f64| json!({"name":name,"width":1920,"height":1080,"refresh_hz":60.0,"x":x,"y":0,"scale":scale,"transform":0,"available_modes":["1920x1080@60Hz"],"current_format":"XRGB8888","vrr":false,"max_bpc":8});
        json!({"hyprland":[mon("eDP-1", edp_x, 1.), mon("HDMI-A-1", hdmi_x, scale)]})
    }
    fn candidate(hdmi_scale: f64, edp_x: i64) -> Value {
        json!({"outputs":[
            {"name":"eDP-1","mode":"1920x1080@60Hz","x":edp_x,"y":0,"scale":1.0},
            {"name":"HDMI-A-1","mode":"1920x1080@60Hz","x":0,"y":0,"scale":hdmi_scale}]})
    }
    // eDP is listed first, so one eval per monitor moved it to 1280/1536 while HDMI
    // still measured 1920 logical; reverting hits the mirror image of that.
    #[test]
    fn monitor_changes_never_pass_through_an_overlapping_layout() {
        for (scale, edp_x) in [(1.5, 1280_i64), (1.25, 1536)] {
            let original = snapshot(1., 1920, 0);
            let start = [
                ("eDP-1", 1920., 0., 1920., 1080.),
                ("HDMI-A-1", 0., 0., 1920., 1080.),
            ];
            let forward = plan(&candidate(scale, edp_x), &original).unwrap();
            assert_eq!(forward["ok"], true, "{forward}");
            let batches = eval_batches(&forward).unwrap();
            for (step, found) in after_batches(&start, &batches).iter().enumerate() {
                assert!(
                    found.is_empty(),
                    "apply {scale}: step {step} overlaps {found:?}"
                );
            }
            // Reverting: the live layout is the candidate, the plan is the original.
            let live = snapshot(scale, edp_x, 0);
            let back = plan(&candidate(1., 1920), &live).unwrap();
            let moved = [
                ("eDP-1", edp_x as f64, 0., 1920., 1080.),
                ("HDMI-A-1", 0., 0., 1920. / scale, 1080. / scale),
            ];
            let batches = eval_batches(&back).unwrap();
            for (step, found) in after_batches(&moved, &batches).iter().enumerate() {
                assert!(
                    found.is_empty(),
                    "revert {scale}: step {step} overlaps {found:?}"
                );
            }
        }
    }
}
