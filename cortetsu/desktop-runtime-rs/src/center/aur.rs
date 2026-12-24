//! The AUR's public RPC, and which of its packages are installed here.
use super::{Args, Fail, Outcome, Task, array, clean, google::segment, installed, iso, parse};
use crate::common;
use serde_json::{Value, json};
use std::{collections::BTreeMap, io::Read, time::Duration};

const RPC: &str = "https://aur.archlinux.org/rpc/v5";
const LIMIT: u64 = 8 << 20;
/// Results of one search shown. `total` counts all of them.
const RESULTS: usize = 100;
/// Names per `info` request: the server limits the length of a URL.
const BATCH: usize = 100;

/// The packages the RPC answers with. `query` is already encoded.
fn rpc(query: &str) -> Result<Vec<Value>, Fail> {
    let url = common::endpoint("CORTETSU_AUR_RPC", &format!("{RPC}/{query}"));
    let request = ureq::AgentBuilder::new()
        .timeout(Duration::from_secs(20))
        .user_agent("Cortetsu")
        .build()
        .get(&url);
    let response = match request.call() {
        Ok(response) => response,
        Err(ureq::Error::Status(429, _)) => {
            return Err(Fail::new(
                "rate_limited",
                "AUR limita las consultas; espera unos minutos",
            ));
        }
        Err(ureq::Error::Status(status, _)) => {
            return Err(Fail::new("failed", format!("AUR falló (HTTP {status})")));
        }
        Err(ureq::Error::Transport(_)) => {
            return Err(Fail::new("offline", "Sin conexión con AUR"));
        }
    };
    let mut bytes = Vec::new();
    response
        .into_reader()
        .take(LIMIT + 1)
        .read_to_end(&mut bytes)
        .map_err(|_| Fail::new("offline", "AUR cortó la respuesta"))?;
    if bytes.len() as u64 > LIMIT {
        return Err(Fail::bad());
    }
    let mut answer = parse(&bytes)?;
    if answer["type"] == "error" {
        let said = answer["error"].as_str().unwrap_or("");
        return Err(Fail::new(
            "failed",
            if said.contains("Too many") {
                "Demasiados resultados; escribe algo más concreto".to_owned()
            } else if said.contains("too small") {
                "Escribe algo más largo".to_owned()
            } else {
                format!("AUR rechazó la búsqueda: {}", clean(said, false))
            },
        ));
    }
    match answer["results"].take() {
        Value::Array(results) => Ok(results),
        _ => Err(Fail::bad()),
    }
}

fn info(names: &[&str]) -> Result<Vec<Value>, Fail> {
    let mut found = Vec::new();
    for batch in names.chunks(BATCH) {
        let query: Vec<String> = batch
            .iter()
            .map(|n| format!("arg[]={}", segment(n)))
            .collect();
        found.extend(rpc(&format!("info?{}", query.join("&")))?);
    }
    Ok(found)
}

fn package_name(value: &str) -> Result<String, String> {
    let ok = !value.is_empty()
        && !value.starts_with(['-', '.'])
        && value
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || "@._+-".contains(c));
    if ok {
        Ok(value.to_owned())
    } else {
        Err(format!("paquete no válido: «{}»", clean(value, false)))
    }
}

fn package(raw: &Value, local: &BTreeMap<String, String>) -> Outcome {
    // Its name goes into a URL and back into the shell.
    let name = raw["Name"]
        .as_str()
        .and_then(|n| package_name(n).ok())
        .ok_or_else(Fail::bad)?;
    let version = raw["Version"].as_str().ok_or_else(Fail::bad)?;
    Ok(json!({
        "name": name, "version": version, "description": raw["Description"],
        "votes": raw["NumVotes"], "popularity": raw["Popularity"], "maintainer": raw["Maintainer"],
        "outOfDate": iso(raw["OutOfDate"].as_i64()), "modified": iso(raw["LastModified"].as_i64()),
        "url": format!("https://aur.archlinux.org/packages/{name}"), "installed": local.get(&name),
        "ref": {"section": "aur", "view": "package", "name": name},
    }))
}

fn search(text: &str, by: &str, sort: &str) -> Outcome {
    let found = rpc(&format!("search/{}?by={by}", segment(text)))?;
    let local = installed("-Q")?;
    let mut results: Vec<Value> = found
        .iter()
        .map(|raw| package(raw, &local))
        .collect::<Result<_, _>>()?;
    let number = |v: &Value| v.as_f64().unwrap_or(0.0);
    let text = |v: &Value| v.as_str().unwrap_or("").to_owned();
    results.sort_by(|a, b| match sort {
        "name" => text(&a["name"]).cmp(&text(&b["name"])),
        "modified" => text(&b["modified"]).cmp(&text(&a["modified"])),
        key => number(&b[key]).total_cmp(&number(&a[key])),
    });
    let total = results.len();
    results.truncate(RESULTS);
    Ok(json!({"results": results, "total": total}))
}

fn foreign() -> Outcome {
    let local = installed("-Qm")?;
    let names: Vec<&str> = local.keys().map(String::as_str).collect();
    let results: Vec<Value> = info(&names)?
        .iter()
        .map(|raw| package(raw, &local))
        .collect::<Result<_, _>>()?;
    // Foreign packages the AUR does not have: built by hand, or removed.
    let unknown: Vec<&&str> = names
        .iter()
        .filter(|name| results.iter().all(|r| r["name"] != **name))
        .collect();
    Ok(json!({"results": results, "notInAur": unknown}))
}

fn detail(name: &str) -> Outcome {
    let found = info(&[name])?;
    let raw = found
        .iter()
        .find(|r| r["Name"] == name)
        .ok_or_else(|| Fail::new("not_found", format!("AUR no tiene «{name}»")))?;
    let mut out = package(raw, &installed("-Q")?)?;
    let list = |key: &str| match raw.get(key) {
        Some(value) => array(value).map(|a| json!(a)),
        None => Ok(json!([])),
    };
    out["upstream"] = raw["URL"].clone();
    out["license"] = list("License")?;
    out["depends"] = list("Depends")?;
    out["makeDepends"] = list("MakeDepends")?;
    out["optDepends"] = list("OptDepends")?;
    out["submitted"] = iso(raw["FirstSubmitted"].as_i64());
    out["commentsUrl"] = json!(format!(
        "https://aur.archlinux.org/packages/{name}#comments"
    ));
    Ok(out)
}

pub fn task(verb: &str, args: &Args) -> Result<Task, String> {
    Ok(match verb {
        "search" => {
            let text = args.positional::<1>()?[0].to_owned();
            if !(2..=100).contains(&text.chars().count()) {
                return Err("la búsqueda lleva de 2 a 100 caracteres".into());
            }
            let by = args
                .one_of("by", &["name", "name-desc", "maintainer"])?
                .unwrap_or("name-desc")
                .to_owned();
            let sort = match args
                .one_of("sort", &["votes", "popularity", "name", "modified"])?
                .unwrap_or("votes")
            {
                "popularity" => "popularity",
                "name" => "name",
                "modified" => "modified",
                _ => "votes",
            };
            Task::read(move || search(&text, &by, sort))
        }
        "installed" => {
            args.positional::<0>()?;
            Task::read(foreign)
        }
        "info" => {
            let name = package_name(args.positional::<1>()?[0])?;
            Task::read(move || detail(&name))
        }
        _ => return Err(format!("verbo de aur desconocido: «{verb}»")),
    })
}
