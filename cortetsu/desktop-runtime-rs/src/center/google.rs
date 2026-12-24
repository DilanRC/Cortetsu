//! Google Calendar and Tasks for the Center, over the session of
//! `cortetsu-calendar` (calendar/oauth.rs). Nothing here opens a browser:
//! only `calendar authorize` asks for consent.
use super::{Fail, Outcome};
use crate::{
    calendar::oauth,
    common::{self, json_load},
};
use serde_json::{Value, json};
use std::{collections::BTreeSet, fs, path::PathBuf, time::Duration};

pub const CALENDAR: &str = "https://www.googleapis.com/calendar/v3";
pub const TASKS: &str = "https://tasks.googleapis.com/tasks/v1";
pub const FORBIDDEN: &str = "Google no permite esta acción";
const SCOPE: &str = "https://www.googleapis.com/auth/";
/// ponytail: 10 pages per listing; the answer says `truncated` past that.
const PAGES: usize = 10;

/// What a verb needs; any one of the scopes of its list is enough.
#[derive(Clone, Copy)]
pub enum Need {
    /// The list of calendars: every read starts there.
    List,
    Read,
    Write,
    TasksRead,
    TasksWrite,
}
impl Need {
    pub fn met_by(self, scopes: &[String]) -> bool {
        let any: &[&str] = match self {
            Need::List => &[
                "calendar.calendarlist.readonly",
                "calendar.calendarlist",
                "calendar.readonly",
                "calendar",
            ],
            Need::Read => &[
                "calendar.events.readonly",
                "calendar.events.owned",
                "calendar.events",
                "calendar.readonly",
                "calendar",
            ],
            Need::Write => &["calendar.events.owned", "calendar.events", "calendar"],
            Need::TasksRead => &["tasks.readonly", "tasks"],
            Need::TasksWrite => &["tasks"],
        };
        scopes.iter().any(|scope| {
            scope
                .strip_prefix(SCOPE)
                .is_some_and(|name| any.contains(&name))
        })
    }
    pub fn missing(self) -> Fail {
        let (message, label, action) = match self {
            Need::List | Need::Read => (
                "Falta el permiso para leer el calendario",
                "Permitir leer",
                "authorize:read",
            ),
            Need::TasksRead => (
                "Falta el permiso para leer tareas",
                "Permitir leer tareas",
                "authorize:read",
            ),
            Need::Write | Need::TasksWrite => (
                "La sesión de Google solo permite leer",
                "Permitir crear y editar",
                "authorize:write",
            ),
        };
        Fail::new("scope_missing", message).next(label, action)
    }
}

pub fn words(scopes: &str) -> Vec<String> {
    scopes.split_whitespace().map(str::to_owned).collect()
}

