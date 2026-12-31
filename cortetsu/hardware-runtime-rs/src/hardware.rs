use crate::util::*;
use cortetsu_signal::{Request, SOCKET};
use nix::unistd::{SysconfVar, Uid, User, sysconf};
use regex::Regex;
use serde_json::{Map, Value, json};
use std::{
    collections::{BTreeSet, HashMap},
    io::Write,
    os::unix::fs::MetadataExt,
    path::{Path, PathBuf},
};
pub fn rounded(x: Option<f64>, digits: i32) -> Value {
    x.map(|n| round(n, digits)).unwrap_or(Value::Null)
}
fn gib(n: f64) -> Value {
    round(n / 1_073_741_824., 2)
}
fn max(values: impl Iterator<Item = f64>) -> Option<f64> {
    values.reduce(f64::max)
}
fn mean(values: &[f64]) -> Option<f64> {
    (!values.is_empty()).then(|| values.iter().sum::<f64>() / values.len() as f64)
}
pub fn cpu_policies() -> Vec<PathBuf> {
    children(&sysfs().join("devices/system/cpu"))
        .into_iter()
        .filter(|p| {
            basename(p)
                .strip_prefix("cpu")
                .is_some_and(|s| !s.is_empty() && s.chars().all(|c| c.is_ascii_digit()))
        })
        .map(|p| p.join("cpufreq"))
        .filter(|p| p.exists())
        .collect()
}
pub fn hwmons() -> Vec<PathBuf> {
    children(&sysfs().join("class/hwmon"))
        .into_iter()
        .filter(|p| basename(p).starts_with("hwmon"))
        .collect()
}
pub fn hwmon_numbers(root: &Path, prefix: &str, suffix: &str, scale: f64) -> Vec<f64> {
    children(root)
        .iter()
        .filter(|p| {
            let n = basename(p);
            n.starts_with(prefix) && n.ends_with(suffix)
        })
        .filter_map(|p| number(p, scale))
        .collect()
}
pub fn gpu_cards() -> Vec<PathBuf> {
    children(&sysfs().join("class/drm"))
        .into_iter()
        .filter(|p| {
            basename(p)
                .strip_prefix("card")
                .is_some_and(|s| !s.is_empty() && s.chars().all(|c| c.is_ascii_digit()))
        })
        .collect()
}
pub fn temperatures(root: &Path) -> Option<f64> {
    max(hwmon_numbers(root, "temp", "_input", 1000.)
        .into_iter()
        .filter(|t| *t > -20. && *t < 130.))
}
/// Hottest reading of the CPU package sensors; Hardware Center and the
/// dashboard (`--cpu-temp`) share this choice.
fn cpu_temp() -> Option<f64> {
    max(hwmons()
        .iter()
        .filter(|p| {
            ["k10temp", "zenpower", "coretemp"]
                .contains(&read(&p.join("name")).to_lowercase().as_str())
        })
        .filter_map(|p| temperatures(p)))
}
fn cpu_numbers(line: &str) -> (i64, i64) {
    let nums = line
        .split_whitespace()
        .skip(1)
        .filter_map(|x| x.parse::<i64>().ok())
        .collect::<Vec<_>>();
    (
        nums.iter().sum(),
        nums.get(3).unwrap_or(&0) + nums.get(4).unwrap_or(&0),
    )
}
fn percent(total: i64, idle: i64, old_total: i64, old_idle: i64) -> Value {
    let dt = (total - old_total).max(0);
    let di = (idle - old_idle).max(0);
    round(
        if dt > 0 {
            ((1. - di as f64 / dt as f64) * 100.).clamp(0., 100.)
        } else {
            0.
        },
        1,
    )
}
fn cpu(previous: &Value) -> (Value, Value) {
    let raw = read(&procfs().join("stat"));
    let (total, idle) = cpu_numbers(raw.lines().find(|l| l.starts_with("cpu ")).unwrap_or(""));
    let mut cores = Map::new();
    let mut usages = vec![];
    for l in raw.lines() {
        let name = l.split_whitespace().next().unwrap_or("");
        if let Some(n) = name
            .strip_prefix("cpu")
            .filter(|x| !x.is_empty() && x.chars().all(|x| x.is_ascii_digit()))
        {
            let (t, i0) = cpu_numbers(l);
            let old = &previous["cpu_cores"][n];
            usages.push(percent(t, i0, i(old, "total", t), i(old, "idle", i0)));
            cores.insert(n.into(), json!({"total":t,"idle":i0}));
        }
    }
    let mut model = "CPU".to_string();
    let mut freq = vec![];
    for l in read(&procfs().join("cpuinfo")).lines() {
        if let Some((k, v)) = l.split_once(':') {
            if k.trim() == "model name" && model == "CPU" {
                model = v.trim().into()
            }
            if k.trim() == "cpu MHz"
                && let Ok(n) = v.trim().parse::<f64>()
            {
                freq.push(n)
            }
        }
    }
    let policies = cpu_policies();
    let cur = policies
        .iter()
        .filter_map(|p| number(&p.join("scaling_cur_freq"), 1000.))
        .filter(|n| *n != 0.)
        .collect::<Vec<_>>();
    let frequency = mean(if cur.is_empty() { &freq } else { &cur });
    let governors = policies
        .iter()
        .map(|p| read(&p.join("scaling_governor")))
        .filter(|s| !s.is_empty())
        .collect::<BTreeSet<_>>();
    let temp = cpu_temp();
    (
        json!({"model":model,"usage":percent(total,idle,i(previous,"cpu_total",total),i(previous,"cpu_idle",idle)),"per_core":usages,"freq_mhz":rounded(frequency,0),"temp_c":rounded(temp,1),"governor":if governors.is_empty(){"unknown".into()}else{governors.into_iter().collect::<Vec<_>>().join(", ")},"cores":if usages.is_empty(){std::thread::available_parallelism().map(|n|n.get()).unwrap_or(0)}else{usages.len()}}),
        json!({"cpu_total":total,"cpu_idle":idle,"cpu_cores":cores}),
    )
}
fn memory() -> (Value, u64) {
    let mut info = HashMap::new();
    for l in read(&procfs().join("meminfo")).lines() {
        if let Some((k, v)) = l.split_once(':')
            && let Some(n) = v
                .split_whitespace()
                .next()
                .and_then(|x| x.parse::<u64>().ok())
        {
            info.insert(k.to_string(), n * 1024);
        }
    }
    let n = |k: &str| *info.get(k).unwrap_or(&0);
    let total = n("MemTotal");
    let available = n("MemAvailable");
    let used = total.saturating_sub(available);
    let swap_total = n("SwapTotal");
    (
        json!({"total_gb":gib(total as f64),"used_gb":gib(used as f64),"available_gb":gib(available as f64),"cache_gb":gib((n("Cached")+n("SReclaimable"))as f64),"buffers_gb":gib(n("Buffers")as f64),"usage":round(if total>0{used as f64/total as f64*100.}else{0.},1),"swap_used_gb":gib(swap_total.saturating_sub(n("SwapFree"))as f64),"swap_total_gb":gib(swap_total as f64)}),
        total,
    )
}
fn disk() -> Value {
    let total = fs2::total_space("/").unwrap_or(0);
    let free = fs2::available_space("/").unwrap_or(0);
    let used = total.saturating_sub(fs2::free_space("/").unwrap_or(0));
    json!({"total_gb":gib(total as f64),"used_gb":gib(used as f64),"free_gb":gib(free as f64),"usage":round(if total>0{used as f64/total as f64*100.}else{0.},1)})
}
/// Bytes of the root filesystem, for the views that follow only the disk.
fn root_disk() -> Value {
    let (Ok(total), Ok(unused), Ok(free)) = (
        fs2::total_space("/"),
        fs2::free_space("/"),
        fs2::available_space("/"),
    ) else {
        return Value::Null;
    };
    json!({"mount":"/","total":total,"used":total.saturating_sub(unused),"free":free})
}
/// Repeats one light reading as a JSON line per period until the reader closes
/// the pipe or a signal arrives: a view that stays open keeps one small process
/// instead of launching one per sample.
fn watch(seconds: f64, sample: impl Fn() -> Value) {
    let mut out = std::io::stdout();
    while writeln!(out, "{}", sample())
        .and_then(|()| out.flush())
        .is_ok()
        && crate::util::wait_interruptible(seconds)
    {}
}
// Source device of the topmost mount on "/", from mountinfo: the file the
// kernel keeps, so no findmnt process per tick. Fields: id parent maj:min
// root mountpoint options [optional...] - fstype source superoptions.
fn root_source(mountinfo: &str) -> String {
    mountinfo
        .lines()
        .filter_map(|line| {
            let (head, tail) = line.split_once(" - ")?;
            (head.split(' ').nth(4)? == "/").then(|| tail.split(' ').nth(1).map(String::from))?
        })
        .next_back()
        .unwrap_or_default()
}
fn root_source_name() -> String {
    let source = root_source(&read(&procfs().join("self/mountinfo")));
    let source = source.as_str();
    if !source.starts_with("/dev/") {
        return String::new();
    }
    let name = basename(Path::new(source));
    let path = sysfs().join("class/block").join(&name);
    if !path.exists() {
        return String::new();
    }
    let underlying = |p: &Path| {
        if p.join("partition").exists() {
            p.canonicalize()
                .ok()
                .and_then(|p| p.parent().map(basename))
                .unwrap_or_default()
        } else {
            basename(p)
        }
    };
    if path.join("partition").exists() {
        return underlying(&path);
    }
    if name.starts_with("dm-")
        && let Some(p) = children(&path.join("slaves")).first()
    {
        return underlying(&sysfs().join("class/block").join(basename(p)));
    }
    name
}
fn disk_io(previous: &Value, now: f64) -> (Value, Vec<Value>, Value) {
    let old = &previous["disk_io"];
    let elapsed = (now - f(old, "time", now)).max(0.001);
    let mut metrics = vec![];
    let mut next = Map::new();
    let re = Regex::new(r"^(nvme\d+n\d+|sd[a-z]+|vd[a-z]+|mmcblk\d+)$").unwrap();
    for p in children(&sysfs().join("class/block")) {
        let name = basename(&p);
        if p.join("partition").exists() || !re.is_match(&name) {
            continue;
        }
        let nums = read(&p.join("stat"))
            .split_whitespace()
            .filter_map(|x| x.parse::<i64>().ok())
            .collect::<Vec<_>>();
        if nums.len() < 7 {
            continue;
        }
        let (reads, rs, writes, ws) = (nums[0], nums[2], nums[4], nums[6]);
        let sector = integer(&p.join("queue/hw_sector_size")).unwrap_or(512);
        let old = &old["devices"][&name];
        let rate = |value: i64, key: &str, unit: f64| {
            (value - i(old, key, value)).max(0) as f64 * unit / elapsed
        };
        let model = read(&p.join("device/model"));
        let model = if model.is_empty() {
            read(&p.join("device/name"))
        } else {
            model
        };
        metrics.push(json!({"device":name,"model":model,"serial":read(&p.join("device/serial")),"rotational":read(&p.join("queue/rotational"))=="1","read_mib_s":round(rate(rs,"read_sectors",sector as f64/1_048_576.),2),"write_mib_s":round(rate(ws,"write_sectors",sector as f64/1_048_576.),2),"read_iops":round(rate(reads,"reads",1.),1),"write_iops":round(rate(writes,"writes",1.),1),"read_total_gb":round(rs as f64*sector as f64/1_000_000_000.,2),"write_total_gb":round(ws as f64*sector as f64/1_000_000_000.,2)}));
        next.insert(
            name,
            json!({"read_sectors":rs,"write_sectors":ws,"reads":reads,"writes":writes}),
        );
    }
    let root = root_source_name();
    let metric=metrics.iter().find(|m|m["device"]==root).or_else(||metrics.first()).cloned().unwrap_or_else(||json!({"device":if root.is_empty(){"root"}else{&root},"model":"","serial":"","read_mib_s":0.0,"write_mib_s":0.0,"read_iops":0.0,"write_iops":0.0,"read_total_gb":0.0,"write_total_gb":0.0}));
    (
        metric,
        metrics,
        json!({"disk_io":{"time":now,"devices":next}}),
    )
}
pub fn battery_roots() -> Vec<PathBuf> {
    children(&sysfs().join("class/power_supply"))
        .into_iter()
        .filter(|p| basename(p).starts_with("BAT"))
        .collect()
}
fn battery() -> Value {
    let roots = battery_roots();
    let Some(root) = roots.first() else {
        return json!({"present":false});
    };
    let power = number(&root.join("power_now"), 1_000_000.).or_else(|| {
        number(&root.join("current_now"), 1_000_000.)
            .zip(number(&root.join("voltage_now"), 1_000_000.))
            .map(|(a, v)| a * v)
    });
    json!({"present":true,"name":basename(root),"percent":rounded(number(&root.join("capacity"),1.),0),"status":read_default(&root.join("status"),"Unknown"),"power_w":rounded(power,1)})
}
fn default_interface() -> String {
    for line in read(&procfs().join("net/route")).lines().skip(1) {
        let p = line.split_whitespace().collect::<Vec<_>>();
        if p.len() >= 4
            && p[1] == "00000000"
            && i64::from_str_radix(p[3], 16).is_ok_and(|n| n & 2 != 0)
        {
            return p[0].into();
        }
    }
    children(&sysfs().join("class/net"))
        .iter()
        .find(|p| basename(p) != "lo" && read(&p.join("operstate")) == "up")
        .map(|p| basename(p))
        .unwrap_or_default()
}
// ip and iw cost a process each. The address and the Wi-Fi link move slowly
// next to the 1.5 s tick, so the last answer for the same interface is reused
// for this long (probe state, monotonic clock).
const NETWORK_META_TTL: f64 = 10.;
// Returns the readings and the time they were taken.
fn network_meta(iface: &str, previous: &Value, now: f64) -> (Value, f64) {
    let old = &previous["network"]["meta"];
    let taken = f(old, "time", f64::NEG_INFINITY);
    if old["interface"] == iface
        && (0. ..NETWORK_META_TTL).contains(&(now - taken))
        && old["data"].is_object()
    {
        return (old["data"].clone(), taken);
    }
    (network_meta_fresh(iface), now)
}
/// The network's name as a person wrote it. `iw` prints every byte that is not
/// plain ASCII, and a space at either end, as `\xNN`, and a backslash as `\\`.
fn ssid_name(raw: &str) -> String {
    let raw = raw.trim().as_bytes();
    let mut bytes = Vec::with_capacity(raw.len());
    let mut at = 0;
    while at < raw.len() {
        let code = raw[at..]
            .strip_prefix(b"\\x")
            .and_then(|hex| std::str::from_utf8(hex.get(..2)?).ok())
            .and_then(|hex| u8::from_str_radix(hex, 16).ok());
        let (byte, used) = match code {
            Some(byte) => (byte, 4),
            None if raw[at..].starts_with(b"\\\\") => (b'\\', 2),
            None => (raw[at], 1),
        };
        bytes.push(byte);
        at += used;
    }
    String::from_utf8_lossy(&bytes).trim().to_string()
}

