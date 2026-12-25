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
    // A pending update: the tab that says what it brings.
    if value["next"].is_string() && value["current"].is_string() && value.get("level").is_some() {
        let detail = format!("{} → {}", text(value, "current"), text(value, "next"));
        let reference = json!({"section": "aur", "tab": "updates", "filter": own("name")});
        return Some(("Actualización", own("name"), detail, reference));
    }
    None
}

/// What can be done with a thing from its row, as Inicio offers it.
fn action(value: &Value, reference: &Value, repo: &str) -> Value {
    let failed = matches!(
        value["conclusion"].as_str(),
        Some("failure" | "timed_out" | "startup_failure")
    );
    if reference["view"] == "run" && failed && value["rerunnable"] == true {
        return json!({"label": "Reintentar",
                      "args": ["github", "rerun", repo, value["id"].to_string(), "--failed"]});
    }
    if reference["section"] == "tasks" && reference["view"] == "task" && value["done"] == false {
        return json!({"label": "Completar",
                      "args": ["tasks", "done", value["id"], "--list", value["listId"]]});
    }
    Value::Null
}

/// How well a text answers: 0 it starts with what was asked, 1 each word
/// starts one of its words, 2 it has them all, 3 only the detail does.
fn closeness(words: &[String], head: &str, all: &str) -> Option<u8> {
    let starts = |w: &String| {
        head.match_indices(w.as_str())
            .any(|(at, _)| !head[..at].ends_with(char::is_alphanumeric))
    };
    if !words.iter().all(|w| all.contains(w)) {
        None
    } else if head.starts_with(&words.join(" ")) {
        Some(0)
    } else if words.iter().all(starts) {
        Some(1)
    } else if words.iter().all(|w| head.contains(w)) {
        Some(2)
    } else {
        Some(3)
    }
}

struct Search {
    words: Vec<String>,
    seen: BTreeSet<String>,
    /// With how close each one is; between equals, the last read goes first.
    found: Vec<(u8, Value)>,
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
            let act = action(value, &reference, repo);
            // «reintentar» finds what can be: the word is on its button.
            let said = format!("{title} {detail} {}", text(&act, "label"));
            if let Some(near) = closeness(&self.words, &folded(&title), &folded(&said))
                && open(&reference)
                && self.seen.insert(digest(&reference))
            {
                self.found.push((
                    near,
                    json!({"section": reference["section"], "kind": kind, "title": title,
                           "detail": detail, "ref": reference, "action": act}),
                ));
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
        found: Vec::new(),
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
    found.found.sort_by_key(|(near, _)| *near);
    let results: Vec<Value> = found.found.into_iter().take(MOST).map(|f| f.1).collect();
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

#[cfg(test)]
mod tests {
    use super::*;

    fn near(asked: &str, head: &str, all: &str) -> Option<u8> {
        let words: Vec<String> = asked.split(' ').map(str::to_owned).collect();
        closeness(&words, head, all)
    }

    #[test]
    fn what_starts_as_asked_goes_before_what_only_contains_it() {
        assert_eq!(near("web", "web", "web"), Some(0));
        assert_eq!(near("web", "faro-web", "faro-web"), Some(1));
        assert_eq!(near("faro web", "web faro", "web faro"), Some(1));
        assert_eq!(near("eb", "web", "web"), Some(2));
        assert_eq!(near("rama", "web", "web rama"), Some(3));
        assert_eq!(near("web zzz", "web", "web"), None);
    }

    #[test]
    fn only_what_can_be_done_has_an_action() {
        let place = json!({"section": "github", "view": "run"});
        let run = |end: &str, again: bool| json!({"id": 7, "conclusion": end, "rerunnable": again});
        assert_eq!(
            action(&run("failure", true), &place, "o/r")["args"],
            json!(["github", "rerun", "o/r", "7", "--failed"])
        );
        assert!(action(&run("success", true), &place, "o/r").is_null());
        assert!(action(&run("failure", false), &place, "o/r").is_null());
        let place = json!({"section": "tasks", "view": "task"});
        let task = |done: bool| json!({"id": "t", "listId": "l", "done": done});
        assert_eq!(
            action(&task(false), &place, "")["args"],
            json!(["tasks", "done", "t", "--list", "l"])
        );
        assert!(action(&task(true), &place, "").is_null());
    }
}
