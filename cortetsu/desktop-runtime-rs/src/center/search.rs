//! A search over what the Center already read: the saved answers of the
//! sections that are on. No network and no process.
use super::{Outcome, Task, digest, enabled, home::folded};
use crate::common;
use serde_json::{Value, json};
use std::{collections::BTreeSet, fs, path::Path};

const MOST: usize = 40;

/// The switches a place of the Center needs.
fn open(reference: &Value) -> bool {
    let ids: &[&str] = match reference["section"].as_str() {
        Some("github") => &["INT-DEV-01"],
        Some("vercel") => &["INT-DEV-02"],
        Some("calendar") => &["INT-PROD-01"],
        Some("tasks") => &["INT-PROD-02"],
        Some("aur") => &["INT-DEV-05"],
        Some("security") if reference["view"] == "cve" => &["INT-DEV-07", "INT-DEV-06"],
        Some("security") => &["INT-DEV-07"],
        Some("news") => &["INT-DEV-04"],
        Some("tailscale") => &["INT-DISP-05"],
        Some("weather") => &["INT-INFO-02"],
        _ => return false,
    };
    ids.iter().all(|id| enabled(id))
}

fn text<'a>(value: &'a Value, key: &str) -> &'a str {
    value[key].as_str().unwrap_or("")
}
fn join(parts: &[&str]) -> String {
    let parts: Vec<&str> = parts.iter().copied().filter(|p| !p.is_empty()).collect();
    parts.join(" · ")
}

/// (kind, title, detail, ref) of an object that is a place to go.
fn entry(value: &Value, repo: &str) -> Option<(&'static str, String, String, Value)> {
    let own = |key: &str| text(value, key).to_owned();
    let reference = &value["ref"];
    if reference["section"].is_string() {
        let view = reference["view"].as_str().unwrap_or("");
        let (kind, title, detail) = match reference["section"].as_str()? {
            "calendar" if view == "event" => (
                "Evento",
                own("title"),
                join(&[
                    text(value, "calendarName"),
                    text(reference, "date"),
                    text(value, "location"),
                ]),
            ),
            "tasks" if view == "task" => (
                "Tarea",
                own("title"),
                join(&[
                    text(value, "due"),
                    text(value, "notes").lines().next().unwrap_or(""),
                ]),
            ),
            "aur" => ("Paquete", own("name"), own("description")),
            "security" if view == "cve" => ("Aviso", own("id"), own("summary")),
            "security" => {
                let packages: Vec<&str> = value["packages"]
                    .as_array()?
                    .iter()
                    .filter_map(Value::as_str)
                    .collect();
                (
                    "Aviso",
                    packages.join(", "),
                    join(&[
                        text(value, "id"),
                        text(value, "severity"),
                        text(value, "status"),
                    ]),
                )
            }
            "news" => ("Noticia", own("title"), own("summary")),
            "tailscale" => ("Máquina", own("name"), own("dnsName")),
            "weather" => ("Lugar", own("name"), own("detail")),
            _ => return None,
        };
        return Some((kind, title, detail, reference.clone()));
    }
    // GitHub and Vercel answers carry no `ref`: their shape says what they are.
    let github = |view: &str| json!({"section": "github", "view": view, "repo": repo});
    if value["fullName"].is_string() && value.get("defaultBranch").is_some() {
        let name = own("fullName");
        let reference = json!({"section": "github", "view": "repo", "repo": name});
        return Some(("Repositorio", name, own("description"), reference));
    }
    if let (Some(kind @ ("pr" | "issue")), Some(number), false) = (
        value["kind"].as_str(),
        value["number"].as_u64(),
        repo.is_empty(),
    ) {
        let mut reference = github("item");
        reference["number"] = json!(number);
        reference["kind"] = json!(kind);
        let label = if kind == "pr" { "PR" } else { "Issue" };
        return Some((label, own("title"), format!("{repo} #{number}"), reference));
    }
    if value.get("workflow").is_some() && value["id"].is_u64() && !repo.is_empty() {
        let mut reference = github("run");
        reference["run"] = value["id"].clone();
        let detail = join(&[repo, text(value, "workflow"), text(value, "branch")]);
        return Some(("Ejecución", own("title"), detail, reference));
    }
    if value.get("projectId").is_some() && value["id"].is_string() {
        let reference = json!({"section": "vercel", "view": "deployment",
                               "project": value["name"], "id": value["id"]});
        let detail = join(&[
            text(value, "state"),
            text(value, "branch"),
            text(value, "commitMessage").lines().next().unwrap_or(""),
        ]);
        return Some(("Despliegue", own("name"), detail, reference));
    }
    if value.get("framework").is_some() && value.get("production").is_some() {
        let reference = json!({"section": "vercel", "view": "project", "project": value["name"],
                               "repo": value["repo"]});
        let detail = join(&[text(value, "framework"), text(value, "repo")]);
        return Some(("Proyecto", own("name"), detail, reference));
    }
    None
}

