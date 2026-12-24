//! Security advisories for the installed packages.
//!
//! Arch Linux Security Tracker (security.archlinux.org/issues/all.json) is
//! the source that knows Arch package names and versions: an issue group
//! (AVG) names packages, the affected and the fixed version. A package is
//! affected when it is installed and older than the fix (or there is no
//! fix yet), the rule arch-audit uses. The tracker list is the same for
//! everybody, so fetching it says nothing about this machine.
//!
//! OSV (api.osv.dev) adds a short summary per CVE; it has no Arch ecosystem
//! to match against. Asking it for the CVEs of affected groups would tell it
//! what is installed and vulnerable, so `cves` asks only when the user opens
//! one advisory in Ajustes, for that advisory's CVEs.
//!
//! The tracker answer is cached for six hours, the CVE summaries for good
//! (they do not change), under $XDG_CACHE_HOME/cortetsu/security.

use serde_json::{Map, Value, json};
use std::{
    cmp::Ordering,
    collections::BTreeMap,
    fs,
    path::{Path, PathBuf},
    process::Command,
    time::{Duration, SystemTime, UNIX_EPOCH},
};

const TRACKER: &str = "https://security.archlinux.org/issues/all.json";
const OSV: &str = "https://api.osv.dev/v1/vulns/";
const FRESH: Duration = Duration::from_secs(6 * 3600);
/// CVE summaries fetched per request.
const OSV_BUDGET: usize = 40;

fn severity_rank(severity: &str) -> u8 {
    match severity {
        "Critical" => 0,
        "High" => 1,
        "Medium" => 2,
        "Low" => 3,
        _ => 4,
    }
}

/// The issue groups that affect what is installed, most severe first.
/// `installed` and `repo` map names to versions; `cmp` is vercmp. With `all`,
/// every group of the tracker, each package saying whether it is installed
/// and whether that version is affected.
pub fn affected(
    groups: &[Value],
    installed: &BTreeMap<String, String>,
    repo: &BTreeMap<String, String>,
    cmp: impl Fn(&str, &str) -> Ordering,
    all: bool,
) -> Vec<Value> {
    let mut out: Vec<Value> = groups
        .iter()
        .filter(|g| all || g["status"].as_str() != Some("Not affected"))
        .filter_map(|g| {
            let fixed = g["fixed"].as_str().unwrap_or("");
            let packages: Vec<Value> = g["packages"]
                .as_array()?
                .iter()
                .filter_map(Value::as_str)
                .filter_map(|name| {
                    let version = installed.get(name);
                    let open = g["status"].as_str() != Some("Not affected")
                        && version.is_some_and(|v| {
                            fixed.is_empty() || cmp(v, fixed) == Ordering::Less
                        });
                    let upgradeable = open
                        && !fixed.is_empty()
                        && repo.get(name).is_some_and(|r| cmp(r, fixed) != Ordering::Less);
                    let mut package =
                        json!({"name": name, "installed": version, "upgradeable": upgradeable});
                    if all {
                        package["affected"] = json!(open);
                    }
                    (all || open).then_some(package)
                })
                .collect();
            if packages.is_empty() {
                return None;
            }
            Some(json!({
                "avg": g["name"], "severity": g["severity"], "type": g["type"], "status": g["status"],
                "affected": g["affected"], "fixed": fixed, "packages": packages,
                "cves": g["issues"].as_array().cloned().unwrap_or_default()
                    .into_iter().map(|id| json!({"id": id, "summary": ""})).collect::<Vec<_>>(),
            }))
        })
        .collect();
    out.sort_by_key(|g| {
        (
            severity_rank(g["severity"].as_str().unwrap_or("")),
            g["avg"].as_str().map(str::to_owned),
        )
    });
    out
}