fn network_meta_fresh(iface: &str) -> Value {
    let root = sysfs().join("class/net").join(iface);
    let mut data = json!({"mac":read(&root.join("address")),"ipv4":"","ssid":"","signal_dbm":null,"bitrate_mbps":null});
    if let Ok(r) = run_str("ip", &["-4", "-o", "addr", "show", "dev", iface], 0.6)
        && let Some(c) = Regex::new(r"\binet\s+([0-9.]+)/")
            .unwrap()
            .captures(&r.stdout)
    {
        data["ipv4"] = json!(&c[1])
    }
    if root.join("wireless").exists()
        && let Ok(r) = run_str("iw", &["dev", iface, "link"], 0.7)
    {
        for line in r.stdout.lines() {
            let line = line.trim();
            if let Some(ssid) = line.strip_prefix("SSID:") {
                data["ssid"] = json!(ssid_name(ssid))
            }
            for (prefix, key, digits) in [
                ("signal:", "signal_dbm", 0),
                ("tx bitrate:", "bitrate_mbps", 1),
            ] {
                if let Some(raw) = line.strip_prefix(prefix) {
                    data[key] = rounded(
                        raw.split_whitespace().next().and_then(|n| n.parse().ok()),
                        digits,
                    )
                }
            }
        }
    }
    data
}
fn network(previous: &Value, now: f64) -> (Value, Value) {
    let iface = default_interface();
    if iface.is_empty() {
        return (
            json!({"interface":"","rx_mbps":0.0,"tx_mbps":0.0}),
            json!({}),
        );
    }
    let root = sysfs().join("class/net").join(&iface).join("statistics");
    let rx = integer(&root.join("rx_bytes")).unwrap_or(0);
    let tx = integer(&root.join("tx_bytes")).unwrap_or(0);
    let old = &previous["network"];
    let elapsed = (now - f(old, "time", now)).max(0.001);
    let (mut out, taken) = network_meta(&iface, previous, now);
    let meta = out.clone();
    let base = json!({"interface":iface,"rx_mbps":round((rx-i(old,"rx",rx)).max(0)as f64*8./elapsed/1_000_000.,2),"tx_mbps":round((tx-i(old,"tx",tx)).max(0)as f64*8./elapsed/1_000_000.,2),"rx_total_gb":round(rx as f64/1_000_000_000.,2),"tx_total_gb":round(tx as f64/1_000_000_000.,2)});
    out.as_object_mut()
        .unwrap()
        .extend(base.as_object().unwrap().clone());
    (
        out,
        json!({"network":{"time":now,"rx":rx,"tx":tx,"meta":{"interface":iface,"time":taken,"data":meta}}}),
    )
}
fn pci_ids_name(vendor: &str, device: &str) -> String {
    let brackets = Regex::new(r"\[(.+)\]").unwrap();
    for p in ["/usr/share/hwdata/pci.ids", "/usr/share/misc/pci.ids"] {
        let mut inside = false;
        for line in read(Path::new(p)).lines() {
            if line.starts_with(vendor) {
                inside = true
            } else if inside && !line.is_empty() && !line.starts_with(['\t', '#']) {
                break;
            } else if inside && line.starts_with(&format!("\t{device} ")) {
                let name = line
                    .split_once(char::is_whitespace)
                    .map(|(_, s)| s.trim())
                    .unwrap_or("");
                let name = name.strip_prefix(device).unwrap_or(name).trim();
                return brackets
                    .captures(name)
                    .map(|c| c[1].into())
                    .unwrap_or_else(|| name.into());
            }
        }
    }
    String::new()
}
// Names that never change while the session lives (a PCI slot's model) are
// asked for once: lspci is a process and pci.ids is a 1.5 MB scan. They live
// next to the probe state under XDG_RUNTIME_DIR, so a new session starts
// empty. Only a real answer is stored; a failure is asked again next time.
// ponytail: two probes at once may each write the file and one entry is lost;
// the next call asks again, which costs one lookup. Revisit with a lock only if
// a name ever became expensive or unstable.
fn cached_name(key: &str, ask: impl FnOnce() -> Option<String>) -> Option<String> {
    let path = runtime().join("cortetsu-hardware-static.json");
    let mut cache = json_file(&path, json!({}));
    if let Some(name) = cache[key].as_str().filter(|n| !n.is_empty()) {
        return Some(name.into());
    }
    let name = ask().filter(|n| !n.is_empty())?;
    if let Some(map) = cache.as_object_mut() {
        map.insert(key.into(), json!(name));
        let _ = atomic_json_volatile(&path, &cache);
    }
    Some(name)
}
pub fn nvidia_devices() -> Vec<Value> {
    let mut devices = vec![];
    for d in children(&sysfs().join("bus/pci/devices")) {
        if read(&d.join("vendor")).to_lowercase() != "0x10de"
            || !read(&d.join("class")).starts_with("0x03")
        {
            continue;
        }
        let name = cached_name(&format!("nvidia:{}", basename(&d)), || {
            Some(pci_ids_name(
                "10de",
                read(&d.join("device"))
                    .to_lowercase()
                    .trim_start_matches("0x"),
            ))
        })
        .unwrap_or_default();
        devices.push(json!({"slot":basename(&d),"status":read_default(&d.join("power/runtime_status"),"unknown"),"name":if name.is_empty(){"NVIDIA GPU"}else{&name}}));
    }
    devices
}
pub fn asleep(d: &Value) -> bool {
    ["suspended", "suspending"].contains(&d["status"].as_str().unwrap_or(""))
}
pub fn nvidia_query(query: &str, devices: &[Value]) -> Option<String> {
    // No NVIDIA display device, or all of them asleep: nothing to ask, and
    // asking would wake a sleeping one.
    if devices.iter().all(asleep) {
        return None;
    }
    let mut args = vec![
        format!("--query-gpu={query}"),
        "--format=csv,noheader,nounits".into(),
    ];
    if devices.iter().any(asleep) {
        let active = devices
            .iter()
            .filter(|d| !asleep(d))
            .map(|d| s(&d["slot"]))
            .collect::<Vec<_>>()
            .join(",");
        args.push(format!("--id={active}"));
    }
    run("nvidia-smi", &args, 1.5)
        .ok()
        .filter(|r| r.code == 0)
        .map(|r| r.stdout)
}
// A driver without gpu_busy_percent has no load reading: null, not 0 %.
fn busy_percent(dev: &Path) -> Value {
    rounded(
        number(&dev.join("gpu_busy_percent"), 1.).map(|x| x.clamp(0., 100.)),
        1,
    )
}
// DRM cards from vendors without a dedicated reader (Intel, unknown): listed
// with whatever sysfs exposes, so the GPU is never silently missing.
fn other_gpus() -> Vec<Value> {
    let mut out = vec![];
    for card in gpu_cards() {
        let dev = card.join("device");
        let vendor_id = read(&dev.join("vendor")).to_lowercase();
        // Only PCI display controllers: simpledrm, vkms or a DisplayLink (evdi)
        // dock also create cardN, without a PCI vendor or display class.
        if ["", "0x1002", "0x10de"].contains(&vendor_id.as_str())
            || !read(&dev.join("class")).starts_with("0x03")
        {
            continue;
        }
        let temp = children(&dev.join("hwmon"))
            .iter()
            .find_map(|h| temperatures(h));
        let name = pci_ids_name(
            vendor_id.trim_start_matches("0x"),
            read(&dev.join("device"))
                .to_lowercase()
                .trim_start_matches("0x"),
        );
        let vendor = if vendor_id == "0x8086" {
            "Intel"
        } else {
            "Desconocida"
        };
        out.push(json!({"vendor":vendor,"vendor_id":vendor_id,"card":basename(&card),"name":if name.is_empty(){format!("GPU {vendor}")}else{name},"usage":busy_percent(&dev),"temp_c":rounded(temp,1),"vram_total_gb":null,"vram_used_gb":null,"power_w":null}));
    }
    out
}
pub fn amd_gpus() -> Vec<Value> {
    let mut out = vec![];
    for card in gpu_cards() {
        let dev = card.join("device");
        if read(&dev.join("vendor")).to_lowercase() != "0x1002" {
            continue;
        }
        let mut temp = None;
        let mut power = None;
        for h in children(&dev.join("hwmon")) {
            if let Some(t) = temperatures(&h) {
                temp = Some(t)
            }
            if let Some(p) = number(&h.join("power1_average"), 1_000_000.) {
                power = Some(p)
            }
        }
        let slot = read(&dev.join("uevent"))
            .lines()
            .find_map(|l| l.strip_prefix("PCI_SLOT_NAME=").map(String::from))
            .unwrap_or_default();
        let name = if slot.is_empty() {
            None
        } else {
            cached_name(&format!("amd:{slot}"), || {
                run_str("lspci", &["-s", &slot], 0.8)
                    .ok()
                    .and_then(|r| r.stdout.trim().split_once(": ").map(|(_, s)| s.to_string()))
            })
        }
        .unwrap_or_else(|| "AMD Radeon GPU".into());
        out.push(json!({"vendor":"AMD","card":basename(&card),"name":name,"usage":busy_percent(&dev),"temp_c":rounded(temp,1),"vram_total_gb":number(&dev.join("mem_info_vram_total"),1.).filter(|x|*x!=0.).map(gib),"vram_used_gb":number(&dev.join("mem_info_vram_used"),1.).filter(|x|*x!=0.).map(gib),"power_w":rounded(power,1)}));
    }
    out
}
fn nvidia_gpus() -> Vec<Value> {
    let devices = nvidia_devices();
    let mut out=devices.iter().filter(|d|asleep(d)).map(|d|json!({"vendor":"NVIDIA","name":d["name"],"state":"suspended","usage":null,"temp_c":null,"vram_used_gb":null,"vram_total_gb":null,"power_w":null})).collect::<Vec<_>>();
    let before = out.len();
    if let Some(raw) = nvidia_query(
        "name,utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw",
        &devices,
    ) {
        for line in raw.lines() {
            let p = line.split(',').map(str::trim).collect::<Vec<_>>();
            if p.len() < 6 {
                continue;
            }
            let n = |i: usize| p[i].parse::<f64>().ok();
            out.push(json!({"vendor":"NVIDIA","name":p[0],"state":"active","usage":round(n(1).unwrap_or(0.).clamp(0.,100.),1),"temp_c":rounded(n(2),1),"vram_used_gb":rounded(n(3).map(|n|n/1024.),2),"vram_total_gb":rounded(n(4).map(|n|n/1024.),2),"power_w":rounded(n(5),1)}));
        }
    }
    // An awake GPU nvidia-smi could not read (missing, failing, timed out)
    // is still present: listed without readings instead of disappearing.
    if out.len() == before {
        for d in devices.iter().filter(|d| !asleep(d)) {
            out.push(json!({"vendor":"NVIDIA","name":d["name"],"state":"unavailable","usage":null,"temp_c":null,"vram_used_gb":null,"vram_total_gb":null,"power_w":null}));
        }
    }
    out
}
pub fn gpus() -> Vec<Value> {
    let mut out = amd_gpus();
    out.extend(nvidia_gpus());
    out.extend(other_gpus());
    let shown = displays();
    for gpu in &mut out {
        let of_it: Vec<&String> = shown
            .iter()
            .filter(|(card, vendor, _)| {
                gpu["card"]
                    .as_str()
                    .map_or(gpu["vendor"] == "NVIDIA" && vendor == "0x10de", |name| {
                        name == card
                    })
            })
            .map(|(_, _, output)| output)
            .collect();
        gpu["displays"] = json!(of_it);
    }
    out
}
/// The connected and lit outputs: (card, vendor, output). The kernel answers
/// from what it already knows: no card wakes up for it.
fn displays() -> Vec<(String, String, String)> {
    let class = sysfs().join("class/drm");
    children(&class)
        .iter()
        .filter_map(|node| {
            let name = basename(node);
            let (card, output) = name.split_once('-')?;
            (read(&node.join("status")) == "connected" && read(&node.join("enabled")) == "enabled")
                .then(|| {
                    let vendor = read(&class.join(card).join("device/vendor")).to_lowercase();
                    (card.to_owned(), vendor, output.to_owned())
                })
        })
        .collect()
}
/// The power state of the first NVIDIA card, or nothing without one.
pub fn nvidia_status() -> Option<String> {
    nvidia_devices()
        .first()
        .map(|card| text(card, "status", "unknown"))
}
// Readings from a sysfs tree other than /sys come from a test or a
// simulation; the UI marks them so they are never taken for real hardware.
pub fn simulated() -> bool {
    sysfs() != Path::new("/sys")
}
fn fans() -> Vec<Value> {
    let mut out = vec![];
    for h in hwmons() {
        let chip = read_default(&h.join("name"), &basename(&h));
        for p in children(&h) {
            let name = basename(&p);
            if let Some(idx) = name
                .strip_prefix("fan")
                .and_then(|s| s.strip_suffix("_input"))
                && let Some(rpm) = number(&p, 1.).filter(|n| *n > 0.)
            {
                let label = read_default(
                    &h.join(format!("fan{idx}_label")),
                    &format!("{chip} fan {idx}"),
                );
                out.push(json!({"name":label,"rpm":round(rpm,0)}));
            }
        }
    }
    out.truncate(8);
    out
}
// What ranking a process needs and what the counters of the next sample need:
// two small reads. The rest of the row (command line, owner, name) is read
// only for the processes that make the list.
struct Light {
    path: PathBuf,
    pid: u32,
    ppid: i64,
    state: String,
    nthreads: i64,
    start: i64,
    cpu: Value,
    rss_bytes: u64,
    mem: Value,
}
impl Light {
    fn cpu_key(&self) -> f64 {
        self.cpu.as_f64().unwrap_or(0.)
    }
}
// `top` > 0 keeps the first `top` rows by CPU, RSS and then PID (a stable
// cut: mass ties at 0 never force reading hundreds of rows). The name only
// orders the rows that were kept.
fn processes(
    previous: &Value,
    now: f64,
    uptime: f64,
    total_mem: u64,
    top: usize,
) -> (Vec<Value>, usize, Value) {
    let elapsed = (now - f(previous, "process_time", now)).max(0.001);
    let clock = sysconf(SysconfVar::CLK_TCK)
        .ok()
        .flatten()
        .unwrap_or(100)
        .max(1) as f64;
    let page = sysconf(SysconfVar::PAGE_SIZE)
        .ok()
        .flatten()
        .unwrap_or(4096) as f64;
    let mut ticks = Map::new();
    let mut lights = vec![];
    for p in children(&procfs()) {
        let pid = match basename(&p).parse::<u32>() {
            Ok(pid) if pid != std::process::id() => pid,
            _ => continue,
        };
        let stat = read(&p.join("stat"));
        let Some(fields) = stat_fields(&stat) else {
            continue;
        };
        let parse = |i: usize| fields[i].parse::<i64>().ok();
        let Some((ppid, user_ticks, sys_ticks, nthreads, start, rss)) = parse(1)
            .zip(parse(11))
            .zip(parse(12))
            .zip(parse(17))
            .zip(parse(STAT_START))
            .zip(parse(21))
            .map(|(((((a, b), c), d), e), f)| (a, b, c, d, e, f))
        else {
            continue;
        };
        let tick = user_ticks + sys_ticks;
        // PID and start time: a reused PID must not inherit the counters of
        // the process that held it in the previous sample.
        let key = format!("{pid}:{start}");
        ticks.insert(key.clone(), json!(tick));
        let old = previous["process_ticks"]
            .get(&key)
            .and_then(Value::as_i64)
            .unwrap_or(tick);
        let cpu = (tick - old).max(0) as f64 / clock / elapsed * 100.;
        // Resident bytes from statm: one cheap read per row. The kernel
        // documents it as approximate (split per-CPU counters); the rss field
        // of stat drifts more. The exact figure comes from smaps_rollup, read
        // only for the selected process in process_detail. The share of RAM
        // is derived from these bytes and is reported as a separate reading.
        let resident = read(&p.join("statm"))
            .split_whitespace()
            .nth(1)
            .and_then(|x| x.parse::<i64>().ok())
            .unwrap_or(rss);
        let rss_bytes = resident.max(0) as u64 * page as u64;
        let mem = if total_mem > 0 {
            rss_bytes as f64 / total_mem as f64 * 100.
        } else {
            0.
        };
        lights.push(Light {
            path: p,
            pid,
            ppid,
            state: fields[0].to_string(),
            nthreads,
            start,
            cpu: round(cpu, 1),
            rss_bytes,
            mem: round(mem, 1),
        });
    }
    let count = lights.len();
    let rank = |a: &Light, b: &Light| {
        b.cpu_key()
            .total_cmp(&a.cpu_key())
            .then_with(|| b.rss_bytes.cmp(&a.rss_bytes))
            .then_with(|| a.pid.cmp(&b.pid))
    };
    lights.sort_by(rank);
    let mut users = HashMap::new();
    let mut out = vec![];
    for l in lights {
        // A row that ended since the scan is skipped and the next candidate
        // takes its place, so a request for N rows returns N.
        if top > 0 && out.len() >= top {
            break;
        }
        let Ok(meta) = l.path.metadata() else {
            continue;
        };
        let uid = meta.uid();
        let user = users.entry(uid).or_insert_with(|| {
            User::from_uid(Uid::from_raw(uid))
                .ok()
                .flatten()
                .map(|u| u.name)
                .unwrap_or_else(|| uid.to_string())
        });
        let name = read_default(&l.path.join("comm"), &l.pid.to_string());
        let cmd = read(&l.path.join("cmdline")).replace('\0', " ");
        let cmd = if cmd.trim().is_empty() {
            name.clone()
        } else {
            cmd.trim().chars().take(700).collect()
        };
        out.push(json!({"pid":l.pid,"ppid":l.ppid,"name":name,"user":user,"state":l.state,"threads":l.nthreads,"elapsed_sec":round((uptime-l.start as f64/clock).max(0.),0),"cpu":l.cpu,"mem":l.mem,"rss_bytes":l.rss_bytes,"start_ticks":l.start,"command":cmd}));
    }
    out.sort_by(|a, b| {
        f(b, "cpu", 0.)
            .total_cmp(&f(a, "cpu", 0.))
            .then_with(|| f(b, "rss_bytes", 0.).total_cmp(&f(a, "rss_bytes", 0.)))
            .then_with(|| {
                text(a, "name", "")
                    .to_lowercase()
                    .cmp(&text(b, "name", "").to_lowercase())
            })
    });
    (
        out,
        count,
        json!({"process_time":now,"process_ticks":ticks}),
    )
}
// Start time in clock ticks since boot (field 22 of stat). With the PID it
// names one process: a reused PID gets a later start.
fn start_ticks(pid: u32) -> Option<i64> {
    start_ticks_in(&procfs(), pid)
}
pub fn start_ticks_in(proc: &Path, pid: u32) -> Option<i64> {
    let stat = read(&proc.join(pid.to_string()).join("stat"));
    stat_fields(&stat)?[STAT_START].parse().ok()
}
// Fields of /proc/PID/stat after the command name, which may itself hold
// spaces and parentheses: index 0 is the state (field 3 of proc(5)).
const STAT_START: usize = 19;
fn stat_fields(stat: &str) -> Option<Vec<&str>> {
    let fields = stat[stat.rfind(')')? + 1..]
        .split_whitespace()
        .collect::<Vec<_>>();
    (fields.len() >= 22).then_some(fields)
}
// "Key:   123 kB" lines of status or smaps_rollup, in bytes.
fn kib_fields(text: &str) -> HashMap<&str, u64> {
    text.lines()
        .filter_map(|l| {
            let (k, v) = l.split_once(':')?;
            let mut v = v.split_whitespace();
            let n = v.next()?.parse::<u64>().ok()?;
            (v.next() == Some("kB")).then_some((k.trim(), n * 1024))
        })
        .collect()
}
// Memory breakdown of one process, read only for the row the user selected.
// smaps_rollup walks the page tables, so it is never read for every row.
// A field the kernel does not give (permission, kernel thread) is null,
// never 0: the view says it is unavailable.
fn process_detail(pid: u32, start: i64) -> Value {
    let identity = json!({"pid":pid,"start_ticks":start});
    let status_of = |s: &str| {
        let mut v = identity.clone();
        v["status"] = json!(s);
        v
    };
    match start_ticks(pid) {
        None => return status_of("gone"),
        Some(s) if s != start => return status_of("replaced"),
        _ => {}
    }
    let dir = procfs().join(pid.to_string());
    let status = std::fs::read_to_string(dir.join("status")).unwrap_or_default();
    let status = kib_fields(&status);
    let rollup = std::fs::read_to_string(dir.join("smaps_rollup"));
    let smaps_state = match &rollup {
        Ok(t) if t.contains("Rss:") => "ok",
        Ok(_) => "empty",
        Err(e) if e.kind() == std::io::ErrorKind::PermissionDenied => "denied",
        Err(_) => "unavailable",
    };
    let rollup = rollup.unwrap_or_default();
    let smaps = kib_fields(&rollup);
    let field = |k: &str| smaps.get(k).copied();
    let private = field("Private_Clean")
        .zip(field("Private_Dirty"))
        .map(|(a, b)| a + b);
    // The PID could have exited and been reused while it was being read.
    if start_ticks(pid) != Some(start) {
        return status_of("gone");
    }
    let mut v = identity;
    for (k, x) in [
        ("rss_bytes", field("Rss").or(status.get("VmRSS").copied())),
        ("pss_bytes", field("Pss")),
        ("pss_anon_bytes", field("Pss_Anon")),
        ("pss_file_bytes", field("Pss_File")),
        ("pss_shmem_bytes", field("Pss_Shmem")),
        ("private_bytes", private),
        // Swap from the same rollup as Rss and Pss. VmSwap counts only
        // anonymous swap entries; the rollup also counts swapped shared
        // memory the process maps, as Rss counts it while resident.
        (
            "swap_bytes",
            field("Swap").or(status.get("VmSwap").copied()),
        ),
        ("swap_pss_bytes", field("SwapPss")),
        ("anon_huge_bytes", field("AnonHugePages")),
    ] {
        v[k] = json!(x);
    }
    v["smaps"] = json!(smaps_state);
    v["status"] = json!("ok");
    v["sampled_at_ms"] = json!((now() * 1000.) as i64);
    v
}
fn parse_detail_target(arg: &str) -> Option<(u32, i64)> {
    let (pid, start) = arg.split_once(':')?;
    Some((pid.parse().ok().filter(|p| *p > 0)?, start.parse().ok()?))
}
fn mangohud_log(path: &Path) -> Result<Value> {
    let log = crate::games::read_log(path, 8 * 1024 * 1024)?;
    Ok(
        json!({ "samples": log.times.len(), "mean_fps": rounded(mean(&log.fps), 1), "frametime_p95_ms": round(log.percentile(95), 2) }),
    )
}

