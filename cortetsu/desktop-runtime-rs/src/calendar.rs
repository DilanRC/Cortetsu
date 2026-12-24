//! Calendar read-only API, desktop OAuth PKCE and Secret Service token storage.
pub(crate) mod oauth;

use crate::common::*;
use chrono::{Duration as Days, Local};
use oauth::{
    Error, SCOPES, agent, auth_state_path, authorize, endpoint, failure, normalize_client, scope,
    secret_clear, token,
};
#[cfg(test)]
use oauth::{TASKS_SCOPE, callback, token_error};
use serde_json::{Value, json};
use std::{collections::BTreeSet, env, fs, path::PathBuf};

const TASKS_ROOT: &str = "https://tasks.googleapis.com/tasks/v1";
const API_ROOT: &str = "https://www.googleapis.com/calendar/v3";
fn paths() -> (PathBuf, PathBuf, PathBuf) {
    (
        config().join("cortetsu/calendar-client.json"),
        config().join("cortetsu/calendar-selection.json"),
        cache().join("calendar-events.json"),
    )
}
fn api(access: &str, path: &str, params: &[(&str, String)]) -> std::result::Result<Value, Error> {
    let query = url::form_urlencoded::Serializer::new(String::new())
        .extend_pairs(params.iter().map(|(k, v)| (*k, v.as_str())))
        .finish();
    agent()
        .get(&endpoint(&format!("{API_ROOT}{path}?{query}")))
        .set("Authorization", &format!("Bearer {access}"))
        .call()?
        .into_json()
        .map_err(|_| failure("ValueError"))
}
/// Google Tasks with a due date inside [start, end], as all-day entries of the
/// calendar cache ("kind":"task"); undated tasks have no day to show. A token
/// without the Tasks scope answers 403: "scope_missing", never "no tasks".
fn tasks(access: &str, start: &str, end: &str) -> (Vec<Value>, &'static str) {
    let get = |url: String| -> std::result::Result<Value, &'static str> {
        match agent()
            .get(&endpoint(&url))
            .set("Authorization", &format!("Bearer {access}"))
            .call()
        {
            Ok(r) => r.into_json().map_err(|_| "error"),
            Err(ureq::Error::Status(code @ (401 | 403), r)) => {
                Err(tasks_denial(code, &r.into_json().unwrap_or(Value::Null)))
            }
            Err(_) => Err("error"),
        }
    };
    // Follows nextPageToken; a repeated token is an error, never a silent cut.
    let pages = |base: String| -> std::result::Result<Vec<Value>, &'static str> {
        let mut found = Vec::new();
        let mut page = String::new();
        let mut seen = BTreeSet::new();
        loop {
            let token = url::form_urlencoded::byte_serialize(page.as_bytes()).collect::<String>();
            let data = get(if page.is_empty() {
                base.clone()
            } else {
                format!("{base}&pageToken={token}")
            })?;
            found.extend(data["items"].as_array().cloned().unwrap_or_default());
            page = text(&data["nextPageToken"]).to_owned();
            if page.is_empty() {
                return Ok(found);
            }
            if !seen.insert(page.clone()) {
                return Err("error");
            }
        }
    };
    let lists = match pages(format!("{TASKS_ROOT}/users/@me/lists?maxResults=100")) {
        Ok(v) => v,
        Err(e) => return (Vec::new(), e),
    };
    let mut items = Vec::new();
    for list in &lists {
        let Some(id) = list["id"].as_str() else {
            continue;
        };
        let encoded = url::form_urlencoded::byte_serialize(id.as_bytes()).collect::<String>();
        let query = url::form_urlencoded::Serializer::new(String::new())
            .extend_pairs([
                ("showCompleted", "false"),
                ("maxResults", "100"),
                ("dueMin", start),
                ("dueMax", end),
            ])
            .finish();
        match pages(format!("{TASKS_ROOT}/lists/{encoded}/tasks?{query}")) {
            Ok(found) => items.extend(found.iter().filter_map(|t| normalize_task(t, list))),
            Err(e) => return (Vec::new(), e),
        }
    }
    (items, "ok")
}
/// Only a missing scope is fixed by consenting again; a disabled API in the
/// user's own OAuth project or an exhausted quota is "api_error".
fn tasks_denial(code: u16, body: &Value) -> &'static str {
    let error = &body["error"];
    let reasons: Vec<&str> = error["errors"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(|e| e["reason"].as_str())
        .chain(
            error["details"]
                .as_array()
                .into_iter()
                .flatten()
                .filter_map(|d| d["reason"].as_str()),
        )
        .collect();
    if code == 401
        || reasons.iter().any(|r| {
            matches!(
                *r,
                "ACCESS_TOKEN_SCOPE_INSUFFICIENT" | "insufficientPermissions"
            )
        })
    {
        "scope_missing"
    } else {
        "api_error"
    }
}
fn normalize_task(task: &Value, list: &Value) -> Option<Value> {
    let id = task["id"].as_str()?;
    // Tasks keeps only the date of "due"; the time part is always midnight UTC.
    let day =
        chrono::NaiveDate::parse_from_str(task["due"].as_str()?.get(..10)?, "%Y-%m-%d").ok()?;
    let title = task["title"]
        .as_str()
        .filter(|t| !t.trim().is_empty())
        .unwrap_or("(untitled)");
    Some(
        json!({"kind":"task","calendarId":format!("tasks:{}", text(&list["id"])),"calendarName":list["title"].clone(),"calendarColor":"","eventId":id,"title":title,"start":day.to_string(),"end":(day + Days::days(1)).to_string(),"allDay":true,"location":"","htmlLink":task.get("webViewLink").cloned().unwrap_or(json!(""))}),
    )
}
fn calendar_list(access: &str) -> std::result::Result<Vec<Value>, Error> {
    let mut result = Vec::new();
    let mut page = String::new();
    let mut seen = BTreeSet::new();
    loop {
        let mut params = vec![("maxResults", "250".to_owned())];
        if !page.is_empty() {
            params.push(("pageToken", page));
        }
        let data = api(access, "/users/me/calendarList", &params)?;
        for item in data["items"].as_array().unwrap_or(&Vec::new()) {
            if let Some(id) = item["id"].as_str().filter(|s| !s.is_empty()) {
                result.push(json!({"calendarId":id,"calendarName":item.get("summary").unwrap_or(&item["id"]),"calendarColor":item.get("backgroundColor").cloned().unwrap_or(json!("")),"selected":item["selected"].as_bool().unwrap_or(false),"primary":item["primary"].as_bool().unwrap_or(false)}));
            }
        }
        page = text(&data["nextPageToken"]).to_owned();
        if page.is_empty() {
            return Ok(result);
        }
        if !seen.insert(page.clone()) {
            return Err(failure("ValueError"));
        }
    }
}
fn normalize_event(item: &Value, calendar: &Value) -> Option<Value> {
    let id = item["id"].as_str()?;
    let begin = item["start"].as_object()?;
    let finish = item["end"].as_object()?;
    let start = begin
        .get("dateTime")
        .or_else(|| begin.get("date"))?
        .as_str()?;
    let end = finish
        .get("dateTime")
        .or_else(|| finish.get("date"))?
        .as_str()?;
    Some(
        json!({"calendarId":calendar["calendarId"],"calendarName":calendar["calendarName"],"calendarColor":calendar["calendarColor"],"eventId":id,"title":item.get("summary").filter(|v|!v.is_null()&&v.as_str()!=Some("")).cloned().unwrap_or(json!("(untitled)")),"start":start,"end":end,"allDay":begin.contains_key("date"),"location":item.get("location").cloned().unwrap_or(json!("")),"htmlLink":item.get("htmlLink").cloned().unwrap_or(json!(""))}),
    )
}
pub(crate) fn timezone() -> String {
    if let Ok(tz) = env::var("TZ")
        && !tz.trim_start_matches(':').is_empty()
    {
        return tz.trim_start_matches(':').to_owned();
    }
    fs::canonicalize("/etc/localtime")
        .ok()
        .and_then(|p| {
            p.to_str()
                .and_then(|s| s.split_once("zoneinfo/").map(|(_, tz)| tz.to_owned()))
        })
        .unwrap_or_else(|| "UTC".to_owned())
}
fn events(
    access: &str,
    calendars: &[Value],
    start: &str,
    end: &str,
    tz: &str,
) -> (Vec<Value>, Vec<Value>) {
    let mut items = Vec::new();
    let mut failures = Vec::new();
    for calendar in calendars {
        let result = (|| -> std::result::Result<(), Error> {
            let mut page = String::new();
            let mut seen = BTreeSet::new();
            loop {
                let mut params = vec![
                    ("singleEvents", "true".to_owned()),
                    ("showDeleted", "false".to_owned()),
                    ("orderBy", "startTime".to_owned()),
                    ("timeMin", start.to_owned()),
                    ("timeMax", end.to_owned()),
                    ("timeZone", tz.to_owned()),
                    ("maxResults", "2500".to_owned()),
                ];
                if !page.is_empty() {
                    params.push(("pageToken", page));
                }
                let encoded =
                    url::form_urlencoded::byte_serialize(text(&calendar["calendarId"]).as_bytes())
                        .collect::<String>()
                        .replace('+', "%20");
                let data = api(access, &format!("/calendars/{encoded}/events"), &params)?;
                if let Some(events) = data["items"].as_array() {
                    items.extend(events.iter().filter_map(|e| normalize_event(e, calendar)));
                }
                page = text(&data["nextPageToken"]).to_owned();
                if page.is_empty() {
                    return Ok(());
                }
                if !seen.insert(page.clone()) {
                    return Err(failure("ValueError"));
                }
            }
        })();
        if let Err(e) = result {
            failures.push(json!({"calendarId":calendar["calendarId"],"error":e.code}));
        }
    }
    (items, failures)
}
fn sort_events(items: &mut [Value]) {
    fn key(e: &Value) -> (&str, &str, &str) {
        (
            text(&e["start"]),
            text(&e["calendarId"]),
            text(&e["eventId"]),
        )
    }
    items.sort_by(|a, b| key(a).cmp(&key(b)));
}
/// A source that could not be read keeps the events it had: whatever pages of
/// a failed calendar did arrive are dropped, and its cached events, those still
/// inside the window, take their place. `start` and `end` are RFC 3339.
fn keep_failed_sources(
    items: &mut Vec<Value>,
    cached: &Value,
    failures: &[Value],
    tasks_failed: bool,
    start: &str,
    end: &str,
) {
    let failed = |e: &Value| {
        if e["kind"] == "task" {
            tasks_failed
        } else {
            failures.iter().any(|f| f["calendarId"] == e["calendarId"])
        }
    };
    let (first, last) = (start.get(..10).unwrap_or(""), end.get(..10).unwrap_or(""));
    items.retain(|e| !failed(e));
    items.extend(
        cached["events"]
            .as_array()
            .into_iter()
            .flatten()
            .filter(|e| {
                let begins = text(&e["start"]).get(..10).unwrap_or("");
                // A task's end is the exclusive next day: only its date counts.
                let ends = if e["kind"] == "task" {
                    begins
                } else {
                    text(&e["end"]).get(..10).unwrap_or(begins)
                };
                failed(e) && begins <= last && ends >= first
            })
            .cloned(),
    );
}

