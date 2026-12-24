//! One bounded run of gh, vercel or git, and what its failure means.
use super::{Fail, Outcome, args::clean};
use crate::common;
use chrono::{DateTime, SecondsFormat};
use serde_json::{Value, json};
use std::{
    collections::BTreeMap,
    path::{Path, PathBuf},
    process::{Command, Output},
    time::Duration,
};

fn tool_path(tool: &str) -> Result<PathBuf, Fail> {
    // The shell's own PATH may lack ~/.local/bin, where vercel installs itself.
    common::which(tool)
        .or_else(|| {
            let local = common::home().join(".local/bin").join(tool);
            common::executable(&local).then_some(local)
        })
        .ok_or_else(|| {
            Fail::new("missing_tool", format!("Falta «{tool}» en este equipo"))
                .next("Instalar", format!("install:{tool}"))
        })
}

/// One bounded run of a CLI: no terminal, no colour, a neutral directory.
pub fn exec(
    tool: &str,
    args: &[&str],
    envs: &[(&str, &Path)],
    seconds: u64,
) -> Result<Output, Fail> {
    let path = tool_path(tool)?;
    // Closing the Center ends this helper: its command goes with it.
    let mut command = match common::which("setpriv") {
        Some(setpriv) => {
            let mut command = Command::new(setpriv);
            command.args(["--pdeathsig", "TERM", "--"]);
            command
        }
        None => Command::new("env"),
    };
    // vercel keeps retrying a rate limit: ending it with coreutils' timeout
    // keeps what it printed, which says why it was still busy.
    if tool == "vercel" {
        command
            .arg(tool_path("timeout")?)
            .args(["-k", "2", &seconds.to_string()]);
    }
    command.arg(path).args(args).current_dir("/");
    for name in [
        "CLICOLOR_FORCE",
        "FORCE_COLOR",
        "GH_FORCE_TTY",
        "GH_DEBUG",
        "DEBUG",
        "GIT_DIR",
        "GIT_WORK_TREE",
        "GIT_INDEX_FILE",
    ] {
        command.env_remove(name);
    }
    command.envs([
        ("NO_COLOR", "1"),
        ("CLICOLOR", "0"),
        ("PAGER", "cat"),
        ("GH_PAGER", "cat"),
        ("GH_PROMPT_DISABLED", "1"),
        ("GH_NO_UPDATE_NOTIFIER", "1"),
        ("GH_SPINNER_DISABLED", "1"),
        ("NO_UPDATE_NOTIFIER", "1"),
        ("VERCEL_TELEMETRY_DISABLED", "1"),
        ("GIT_TERMINAL_PROMPT", "0"),
        ("LC_ALL", "C.UTF-8"),
    ]);
    command.envs(envs.iter().copied());
    common::run(&mut command, None, Duration::from_secs(seconds + 5)).map_err(|error| {
        if error.kind() == std::io::ErrorKind::TimedOut {
            Fail::new("offline", format!("{tool} no respondió en {seconds} s"))
        } else {
            Fail::new("failed", format!("No se pudo ejecutar {tool}: {error}"))
        }
    })
}

