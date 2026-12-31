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
use std::sync::LazyLock;

// A tree with any of these mounted (or a swap) is the running system, whatever
// bus it hangs from: a root on a USB disk must never be offered for ejection.
// Matched as a path prefix on a boundary (`/var` and `/var/lib/docker`, not
// `/variety`). `/` itself only matches exactly, or nothing could be removable;
// `/run/media/...` is where udisks mounts a stick and stays legitimate.
const SYSTEM_MOUNTS: [&str; 14] = [
    "/",
    "/boot",
    "/efi",
    "/home",
    "/usr",
    "/var",
    "/etc",
    "/nix",
    "/opt",
    "/srv",
    "/root",
    "/run/archiso",
    "/run/initramfs",
    "/sysroot",
];
static DEVICE_PATH: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"^/dev/(mapper/)?[A-Za-z0-9._+-]+$").expect("device regex"));

fn is_system_mount(point: &str) -> bool {
    point == "[SWAP]"
        || SYSTEM_MOUNTS.iter().any(|m| {
            point == *m || (*m != "/" && point.strip_prefix(m).is_some_and(|r| r.starts_with('/')))
        })
}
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
    // A volume group or a RAID set can span several disks and carry the system
    // on another one: its whole tree stays out, whatever is mounted on it now.
    let kind = str_of(node, "type");
    if own.iter().any(|p| is_system_mount(p))
        || str_of(node, "fstype") == "swap"
        || kind.starts_with("lvm")
        || kind.starts_with("raid")
        || kind == "md"
        || str_of(node, "fstype") == "LVM2_member"
        || str_of(node, "fstype").ends_with("_raid_member")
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
// Drives that share one physical USB device (a multi-slot reader shows each
// slot as its own disk on one SCSI host) share a group; powering one off
// powers all of them. Anything else is its own group.
fn group_of(disk: &Value) -> String {
    let host = str_of(disk, "hctl").split(':').next().unwrap_or("");
    if str_of(disk, "tran") == "usb" && !host.is_empty() {
        format!("usb-host-{host}")
    } else {
        str_of(disk, "path").to_string()
    }
}
// What a drive is, to notice a different one at the same /dev name.
fn drive_identity(disk: &Value) -> String {
    format!(
        "{}|{}|{}|{}",
        str_of(disk, "maj:min"),
        str_of(disk, "serial"),
        str_of(disk, "model"),
        str_of(disk, "size")
    )
}
/// Without the numbers of the kernel: another drive can take the same ones.
fn identity_of(node: &Value, disk: &Value) -> String {
    [
        str_of(disk, "serial"),
        str_of(disk, "model"),
        &s(&disk["size"]),
        str_of(node, "uuid"),
        &s(&node["size"]),
    ]
    .join("|")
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
    let crypt = str_of(node, "type") == "crypt";
    let pkname = str_of(node, "pkname");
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
        "crypt": crypt,
        // The LUKS container that closing this device needs `lock` on.
        "parent": if crypt && !pkname.is_empty() { format!("/dev/{pkname}") } else { String::new() },
        "group": group_of(disk),
        // The drive and this filesystem: what an action must still find here.
        "identity": identity_of(node, disk),
    }))
}
fn collect(node: &Value, disk: &Value, encrypted: bool, out: &mut Vec<Value>) {
    let kids = children_of(node);
    let is_crypt = str_of(node, "type") == "crypt";
    // A partitioned disk is its partitions; a bare disk with a filesystem
    // (a card formatted without a table) is itself.
    let kind = str_of(node, "type");
    if ["disk", "part", "crypt"].contains(&kind)
        && (kind != "disk" || kids.is_empty())
        && let Some(v) = volume(node, disk, encrypted || is_crypt)
        // Multipath and similar show one device under several parents.
        && !out.iter().any(|o| o["device"] == v["device"])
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
        if str_of(disk, "type") != "disk" || !removable_drive(disk) || tree_is_system(disk) {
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
            "NAME,PATH,LABEL,PARTLABEL,SIZE,FSTYPE,MOUNTPOINTS,RM,HOTPLUG,TYPE,FSUSED,FSAVAIL,RO,PKNAME,MODEL,VENDOR,TRAN,HCTL,SERIAL,UUID,MAJ:MIN",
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
    (["mount", "unmount", "eject"].contains(&action) && DEVICE_PATH.is_match(device))
        .then_some((action, device))
}
pub fn act(arg: &str, identity: Option<&str>) -> (Value, i32) {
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
    let raw = match read_lsblk() {
        Ok(v) => v,
        Err(e) => return reply("failed", e, ""),
    };
    let volumes = classify(&raw);
    // The view's list may be old: the device must still be a removable volume now.
    let Some(target) = volumes.iter().find(|v| v["device"] == device) else {
        return reply("not-removable", String::new(), "");
    };
    if identity.is_some_and(|seen| target["identity"] != seen) {
        return reply("replaced", String::new(), "");
    }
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
        _ => eject(&raw, &volumes, target, &reply),
    }
}

