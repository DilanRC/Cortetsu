// F5 H-1: removable volumes for the Hardware Center. No root: the list comes
// from `lsblk --json` (util-linux is always present; UDisks2 is only
// activatable on this machine and its D-Bus object tree would add a client
// for the same facts) and the actions go through `udisksctl`, which asks
// polkit as the user.
//
// The classifier is pure (JSON in, JSON out) so the cases that matter - the
// system disk, a card reader with no card, a locked LUKS stick - are tested
// with real lsblk output. An action never trusts the device the view named:
// it reads lsblk again, runs the same classifier and refuses anything the
// classifier does not call a removable volume, like `--signal` rereads the
// process start time right before kill(2).
use crate::util::*;
use regex::Regex;
use serde_json::{Value, json};

// A tree with any of these mounted (or a swap) is the running system, whatever
// bus it hangs from: a root on a USB disk must never be offered for ejection.
const SYSTEM_MOUNTS: [&str; 9] = [
    "/",
    "/boot",
    "/boot/efi",
    "/efi",
    "/home",
    "/usr",
    "/var",
    "/etc",
    "/nix",
];
// Filesystem signatures that are not something udisks can mount directly.
// A locked LUKS partition only becomes a volume once unlocked, and then its
// `crypt` child is the one listed.
const NOT_MOUNTABLE: [&str; 11] = [
    "crypto_LUKS",
    "BitLocker",
    "LVM2_member",
    "linux_raid_member",
    "isw_raid_member",
    "ddf_raid_member",
    "zfs_member",
    "swap",
    "ceph_bluestore",
    "bcache",
    "stratis",
];

fn num(v: &Value) -> Option<u64> {
    v.as_u64()
        .or_else(|| v.as_str().and_then(|s| s.parse().ok()))
}
// lsblk 2.42 prints booleans, older ones "0"/"1".
fn on(v: &Value) -> bool {
    match v {
        Value::Bool(b) => *b,
        Value::String(s) => s == "1" || s == "true",
        Value::Number(n) => n.as_u64() == Some(1),
        _ => false,
    }
}
fn str_of<'a>(v: &'a Value, key: &str) -> &'a str {
    v.get(key).and_then(Value::as_str).unwrap_or("").trim()
}
fn mountpoints(node: &Value) -> Vec<String> {
    let mut points: Vec<String> = match node.get("mountpoints") {
        Some(Value::Array(list)) => list
            .iter()
            .filter_map(Value::as_str)
            .map(str::to_string)
            .collect(),
        _ => vec![],
    };
    // Older util-linux: a single "mountpoint" string.
    if let Some(p) = node.get("mountpoint").and_then(Value::as_str) {
        points.push(p.to_string());
    }
    points.retain(|p| !p.is_empty());
    points
}
fn tree_is_system(node: &Value) -> bool {
    let own = mountpoints(node);
    if own
        .iter()
        .any(|p| SYSTEM_MOUNTS.contains(&p.as_str()) || p == "[SWAP]")
        || str_of(node, "fstype") == "swap"
    {
        return true;
    }
    children_of(node).iter().any(tree_is_system)
}
fn children_of(node: &Value) -> Vec<Value> {
    node.get("children")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default()
}
// Only buses and flags that mean "a person can pull it out". A SATA or NVMe
// data disk that reports hotplug is internal and is not offered.
fn removable_drive(disk: &Value) -> bool {
    let name = str_of(disk, "name");
    let transport = str_of(disk, "tran");
    on(&disk["rm"]) || transport == "usb" || (name.starts_with("mmcblk") && on(&disk["hotplug"]))
}
fn volume(node: &Value, disk: &Value, encrypted: bool) -> Option<Value> {
    let fstype = str_of(node, "fstype");
    let size = node.get("size").and_then(num).unwrap_or(0);
    if fstype.is_empty() || NOT_MOUNTABLE.contains(&fstype) || size == 0 {
        return None;
    }
    let device = str_of(node, "path");
    if !device.starts_with("/dev/") {
        return None;
    }
    let mount = mountpoints(node).into_iter().next();
    let used = node.get("fsused").and_then(num);
    let free = node.get("fsavail").and_then(num);
    let usage = used.map(|u| round(u as f64 * 100.0 / size as f64, 1));
    let disk_name = str_of(disk, "name");
    let transport = str_of(disk, "tran");
    let kind = if disk_name.starts_with("mmcblk") || transport == "mmc" {
        "card"
    } else if transport == "usb" {
        "usb"
    } else {
        "disk"
    };
    let label = str_of(node, "label");
    let model = [str_of(disk, "vendor"), str_of(disk, "model")]
        .iter()
        .filter(|s| !s.is_empty())
        .cloned()
        .collect::<Vec<_>>()
        .join(" ");
    Some(json!({
        "device": device,
        "name": str_of(node, "name"),
        "label": label,
        "title": if !label.is_empty() { label.to_string() }
            else if !str_of(node, "partlabel").is_empty() { str_of(node, "partlabel").to_string() }
            else if !model.is_empty() { model.clone() }
            else { str_of(node, "name").to_string() },
        "size_bytes": size,
        "fstype": fstype,
        "mounted": mount.is_some(),
        "mountpoint": mount.unwrap_or_default(),
        "used_bytes": used,
        "free_bytes": free,
        "usage": usage,
        "read_only": on(&node["ro"]),
        "encrypted": encrypted,
        "removable": true,
        "kind": kind,
        "drive": str_of(disk, "path"),
        "drive_model": model,
    }))
}
fn collect(node: &Value, disk: &Value, encrypted: bool, out: &mut Vec<Value>) {
    let kids = children_of(node);
    let is_crypt = str_of(node, "type") == "crypt";
    // A partitioned disk is its partitions; a bare disk with a filesystem
    // (a card formatted without a table) is itself.
    if (str_of(node, "type") != "disk" || kids.is_empty())
        && let Some(v) = volume(node, disk, encrypted || is_crypt)
    {
        out.push(v);
    }
    for kid in &kids {
        collect(kid, disk, encrypted || is_crypt, out);
    }
}
// The volumes this module may touch, in lsblk order. Pure.
pub fn classify(lsblk: &Value) -> Vec<Value> {
    let mut out = vec![];
    for disk in lsblk
        .get("blockdevices")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
    {
        if str_of(disk, "type") != "disk" && str_of(disk, "type") != "loop" {
            continue;
        }
        if str_of(disk, "type") == "loop" || !removable_drive(disk) || tree_is_system(disk) {
            continue;
        }
        collect(disk, disk, false, &mut out);
    }
    out
}