// EXH0040-processes-02: one signal to one process named by PID and start time,
// so a PID reused since the view's last reading (seconds old) is refused. The
// signal goes through a pidfd (cortetsu-signal): directly to the user's own
// processes, through the signal helper to the rest.
fn parse_signal_target(arg: &str) -> Option<Request> {
    let (target, name) = arg.rsplit_once(':')?;
    let (pid, start) = parse_detail_target(target)?;
    Request::new(pid.try_into().ok()?, start.try_into().ok()?, name)
}
pub fn main(args: &[String]) -> (Value, i32) {
    if let [option, path] = args
        && option == "--mangohud-log"
    {
        return match mangohud_log(Path::new(path)) {
            Ok(value) => (value, 0),
            Err(error) => (json!({"error": error}), 1),
        };
    }
    if let [option, target] = args
        && option == "--signal"
    {
        return match parse_signal_target(target) {
            Some(request) => {
                let (outcome, _) = cortetsu_signal::send(Path::new(SOCKET), &request);
                (
                    json!({"pid": request.pid, "signal": request.signal(), "outcome": outcome.name()}),
                    0,
                )
            }
            None => {
                eprintln!("cortetsu-hardware-probe: --signal requires PID:START_TICKS:SIGNAL");
                (Value::Null, 2)
            }
        };
    }
    // F5 H-1: removable volumes (list) and one action on one of them.
    if let [option] = args
        && option == "--volumes"
    {
        return crate::volumes::list();
    }
    if let [option] = args
        && option == "--capabilities"
    {
        return crate::capabilities::probe();
    }
    // A volume is acted on as the one that was seen, not as whoever has its name now.
    if let [option, target, expect, identity] = args
        && option == "--volume"
        && expect == "--identity"
    {
        return crate::volumes::act(target, Some(identity));
    }
    if let [option, target] = args
        && option == "--volume"
    {
        return crate::volumes::act(target, None);
    }
    // F5 H-2: SMART/hwmon disk health and failed systemd units.
    if let [option] = args
        && option == "--health"
    {
        return crate::health::probe();
    }
    if let [option] = args
        && option == "--battery-now"
    {
        return crate::live::battery();
    }
    if let [option] = args
        && option == "--interfaces"
    {
        return crate::live::interfaces();
    }
    if let [option, device] = args
        && option == "--wifi-scan"
    {
        return crate::live::wifi_scan(device);
    }
    // F5 H-3: listening ports (and UDP bound sockets) from /proc/net.
    if let [option] = args
        && option == "--ports"
    {
        return crate::ports::probe();
    }
    // Who has the NVIDIA card open, without waking it.
    if let [option] = args
        && option == "--gpu-users"
    {
        return crate::gpu::users();
    }
    if let [option] = args
        && option == "--free-ollama"
    {
        return crate::gpu::free_ollama();
    }
    // What a game did, from the log of MangoHud.
    if let [option, action] = args
        && option == "--games"
    {
        return crate::games::main(action);
    }
    // Stops the container behind one of those ports.
    if let [option, target] = args
        && option == "--container"
    {
        return crate::docker::act(target);
    }
    let mut top = 0_i64;
    let mut reading: Option<fn() -> Value> = None;
    let mut period = None;
    let mut detail = None;
    let mut options = args.iter();
    while let Some(option) = options.next() {
        match option.as_str() {
            "--gpus" => reading = Some(|| json!({"gpus":gpus(),"simulated":simulated()})),
            "--cpu-temp" => reading = Some(|| json!({"temp_c": rounded(cpu_temp(), 1)})),
            // What the shell costs, for as long as somebody looks.
            "--self" => match options.next().and_then(|s| s.parse::<i32>().ok()) {
                Some(pid) if pid > 1 => {
                    crate::diagnose::watch(pid);
                    reading = Some(crate::diagnose::reading)
                }
                _ => {
                    eprintln!("cortetsu-hardware-probe: --self requires a PID");
                    return (Value::Null, 2);
                }
            },
            "--disk" => reading = Some(|| json!({"disk": root_disk()})),
            "--watch" => match options.next().and_then(|s| s.parse::<f64>().ok()) {
                Some(n) if (0.1..=3600.).contains(&n) => period = Some(n),
                _ => {
                    eprintln!("cortetsu-hardware-probe: --watch requires seconds (0.1 to 3600)");
                    return (Value::Null, 2);
                }
            },
            "--top-processes" => match options.next().and_then(|s| s.parse().ok()) {
                Some(n) => top = n,
                None => {
                    eprintln!("cortetsu-hardware-probe: --top-processes requires an integer");
                    return (Value::Null, 2);
                }
            },
            "--process-detail" => match options.next().and_then(|s| parse_detail_target(s)) {
                Some(target) => detail = Some(target),
                None => {
                    eprintln!("cortetsu-hardware-probe: --process-detail requires PID:START_TICKS");
                    return (Value::Null, 2);
                }
            },
            "-h" | "--help" => {
                eprintln!(
                    "usage: cortetsu-hardware-probe [(--gpus | --cpu-temp | --disk | --self PID) [--watch SECONDS] | --mangohud-log FILE | --process-detail PID:START_TICKS | --signal PID:START_TICKS:SIGNAL | --volumes | --volume ACTION:/dev/NAME [--identity ID] | --capabilities | --health | --battery-now | --interfaces | --wifi-scan DEVICE | --ports | --container stop:ID] [--top-processes N]"
                );
                return (Value::Null, 0);
            }
            _ => {
                eprintln!("cortetsu-hardware-probe: unrecognized argument {option}");
                return (Value::Null, 2);
            }
        }
    }
    match (reading, period) {
        (Some(sample), Some(seconds)) => {
            watch(seconds, sample);
            return (Value::Null, 0);
        }
        (Some(sample), None) => return (sample(), 0),
        (None, Some(_)) => {
            eprintln!("cortetsu-hardware-probe: --watch needs --gpus, --cpu-temp or --disk");
            return (Value::Null, 2);
        }
        (None, None) => {}
    }
    let process_detail = detail.map(|(pid, start)| process_detail(pid, start));
    let state = runtime().join("cortetsu-hardware-probe-state.json");
    let _lock = lock(&state.with_extension("lock")).ok();
    let previous = json_file(&state, json!({}));
    let now_mono = monotonic();
    let uptime = read(&procfs().join("uptime"))
        .split_whitespace()
        .next()
        .and_then(|x| x.parse::<f64>().ok())
        .unwrap_or(0.);
    let (cpu, cpu_state) = cpu(&previous);
    let (memory, total) = memory();
    let (net, net_state) = network(&previous, now_mono);
    let (disk_io, disks_io, disk_state) = disk_io(&previous, now_mono);
    let (processes, count, process_state) =
        processes(&previous, now_mono, uptime, total, top.max(0) as usize);
    let mut next = Map::new();
    for v in [cpu_state, net_state, disk_state, process_state] {
        next.extend(v.as_object().unwrap().clone())
    }
    let _ = atomic_json_volatile(&state, &Value::Object(next));
    let load = read(&procfs().join("loadavg"))
        .split_whitespace()
        .take(3)
        .filter_map(|n| n.parse::<f64>().ok())
        .map(|n| round(n, 2))
        .collect::<Vec<_>>();
    (
        json!({"timestamp":now()as i64,"host":read(&procfs().join("sys/kernel/hostname")),"kernel":read(&procfs().join("sys/kernel/osrelease")),"uptime_sec":round(uptime,0),"load":load,"cpu":cpu,"memory":memory,"disk":disk(),"disk_io":disk_io,"disks_io":disks_io,"battery":battery(),"network":net,"gpus":gpus(),"fans":fans(),"processes":processes,"process_count":count,"process_detail":process_detail,"simulated":simulated()}),
        0,
    )
}