/// How long a cache answers for. One that is missing a calendar is retried
/// after two minutes.
fn fresh_for(cached: &Value) -> f64 {
    match cached["failures"].as_array() {
        Some(failures) if !failures.is_empty() => 120.0,
        _ => 900.0,
    }
}

struct FetchSnapshot {
    tasks_status: &'static str,
    calendars: Vec<Value>,
    items: Vec<Value>,
    failures: Vec<Value>,
    start: String,
    end: String,
    tz: String,
}

/// The calendars the user keeps in view. The first reading writes down
/// Google's own choice: `set-selection` changes one of them, not all.
pub fn enabled_calendars(
    path: &std::path::Path,
    calendars: &[Value],
    id: &str,
) -> crate::common::Result<Vec<Value>> {
    let _guard = lock(&path.with_file_name("calendar-selection.lock"), false)?;
    if let Some(ids) = json_load(path, json!({}))["enabled"].as_array() {
        return Ok(ids.clone());
    }
    let ids: Vec<Value> = calendars
        .iter()
        .filter(|c| c["selected"] == true || c["primary"] == true)
        .map(|c| c[id].clone())
        .collect();
    json_save(path, &json!({"enabled":ids,"initialized":true}))?;
    Ok(ids)
}

fn fetch_calendar_snapshot(
    client: &Value,
    selection_path: &std::path::Path,
    with_tasks: bool,
) -> std::result::Result<FetchSnapshot, Error> {
    let access = token(client, with_tasks)?;
    let calendars = calendar_list(&access)?;
    let enabled = enabled_calendars(selection_path, &calendars, "calendarId")
        .map_err(|_| failure("OSError"))?;
    let chosen: Vec<Value> = calendars
        .iter()
        .filter(|c| enabled.contains(&c["calendarId"]))
        .cloned()
        .collect();
    let current = Local::now();
    let start = (current - Days::days(62)).to_rfc3339();
    let end = (current + Days::days(370)).to_rfc3339();
    let tz = timezone();
    let (mut items, failures) = events(&access, &chosen, &start, &end, &tz);
    let tasks_status = if with_tasks {
        let (found, status) = tasks(&access, &start, &end);
        items.extend(found);
        status
    } else {
        "disabled"
    };
    Ok(FetchSnapshot {
        tasks_status,
        calendars,
        items,
        failures,
        start,
        end,
        tz,
    })
}

