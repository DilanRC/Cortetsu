//! Google's desktop OAuth (PKCE) and the Secret Service refresh token,
//! shared by `cortetsu-calendar` and `cortetsu-center`.
use crate::common::*;
use base64::{Engine, engine::general_purpose::URL_SAFE_NO_PAD};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::{
    fs::File,
    io::{Read, Write},
    net::TcpListener,
    path::PathBuf,
    process::{Command, Stdio},
    time::{Duration, Instant},
};

pub(crate) const SCOPES: [&str; 2] = [
    "https://www.googleapis.com/auth/calendar.events.readonly",
    "https://www.googleapis.com/auth/calendar.calendarlist.readonly",
];
// INT-PROD-02: requested only by `authorize --tasks`, after the user enables
// Google Tasks; calendar-only tokens keep working without it.
pub(crate) const TASKS_SCOPE: &str = "https://www.googleapis.com/auth/tasks.readonly";
pub(crate) const TOKEN_URL: &str = "https://oauth2.googleapis.com/token";
const SERVICE: &str = "cortetsu-google-calendar";
#[derive(Debug)]
pub(crate) struct Error {
    pub(crate) code: &'static str,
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
pub(crate) fn failure(code: &'static str) -> Error {
    Error { code }
}
pub(crate) fn normalize_client(raw: Value) -> Option<Value> {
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
pub(crate) fn secret_get() -> std::result::Result<Option<String>, Error> {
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
pub(crate) fn secret_clear() -> std::result::Result<(), Error> {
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
pub(crate) fn agent() -> ureq::Agent {
    ureq::AgentBuilder::new()
        .timeout(Duration::from_secs(20))
        .build()
}
// Google answers a dead refresh token (revoked, or expired because the
// OAuth app is still in Testing) with 400 `invalid_grant`. Only that means
// "sign in again"; any other 4xx/5xx is not a reason to drop the token.
pub(crate) fn token_error(body: &Value) -> Error {
    Error {
        code: if body["error"].as_str() == Some("invalid_grant") {
            "auth_expired"
        } else {
            "HTTPError"
        },
    }
}
/// Google's own URL, or the simulated server of the tests.
pub(crate) fn endpoint(url: &str) -> String {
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
pub(crate) fn auth_state_path() -> PathBuf {
    config().join("cortetsu/calendar-auth.json")
}
pub(crate) fn record_auth(update: Value) {
    let path = auth_state_path();
    let mut state = json_load(&path, json!({}));
    if let (Some(state), Some(update)) = (state.as_object_mut(), update.as_object()) {
        state.extend(update.clone());
    }
    let _ = json_save(&path, &state);
}
/// An access token, and the scopes Google says it carries (when it says).
pub(crate) fn refresh(
    client: &Value,
    token: &str,
) -> std::result::Result<(String, Option<String>), Error> {
    let body = token_request(&[
        ("client_id", text(&client["client_id"])),
        ("client_secret", text(&client["client_secret"])),
        ("refresh_token", token),
        ("grant_type", "refresh_token"),
    ])?;
    let access = body["access_token"]
        .as_str()
        .filter(|s| !s.is_empty())
        .ok_or_else(|| failure("token_response_invalid"))?;
    Ok((access.to_owned(), body["scope"].as_str().map(str::to_owned)))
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
pub(crate) fn callback(query: &str, state: &str) -> (Option<String>, Option<&'static str>) {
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
pub(crate) fn scope(tasks: bool) -> String {
    let mut all = SCOPES.to_vec();
    if tasks {
        all.push(TASKS_SCOPE);
    }
    all.join(" ")
}
pub(crate) fn authorize(client: &Value, tasks: bool) -> std::result::Result<String, Error> {
    let grant = consent(client, &scope(tasks))?;
    store(&grant)?;
    Ok(grant.access)
}

/// A consent the user just gave; nothing is kept until `store`.
pub(crate) struct Grant {
    pub(crate) access: String,
    refresh: String,
    /// The scopes granted, space separated; the user may untick some.
    pub(crate) scopes: String,
    expires_in: Value,
}
/// Keeps the grant: the only step that replaces the stored session.
pub(crate) fn store(grant: &Grant) -> std::result::Result<(), Error> {
    secret_set(&grant.refresh)?;
    record_auth(
        json!({"issuedAt":now(),"refreshTokenExpiresIn":grant.expires_in,
        "scopes":grant.scopes.split_whitespace().collect::<Vec<_>>(),"account":null}),
    );
    Ok(())
}
/// The browser's consent page and the loopback return, asking for `scopes`.
pub(crate) fn consent(client: &Value, scopes: &str) -> std::result::Result<Grant, Error> {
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
            ("scope", scopes),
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
    Ok(Grant {
        access: access.to_owned(),
        refresh: refresh.to_owned(),
        scopes: body["scope"].as_str().unwrap_or(scopes).to_owned(),
        expires_in: body["refresh_token_expires_in"].clone(),
    })
}
pub(crate) fn token(client: &Value, tasks: bool) -> std::result::Result<String, Error> {
    if let Some(refresh_token) = secret_get()? {
        match refresh(client, &refresh_token) {
            Ok((access, _)) => return Ok(access),
            Err(e) if e.code == "auth_expired" => {
                record_auth(json!({"expiredAt":now()}));
                secret_clear()?
            }
            Err(e) => return Err(e),
        }
    }
    authorize(client, tasks)
}
