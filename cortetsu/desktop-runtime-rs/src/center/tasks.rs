//! The `tasks` section (Google Tasks), child of `calendar`.
use super::gcal::{day_of, words_of};
use super::google::{self, Need, Session, TASKS, account_of, segment};
use super::{Args, Fail, Outcome, Prepared, Task, clean, when};
use chrono::{DateTime, Duration, NaiveDate, SecondsFormat, Utc};
use serde_json::{Map, Value, json};

/// ponytail: lists read by one `tasks lists`; the answer says `truncated`.
const LISTS: usize = 100;
const DONE_DAYS: i64 = 7;

fn tasks_url(list: &str) -> String {
    format!("{TASKS}/lists/{}/tasks", segment(list))
}

/// The first https address written in the notes.
fn link(notes: &str) -> Value {
    let Some(at) = notes.find("https://") else {
        return Value::Null;
    };
    let url = notes[at..]
        .split(|c: char| c.is_whitespace() || "<>\"'".contains(c))
        .next()
        .unwrap_or("")
        .trim_end_matches(['.', ',', ';', ':', '!', '?', ')', ']']);
    if url.len() > "https://".len() {
        json!(url)
    } else {
        Value::Null
    }
}

fn task_value(raw: &Value, list: &str) -> Outcome {
    let id = raw["id"].as_str().ok_or_else(Fail::bad)?;
    let notes = raw["notes"].as_str().unwrap_or("");
    Ok(json!({
        "id": id, "listId": list, "title": raw["title"].as_str().unwrap_or(""), "notes": notes,
        // Google keeps only the day of `due`.
        "due": raw["due"].as_str().and_then(|due| due.get(..10)),
        "done": raw["status"] == "completed", "completedAt": raw["completed"],
        "parent": raw["parent"], "link": link(notes),
        "ref": {"section": "tasks", "view": "task", "id": id, "listId": list},
    }))
}

/// Google's order, each task followed by its subtasks.
fn nest(mut tasks: Vec<Value>) -> Vec<Value> {
    tasks.sort_by_key(|t| t["position"].as_str().unwrap_or("").to_owned());
    let known = |id: &Value| tasks.iter().any(|t| t["id"] == *id);
    let (tops, children): (Vec<&Value>, Vec<&Value>) =
        tasks.iter().partition(|t| !known(&t["parent"]));
    let mut out = Vec::new();
    for top in tops {
        out.push(top.clone());
        out.extend(
            children
                .iter()
                .filter(|c| c["parent"] == top["id"])
                .map(|c| (*c).clone()),
        );
    }
    out
}

/// The open tasks of a list, and whether there are more.
fn open_tasks(session: &Session, list: &str) -> Result<(Vec<Value>, bool), Fail> {
    session.pages(
        Need::TasksRead,
        &tasks_url(list),
        &[("showCompleted", "false"), ("maxResults", "100")],
    )
}

fn lists() -> Outcome {
    let session = google::session()?;
    session.require(Need::TasksRead)?;
    let (mut lists, mut truncated) = session.pages(
        Need::TasksRead,
        &format!("{TASKS}/users/@me/lists"),
        &[("maxResults", "100")],
    )?;
    truncated |= lists.len() > LISTS;
    lists.truncate(LISTS);
    let since = Utc::now() - Duration::days(DONE_DAYS);
    let cutoff = since.to_rfc3339_opts(SecondsFormat::Secs, true);
    let mut out = Vec::new();
    for list in &lists {
        let id = list["id"].as_str().ok_or_else(Fail::bad)?;
        let (mut found, cut) = open_tasks(&session, id)?;
        // Done in a Google app means hidden as well.
        let (done, done_cut) = session.pages(
            Need::TasksRead,
            &tasks_url(id),
            &[
                ("showCompleted", "true"),
                ("showHidden", "true"),
                ("completedMin", &cutoff),
                ("maxResults", "100"),
            ],
        )?;
        truncated |= cut || done_cut;
        let recent = |t: &Value| {
            t["completed"]
                .as_str()
                .and_then(|at| DateTime::parse_from_rfc3339(at).ok())
                .is_some_and(|at| at >= since)
        };
        for task in done {
            if task["status"] == "completed"
                && recent(&task)
                && !found.iter().any(|t| t["id"] == task["id"])
            {
                found.push(task);
            }
        }
        found.retain(|t| t["deleted"] != true);
        let tasks: Vec<Value> = nest(found)
            .iter()
            .map(|t| task_value(t, id))
            .collect::<Result<_, _>>()?;
        out.push(
            json!({"id": id, "title": list["title"].as_str().unwrap_or(""), "tasks": tasks,
                   "ref": {"section": "tasks", "view": "list", "listId": id}}),
        );
    }
    Ok(json!({"lists": out, "truncated": truncated}))
}