struct Search {
    words: Vec<String>,
    seen: BTreeSet<String>,
    /// Matches by title first.
    by_title: Vec<Value>,
    by_detail: Vec<Value>,
}
impl Search {
    fn walk(&mut self, value: &Value, repo: &str) {
        let repo = value["repo"]
            .as_str()
            .or_else(|| value["fullName"].as_str())
            .unwrap_or(repo);
        if let Some((kind, title, detail, reference)) = entry(value, repo)
            && !title.is_empty()
        {
            let (head, all) = (folded(&title), folded(&format!("{title} {detail}")));
            if self.words.iter().all(|w| all.contains(w))
                && open(&reference)
                && self.seen.insert(digest(&reference))
            {
                let found = json!({"section": reference["section"], "kind": kind, "title": title,
                                   "detail": detail, "ref": reference});
                if self.words.iter().all(|w| head.contains(w)) {
                    self.by_title.push(found);
                } else {
                    self.by_detail.push(found);
                }
            }
        }
        match value {
            Value::Array(items) => items.iter().for_each(|item| self.walk(item, repo)),
            Value::Object(map) => map.values().for_each(|item| self.walk(item, repo)),
            _ => {}
        }
    }
}

/// The saved answers of a folder, as (when, data).
fn answers(folder: &Path, out: &mut Vec<(u64, Value)>) {
    for entry in fs::read_dir(folder).into_iter().flatten().flatten() {
        let path = entry.path();
        if path.extension().is_none_or(|e| e != "json")
            || !entry.file_type().is_ok_and(|t| t.is_file())
        {
            continue;
        }
        let Some(mut saved) = fs::read(&path)
            .ok()
            .and_then(|bytes| serde_json::from_slice::<Value>(&bytes).ok())
        else {
            continue;
        };
        if let Some(fetched) = saved["fetchedAt"].as_u64() {
            out.push((fetched, saved["data"].take()));
        }
    }
}

fn search(text: &str) -> Outcome {
    let mut found = Search {
        words: folded(text).split_whitespace().map(str::to_owned).collect(),
        seen: BTreeSet::new(),
        by_title: Vec::new(),
        by_detail: Vec::new(),
    };
    let root = common::cache().join("center");
    let mut saved = Vec::new();
    answers(&root, &mut saved);
    answers(&root.join("google"), &mut saved);
    // The newest reading of a thing is the one shown.
    saved.sort_by_key(|(fetched, _)| std::cmp::Reverse(*fetched));
    for (_, data) in &saved {
        found.walk(data, "");
    }
    let results: Vec<Value> = found
        .by_title
        .into_iter()
        .chain(found.by_detail)
        .take(MOST)
        .collect();
    Ok(json!({"results": results}))
}

pub fn task(words: &[String]) -> Result<Task, String> {
    let text = words.join(" ").trim().to_owned();
    if !(2..=100).contains(&text.chars().count()) {
        return Err("escribe entre 2 y 100 caracteres".into());
    }
    Ok(Task::Read {
        cache: false,
        run: Box::new(move || search(&text)),
    })
}