#[cfg(test)]
mod mango_tests {
    use super::*;

    #[test]
    fn imports_logged_samples_and_ignores_non_readings() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("log.csv");
        std::fs::write(&path, "v1\n0.8.4\nos,cpu,gpu\nLinux,CPU,GPU\nfps,frametime,cpu_load,elapsed\n60,16.67,20,100\n120,8.33,10,200\nNaN,0,10,300\n").unwrap();
        assert_eq!(
            mangohud_log(&path).unwrap(),
            json!({"samples": 2, "mean_fps": 90.0, "frametime_p95_ms": 16.67})
        );
        assert!(mangohud_log(Path::new("log.csv")).is_err());
    }
}

#[cfg(test)]
mod signal_tests {
    use super::*;

    #[test]
    fn signal_target_rejects_malformed_input() {
        assert_eq!(
            parse_signal_target("42:7:TERM"),
            Request::new(42, 7, "TERM")
        );
        assert!(parse_signal_target("1:7:TERM").is_some());
        assert_eq!(parse_signal_target("42:7:HUP"), None);
        assert_eq!(parse_signal_target("42:-7:TERM"), None);
        assert_eq!(parse_signal_target("0:7:TERM"), None);
        assert_eq!(parse_signal_target("42:TERM"), None);
        assert_eq!(parse_signal_target("x:7:TERM"), None);
    }
}

#[cfg(test)]
mod root_tests {
    use super::*;

    #[test]
    fn root_source_is_the_last_mount_on_slash() {
        let info = "20 1 0:21 /@ / rw,noatime shared:1 - btrfs /dev/nvme0n1p2 rw\n\
                    30 20 0:5 / /dev rw - devtmpfs dev rw\n\
                    40 1 0:30 / / rw - overlay overlay rw\n";
        assert_eq!(root_source(info), "overlay");
        assert_eq!(
            root_source(&info.lines().take(2).collect::<Vec<_>>().join("\n")),
            "/dev/nvme0n1p2"
        );
        assert_eq!(root_source("garbage\n"), "");
    }
}

#[cfg(test)]
mod ssid_tests {
    use super::ssid_name;

    #[test]
    fn a_network_reads_as_it_was_named() {
        assert_eq!(ssid_name(r" Casa Azul\x20"), "Casa Azul");
        assert_eq!(ssid_name(r"Caf\xc3\xa9"), "Café");
        assert_eq!(ssid_name(r"a\\x20b"), r"a\x20b");
        assert_eq!(ssid_name(r"corta\x2"), r"corta\x2");
        assert_eq!(ssid_name("Sala"), "Sala");
    }
}
