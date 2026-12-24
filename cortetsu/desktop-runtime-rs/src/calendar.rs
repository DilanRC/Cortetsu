//! Calendar read-only API, desktop OAuth PKCE and Secret Service token storage.
use crate::common::*;
use base64::{Engine, engine::general_purpose::URL_SAFE_NO_PAD};
use chrono::{Duration as Days, Local};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::{
    collections::BTreeSet,
    env,
    fs::{self, File},
    io::{Read, Write},
    net::TcpListener,
    path::PathBuf,
    process::{Command, Stdio},
    time::{Duration, Instant},
};

const SCOPES: [&str; 2] = [
    "https://www.googleapis.com/auth/calendar.events.readonly",
    "https://www.googleapis.com/auth/calendar.calendarlist.readonly",
];
// INT-PROD-02: requested only by `authorize --tasks`, after the user enables
// Google Tasks; calendar-only tokens keep working without it.
const TASKS_SCOPE: &str = "https://www.googleapis.com/auth/tasks.readonly";
const TASKS_ROOT: &str = "https://tasks.googleapis.com/tasks/v1";
const TOKEN_URL: &str = "https://oauth2.googleapis.com/token";
const API_ROOT: &str = "https://www.googleapis.com/calendar/v3";
const SERVICE: &str = "cortetsu-google-calendar";
#[derive(Debug)]
struct Error {
    code: &'static str,
}
impl std::fmt::Display for Error {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(self.code)
    }
}
impl std::error::Error for Error {}
impl From<ureq::Error> for Error {
    fn from(e: ureq::Error) -> Self {
        match e {
            ureq::Error::Status(..) => Self { code: "HTTPError" },
            ureq::Error::Transport(_) => Self { code: "URLError" },
        }
    }
}
fn failure(code: &'static str) -> Error {
    Error { code }
}
fn paths() -> (PathBuf, PathBuf, PathBuf) {
    (
        config().join("cortetsu/calendar-client.json"),
        config().join("cortetsu/calendar-selection.json"),
        cache().join("calendar-events.json"),
    )
}
fn normalize_client(raw: Value) -> Option<Value> {
    let mut raw = raw;
    let map = raw.as_object_mut()?;
    let client = if map.contains_key("installed") {
        map.remove("installed")?
    } else if map.contains_key("web") {
        return None;
    } else {
        raw
    };
    client
        .get("client_id")?
        .as_str()
        .filter(|s| !s.trim().is_empty())?;
    Some(client)
}
fn secret_tool() -> std::result::Result<PathBuf, Error> {
    which("secret-tool").ok_or_else(|| failure("secret_service_unavailable"))
}
fn secret_get() -> std::result::Result<Option<String>, Error> {
    let out = run(
        Command::new(secret_tool()?).args(["lookup", "service", SERVICE]),
        None,
        Duration::from_secs(10),
    )
    .map_err(|_| failure("SubprocessError"))?;
    let value = String::from_utf8(out.stdout).map_err(|_| failure("ValueError"))?;
    Ok((out.status.success() && !value.trim().is_empty()).then(|| value.trim().to_owned()))
}
fn secret_set(token: &str) -> std::result::Result<(), Error> {
    let out = run(
        Command::new(secret_tool()?).args([
            "store",
            "--label",
            "Cortetsu Google Calendar refresh token",
            "service",
            SERVICE,
        ]),
        Some(token.as_bytes()),
        Duration::from_secs(15),
    )
    .map_err(|_| failure("SubprocessError"))?;
    if !out.status.success() {
        return Err(failure("SubprocessError"));
    }
    Ok(())
}
fn secret_clear() -> std::result::Result<(), Error> {
    let out = run(
        Command::new(secret_tool()?).args(["clear", "service", SERVICE]),
        None,
        Duration::from_secs(10),
    )
    .map_err(|_| failure("SubprocessError"))?;
    // With nothing stored it exits 1 in silence; a locked keyring, or an
    // unlock the user dismissed, says why. The token is still there then.
    if !out.status.success() && !out.stderr.trim_ascii().is_empty() {
        return Err(failure("SubprocessError"));
    }
    Ok(())
}
fn agent() -> ureq::Agent {
    ureq::AgentBuilder::new()
        .timeout(Duration::from_secs(20))
        .build()
}
// Google answers a dead refresh token (revoked, or expired because the
// OAuth app is still in Testing) with 400 `invalid_grant`. Only that means
// "sign in again"; any other 4xx/5xx is not a reason to drop the token.
fn token_error(body: &Value) -> Error {
    Error {
        code: if body["error"].as_str() == Some("invalid_grant") {
            "auth_expired"
        } else {
            "HTTPError"
        },
    }
}
/// Google's own URL, or the simulated server of the tests.
fn endpoint(url: &str) -> String {
    crate::common::endpoint("CORTETSU_GOOGLE_BASE", url)
}
fn token_request(data: &[(&str, &str)]) -> std::result::Result<Value, Error> {
    match agent().post(&endpoint(TOKEN_URL)).send_form(data) {
        Ok(response) => response.into_json().map_err(|_| failure("ValueError")),
        Err(ureq::Error::Status(_, response)) => {
            Err(token_error(&response.into_json().unwrap_or(Value::Null)))
        }
        Err(e) => Err(e.into()),
    }
}
// Non-secret evidence of how long Google lets the token live: Testing-mode
// apps get `refresh_token_expires_in` (7 days); published apps get none.
fn auth_state_path() -> PathBuf {
    config().join("cortetsu/calendar-auth.json")
}
fn record_auth(update: Value) {
    let path = auth_state_path();
    let mut state = json_load(&path, json!({}));
    if let (Some(state), Some(update)) = (state.as_object_mut(), update.as_object()) {
        state.extend(update.clone());
    }
    let _ = json_save(&path, &state);
}
fn refresh(client: &Value, token: &str) -> std::result::Result<String, Error> {
    let body = token_request(&[
        ("client_id", text(&client["client_id"])),
        ("client_secret", text(&client["client_secret"])),
        ("refresh_token", token),
        ("grant_type", "refresh_token"),
    ])?;
    body["access_token"]
        .as_str()
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .ok_or_else(|| failure("token_response_invalid"))
}
fn constant_equal(a: &str, b: &str) -> bool {
    if a.len() != b.len() {
        return false;
    }
    a.as_bytes()
        .iter()
        .zip(b.as_bytes())
        .fold(0u8, |v, (a, b)| v | (a ^ b))
        == 0
}
fn callback(query: &str, state: &str) -> (Option<String>, Option<&'static str>) {
    let params: Vec<_> = url::form_urlencoded::parse(query.as_bytes()).collect();
    let get = |key: &str| {
        params
            .iter()
            .find(|(k, v)| k == key && !v.is_empty())
            .map(|(_, v)| v.as_ref())
    };
    if !get("state").is_some_and(|s| constant_equal(s, state)) {
        return (None, Some("oauth_state_mismatch"));
    }
    if get("error").is_some() {
        return (None, Some("oauth_denied"));
    }
    match get("code") {
        Some(c) => (Some(c.to_owned()), None),
        None => (None, Some("oauth_code_missing")),
    }
}
fn random() -> std::result::Result<String, Error> {
    let mut b = [0u8; 32];
    File::open("/dev/urandom")
        .and_then(|mut f| f.read_exact(&mut b))
        .map_err(|_| failure("OSError"))?;
    Ok(URL_SAFE_NO_PAD.encode(b))
}
fn scope(tasks: bool) -> String {
    let mut all = SCOPES.to_vec();
    if tasks {
        all.push(TASKS_SCOPE);
    }
    all.join(" ")
}
fn authorize(client: &Value, tasks: bool) -> std::result::Result<String, Error> {
    let verifier = random()?;
    let challenge = URL_SAFE_NO_PAD.encode(Sha256::digest(verifier.as_bytes()));
    let expected = random()?;
    let listener = TcpListener::bind(("127.0.0.1", 0)).map_err(|_| failure("OSError"))?;
    listener
        .set_nonblocking(true)
        .map_err(|_| failure("OSError"))?;
    let redirect = format!(
        "http://127.0.0.1:{}/oauth2callback",
        listener
            .local_addr()
            .map_err(|_| failure("OSError"))?
            .port()
    );
    let query = url::form_urlencoded::Serializer::new(String::new())
        .extend_pairs([
            ("client_id", text(&client["client_id"])),
            ("redirect_uri", redirect.as_str()),
            ("response_type", "code"),
            ("scope", scope(tasks).as_str()),
            ("include_granted_scopes", "true"),
            ("access_type", "offline"),
            ("prompt", "consent"),
            ("code_challenge", challenge.as_str()),
            ("code_challenge_method", "S256"),
            ("state", expected.as_str()),
        ])
        .finish();
    let auth_url = format!("https://accounts.google.com/o/oauth2/v2/auth?{query}");
    if !Command::new("xdg-open")
        .arg(&auth_url)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .is_ok()
    {
        eprintln!("Open this URL to authorize Cortetsu:\n{auth_url}");
    }
    let deadline = Instant::now() + Duration::from_secs(300);
    let mut result = None;
    while Instant::now() < deadline {
        match listener.accept() {
            Ok((mut socket, _)) => {
                let _ = socket.set_read_timeout(Some(Duration::from_secs(1)));
                let _ = socket.set_write_timeout(Some(Duration::from_secs(1)));
                let mut bytes = [0u8; 8192];
                let n = socket.read(&mut bytes).unwrap_or(0);
                let request = String::from_utf8_lossy(&bytes[..n]);
                let first = request.lines().next().unwrap_or("");
                let target = first.split_whitespace().nth(1).unwrap_or("");
                let raw = target.split_once('?').map(|(_, q)| q).unwrap_or("");
                let (code, error) = callback(raw, &expected);
                let valid = code.is_some();
                let message = if valid {
                    "Cortetsu authorization received. You can close this tab."
                } else {
                    "Cortetsu could not validate the authorization response."
                };
                let response = format!(
                    "HTTP/1.1 {}\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                    if valid { "200 OK" } else { "400 Bad Request" },
                    message.len(),
                    message
                );
                let _ = socket.write_all(response.as_bytes());
                if error != Some("oauth_state_mismatch") {
                    result = Some((code, error));
                    break;
                }
            }
            Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => crate::common::wait_readable(
                &listener,
                deadline
                    .saturating_duration_since(Instant::now())
                    .min(Duration::from_secs(1)),
            ),
            Err(_) => return Err(failure("OSError")),
        }
    }
    let (code, error) = result.ok_or_else(|| failure("oauth_timeout"))?;
    if let Some(error) = error {
        return Err(failure(error));
    }
    let code = code.ok_or_else(|| failure("oauth_code_missing"))?;
    let body = token_request(&[
        ("client_id", text(&client["client_id"])),
        ("client_secret", text(&client["client_secret"])),
        ("code", &code),
        ("code_verifier", &verifier),
        ("grant_type", "authorization_code"),
        ("redirect_uri", &redirect),
    ])?;
    let access = body["access_token"]
        .as_str()
        .filter(|s| !s.is_empty())
        .ok_or_else(|| failure("token_response_invalid"))?;
    let refresh = body["refresh_token"]
        .as_str()
        .filter(|s| !s.is_empty())
        .ok_or_else(|| failure("refresh_token_missing"))?;
    secret_set(refresh)?;
    record_auth(json!({"issuedAt":now(),"refreshTokenExpiresIn":body["refresh_token_expires_in"]}));
    Ok(access.to_owned())
}
fn token(client: &Value, tasks: bool) -> std::result::Result<String, Error> {
    if let Some(refresh_token) = secret_get()? {
        match refresh(client, &refresh_token) {
            Ok(access) => return Ok(access),
            Err(e) if e.code == "auth_expired" => {
                record_auth(json!({"expiredAt":now()}));
                secret_clear()?
            }
            Err(e) => return Err(e),
        }
    }
    authorize(client, tasks)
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
fn timezone() -> String {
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

fn fetch_calendar_snapshot(
    client: &Value,
    selection_path: &std::path::Path,
    with_tasks: bool,
) -> std::result::Result<FetchSnapshot, Error> {
    let access = token(client, with_tasks)?;
    let calendars = calendar_list(&access)?;
    let enabled = {
        let _selection_guard = lock(
            &selection_path.with_file_name("calendar-selection.lock"),
            false,
        )
        .map_err(|_| failure("OSError"))?;
        let selection = json_load(selection_path, json!({}));
        if let Some(ids) = selection["enabled"].as_array() {
            ids.clone()
        } else {
            let ids: Vec<Value> = calendars
                .iter()
                .filter(|c| c["selected"] == true || c["primary"] == true)
                .map(|c| c["calendarId"].clone())
                .collect();
            json_save(selection_path, &json!({"enabled":ids,"initialized":true}))
                .map_err(|_| failure("OSError"))?;
            ids
        }
    };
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
            emit(
                &json!({"status":if client.exists(){"ready"}else{"auth_required"},"clientPath":client,"cache":cache,"cacheAgeSeconds":age,"eventCount":cached["events"].as_array().map_or(0,Vec::len),"auth":json_load(&auth_state_path(), json!({}))}),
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