/// The first sentence-sized piece of an OSV record: its summary, or the
/// start of its details.
pub fn osv_summary(record: &Value) -> String {
    let text = record["summary"]
        .as_str()
        .filter(|s| !s.trim().is_empty())
        .or_else(|| record["details"].as_str())
        .unwrap_or("")
        .trim();
    let first = text.lines().next().unwrap_or("");
    if first.chars().count() > 200 {
        format!("{}…", first.chars().take(199).collect::<String>())
    } else {
        first.to_string()
    }
}

fn cache_dir() -> PathBuf {
    if let Some(dir) = crate::test_dir() {
        return dir.join("security-cache");
    }
    std::env::var_os("XDG_CACHE_HOME")
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".cache")))
        .unwrap_or_else(|| "/tmp".into())
        .join("cortetsu/security")
}

/// GET with curl (installed with pacman itself). In a test system the
/// answers come from files beside its pacman.conf.
fn get(url: &str) -> Result<Vec<u8>, String> {
    if let Some(dir) = crate::test_dir() {
        let name = url.rsplit('/').next().unwrap_or("");
        return fs::read(dir.join("fixtures").join(name)).map_err(|e| e.to_string());
    }
    let out = Command::new("curl")
        .args([
            "-fsSL",
            "--globoff",
            "--connect-timeout",
            "5",
            "--max-time",
            "20",
            "--max-filesize",
            "20000000",
            "--proto",
            "=https",
        ])
        .args(["-A", "Cortetsu"])
        .arg(url)
        .output()
        .map_err(|e| format!("curl: {e}"))?;
    if out.status.success() {
        Ok(out.stdout)
    } else {
        Err(String::from_utf8_lossy(&out.stderr).trim().to_string())
    }
}

fn age(path: &Path) -> Option<Duration> {
    fs::metadata(path).ok()?.modified().ok()?.elapsed().ok()
}

fn write(path: &Path, bytes: &[u8]) {
    if let Some(dir) = path.parent() {
        let _ = fs::create_dir_all(dir);
    }
    let tmp = path.with_extension(format!("{}.tmp", std::process::id()));
    if fs::write(&tmp, bytes).is_ok() {
        let _ = fs::rename(tmp, path);
    }
}

/// The tracker list: fresh from the cache, else from the network, else a
/// stale cache (said so), else the error.
type Tracker = (Vec<Value>, SystemTime, bool, String);

fn tracker(refresh: bool) -> Result<Tracker, String> {
    let path = cache_dir().join("arch.json");
    let cached = || -> Option<(Vec<Value>, SystemTime)> {
        let list = serde_json::from_slice(&fs::read(&path).ok()?).ok()?;
        Some((list, fs::metadata(&path).ok()?.modified().ok()?))
    };
    if !refresh
        && age(&path).is_some_and(|a| a < FRESH)
        && let Some((list, at)) = cached()
    {
        return Ok((list, at, false, String::new()));
    }
    match get(TRACKER).and_then(|b| {
        serde_json::from_slice::<Vec<Value>>(&b)
            .map(|l| (l, b))
            .map_err(|e| format!("respuesta no válida: {e}"))
    }) {
        Ok((list, bytes)) => {
            write(&path, &bytes);
            Ok((list, SystemTime::now(), false, String::new()))
        }
        Err(error) => cached()
            .map(|(list, at)| (list, at, true, error.clone()))
            .ok_or(format!("security.archlinux.org: {error}")),
    }
}

/// "CVE-2024-12345": the only shape put into an OSV URL.
pub fn is_cve(id: &str) -> bool {
    let mut parts = id.splitn(3, '-');
    matches!(
        (parts.next(), parts.next(), parts.next()),
        (Some("CVE"), Some(year), Some(number))
            if year.len() == 4 && year.bytes().all(|b| b.is_ascii_digit())
                && number.len() >= 4 && number.bytes().all(|b| b.is_ascii_digit())
    )
}

fn osv_cache() -> (PathBuf, Map<String, Value>) {
    let path = cache_dir().join("osv.json");
    let known = fs::read(&path)
        .ok()
        .and_then(|b| serde_json::from_slice(&b).ok())
        .unwrap_or_default();
    (path, known)
}