fn read_lsblk() -> Result<Value> {
    let out = run_str(
        "lsblk",
        &[
            "--json",
            "-b",
            "-o",
            "NAME,PATH,LABEL,PARTLABEL,SIZE,FSTYPE,MOUNTPOINTS,RM,HOTPLUG,TYPE,FSUSED,FSAVAIL,RO,PKNAME,MODEL,VENDOR,TRAN",
        ],
        10.0,
    )
    .map_err(|e| format!("lsblk: {e}"))?;
    if out.code != 0 {
        return Err(format!("lsblk: {}", out.detail()));
    }
    serde_json::from_str(&out.stdout).map_err(|e| format!("lsblk: {e}"))
}
pub fn list() -> (Value, i32) {
    match read_lsblk() {
        Ok(v) => (json!({"volumes": classify(&v), "time": now()}), 0),
        Err(e) => (json!({"error": e, "volumes": []}), 1),
    }
}

// What udisksctl said, as a stable word the view translates. udisksctl output
// is run with LC_ALL=C below, so the matching is on its English.
pub fn outcome_of(code: i32, stderr: &str) -> &'static str {
    if code == 0 {
        return "ok";
    }
    let s = stderr.to_lowercase();
    if s.contains("notauthorized") || s.contains("not authorized") {
        "denied"
    } else if s.contains("devicebusy") || s.contains("target is busy") || s.contains("is busy") {
        "busy"
    } else if s.contains("alreadymounted") || s.contains("already mounted") {
        "already-mounted"
    } else if s.contains("notmounted") || s.contains("not mounted") {
        "not-mounted"
    } else if s.contains("notsupported")
        || s.contains("not supported")
        || s.contains("cannot be powered off")
    {
        "unsupported"
    } else {
        "failed"
    }
}
fn udisks(args: &[&str]) -> (&'static str, String) {
    let mut command = std::process::Command::new("udisksctl");
    command.args(args).env("LC_ALL", "C").env("LANG", "C");
    match run_command(command, 30.0) {
        Ok(o) => (outcome_of(o.code, &o.stderr), o.detail()),
        Err(e) if e.contains("No such file") => ("unavailable", e),
        Err(e) => ("failed", e),
    }
}
fn device_arg(arg: &str) -> Option<(&str, &str)> {
    let (action, device) = arg.split_once(':')?;
    let pattern = Regex::new(r"^/dev/(mapper/)?[A-Za-z0-9._+-]+$").ok()?;
    (["mount", "unmount", "eject"].contains(&action) && pattern.is_match(device))
        .then_some((action, device))
}
pub fn act(arg: &str) -> (Value, i32) {
    let Some((action, device)) = device_arg(arg) else {
        eprintln!("cortetsu-hardware-probe: --volume requires mount|unmount|eject:/dev/NAME");
        return (Value::Null, 2);
    };
    let reply = |outcome: &str, detail: String, mountpoint: &str| {
        (
            json!({"action": action, "device": device, "outcome": outcome, "detail": detail, "mountpoint": mountpoint}),
            0,
        )
    };
    let volumes = match read_lsblk() {
        Ok(v) => classify(&v),
        Err(e) => return reply("failed", e, ""),
    };
    // The view's list may be old: the device must still be a removable volume now.
    let Some(target) = volumes.iter().find(|v| v["device"] == device) else {
        return reply("not-removable", String::new(), "");
    };
    match action {
        "mount" => {
            let (outcome, detail) = udisks(&["mount", "-b", device, "--no-user-interaction"]);
            // "Mounted /dev/sdb1 at /run/media/u/LABEL."
            let at = detail
                .split_once(" at ")
                .map(|(_, p)| p.trim().trim_end_matches('.').to_string())
                .unwrap_or_default();
            reply(outcome, detail, &at)
        }
        "unmount" => {
            let (outcome, detail) = udisks(&["unmount", "-b", device, "--no-user-interaction"]);
            reply(outcome, detail, "")
        }
        _ => {
            // Eject: every mounted volume of the same drive first, then the drive.
            let drive = target["drive"].as_str().unwrap_or("").to_string();
            for v in volumes
                .iter()
                .filter(|v| v["drive"] == drive.as_str() && v["mounted"] == true)
            {
                let part = v["device"].as_str().unwrap_or("");
                let (outcome, detail) = udisks(&["unmount", "-b", part, "--no-user-interaction"]);
                if outcome != "ok" && outcome != "not-mounted" {
                    return reply(outcome, detail, "");
                }
            }
            let (outcome, detail) = udisks(&["power-off", "-b", &drive, "--no-user-interaction"]);
            // A card reader or a drive udisks cannot power down is still safe to pull.
            match outcome {
                "unsupported" => reply("unmounted", detail, ""),
                other => reply(other, detail, ""),
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn fixture() -> Value {
        serde_json::from_str(include_str!("../tests/fixtures/lsblk-volumes.json")).unwrap()
    }
    fn devices(v: &[Value]) -> Vec<&str> {
        v.iter().map(|x| x["device"].as_str().unwrap()).collect()
    }

    #[test]
    fn lists_only_removable_mountable_volumes() {
        let volumes = classify(&fixture());
        // The stick's data partition and the card's bare filesystem, the
        // unlocked LUKS stick; never the system NVMe, the zram swap, the
        // loop image, the empty card reader or a stick with no filesystem.
        assert_eq!(
            devices(&volumes),
            [
                "/dev/sdb1",
                "/dev/sdc1",
                "/dev/mmcblk0",
                "/dev/mapper/luks-5a1c"
            ]
        );
    }
    #[test]
    fn a_mounted_stick_reports_mount_and_use() {
        let volumes = classify(&fixture());
        let stick = &volumes[0];
        assert_eq!(stick["title"], "FOTOS");
        assert_eq!(stick["fstype"], "exfat");
        assert_eq!(stick["mounted"], true);
        assert_eq!(stick["mountpoint"], "/run/media/user/FOTOS");
        assert_eq!(stick["size_bytes"], 64021856256u64);
        assert_eq!(stick["used_bytes"], 12884901888u64);
        assert_eq!(stick["usage"], 20.1);
        assert_eq!(stick["kind"], "usb");
        assert_eq!(stick["drive"], "/dev/sdb");
        assert_eq!(stick["drive_model"], "SanDisk Ultra");
        assert_eq!(stick["removable"], true);
    }
    #[test]
    fn an_unmounted_volume_has_no_use_and_a_bare_card_is_listed() {
        let volumes = classify(&fixture());
        let ntfs = &volumes[1];
        assert_eq!(ntfs["mounted"], false);
        assert_eq!(ntfs["mountpoint"], "");
        assert!(ntfs["used_bytes"].is_null() && ntfs["usage"].is_null());
        assert_eq!(ntfs["title"], "Backup");
        let card = &volumes[2];
        assert_eq!(card["kind"], "card");
        assert_eq!(card["fstype"], "vfat");
        assert_eq!(card["drive"], "/dev/mmcblk0");
    }
    #[test]
    fn luks_lists_only_the_unlocked_device() {
        let volumes = classify(&fixture());
        let crypt = &volumes[3];
        assert_eq!(crypt["encrypted"], true);
        assert_eq!(crypt["fstype"], "ext4");
        assert_eq!(crypt["drive"], "/dev/sdd");
        assert!(!devices(&volumes).contains(&"/dev/sdd1"));
    }
    #[test]
    fn a_system_root_on_usb_is_never_offered() {
        let mut v = fixture();
        // Same stick, but now it carries the running system.
        v["blockdevices"][1]["children"][0]["mountpoints"] = json!(["/"]);
        assert!(!devices(&classify(&v)).contains(&"/dev/sdb1"));
    }
    #[test]
    fn an_internal_disk_that_reports_hotplug_is_not_removable() {
        let mut v = fixture();
        v["blockdevices"][3]["hotplug"] = json!(true);
        assert!(
            devices(&classify(&v))
                .iter()
                .all(|d| !d.starts_with("/dev/sdf"))
        );
    }
    #[test]
    fn older_lsblk_string_booleans_and_single_mountpoint_parse() {
        let v = json!({"blockdevices":[{
            "name":"sdz","path":"/dev/sdz","type":"disk","rm":"1","hotplug":"1","tran":"usb",
            "size":"1000","fstype":"vfat","mountpoint":"/mnt/x","ro":"0","fsused":"250","label":"X"}]});
        let volumes = classify(&v);
        assert_eq!(devices(&volumes), ["/dev/sdz"]);
        assert_eq!(volumes[0]["mounted"], true);
        assert_eq!(volumes[0]["usage"], 25.0);
    }
    #[test]
    fn udisks_errors_become_stable_outcomes() {
        assert_eq!(outcome_of(0, ""), "ok");
        assert_eq!(
            outcome_of(
                1,
                "Error unmounting /dev/sdb1: GDBus.Error:org.freedesktop.UDisks2.Error.DeviceBusy: target is busy"
            ),
            "busy"
        );
        assert_eq!(
            outcome_of(
                1,
                "Error mounting /dev/sdb1: GDBus.Error:org.freedesktop.UDisks2.Error.NotAuthorizedCanObtain: Not authorized to perform operation"
            ),
            "denied"
        );
        assert_eq!(
            outcome_of(
                1,
                "...Error.AlreadyMounted: Device /dev/sdb1 is already mounted at"
            ),
            "already-mounted"
        );
        assert_eq!(
            outcome_of(1, "...Error.NotMounted: Device is not mounted"),
            "not-mounted"
        );
        assert_eq!(
            outcome_of(1, "...Error.NotSupported: cannot be powered off"),
            "unsupported"
        );
        assert_eq!(outcome_of(1, "something else"), "failed");
    }
    #[test]
    fn the_device_argument_is_a_dev_path_and_a_known_action() {
        assert_eq!(device_arg("mount:/dev/sdb1"), Some(("mount", "/dev/sdb1")));
        assert_eq!(
            device_arg("eject:/dev/mapper/luks-5a1c"),
            Some(("eject", "/dev/mapper/luks-5a1c"))
        );
        assert_eq!(device_arg("mount:/etc/passwd"), None);
        assert_eq!(device_arg("mount:/dev/../etc/passwd"), None);
        assert_eq!(device_arg("mount:/dev/sdb1;reboot"), None);
        assert_eq!(device_arg("format:/dev/sdb1"), None);
        assert_eq!(device_arg("mount:-b"), None);
    }
}
