//! Pending updates next to the advisories and news that concern them. It only
//! reads; each source that is off is left out and named in `skipped`.
use super::{Args, Fail, Outcome, Task, array, enabled, helper, iso, news, security};
use crate::common::now;
use serde_json::{Value, json};
use std::thread;

/// Repository updates from libalpm on a private copy of the databases.
fn repositories() -> Result<Vec<Value>, Fail> {
    let plan = helper("cortetsu-system-update", &["plan"], 120)?;
    match plan["error"].as_str() {
        Some("") => Ok(array(&plan["packages"])?.clone()),
        Some(error) if error.contains("en curso") => Err(Fail::new("failed", error)),
        Some(_) => Err(Fail::new(
            "offline",
            "No se pudieron consultar los repositorios",
        )),
        None => Err(Fail::bad()),
    }
}

fn aur() -> Result<Vec<Value>, Fail> {
    let found = helper(
        "cortetsu-system-updates",
        &["--skip-repo", "--skip-flatpak"],
        130,
    )?;
    match found["aurError"].as_str() {
        Some("") if found["hasYay"] == true => Ok(array(&found["aur"])?.clone()),
        Some("") => {
            Err(Fail::new("missing_tool", "Falta «yay» en este equipo")
                .next("Instalar", "install:yay"))
        }
        Some(_) => Err(Fail::new("offline", "No se pudo consultar AUR")),
        None => Err(Fail::bad()),
    }
}

/// The leading number of the upstream version, with its epoch.
fn lead(version: &str) -> (&str, &str) {
    let (epoch, rest) = version.split_once(':').unwrap_or(("0", version));
    let end = rest
        .find(|c: char| !c.is_ascii_digit())
        .unwrap_or(rest.len());
    (epoch, &rest[..end])
}
/// ponytail: a date as version (20261201) changes every time, so four digits
/// or more never count; a per-package rule if one is missed.
fn major(current: &str, next: &str) -> bool {
    let (old, new) = (lead(current), lead(next));
    old.0 != new.0 || (old.1 != new.1 && old.1.len() < 4 && new.1.len() < 4)
}

fn entry(update: &Value, repo: Value, advisories: &[Value], cves: bool, news: &[Value]) -> Outcome {
    let name = update["name"].as_str().ok_or_else(Fail::bad)?;
    let current = update["from"].as_str().ok_or_else(Fail::bad)?;
    let next = update["to"].as_str().ok_or_else(Fail::bad)?;
    let names = |list: &Value| list.as_array().is_some_and(|l| l.iter().any(|n| n == name));
    let found: Vec<&Value> = advisories
        .iter()
        .filter(|a| names(&a["packages"]))
        .collect();
    let told: Vec<&Value> = news.iter().filter(|n| names(&n["packages"])).collect();
    let mut ids: Vec<&str> = found
        .iter()
        .filter(|_| cves)
        .flat_map(|a| a["cves"].as_array().into_iter().flatten())
        .filter_map(Value::as_str)
        .collect();
    ids.sort_unstable();
    ids.dedup();
    let serious = found
        .iter()
        .any(|a| a["severity"] == "Critical" || a["severity"] == "High");
    let jump = major(current, next);
    let (level, reason) = if serious {
        ("high", "Tiene un aviso de seguridad grave")
    } else if told.iter().any(|n| n["recent"] == true) {
        ("high", "Una noticia reciente de Arch lo nombra")
    } else if !found.is_empty() {
        ("medium", "Tiene un aviso de seguridad")
    } else if jump {
        ("medium", "Cambia de versión mayor")
    } else {
        ("none", "")
    };
    Ok(json!({
        "name": name, "current": current, "next": next, "repo": repo, "major": jump,
        "advisories": found.iter().map(|a| a["id"].clone()).collect::<Vec<_>>(), "cves": ids,
        "news": told.iter().map(|n| n["url"].clone()).collect::<Vec<_>>(),
        "level": level, "reason": reason,
    }))
}