/// The non-secret facts about the session: dates, scopes and account.
pub fn state() -> Value {
    json_load(&oauth::auth_state_path(), json!({}))
}
pub fn granted(state: &Value) -> Vec<String> {
    state["scopes"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(Value::as_str)
        .map(str::to_owned)
        .collect()
}
fn remember(key: &str, value: Value) {
    if state()[key] != value {
        oauth::record_auth(json!({ key: value }));
    }
}

/// Answers of this account; signing in or out removes them all.
pub fn cache_dir() -> PathBuf {
    common::cache().join("center/google")
}
pub fn forget_answers() {
    // Nothing to remove is the usual case.
    let _ = fs::remove_dir_all(cache_dir());
}

pub fn client() -> Result<Value, Fail> {
    let path = common::config().join("cortetsu/calendar-client.json");
    oauth::normalize_client(json_load(&path, json!({}))).ok_or_else(|| {
        Fail::new(
            "auth_required",
            "Falta el cliente OAuth de escritorio en ~/.config/cortetsu/calendar-client.json",
        )
        .next(
            "Crear las credenciales",
            "url:https://console.cloud.google.com/apis/credentials",
        )
    })
}

pub fn signed_out() -> Fail {
    Fail::new("auth_required", "No has iniciado sesión con Google")
        .next("Iniciar sesión con Google", "authorize:read")
}

/// What an error of the OAuth module means here.
pub fn oauth_fail(error: &oauth::Error) -> Fail {
    match error.code {
        "auth_expired" => Fail::new("auth_required", "La sesión de Google caducó")
            .next("Iniciar sesión con Google", "authorize:read"),
        "URLError" => Fail::new("offline", "Sin conexión con Google"),
        "secret_service_unavailable" => {
            Fail::new("missing_tool", "Falta «secret-tool» en este equipo")
                .next("Instalar", "install:libsecret")
        }
        "SubprocessError" => Fail::new("failed", "No se pudo usar el llavero"),
        "ValueError" | "token_response_invalid" | "refresh_token_missing" => Fail::bad(),
        "oauth_denied" => Fail::new(
            "failed",
            "Se canceló el permiso; la sesión anterior sigue igual",
        ),
        "oauth_timeout" => Fail::new(
            "failed",
            "No llegó la respuesta del navegador; la sesión anterior sigue igual",
        ),
        "HTTPError" => Fail::new("failed", "Google rechazó la petición de acceso"),
        _ => Fail::new("failed", "No se pudo completar el acceso a Google"),
    }
}

pub struct Session {
    access: String,
    scopes: Vec<String>,
}

/// An access token from the stored refresh token.
pub fn session() -> Result<Session, Fail> {
    let refresh = oauth::secret_get()
        .map_err(|e| oauth_fail(&e))?
        .ok_or_else(signed_out)?;
    let (access, said) = oauth::refresh(&client()?, &refresh).map_err(|e| {
        if e.code == "auth_expired" {
            oauth::record_auth(json!({"expiredAt": common::now()}));
        }
        oauth_fail(&e)
    })?;
    if let Some(said) = &said {
        remember("scopes", json!(words(said)));
    }
    let scopes = said.map_or_else(|| granted(&state()), |s| words(&s));
    Ok(Session { access, scopes })
}

/// Why Google said no. Only a missing scope is fixed by consenting again.
fn refusal(status: u16, body: &Value, writing: bool, need: Need) -> Fail {
    let error = &body["error"];
    let reasons: Vec<&str> = ["errors", "details"]
        .iter()
        .flat_map(|key| error[*key].as_array().into_iter().flatten())
        .filter_map(|e| e["reason"].as_str())
        .collect();
    let has = |names: &[&str]| reasons.iter().any(|r| names.contains(r));
    match status {
        401 => Fail::new("auth_required", "La sesión de Google no es válida")
            .next("Iniciar sesión con Google", "authorize:read"),
        403 if has(&["insufficientPermissions", "ACCESS_TOKEN_SCOPE_INSUFFICIENT"]) => {
            match (need, writing) {
                (Need::TasksRead | Need::TasksWrite, true) => Need::TasksWrite.missing(),
                (Need::TasksRead | Need::TasksWrite, false) => Need::TasksRead.missing(),
                (_, true) => Need::Write.missing(),
                (_, false) => Need::Read.missing(),
            }
        }
        403 | 429
            if status == 429
                || has(&[
                    "rateLimitExceeded",
                    "userRateLimitExceeded",
                    "quotaExceeded",
                    "dailyLimitExceeded",
                    "RATE_LIMIT_EXCEEDED",
                ]) =>
        {
            Fail::new(
                "rate_limited",
                "Google limita las consultas; espera unos minutos",
            )
        }
        403 if has(&["SERVICE_DISABLED", "accessNotConfigured"]) => {
            let (name, service) = match need {
                Need::TasksRead | Need::TasksWrite => ("Google Tasks", "tasks"),
                _ => ("Google Calendar", "calendar-json"),
            };
            // Google says which project: the person may have several.
            let project = error["details"]
                .as_array()
                .into_iter()
                .flatten()
                .filter_map(|e| {
                    e["metadata"]["consumer"]
                        .as_str()?
                        .strip_prefix("projects/")
                })
                .find(|p| p.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-'))
                .map_or_else(String::new, |p| format!("?project={p}"));
            Fail::new(
                "failed",
                format!("La API de {name} no está activada en tu proyecto de Google Cloud"),
            )
            .next(
                "Activar la API",
                format!("url:https://console.cloud.google.com/apis/library/{service}.googleapis.com{project}"),
            )
        }
        403 => Fail::new("failed", FORBIDDEN),
        404 | 410 => Fail::new("not_found", "Google no encuentra lo pedido"),
        _ => Fail::new("failed", format!("Google falló (HTTP {status})")),
    }
}

impl Session {
    #[cfg(test)]
    pub fn fake(scopes: &str) -> Self {
        Session {
            access: String::new(),
            scopes: words(scopes),
        }
    }
    /// Refused here when the token is known not to carry the scope.
    pub fn require(&self, need: Need) -> Result<(), Fail> {
        if self.scopes.is_empty() || need.met_by(&self.scopes) {
            Ok(())
        } else {
            Err(need.missing())
        }
    }
    /// One request. The status comes back with the failure so a caller can
    /// tell "not there" from the rest. An empty 2xx body is `null`.
    pub fn request(
        &self,
        need: Need,
        method: &str,
        url: &str,
        body: Option<&Value>,
        etag: Option<&str>,
    ) -> Result<Value, (u16, Fail)> {
        let mut request = ureq::AgentBuilder::new()
            .timeout(Duration::from_secs(20))
            .build()
            .request(method, &oauth::endpoint(url))
            .set("Authorization", &format!("Bearer {}", self.access));
        if let Some(etag) = etag.filter(|e| !e.is_empty()) {
            request = request.set("If-Match", etag);
        }
        let response = match body {
            Some(body) => request.send_json(body),
            None => request.call(),
        };
        match response {
            Ok(response) => {
                let status = response.status();
                let text = response.into_string().map_err(|_| (status, Fail::bad()))?;
                if text.trim().is_empty() && method == "DELETE" {
                    return Ok(Value::Null);
                }
                match serde_json::from_str::<Value>(&text) {
                    Ok(value) if value.is_object() => Ok(value),
                    _ => Err((status, Fail::bad())),
                }
            }
            Err(ureq::Error::Status(status, response)) => {
                let body = response.into_json().unwrap_or(Value::Null);
                Err((status, refusal(status, &body, method != "GET", need)))
            }
            Err(ureq::Error::Transport(_)) => {
                Err((0, Fail::new("offline", "Sin conexión con Google")))
            }
        }
    }
    pub fn get(&self, need: Need, url: &str) -> Outcome {
        self.request(need, "GET", url, None, None)
            .map_err(|(_, fail)| fail)
    }
    /// Every item of a listing, and whether it was cut short. Google leaves
    /// `items` out of an empty page, so `kind` also proves the shape.
    pub fn pages(
        &self,
        need: Need,
        url: &str,
        params: &[(&str, &str)],
    ) -> Result<(Vec<Value>, bool), Fail> {
        let mut found = Vec::new();
        let (mut page, mut seen) = (String::new(), BTreeSet::new());
        for _ in 0..PAGES {
            let mut query = url::form_urlencoded::Serializer::new(String::new());
            query.extend_pairs(params);
            if !page.is_empty() {
                query.append_pair("pageToken", &page);
            }
            let mut data = self.get(need, &format!("{url}?{}", query.finish()))?;
            match data["items"].take() {
                Value::Array(items) => found.extend(items),
                Value::Null if data["kind"].is_string() => {}
                _ => return Err(Fail::bad()),
            }
            page = data["nextPageToken"].as_str().unwrap_or("").to_owned();
            if page.is_empty() {
                return Ok((found, false));
            }
            if !seen.insert(page.clone()) {
                return Err(Fail::bad());
            }
        }
        Ok((found, true))
    }
    /// The raw calendar list. Its primary calendar names the account.
    pub fn calendars(&self) -> Result<Vec<Value>, Fail> {
        let (list, _) = self.pages(
            Need::Read,
            &format!("{CALENDAR}/users/me/calendarList"),
            &[("maxResults", "250")],
        )?;
        if let Some(primary) = list.iter().find(|c| c["primary"] == true) {
            remember("account", primary["id"].clone());
        }
        Ok(list)
    }
}

pub fn account_of(calendars: &[Value]) -> Result<String, Fail> {
    calendars
        .iter()
        .find(|c| c["primary"] == true)
        .and_then(|c| c["id"].as_str())
        .map(str::to_owned)
        .ok_or_else(Fail::bad)
}

/// One path segment, fully encoded.
pub fn segment(value: &str) -> String {
    url::form_urlencoded::byte_serialize(value.as_bytes())
        .collect::<String>()
        .replace('+', "%20")
}

/// An id of Google that goes into a URL path.
pub fn opaque_id(value: &str) -> Result<String, String> {
    let ok = !matches!(value, "" | "." | "..")
        && value.len() <= 1024
        && !value.chars().any(|c| c.is_control() || c.is_whitespace());
    if ok {
        Ok(value.to_owned())
    } else {
        Err("identificador no válido".into())
    }
}

/// Held from the plan to the write, so two identical applications of one
/// plan cannot both find that nothing is there yet.
pub fn write_lock() -> Result<fs::File, Fail> {
    common::lock(&common::cache().join("center-google-write.lock"), false)
        .map_err(|_| Fail::new("failed", "No se pudo preparar la escritura"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_read_only_session_reads_and_does_not_write() {
        let session = Session::fake(&format!(
            "{SCOPE}calendar.events.readonly {SCOPE}tasks.readonly"
        ));
        assert!(session.require(Need::Read).is_ok() && session.require(Need::TasksRead).is_ok());
        for need in [Need::Write, Need::TasksWrite] {
            assert_eq!(session.require(need).unwrap_err().code, "scope_missing");
        }
        // Unknown scopes are left for Google to judge.
        assert!(Session::fake("").require(Need::Write).is_ok());
    }

    #[test]
    fn a_refusal_says_whether_consenting_again_helps() {
        let code = |status, reason: &str| {
            let body = json!({"error": {"errors": [{"reason": reason}]}});
            refusal(status, &body, false, Need::Read).code
        };
        assert_eq!(code(403, "insufficientPermissions"), "scope_missing");
        assert_eq!(code(403, "userRateLimitExceeded"), "rate_limited");
        assert_eq!(code(429, ""), "rate_limited");
        assert_eq!(code(403, "accessNotConfigured"), "failed");
        assert_eq!(code(403, "forbiddenForNonOrganizer"), "failed");
        assert_eq!(code(401, "authError"), "auth_required");
        assert_eq!(code(410, "deleted"), "not_found");
        let off = json!({"error": {"details": [{"reason": "SERVICE_DISABLED", "metadata": {"consumer": "projects/42"}}]}});
        assert_eq!(
            refusal(403, &off, false, Need::TasksRead).value()["next"]["action"],
            "url:https://console.cloud.google.com/apis/library/tasks.googleapis.com?project=42"
        );
        assert_eq!(code(500, "backendError"), "failed");
    }

    #[test]
    fn an_id_cannot_leave_its_path_segment() {
        for bad in ["", ".", "..", "a b", "a\n"] {
            assert!(opaque_id(bad).is_err(), "{bad}");
        }
        assert_eq!(
            segment("es.x#holiday@v/../y"),
            "es.x%23holiday%40v%2F..%2Fy"
        );
    }
}