/// Fills the summaries already cached; asks nobody.
fn summarize_cached(groups: &mut [Value]) {
    let (_, known) = osv_cache();
    for cve in groups
        .iter_mut()
        .flat_map(|g| g["cves"].as_array_mut().into_iter().flatten())
    {
        if let Some(summary) = cve["id"].as_str().and_then(|id| known.get(id)) {
            cve["summary"] = summary.clone();
        }
    }
}

/// Summaries for the given CVEs, from the cache or OSV, at most
/// OSV_BUDGET fetched, stopping at the first network failure.
pub fn cves(ids: &[String]) -> Value {
    let (path, mut known) = osv_cache();
    let mut budget = OSV_BUDGET;
    let mut changed = false;
    let mut error = String::new();
    for id in ids.iter().filter(|id| is_cve(id)) {
        if known.contains_key(id) || budget == 0 || !error.is_empty() {
            continue;
        }
        budget -= 1;
        // Only real summaries are kept: a CVE OSV does not know yet (404)
        // or without text is asked again next time.
        match get(&format!("{OSV}{id}")) {
            Ok(bytes) => {
                let summary = serde_json::from_slice::<Value>(&bytes)
                    .map(|r| osv_summary(&r))
                    .unwrap_or_default();
                if !summary.is_empty() {
                    known.insert(id.clone(), json!(summary));
                    changed = true;
                }
            }
            Err(e) if e.contains("404") => {}
            Err(e) => error = format!("api.osv.dev: {e}"),
        }
    }
    if changed {
        write(&path, Value::Object(known.clone()).to_string().as_bytes());
    }
    let found: Map<String, Value> = ids
        .iter()
        .filter_map(|id| known.get(id).map(|s| (id.clone(), s.clone())))
        .collect();
    json!({"summaries": found, "error": error})
}

/// The whole OSV record of one CVE, for the user who opened it. Kept as the
/// summaries are; a saved one answers when the network does not.
pub fn record(id: &str) -> Value {
    if !is_cve(id) {
        return json!({"record": null, "error": "identificador no válido"});
    }
    let path = cache_dir().join(format!("{id}.json"));
    let parsed = |bytes: &[u8]| {
        serde_json::from_slice::<Value>(bytes)
            .ok()
            .filter(|record| record["id"].is_string())
    };
    let cached = || fs::read(&path).ok().and_then(|b| parsed(&b));
    if age(&path).is_some_and(|a| a < FRESH)
        && let Some(record) = cached()
    {
        return json!({"record": record, "error": ""});
    }
    match get(&format!("{OSV}{id}")) {
        Ok(bytes) => match parsed(&bytes) {
            Some(record) => {
                write(&path, &bytes);
                json!({"record": record, "error": ""})
            }
            None => json!({"record": null, "error": "respuesta no válida de api.osv.dev"}),
        },
        Err(error) => {
            let error = format!("api.osv.dev: {error}");
            json!({"record": cached(), "error": error})
        }
    }
}