fn risk() -> Outcome {
    let (aur_on, security_on, news_on) = (
        enabled("INT-DEV-05"),
        enabled("INT-DEV-07"),
        enabled("INT-DEV-04"),
    );
    let cves = enabled("INT-DEV-06");
    let skipped: Vec<&str> = [
        ("INT-DEV-05", aur_on),
        ("INT-DEV-07", security_on),
        ("INT-DEV-06", cves),
        ("INT-DEV-04", news_on),
    ]
    .iter()
    .filter(|(_, on)| !on)
    .map(|(id, _)| *id)
    .collect();
    let (repo, foreign, advisories, told) = thread::scope(|scope| {
        let repo = scope.spawn(repositories);
        let foreign = aur_on.then(|| scope.spawn(aur));
        // An old tracker list still says something.
        let advisories = security_on.then(|| {
            scope.spawn(|| {
                security::advisories(false).or_else(|e| e.kept.clone().map(|k| k.1).ok_or(e))
            })
        });
        let told = news_on.then(|| scope.spawn(news::items));
        (
            join(repo),
            foreign.map(join),
            advisories.map(join),
            told.map(join),
        )
    });
    let mut failed = Vec::new();
    let mut first = None;
    let mut answered = 0;
    let mut take = |id: &str, result: Option<Result<Vec<Value>, Fail>>| match result {
        Some(Ok(list)) => {
            answered += 1;
            list
        }
        Some(Err(error)) => {
            failed.push(json!({"id": id, "code": error.code, "message": error.message}));
            first.get_or_insert(error);
            Vec::new()
        }
        None => Vec::new(),
    };
    let list = |key: &'static str| {
        move |found: Result<Value, Fail>| found.and_then(|v| Ok(array(&v[key])?.clone()))
    };
    // Without the repositories' list this is half a reading: the saved one is
    // worth more, and it must not be written over.
    let offline = repo
        .as_ref()
        .err()
        .filter(|e| e.code == "offline")
        .map(|e| e.message.clone());
    let repo = take("repo", Some(repo));
    let foreign = take("INT-DEV-05", foreign);
    let advisories = take("INT-DEV-07", advisories.map(list("advisories")));
    let told = take("INT-DEV-04", told.map(list("items")));
    if answered == 0
        && let Some(error) = first
    {
        return Err(error);
    }
    let mut updates = Vec::new();
    for update in &repo {
        updates.push(entry(
            update,
            update["repo"].clone(),
            &advisories,
            cves,
            &told,
        )?);
    }
    for update in &foreign {
        updates.push(entry(update, json!("aur"), &advisories, cves, &told)?);
    }
    updates.sort_by_key(|u| {
        (
            match u["level"].as_str() {
                Some("high") => 0,
                Some("medium") => 1,
                _ => 2,
            },
            u["name"].as_str().unwrap_or("").to_owned(),
        )
    });
    let data = json!({"updates": updates, "checkedAt": iso(Some(now() as i64)),
                      "skipped": skipped, "failed": failed});
    match offline {
        Some(message) => Err(Fail::new("offline", message).keeping(now() as u64, data)),
        None => Ok(data),
    }
}

fn join<T>(handle: thread::ScopedJoinHandle<'_, Result<T, Fail>>) -> Result<T, Fail> {
    handle
        .join()
        .unwrap_or_else(|_| Err(Fail::new("failed", "Una consulta se interrumpió")))
}

pub fn task(verb: &str, args: &Args) -> Result<Task, String> {
    args.positional::<0>()?;
    match verb {
        "risk" => Ok(Task::read(risk)),
        _ => Err(format!("verbo de updates desconocido: «{verb}»")),
    }
}

#[cfg(test)]
mod tests {
    use super::major;

    #[test]
    fn only_a_new_leading_number_is_a_major_change() {
        assert!(major("1.9-1", "2.0-1") && major("2.0-1", "1:2.0-1"));
        assert!(!major("2.0-1", "2.1-1") && !major("20261101-1", "20261201-1"));
    }
}
