// «Diagnóstico de Cortetsu»: what one process tree (the shell and its
// helpers) costs right now. Read on demand by Hardware → Sistema and never in
// the background: smaps_rollup walks every mapping of each process.
//
// Names are the program's file, never its folder or its command line, and the last warning
// goes through `redact`, so that what is shown can be shared.
use crate::util::*;
use regex::Regex;
use serde_json::{Value, json};
use std::{
    collections::BTreeMap,
    fs,
    io::{Read, Seek, SeekFrom},
    path::{Path, PathBuf},
    sync::{
        LazyLock,
        atomic::{AtomicI32, Ordering},
    },
};

static PID: AtomicI32 = AtomicI32::new(0);
// Caches are walked with a bound: this is a reading, not an audit.
const MAX_ENTRIES: usize = 20_000;
const LOG_TAIL: u64 = 64 * 1024;

pub fn watch(pid: i32) {
    PID.store(pid, Ordering::Relaxed);
}

fn parent(pid: i32) -> Option<i32> {
    // The name is in parentheses and may hold spaces and parentheses.
    let stat = fs::read_to_string(procfs().join(pid.to_string()).join("stat")).ok()?;
    stat.rsplit_once(')')?
        .1
        .split_whitespace()
        .nth(1)?
        .parse()
        .ok()
}

/// `root` and everything below it, from one pass over /proc.
fn tree(root: i32) -> Vec<i32> {
    let mut below: BTreeMap<i32, Vec<i32>> = BTreeMap::new();
    for entry in children(&procfs()) {
        if let Ok(pid) = basename(&entry).parse::<i32>()
            && let Some(up) = parent(pid)
        {
            below.entry(up).or_default().push(pid);
        }
    }
    let mut found = vec![];
    let mut queue = vec![root];
    while let Some(pid) = queue.pop() {
        if found.contains(&pid) {
            continue;
        }
        found.push(pid);
        queue.extend(below.get(&pid).into_iter().flatten());
    }
    found
}

fn field(text: &str, name: &str) -> Option<i64> {
    text.lines()
        .find_map(|l| l.strip_prefix(name)?.strip_prefix(':'))
        .and_then(|v| v.split_whitespace().next()?.parse().ok())
}

/// `avg10` and `avg60` of the `some` line, or null without PSI.
pub fn pressure(text: &str) -> Value {
    let some = text.lines().find(|l| l.starts_with("some "));
    let value = |key: &str| {
        some.and_then(|l| {
            l.split_whitespace()
                .find_map(|w| w.strip_prefix(key)?.parse::<f64>().ok())
        })
    };
    match (value("avg10="), value("avg60=")) {
        (Some(ten), Some(sixty)) => json!({"avg10": ten, "avg60": sixty}),
        _ => Value::Null,
    }
}

fn size(path: &Path, left: &mut usize) -> u64 {
    let Ok(meta) = fs::symlink_metadata(path) else {
        return 0;
    };
    *left = left.saturating_sub(1);
    if !meta.is_dir() {
        return meta.len();
    }
    let mut total = 0;
    for child in children(path) {
        if *left == 0 {
            break;
        }
        total += size(&child, left);
    }
    total
}