pub fn report(
    all: bool,
    refresh: bool,
    installed: &BTreeMap<String, String>,
    repo: &BTreeMap<String, String>,
) -> Value {
    match tracker(refresh) {
        Ok((list, at, stale, reason)) => {
            let mut groups = affected(&list, installed, repo, |a, b| alpm::vercmp(a, b), all);
            summarize_cached(&mut groups);
            let checked = at
                .duration_since(UNIX_EPOCH)
                .map(|d| d.as_millis() as u64)
                .unwrap_or(0);
            json!({"advisories": groups, "checked_ms": checked, "stale": stale, "error": "",
                   "reason": reason})
        }
        Err(error) => json!({"advisories": [], "checked_ms": 0, "stale": false, "error": error}),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn versions(pairs: &[(&str, &str)]) -> BTreeMap<String, String> {
        pairs
            .iter()
            .map(|(n, v)| (n.to_string(), v.to_string()))
            .collect()
    }

    #[test]
    fn only_installed_packages_older_than_the_fix() {
        let groups = vec![
            json!({"name": "AVG-1", "packages": ["openssl"], "status": "Fixed", "severity": "Medium",
                   "type": "denial of service", "affected": "3.0-1", "fixed": "3.1-1", "issues": ["CVE-1"]}),
            json!({"name": "AVG-2", "packages": ["vim", "gvim"], "status": "Vulnerable", "severity": "Critical",
                   "type": "arbitrary code execution", "affected": "9.1-1", "fixed": null, "issues": ["CVE-2", "CVE-3"]}),
            json!({"name": "AVG-3", "packages": ["bash"], "status": "Fixed", "severity": "High",
                   "type": "x", "affected": "5.0-1", "fixed": "5.1-1", "issues": []}),
            json!({"name": "AVG-4", "packages": ["zsh"], "status": "Not affected", "severity": "High",
                   "type": "x", "affected": "5.9-1", "fixed": null, "issues": []}),
            json!({"name": "AVG-5", "packages": ["absent"], "status": "Vulnerable", "severity": "High",
                   "type": "x", "affected": "1-1", "fixed": null, "issues": []}),
        ];
        let installed = versions(&[
            ("openssl", "3.0-2"),
            ("vim", "9.1-3"),
            ("bash", "5.2-1"),
            ("zsh", "5.9-1"),
        ]);
        let repo = versions(&[("openssl", "3.1-1")]);
        let every = affected(&groups, &installed, &repo, |a, b| alpm::vercmp(a, b), true);
        assert_eq!(every.len(), 5, "--all keeps every group");
        let bash = every.iter().find(|g| g["avg"] == "AVG-3").unwrap();
        assert_eq!(
            bash["packages"][0],
            json!({"name": "bash", "installed": "5.2-1", "upgradeable": false, "affected": false})
        );
        let zsh = every.iter().find(|g| g["avg"] == "AVG-4").unwrap();
        assert_eq!(
            zsh["packages"][0]["affected"], false,
            "not affected stays so"
        );
        let out = affected(&groups, &installed, &repo, |a, b| alpm::vercmp(a, b), false);
        let names: Vec<_> = out.iter().map(|g| g["avg"].as_str().unwrap()).collect();
        assert_eq!(
            names,
            ["AVG-2", "AVG-1"],
            "critical first; fixed bash and not-affected zsh left out"
        );
        assert_eq!(
            out[0]["packages"].as_array().unwrap().len(),
            1,
            "gvim is not installed"
        );
        assert_eq!(out[0]["packages"][0]["upgradeable"], false, "no fix exists");
        assert_eq!(
            out[1]["packages"][0]["upgradeable"], true,
            "the repositories carry the fix"
        );
        assert_eq!(out[0]["cves"][1]["id"], "CVE-3");
    }

    #[test]
    fn only_cve_identifiers_reach_a_url() {
        for id in ["CVE-2024-1234", "CVE-1999-0001", "CVE-2024-1234567"] {
            assert!(is_cve(id), "{id}");
        }
        for id in [
            "CVE-2024-123",
            "CVE-24-1234",
            "CVE-2024-12a4",
            "GHSA-xxxx",
            "CVE-2024-{1,2}",
            "CVE-2024-1234/../x",
            "",
        ] {
            assert!(!is_cve(id), "{id}");
        }
    }

    #[test]
    fn osv_summary_prefers_the_summary_and_stays_short() {
        assert_eq!(
            osv_summary(&json!({"summary": "Heap overflow in foo", "details": "long"})),
            "Heap overflow in foo"
        );
        assert_eq!(
            osv_summary(&json!({"summary": " ", "details": "First line.\nSecond"})),
            "First line."
        );
        assert_eq!(osv_summary(&json!({})), "");
        assert_eq!(
            osv_summary(&json!({"details": "x".repeat(500)}))
                .chars()
                .count(),
            200
        );
    }
}