// Eject one drive: the volumes mounted on it, then its open LUKS containers,
// then the drive. Stops at the first failure and says what was already done.
fn eject(
    raw: &Value,
    volumes: &[Value],
    target: &Value,
    reply: &dyn Fn(&str, String, &str) -> (Value, i32),
) -> (Value, i32) {
    let drive = target["drive"].as_str().unwrap_or("").to_string();
    let group = target["group"].as_str().unwrap_or("").to_string();
    let title = |v: &Value| v["title"].as_str().unwrap_or("").to_string();
    // Powering off a multi-slot reader powers off every slot: another slot with
    // something mounted could lose data, so that eject is refused outright
    // (the safest choice; the view tells the person to unmount those first).
    let siblings: Vec<String> = volumes
        .iter()
        .filter(|v| {
            v["group"] == group.as_str() && v["drive"] != drive.as_str() && v["mounted"] == true
        })
        .map(title)
        .collect();
    if !siblings.is_empty() {
        return reply("siblings-mounted", siblings.join(", "), "");
    }
    let identity = raw_drive(raw, &drive).map(drive_identity);
    let mut done: Vec<String> = vec![];
    let partial = |(mut v, c): (Value, i32), blocked: &str, done: &[String]| {
        v["unmounted"] = json!(done);
        v["blocked"] = json!(blocked);
        (v, c)
    };
    for v in volumes
        .iter()
        .filter(|v| v["drive"] == drive.as_str() && v["mounted"] == true)
    {
        let part = v["device"].as_str().unwrap_or("");
        let (outcome, detail) = udisks(&["unmount", "-b", part, "--no-user-interaction"]);
        if outcome != "ok" && outcome != "not-mounted" {
            return partial(reply(outcome, detail, ""), part, &done);
        }
        done.push(part.to_string());
    }
    let mut parents: Vec<&str> = volumes
        .iter()
        .filter(|v| v["drive"] == drive.as_str() && v["crypt"] == true)
        .filter_map(|v| v["parent"].as_str().filter(|p| !p.is_empty()))
        .collect();
    parents.sort();
    parents.dedup();
    for parent in parents {
        let (outcome, detail) = udisks(&["lock", "-b", parent, "--no-user-interaction"]);
        if outcome != "ok" {
            return partial(reply("lock-failed", detail, ""), parent, &done);
        }
    }
    // The unmounts took time: the same /dev name must still be the same drive,
    // still removable and still not the system, before it is powered off.
    let still = read_lsblk().ok().and_then(|now| {
        let disk = raw_drive(&now, &drive)?;
        (removable_drive(disk) && !tree_is_system(disk) && Some(drive_identity(disk)) == identity)
            .then_some(())
    });
    if still.is_none() {
        return partial(reply("not-removable", String::new(), ""), "", &done);
    }
    let (outcome, detail) = udisks(&["power-off", "-b", &drive, "--no-user-interaction"]);
    // A card reader or a drive udisks cannot power down is still safe to pull.
    let outcome = if outcome == "unsupported" {
        "unmounted"
    } else {
        outcome
    };
    partial(reply(outcome, detail, ""), "", &done)
}
fn raw_drive<'a>(lsblk: &'a Value, path: &str) -> Option<&'a Value> {
    lsblk
        .get("blockdevices")?
        .as_array()?
        .iter()
        .find(|d| str_of(d, "path") == path && str_of(d, "type") == "disk")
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
                "/dev/mapper/luks-5a1c",
                "/dev/sdj1",
                "/dev/sdk1"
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
    fn system_mounts_match_on_a_path_boundary() {
        for p in [
            "/",
            "/var",
            "/var/lib/docker",
            "/run/archiso/bootmnt",
            "/opt/x",
            "[SWAP]",
            "/boot/efi",
        ] {
            assert!(is_system_mount(p), "{p}");
        }
        for p in [
            "/run/media/u/X",
            "/variety",
            "/mnt/usb",
            "/homework",
            "/rootfs-copy",
        ] {
            assert!(!is_system_mount(p), "{p}");
        }
    }
    #[test]
    fn docker_live_usb_and_lvm_trees_are_excluded_but_a_slot_is_not() {
        let listed = devices_owned();
        for gone in ["/dev/sdg1", "/dev/sdh1", "/dev/sdi1", "/dev/mapper/vg-data"] {
            assert!(!listed.contains(&gone.to_string()), "{gone}");
        }
        assert!(listed.contains(&"/dev/sdj1".to_string()));
    }
    fn devices_owned() -> Vec<String> {
        classify(&fixture())
            .iter()
            .map(|v| v["device"].as_str().unwrap().to_string())
            .collect()
    }
    #[test]
    fn slots_of_one_reader_share_a_group_and_other_sticks_do_not() {
        let v = classify(&fixture());
        let group = |d: &str| v.iter().find(|x| x["device"] == d).unwrap()["group"].clone();
        assert_eq!(group("/dev/sdj1"), group("/dev/sdk1"));
        assert_ne!(group("/dev/sdj1"), group("/dev/sdb1"));
    }
    #[test]
    fn a_device_listed_twice_is_listed_once() {
        let mut v = fixture();
        let dup = v["blockdevices"][1]["children"][0].clone();
        v["blockdevices"][1]["children"]
            .as_array_mut()
            .unwrap()
            .push(dup);
        assert_eq!(devices_owned().len(), classify(&v).len());
    }
    #[test]
    fn crypt_devices_name_their_luks_container() {
        let v = classify(&fixture());
        let c = v
            .iter()
            .find(|x| x["device"] == "/dev/mapper/luks-5a1c")
            .unwrap();
        assert_eq!(c["crypt"], true);
        assert_eq!(c["parent"], "/dev/sdd1");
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