static HIDE: LazyLock<Vec<(Regex, &str)>> = LazyLock::new(|| {
    [
        // A path of the shell keeps its file name; every other one goes whole.
        (
            r"(?:file://)?(?:/[^\s:\[\]]+)*/([A-Za-z0-9_]+\.(?:qml|js))",
            "$1",
        ),
        (r"\b[a-z][a-z0-9+.-]*://\S+", "«dirección»"),
        (r#""[^"]*""#, "«texto»"),
        (r"[\w.+-]+@[\w-]+\.[\w.-]+", "«correo»"),
        (r"(?i)\b[0-9a-f]{2}(?::[0-9a-f]{2}){5}\b", "«equipo»"),
        (r"\b\d{1,3}(?:\.\d{1,3}){3}\b", "«ip»"),
        (
            r"(?:~|/(?:home|run|tmp|root|mnt|media|srv|var))(?:/[^\s:]*)+",
            "«ruta»",
        ),
        (r"\b[A-Za-z0-9_-]{24,}\b", "«clave»"),
    ]
    .into_iter()
    .map(|(r, t)| (Regex::new(r).unwrap(), t))
    .collect()
});

pub fn redact(line: &str) -> String {
    let mut text = line.trim().to_string();
    for (pattern, with) in HIDE.iter() {
        text = pattern.replace_all(&text, *with).into_owned();
    }
    text.chars().take(200).collect()
}

/// The newest warning or error of the shell's own log: `{at, text}`.
pub fn last_problem(log: &str) -> Value {
    log.lines()
        .rev()
        .find_map(|line| {
            let mut words = line.splitn(3, ' ');
            let (day, rest) = (words.next()?, (words.next()?, words.next()?));
            let level = rest.1.trim_start();
            if day.len() != 10 || !(level.starts_with("WARN") || level.starts_with("ERROR")) {
                return None;
            }
            Some(json!({"at": format!("{day} {}", rest.0.split('.').next()?), "text": redact(level)}))
        })
        .unwrap_or(Value::Null)
}

fn tail(path: &Path) -> String {
    let mut text = vec![];
    if let Ok(mut file) = fs::File::open(path) {
        let len = file.metadata().map(|m| m.len()).unwrap_or(0);
        let _ = file.seek(SeekFrom::Start(len.saturating_sub(LOG_TAIL)));
        let _ = file.take(LOG_TAIL).read_to_end(&mut text);
    }
    String::from_utf8_lossy(&text).into_owned()
}

/// The file it runs: `comm` is cut at 15 letters. Without access, `comm`.
fn name(dir: &Path) -> String {
    match fs::read_link(dir.join("exe")) {
        Ok(exe) => basename(&exe).trim_end_matches(" (deleted)").to_string(),
        Err(_) => read(&dir.join("comm")),
    }
}

// Once per opening: walking a cache costs far more than the rest together.
// What the development tools leave in the same folder is not the shell's.
const TOOLING: [&str; 6] = [
    "realm",
    "review",
    "upstream",
    "ref",
    "security",
    "qml-stage",
];
static CACHES: LazyLock<(Value, bool)> = LazyLock::new(|| {
    let cache = std::env::var_os("XDG_CACHE_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| home().join(".cache"));
    let own: Vec<PathBuf> = children(&cache.join("cortetsu"))
        .into_iter()
        .filter(|p| !TOOLING.contains(&basename(p).as_str()))
        .collect();
    let shaders = cache.join("quickshell/qtshadercache-x86_64-little_endian-lp64");
    let mut complete = true;
    let list = [
        ("cortetsu", own),
        ("qml", vec![cache.join("quickshell/qmlcache")]),
        ("shaders", vec![shaders]),
    ]
    .into_iter()
    .map(|(id, paths)| {
        let mut left = MAX_ENTRIES;
        let bytes: u64 = paths.iter().map(|p| size(p, &mut left)).sum();
        complete &= left > 0;
        json!({"id": id, "bytes": bytes})
    })
    .collect();
    (Value::Array(list), complete)
});

pub fn reading() -> Value {
    let pid = PID.load(Ordering::Relaxed);
    let proc_ = procfs();
    if !proc_.join(pid.to_string()).is_dir() {
        return json!({"error": "gone"});
    }
    let mut names: BTreeMap<String, (i64, i64)> = BTreeMap::new();
    let (mut pss, mut swap, mut unread) = (0, 0, 0);
    let mut shell = None;
    for id in tree(pid) {
        if id == std::process::id() as i32 {
            continue; // this probe is not part of what it measures
        }
        let dir = proc_.join(id.to_string());
        let maps = fs::read_to_string(dir.join("smaps_rollup")).unwrap_or_default();
        let Some(own) = field(&maps, "Pss") else {
            unread += 1;
            continue;
        };
        pss += own;
        swap += field(&maps, "SwapPss").unwrap_or(0);
        if id == pid {
            shell = Some(own);
        }
        let entry = names.entry(name(&dir)).or_default();
        entry.0 += 1;
        entry.1 += own;
    }
    let mut processes: Vec<Value> = names
        .into_iter()
        .map(|(name, (count, kib))| json!({"name": name, "count": count, "pss_kib": kib}))
        .collect();
    processes.sort_by_key(|p| -p["pss_kib"].as_i64().unwrap_or(0));
    let psi = |name: &str| pressure(&read(&proc_.join("pressure").join(name)));
    json!({
        "shell_pss_kib": shell, "pss_kib": pss, "swap_kib": swap, "unread": unread,
        "processes": processes, "caches": CACHES.0, "caches_complete": CACHES.1,
        "pressure": {"memory": psi("memory"), "cpu": psi("cpu"), "io": psi("io")},
        "last_problem": last_problem(&tail(&runtime().join(format!("quickshell/by-pid/{pid}/log.log")))),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn pressure_reads_the_some_line_and_nothing_without_it() {
        let text = "some avg10=1.50 avg60=0.25 avg300=0.00 total=9\nfull avg10=9.00 avg60=9.00 avg300=0 total=1\n";
        assert_eq!(pressure(text), json!({"avg10": 1.5, "avg60": 0.25}));
        assert_eq!(pressure(""), Value::Null);
    }
    #[test]
    fn a_warning_loses_everything_private_and_keeps_where_it_was() {
        let line = "WARN scene: file:///home/ana/.config/quickshell/x/modules/bar/Popup.qml[42:-1]: TypeError: Cannot read \"Contrato Ana.pdf\" of ana@ejemplo.org at https://a.example/t?k=1 10.0.0.7 aa:bb:cc:dd:ee:ff /home/ana/Notas/x.md";
        let text = redact(line);
        assert!(text.contains("Popup.qml[42:-1]: TypeError"), "{text}");
        for secret in [
            "ana", "Contrato", "ejemplo", "example", "10.0.0.7", "aa:bb", "Notas",
        ] {
            assert!(!text.contains(secret), "{secret} in {text}");
        }
        assert!(!redact("WARN token ghp_abcdefghijklmnopqrstuvwxyz012345").contains("ghp_"));
    }
    #[test]
    fn the_last_problem_is_the_newest_and_info_does_not_count() {
        let log = "2026-12-31 00:10:00.100  WARN scene: uno\n2026-12-31 00:11:00.200 ERROR scene: dos\n2026-12-31 00:12:00.300  INFO listo\n  WARN sangrado\n";
        assert_eq!(
            last_problem(log),
            json!({"at": "2026-12-31 00:11:00", "text": "ERROR scene: dos"})
        );
        assert_eq!(last_problem("nada"), Value::Null);
    }
    #[test]
    fn this_process_and_its_child_are_one_tree() {
        let mut child = std::process::Command::new("sleep")
            .arg("30")
            .spawn()
            .unwrap();
        let me = std::process::id() as i32;
        let found = tree(me);
        child.kill().unwrap();
        child.wait().unwrap();
        assert!(found.contains(&me) && found.contains(&(child.id() as i32)));
    }
}