fn sync(force: bool, with_tasks: bool) -> Result<i32> {
    let (client_path, selection_path, cache_path) = paths();
    if !client_path.exists() {
        emit(&json!({"status":"auth_required","clientPath":client_path}))?;
        return Ok(2);
    }
    let _guard = match lock(&cache_path.with_file_name("calendar-sync.lock"), true) {
        Ok(l) => l,
        Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => {
            emit(&json!({"status":"sync_in_progress","cache":cache_path}))?;
            return Ok(0);
        }
        Err(e) => return Err(e.into()),
    };
    let cached = json_load(&cache_path, json!({}));
    let fetched = cached.get("fetchedAt").and_then(|v| {
        v.as_f64()
            .or_else(|| v.as_str().and_then(|s| s.parse().ok()))
    });
    // A cache made without (or with) Tasks does not answer the other request,
    // and a failed Tasks fetch is retried instead of being reused for 15 min.
    let cached_tasks = cached["tasksStatus"].as_str().unwrap_or("disabled");
    let same_tasks = if with_tasks {
        cached_tasks == "ok"
    } else {
        cached_tasks == "disabled"
    };
    if !force
        && same_tasks
        && fetched.is_some_and(|t| (0.0..fresh_for(&cached)).contains(&(now() - t)))
    {
        emit(
            &json!({"status":"cached","cache":cache_path,"eventCount":cached["events"].as_array().map_or(0,Vec::len),"fetchedAt":cached["fetchedAt"]}),
        )?;
        return Ok(0);
    }
    let Some(client) = normalize_client(json_load(&client_path, json!({}))) else {
        emit(&json!({"status":"credential_error","clientPath":client_path}))?;
        return Ok(2);
    };
    let operation = fetch_calendar_snapshot(&client, &selection_path, with_tasks);
    match operation {
        Ok(FetchSnapshot {
            tasks_status,
            calendars,
            mut items,
            failures,
            start,
            end,
            tz,
        }) => {
            let tasks_failed = with_tasks && tasks_status != "ok";
            keep_failed_sources(&mut items, &cached, &failures, tasks_failed, &start, &end);
            // The views show the cache in the order it is written.
            sort_events(&mut items);
            json_save(
                &cache_path,
                &json!({"schema":1,"fetchedAt":now(),"timezone":tz,"range":{"start":start,"end":end},"calendars":calendars,"events":items,"failures":failures,"tasksStatus":tasks_status}),
            )?;
            emit(
                &json!({"status":if failures.is_empty(){"ok"}else{"partial"},"cache":cache_path,"eventCount":items.len(),"failedCalendars":failures}),
            )?;
            Ok(if failures.is_empty() { 0 } else { 4 })
        }
        Err(e) => {
            if matches!(
                e.code,
                "HTTPError"
                    | "URLError"
                    | "OSError"
                    | "ValueError"
                    | "TypeError"
                    | "KeyError"
                    | "SubprocessError"
            ) {
                emit(&json!({"status":"error","error":e.code}))?;
            } else {
                emit(&json!({"status":e.code}))?;
            }
            Ok(3)
        }
    }
}
pub fn main(args: &[String]) -> Result<i32> {
    let a: Vec<_> = args
        .iter()
        .filter(|a| a.as_str() != "--force")
        .map(String::as_str)
        .collect();
    let (client, selection, cache) = paths();
    match a.as_slice() {
        ["scopes"] => {
            println!("{}", SCOPES.join("\n"));
            Ok(0)
        }
        ["disconnect"] => match secret_clear() {
            Ok(()) => {
                emit(&json!({"status":"disconnected"}))?;
                Ok(0)
            }
            Err(e) => {
                emit(&json!({"status":e.code}))?;
                Ok(3)
            }
        },
        ["status"] => {
            let cached = json_load(&cache, json!({}));
            let age = cached
                .get("fetchedAt")
                .and_then(|v| {
                    v.as_f64()
                        .or_else(|| v.as_str().and_then(|s| s.parse().ok()))
                })
                .filter(|t| t.is_finite())
                .map(|t| (now() - t).max(0.0) as u64);
            let mut auth = json_load(&auth_state_path(), json!({}));
            // The Center keeps the account there; this command never printed it.
            if let Some(auth) = auth.as_object_mut() {
                auth.retain(|key, _| !matches!(key.as_str(), "account" | "scopes"));
            }
            emit(
                &json!({"status":if client.exists(){"ready"}else{"auth_required"},"clientPath":client,"cache":cache,"cacheAgeSeconds":age,"eventCount":cached["events"].as_array().map_or(0,Vec::len),"auth":auth}),
            )?;
            Ok(0)
        }
        ["set-selection", id, enabled]
            if matches!(*enabled, "true" | "false") && !id.is_empty() =>
        {
            let _guard = lock(&selection.with_file_name("calendar-selection.lock"), false)?;
            let old = json_load(&selection, json!({}));
            let mut ids: BTreeSet<String> = old["enabled"]
                .as_array()
                .map(|a| {
                    a.iter()
                        .filter_map(Value::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            if *enabled == "true" {
                ids.insert((*id).to_owned());
            } else {
                ids.remove(*id);
            }
            json_save(&selection, &json!({"enabled":ids,"initialized":true}))?;
            emit(&json!({"status":"selection_updated","enabled":ids,"initialized":true}))?;
            Ok(0)
        }
        ["sync"] => sync(args.iter().any(|a| a == "--force"), false),
        ["sync", "--tasks"] => sync(args.iter().any(|a| a == "--force"), true),
        // Re-consent with the Tasks scope; replaces the stored refresh token.
        ["authorize", "--tasks"] => {
            let Some(client) = normalize_client(json_load(&client, json!({}))) else {
                emit(&json!({"status":"credential_error"}))?;
                return Ok(2);
            };
            match authorize(&client, true) {
                Ok(_) => {
                    emit(&json!({"status":"authorized","scopes":scope(true)}))?;
                    Ok(0)
                }
                Err(e) => {
                    emit(&json!({"status":e.code}))?;
                    Ok(3)
                }
            }
        }
        _ => Ok(2),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn event(calendar: &str, id: &str, day: &str) -> Value {
        json!({"calendarId":calendar,"eventId":id,"start":day,"end":day})
    }

    #[test]
    fn a_calendar_that_fails_keeps_its_cached_events() {
        let cached = json!({"events":[
            event("work", "kept", "2026-12-20"),
            event("work", "too-old", "2026-01-02"),
            event("home", "deleted-upstream", "2026-12-21"),
            {"calendarId":"work","kind":"task","start":"2026-12-20"},
        ]});
        let mut items = vec![
            event("work", "first-page-only", "2026-12-19"),
            event("home", "current", "2026-12-22"),
        ];
        let failures = [json!({"calendarId":"work","error":"URLError"})];
        keep_failed_sources(
            &mut items,
            &cached,
            &failures,
            false,
            "2026-10-15T00:00:00-06:00",
            "2027-12-21T00:00:00-06:00",
        );
        sort_events(&mut items);
        let ids: Vec<&str> = items.iter().map(|e| text(&e["eventId"])).collect();
        assert_eq!(ids, ["kept", "current"]);
    }

    #[test]
    fn without_failures_the_cache_adds_nothing() {
        let cached = json!({"events":[event("work", "deleted-upstream", "2026-12-20")]});
        let mut items = vec![];
        keep_failed_sources(&mut items, &cached, &[], false, "2026-10-15", "2027-12-21");
        assert!(items.is_empty());
    }

    #[test]
    fn failed_tasks_keep_only_the_tasks_still_in_the_window() {
        let task = |start: &str, end: &str| json!({"kind":"task","start":start,"end":end});
        let cached = json!({"events":[
            task("2026-10-14", "2026-10-15"),
            task("2026-10-15", "2026-10-16"),
            event("work", "deleted-upstream", "2026-12-20"),
        ]});
        let mut items = vec![];
        keep_failed_sources(&mut items, &cached, &[], true, "2026-10-15", "2027-12-21");
        assert_eq!(items, [task("2026-10-15", "2026-10-16")]);
    }

    #[test]
    fn an_incomplete_cache_is_retried_sooner() {
        assert_eq!(fresh_for(&json!({"failures":[]})), 900.0);
        assert_eq!(fresh_for(&json!({})), 900.0);
        assert_eq!(
            fresh_for(&json!({"failures":[{"calendarId":"work"}]})),
            120.0
        );
    }

    #[test]
    fn oauth_stray_request_does_not_match() {
        assert_eq!(
            callback("state=wrong&code=secret", "right"),
            (None, Some("oauth_state_mismatch"))
        );
        assert_eq!(
            callback("state=s&error=access_denied", "s"),
            (None, Some("oauth_denied"))
        );
        assert_eq!(
            callback("state=s&code=authorization-code", "s"),
            (Some("authorization-code".to_owned()), None)
        );
    }
    #[test]
    fn only_invalid_grant_drops_the_refresh_token() {
        assert_eq!(
            token_error(&json!({"error":"invalid_grant"})).code,
            "auth_expired"
        );
        assert_eq!(
            token_error(&json!({"error":"invalid_request"})).code,
            "HTTPError"
        );
        assert_eq!(
            token_error(&json!({"error":"invalid_client"})).code,
            "HTTPError"
        );
        assert_eq!(token_error(&Value::Null).code, "HTTPError");
    }
    #[test]
    fn tasks_become_all_day_entries_and_need_a_due_date() {
        let list = json!({"id":"L1","title":"Mis tareas"});
        let t = normalize_task(
            &json!({"id":"t","title":"Pagar","due":"2026-12-09T00:00:00.000Z"}),
            &list,
        )
        .unwrap();
        assert_eq!(
            (t["start"].as_str(), t["end"].as_str()),
            (Some("2026-12-09"), Some("2026-12-10"))
        );
        assert_eq!(
            (t["kind"].as_str(), t["allDay"].as_bool()),
            (Some("task"), Some(true))
        );
        assert_eq!(t["calendarId"], "tasks:L1");
        assert!(normalize_task(&json!({"id":"u","title":"Sin fecha"}), &list).is_none());
        assert!(normalize_task(&json!({"id":"b","due":"garbage"}), &list).is_none());
        let insufficient = json!({"error":{"errors":[{"reason":"insufficientPermissions"}]}});
        assert_eq!(tasks_denial(403, &insufficient), "scope_missing");
        let disabled = json!({"error":{"details":[{"reason":"SERVICE_DISABLED"}]}});
        assert_eq!(tasks_denial(403, &disabled), "api_error");
        assert_eq!(tasks_denial(401, &Value::Null), "scope_missing");
        assert!(scope(true).contains(TASKS_SCOPE) && !scope(false).contains(TASKS_SCOPE));
    }
    #[test]
    fn google_desktop_client_and_events() {
        assert!(normalize_client(json!({"web":{"client_id":"id"}})).is_none());
        assert!(normalize_client(json!({"installed":{"client_id":"id"}})).is_some());
        let c = json!({"calendarId":"a","calendarName":"Calendar","calendarColor":"red"});
        let e = normalize_event(
            &json!({"id":"e","start":{"date":"2026-01-01"},"end":{"date":"2026-01-02"}}),
            &c,
        )
        .unwrap();
        assert_eq!(e["allDay"], true);
        assert_eq!(e["title"], "(untitled)");
    }
}