/// A session that may write, its account, and the list (`@default` is the
/// first one of Google Tasks).
fn open(list: &str) -> Result<(Session, String, String, String), Fail> {
    let session = google::session()?;
    session.require(Need::TasksWrite)?;
    let account = account_of(&session.calendars()?)?;
    let found = session.get(
        Need::TasksWrite,
        &format!("{TASKS}/users/@me/lists/{}", segment(list)),
    )?;
    let id = found["id"].as_str().ok_or_else(Fail::bad)?.to_owned();
    let title = found["title"].as_str().unwrap_or("").to_owned();
    Ok((session, account, id, title))
}

fn day_text(due: &str) -> String {
    due.get(..10)
        .and_then(when::date)
        .map_or_else(|| "sin fecha".into(), when::long_date)
}

struct Draft {
    title: String,
    due: Option<NaiveDate>,
    notes: String,
}

fn add(draft: Draft, list: String) -> Result<Prepared, Fail> {
    let guard = google::write_lock()?;
    let (session, account, list, name) = open(&list)?;
    let due = draft.due.map(|d| d.to_string());
    let (current, _) = open_tasks(&session, &list)?;
    // Tasks takes no id of ours: an identical open task is the same request.
    let existing = current.into_iter().find(|t| {
        t["title"].as_str() == Some(&draft.title)
            && t["notes"].as_str().unwrap_or("") == draft.notes
            && t["due"].as_str().and_then(|d| d.get(..10)) == due.as_deref()
    });
    let mut steps = vec![
        format!("Vence: {}", day_text(due.as_deref().unwrap_or(""))),
        format!("Lista: {name}"),
    ];
    if !draft.notes.is_empty() {
        steps.push("Con las notas escritas".into());
    }
    steps.push(match existing {
        Some(_) => "Esa tarea ya está pendiente: no se creará otra".into(),
        None => "Se creará la tarea; al hacerlo podrás borrarla".into(),
    });
    Ok(Prepared {
        title: format!("Añadir «{}»", draft.title),
        account,
        target: name,
        steps,
        // Its id is Google's to give: the undo comes with the result.
        undo: Value::Null,
        state: json!({"list": list, "existing": existing.as_ref().map(|t| &t["id"])}),
        apply: Box::new(move || {
            let _guard = guard;
            if let Some(found) = existing {
                return task_value(&found, &list);
            }
            let mut body = Map::from_iter([("title".to_owned(), json!(draft.title))]);
            if let Some(due) = due {
                body.insert("due".into(), json!(format!("{due}T00:00:00.000Z")));
            }
            if !draft.notes.is_empty() {
                body.insert("notes".into(), json!(draft.notes));
            }
            let made = session
                .request(
                    Need::TasksWrite,
                    "POST",
                    &tasks_url(&list),
                    Some(&Value::Object(body)),
                    None,
                )
                .map_err(|(_, fail)| fail)?;
            let mut made = task_value(&made, &list)?;
            made["undo"] = json!({"label": "Borrar la tarea creada",
                "args": ["tasks", "delete", made["id"], "--list", list]});
            Ok(made)
        }),
    })
}

struct Found {
    session: Session,
    account: String,
    list: String,
    name: String,
    task: Value,
    url: String,
}
fn one(id: &str, list: &str) -> Result<Found, Fail> {
    let (session, account, list, name) = open(list)?;
    let url = format!("{}/{}", tasks_url(&list), segment(id));
    let task = session.get(Need::TasksWrite, &url)?;
    if task["deleted"] == true {
        return Err(Fail::new("not_found", "Esa tarea ya está borrada"));
    }
    if !task["id"].is_string() {
        return Err(Fail::bad());
    }
    Ok(Found {
        session,
        account,
        list,
        name,
        task,
        url,
    })
}

