//! Arch Security Tracker advisories and OSV records, both through
//! `cortetsu-system-update`: it owns the client, the cache and `vercmp`.
use super::{Args, Fail, Outcome, Task, array, helper, iso};
use serde_json::{Value, json};

const SEVERITIES: [&str; 5] = ["Critical", "High", "Medium", "Low", "Unknown"];
const STATUSES: [&str; 5] = ["Vulnerable", "Fixed", "Testing", "Unknown", "Not affected"];

/// What an error of the helper means.
fn failure(text: &str) -> Fail {
    if text.contains("429") {
        Fail::new(
            "rate_limited",
            "La fuente de seguridad limita las consultas; espera unos minutos",
        )
    } else if text.contains("404") {
        Fail::new("not_found", "La fuente de seguridad no encuentra lo pedido")
    } else if text.contains("respuesta no válida") {
        Fail::bad()
    } else if text.starts_with("security.archlinux.org") || text.starts_with("api.osv.dev") {
        Fail::new("offline", "Sin conexión con la fuente de seguridad")
    } else {
        Fail::new("failed", "No se pudo leer la base de paquetes del sistema")
    }
}

fn names(list: &[Value], key: &str) -> Vec<Value> {
    list.iter().map(|item| item[key].clone()).collect()
}

fn advisory(raw: &Value) -> Outcome {
    let id = raw["avg"].as_str().ok_or_else(Fail::bad)?;
    let packages = array(&raw["packages"])?;
    let text = |key: &str| raw[key].as_str().filter(|s| !s.is_empty());
    let installed = packages.iter().find_map(|p| p["installed"].as_str());
    // Without `--all` every listed package is an affected one.
    let affects = packages.iter().any(|p| p["affected"] != false);
    Ok(json!({
        "id": id, "severity": raw["severity"], "status": raw["status"], "type": raw["type"],
        "packages": names(packages, "name"), "affected": raw["affected"], "fixed": text("fixed"),
        "cves": names(array(&raw["cves"])?, "id"),
        "url": format!("https://security.archlinux.org/{id}"),
        "installed": installed, "affects": affects,
        "fixable": packages.iter().any(|p| p["upgradeable"] == true),
        "ref": {"section": "security", "view": "advisory", "id": id},
    }))
}

/// Every advisory of the helper's answer. An old tracker list (no network) is
/// offline, carrying what it says.
pub fn advisories(all: bool) -> Outcome {
    let flag: &[&str] = if all { &["--all"] } else { &[] };
    let report = helper(
        "cortetsu-system-update",
        &[&["advisories"], flag].concat(),
        60,
    )?;
    if let Some(error) = report["error"].as_str().filter(|e| !e.is_empty()) {
        return Err(failure(error));
    }
    let list: Vec<Value> = array(&report["advisories"])?
        .iter()
        .map(advisory)
        .collect::<Result<_, _>>()?;
    let checked = report["checked_ms"].as_u64().ok_or_else(Fail::bad)? / 1000;
    let data = json!({"advisories": list, "checkedAt": iso(Some(checked as i64))});
    if report["stale"] != true {
        return Ok(data);
    }
    let reason = report["reason"].as_str().unwrap_or("");
    Err(failure(&format!("security.archlinux.org: {reason}")).keeping(checked, data))
}

fn keep(data: &mut Value, severity: Option<&str>, status: Option<&str>) {
    if let Some(list) = data["advisories"].as_array_mut() {
        list.retain(|a| {
            severity.is_none_or(|s| a["severity"] == s) && status.is_none_or(|s| a["status"] == s)
        });
    }
}

fn list(all: bool, severity: Option<&str>, status: Option<&str>) -> Outcome {
    match advisories(all) {
        Ok(mut data) => {
            keep(&mut data, severity, status);
            Ok(data)
        }
        Err(mut error) => {
            if let Some(kept) = error.kept.as_mut() {
                keep(&mut kept.1, severity, status);
            }
            Err(error)
        }
    }
}

fn cve(id: &str) -> Outcome {
    let answer = helper("cortetsu-system-update", &["cve", id], 40)?;
    let error = answer["error"].as_str().ok_or_else(Fail::bad)?;
    let record = &answer["record"];
    if record.is_null() {
        return Err(failure(error));
    }
    // What is installed and names this CVE; the tracker list is cached.
    let known = advisories(false).or_else(|e| e.kept.clone().map(|k| k.1).ok_or(e))?;
    let found: Vec<&Value> = known["advisories"]
        .as_array()
        .into_iter()
        .flatten()
        .filter(|a| {
            a["cves"]
                .as_array()
                .is_some_and(|c| c.iter().any(|c| c == id))
        })
        .collect();
    let mut affects: Vec<&str> = found
        .iter()
        .flat_map(|a| a["packages"].as_array().into_iter().flatten())
        .filter_map(Value::as_str)
        .collect();
    affects.sort_unstable();
    affects.dedup();
    // The tracker's word first: OSV often has only a CVSS vector.
    let severity = found
        .first()
        .map(|a| a["severity"].clone())
        .or_else(|| Some(record["database_specific"]["severity"].clone()).filter(Value::is_string));
    let references: Vec<&str> = record["references"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(|r| r["url"].as_str())
        .filter(|url| url.starts_with("https://") || url.starts_with("http://"))
        .collect();
    let data = json!({
        "id": record["id"], "summary": record["summary"], "details": record["details"],
        "severity": severity, "published": record["published"], "modified": record["modified"],
        "aliases": record["aliases"].as_array().cloned().unwrap_or_default(),
        "references": references, "affects": affects,
        "ref": {"section": "security", "view": "cve", "id": id},
    });
    if error.is_empty() {
        Ok(data)
    } else {
        Err(failure(error).keeping(crate::common::now() as u64, data))
    }
}

pub fn task(verb: &str, args: &Args) -> Result<Task, String> {
    Ok(match verb {
        "list" => {
            args.positional::<0>()?;
            let pick = |name: &str, allowed: &[&'static str]| match args.get(name) {
                None => Ok(None),
                Some(word) => allowed
                    .iter()
                    .find(|a| a.eq_ignore_ascii_case(word))
                    .map(|a| Some(*a))
                    .ok_or(format!("--{name} admite: {}", allowed.join(", "))),
            };
            let severity = pick("severity", &SEVERITIES)?;
            let status = pick("status", &STATUSES)?;
            let all = args.has("all");
            Task::read(move || list(all, severity, status))
        }
        "cve" => {
            let id = args.positional::<1>()?[0].to_ascii_uppercase();
            let mut parts = id.splitn(3, '-');
            let digits = |part: Option<&str>, least: usize| {
                part.is_some_and(|p| p.len() >= least && p.bytes().all(|b| b.is_ascii_digit()))
            };
            if parts.next() != Some("CVE") || !digits(parts.next(), 4) || !digits(parts.next(), 4) {
                return Err("identificador CVE no válido (CVE-AAAA-NNNN)".into());
            }
            Task::read(move || cve(&id))
        }
        _ => return Err(format!("verbo de security desconocido: «{verb}»")),
    })
}