/// What a failed gh or vercel run means, from what it printed.
pub fn classify(tool: &str, stdout: &str, stderr: &str) -> Fail {
    // Of vercel's --debug trace only a rate limit answer says something.
    let stderr: Vec<&str> = stderr
        .lines()
        .map(str::trim)
        .filter(|l| !l.is_empty() && !l.starts_with("at ") && !l.starts_with('<'))
        .filter(|l| !l.starts_with("Vercel CLI"))
        .filter(|l| !l.starts_with("> [debug]") || l.contains("429 Too Many Requests"))
        .collect();
    let text = format!("{}\n{stdout}", stderr.join("\n")).to_lowercase();
    let has = |needles: &[&str]| needles.iter().any(|n| text.contains(n));
    let login = format!(
        "terminal:{tool} {}login",
        if tool == "gh" { "auth " } else { "" }
    );
    let service = if tool == "gh" { "GitHub" } else { "Vercel" };
    let status =
        |code: &str| text.contains(&format!("http {code}")) || text.contains(&format!("({code})"));
    if has(&["still in progress"]) {
        Fail::new(
            "failed",
            "La ejecución sigue en curso; el registro llega al terminar",
        )
    } else if has(&[
        "rate limit",
        "rate-limit",
        "too many requests",
        "rate_limited",
    ]) || status("429")
    {
        Fail::new(
            "rate_limited",
            format!("{service} limita las consultas; espera unos minutos"),
        )
    } else if status("401")
        || has(&[
            "bad credentials",
            "gh auth login",
            "vercel login",
            "token is not valid",
            "invalidtoken",
            "no existing credentials",
            "no token found",
        ])
    {
        Fail::new(
            "auth_required",
            format!("La sesión de {service} no es válida"),
        )
        .next("Iniciar sesión", login)
    } else if has(&[
        "error connecting to",
        "dial tcp",
        "no such host",
        "network is unreachable",
        "connection refused",
        "connection reset",
        "i/o timeout",
        "tls handshake timeout",
        "enotfound",
        "econnrefused",
        "econnreset",
        "enetunreach",
        "eai_again",
        "etimedout",
        "fetch failed",
        "getaddrinfo",
    ]) {
        Fail::new("offline", format!("Sin conexión con {service}"))
    } else if status("403") || has(&["resource not accessible", "not authorized", "admin rights"]) {
        Fail::new(
            "scope_missing",
            format!("La sesión de {service} no tiene permiso para esto"),
        )
        .next("Revisar la sesión", login)
    } else if status("404") {
        Fail::new("not_found", format!("{service} no encuentra lo pedido"))
    } else {
        let said = stderr.iter().find(|l| l.starts_with("Error"));
        let line = said.or(stderr.first()).copied().unwrap_or("sin detalle");
        let line: String = clean(line, false).chars().take(200).collect();
        Fail::new("failed", format!("{service} falló: {line}"))
    }
}

/// The stdout of a run that succeeded.
pub fn output(
    tool: &str,
    args: &[&str],
    envs: &[(&str, &Path)],
    seconds: u64,
) -> Result<Vec<u8>, Fail> {
    let out = exec(tool, args, envs, seconds)?;
    if out.status.success() {
        return Ok(out.stdout);
    }
    let fail = classify(
        tool,
        &String::from_utf8_lossy(&out.stdout),
        &String::from_utf8_lossy(&out.stderr),
    );
    // 124: timeout(1) ended it and it had not said why.
    if out.status.code() == Some(124) && fail.code == "failed" {
        return Err(Fail::new(
            "offline",
            format!("{tool} no respondió en {seconds} s"),
        ));
    }
    Err(fail)
}

/// What one of Cortetsu's own helpers prints.
pub fn helper(tool: &str, args: &[&str], seconds: u64) -> Outcome {
    parse(&output(tool, args, &[], seconds)?)
}

/// `pacman -Q…` as (name, version). Exit 1 with nothing said is "none".
pub fn installed(query: &str) -> Result<BTreeMap<String, String>, Fail> {
    let out = exec("pacman", &[query], &[], 30)?;
    if !out.status.success() && !out.stderr.is_empty() {
        return Err(Fail::new("failed", "pacman no pudo listar los paquetes"));
    }
    Ok(String::from_utf8_lossy(&out.stdout)
        .lines()
        .filter_map(|line| line.split_once(' '))
        .map(|(name, version)| (name.to_owned(), version.to_owned()))
        .collect())
}

/// Seconds since the epoch as ISO 8601, or null.
pub fn iso(seconds: Option<i64>) -> Value {
    seconds
        .and_then(|s| DateTime::from_timestamp(s, 0))
        .map_or(Value::Null, |at| {
            json!(at.to_rfc3339_opts(SecondsFormat::Secs, true))
        })
}

pub fn parse(bytes: &[u8]) -> Outcome {
    match serde_json::from_slice::<Value>(bytes) {
        Ok(value) if value.is_object() || value.is_array() => Ok(value),
        _ => Err(Fail::bad()),
    }
}
pub fn array(value: &Value) -> Result<&Vec<Value>, Fail> {
    value.as_array().ok_or_else(Fail::bad)
}