fn mark(id: String, list: String, done: bool) -> Result<Prepared, Fail> {
    let guard = google::write_lock()?;
    let found = one(&id, &list)?;
    let title = found.task["title"].as_str().unwrap_or("").to_owned();
    let already = (found.task["status"] == "completed") == done;
    let (verb, back) = if done {
        ("Completar", "undone")
    } else {
        ("Reabrir", "done")
    };
    let due = found.task["due"].as_str().unwrap_or("");
    let mut steps = vec![
        format!("Vence: {}", day_text(due)),
        format!("Lista: {}", found.name),
    ];
    steps.push(match (already, done) {
        (true, true) => "Ya está completada: no cambia nada".into(),
        (true, false) => "Ya está pendiente: no cambia nada".into(),
        (false, true) => "Quedará completada; podrás reabrirla".into(),
        (false, false) => "Volverá a estar pendiente; podrás completarla".into(),
    });
    let undo = if already {
        Value::Null
    } else {
        json!({"label": if done { "Reabrir" } else { "Volver a completar" },
               "args": ["tasks", back, id, "--list", found.list]})
    };
    Ok(Prepared {
        title: format!("{verb} «{title}»"),
        account: found.account.clone(),
        target: found.name.clone(),
        steps,
        undo,
        state: json!({"status": found.task["status"], "updated": found.task["updated"],
                      "etag": found.task["etag"], "title": title}),
        apply: Box::new(move || {
            let _guard = guard;
            if already {
                return task_value(&found.task, &found.list);
            }
            let body = if done {
                json!({"status": "completed"})
            } else {
                json!({"status": "needsAction", "completed": null})
            };
            let changed = found
                .session
                .request(Need::TasksWrite, "PATCH", &found.url, Some(&body), None)
                .map_err(|(_, fail)| fail)?;
            task_value(&changed, &found.list)
        }),
    })
}

fn delete(id: String, list: String) -> Result<Prepared, Fail> {
    let guard = google::write_lock()?;
    let found = one(&id, &list)?;
    let title = found.task["title"].as_str().unwrap_or("").to_owned();
    let due = found.task["due"].as_str().unwrap_or("");
    let (current, _) = open_tasks(&found.session, &found.list)?;
    let children = current
        .iter()
        .filter(|t| t["parent"] == id.as_str())
        .count();
    let mut steps = vec![
        format!("Vence: {}", day_text(due)),
        format!("Lista: {}", found.name),
    ];
    if children > 0 {
        steps.push(format!(
            "Tiene {children} subtarea(s) pendiente(s), que Google puede borrar con ella"
        ));
    }
    steps.push("No se puede deshacer".into());
    Ok(Prepared {
        title: format!("Borrar «{title}»"),
        account: found.account.clone(),
        target: found.name.clone(),
        steps,
        undo: Value::Null,
        state: json!({"updated": found.task["updated"], "etag": found.task["etag"],
                      "title": title, "children": children}),
        apply: Box::new(move || {
            let _guard = guard;
            found
                .session
                .request(Need::TasksWrite, "DELETE", &found.url, None, None)
                .map_err(|(_, fail)| fail)?;
            Ok(json!({"deleted": true}))
        }),
    })
}

pub fn task(verb: &str, args: &Args) -> Result<Task, String> {
    let target = || -> Result<(String, String), String> {
        let id = google::opaque_id(args.positional::<1>()?[0])?;
        let list = google::opaque_id(args.get("list").ok_or("falta --list")?)?;
        Ok((id, list))
    };
    Ok(match verb {
        "lists" => {
            args.positional::<0>()?;
            Task::read(lists)
        }
        "add" => {
            args.positional::<0>()?;
            let draft = Draft {
                title: words_of(args, "title", 1024)?.ok_or("falta --title")?,
                due: day_of(args, "due")?,
                notes: words_of(args, "notes", 8000)?.unwrap_or_default(),
            };
            let list = google::opaque_id(args.get("list").unwrap_or("@default"))?;
            Task::write(move || add(draft, list))
        }
        "done" | "undone" => {
            let (id, list) = target()?;
            let done = verb == "done";
            Task::write(move || mark(id, list, done))
        }
        "delete" => {
            let (id, list) = target()?;
            Task::write(move || delete(id, list))
        }
        _ => {
            return Err(format!(
                "verbo de tasks desconocido: «{}»",
                clean(verb, false)
            ));
        }
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_link_is_the_first_https_address_of_the_notes() {
        assert_eq!(
            link("ver (https://github.com/o/r/issues/1). y https://b"),
            "https://github.com/o/r/issues/1"
        );
        assert!(link("http://a y https://").is_null() && link("").is_null());
    }

    #[test]
    fn subtasks_follow_their_task() {
        let task = |id: &str, position: &str, parent: Value| json!({"id": id, "position": position, "parent": parent});
        let ordered = nest(vec![
            task("child", "0", json!("b")),
            task("b", "2", Value::Null),
            task("a", "1", Value::Null),
            task("orphan", "3", json!("gone")),
        ]);
        let ids: Vec<&str> = ordered.iter().filter_map(|t| t["id"].as_str()).collect();
        assert_eq!(ids, ["a", "b", "child", "orphan"]);
    }
}
