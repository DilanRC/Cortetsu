//! Cloudflare WARP through `warp-cli`. Its terms of service are the user's to
//! accept, in a terminal: nothing here passes `--accept-tos`.
use super::{Args, Fail, Outcome, Prepared, Task, clean, exec};
use serde_json::{Value, json};

/// Modes as `warp-cli mode` takes them, and as `settings` names them.
const MODES: [(&str, &str); 7] = [
    ("warp", "warp"),
    ("doh", "dnsoverhttps"),
    ("warp+doh", "warpwithdnsoverhttps"),
    ("dot", "dnsovertls"),
    ("warp+dot", "warpwithdnsovertls"),
    ("proxy", "warpproxy"),
    ("tunnel_only", "tunnelonly"),
];

fn missing() -> Fail {
    Fail::new("missing_tool", "Falta «warp-cli» en este equipo")
        .next("Instalar", "install:cloudflare-warp-bin")
}

/// The words of one run, and whether it went well.
fn cli(args: &[&str]) -> Result<(bool, String), Fail> {
    let out = exec("warp-cli", args, &[], 30).map_err(|e| {
        if e.code == "missing_tool" {
            missing()
        } else {
            e
        }
    })?;
    let text = format!(
        "{}\n{}",
        String::from_utf8_lossy(&out.stdout),
        String::from_utf8_lossy(&out.stderr)
    );
    let low = text.to_lowercase();
    if low.contains("terms of service") {
        return Err(Fail::new(
            "auth_required",
            "WARP pide aceptar sus condiciones antes de usarse",
        )
        .next(
            "Aceptarlas en una terminal",
            "terminal:warp-cli registration new",
        ));
    }
    if low.contains("unable to connect to the cloudflarewarp daemon")
        || low.contains("error communicating with daemon")
    {
        return Err(
            Fail::new("failed", "El servicio warp-svc no está en marcha").next(
                "Arrancarlo en una terminal",
                "terminal:sudo systemctl start warp-svc",
            ),
        );
    }
    Ok((out.status.success(), text))
}

fn refused(text: &str) -> Fail {
    let line = text.lines().find(|l| !l.trim().is_empty()).unwrap_or("");
    let line: String = clean(line, false).chars().take(200).collect();
    Fail::new("failed", format!("warp-cli falló: {line}"))
}

/// The value of the first line that has `key:` in it.
fn field<'a>(text: &'a str, key: &str) -> Option<&'a str> {
    text.lines()
        .find_map(|line| line.split_once(key))
        .map(|(_, value)| value.trim())
}

fn mode_of(settings: &str) -> Option<&'static str> {
    let said = field(settings, "Mode:")?.split(' ').next()?.to_lowercase();
    MODES
        .iter()
        .find(|(name, long)| said == *long || said == *name)
        .map(|(name, _)| *name)
}

fn status() -> Outcome {
    let (ok, registration) = cli(&["registration", "show"])?;
    let registered = ok && !registration.to_lowercase().contains("missing registration");
    let (_, status) = cli(&["status"])?;
    let state = field(&status, "Status update:")
        .and_then(|s| s.split(['.', ' ']).next())
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let state = match state {
        Some(state) => state,
        None if !registered => "Unregistered".into(),
        None => return Err(Fail::bad()),
    };
    let (ok, settings) = cli(&["settings"])?;
    Ok(json!({
        "installed": true, "registered": registered, "connected": state == "Connected",
        "state": state, "mode": ok.then(|| mode_of(&settings)).flatten(),
        // The plan of the account; its identifiers are never repeated.
        "account": field(&registration, "Account type:"),
    }))
}

fn unregistered() -> Fail {
    Fail::new("auth_required", "Este equipo no está registrado en WARP").next(
        "Registrarlo en una terminal",
        "terminal:warp-cli registration new",
    )
}

fn plan(title: String, found: &Value, command: Option<Vec<&'static str>>, undo: Value) -> Prepared {
    let steps = command
        .iter()
        .map(|words| format!("warp-cli {}", words.join(" ")))
        .collect();
    Prepared {
        title,
        account: found["account"].as_str().unwrap_or("local").to_owned(),
        target: "este equipo".into(),
        steps,
        undo: if command.is_some() { undo } else { Value::Null },
        state: json!({"state": found["state"], "mode": found["mode"]}),
        apply: Box::new(move || {
            if let Some(words) = command {
                let (ok, text) = cli(&words)?;
                if !ok {
                    return Err(refused(&text));
                }
            }
            status()
        }),
    }
}

fn switch(up: bool) -> Result<Prepared, Fail> {
    let found = status()?;
    if up && found["registered"] != true {
        return Err(unregistered());
    }
    let done = found["connected"] == up;
    let title = match (done, up) {
        (true, true) => "WARP ya está conectado",
        (true, false) => "WARP ya está desconectado",
        (false, true) => "Conectar WARP",
        (false, false) => "Desconectar WARP",
    };
    let (command, back, label) = if up {
        ("connect", "disconnect", "Desconectar")
    } else {
        ("disconnect", "connect", "Volver a conectar")
    };
    Ok(plan(
        title.into(),
        &found,
        (!done).then(|| vec![command]),
        json!({"label": label, "args": ["warp", back]}),
    ))
}

fn mode(wanted: &'static str) -> Result<Prepared, Fail> {
    let found = status()?;
    let previous = found["mode"].as_str();
    let done = previous == Some(wanted);
    let title = if done {
        format!("WARP ya está en modo {wanted}")
    } else {
        format!("Cambiar WARP al modo {wanted}")
    };
    let undo = previous.map_or(
        Value::Null,
        |mode| json!({"label": format!("Volver al modo {mode}"), "args": ["warp", "mode", mode]}),
    );
    Ok(plan(
        title,
        &found,
        (!done).then(|| vec!["mode", wanted]),
        undo,
    ))
}

pub fn task(verb: &str, args: &Args) -> Result<Task, String> {
    Ok(match verb {
        "status" => {
            args.positional::<0>()?;
            Task::Read {
                cache: false,
                run: Box::new(status),
            }
        }
        "connect" | "disconnect" => {
            args.positional::<0>()?;
            let up = verb == "connect";
            Task::write(move || switch(up))
        }
        "mode" => {
            let word = args.positional::<1>()?[0];
            let wanted = MODES
                .iter()
                .find(|(name, _)| *name == word)
                .map(|(name, _)| *name)
                .ok_or("modos: warp, doh, warp+doh, dot, warp+dot, proxy, tunnel_only")?;
            Task::write(move || mode(wanted))
        }
        _ => return Err(format!("verbo de warp desconocido: «{verb}»")),
    })
}

#[cfg(test)]
mod tests {
    use super::mode_of;

    #[test]
    fn settings_name_the_modes_as_the_command_takes_them() {
        assert_eq!(
            mode_of("(user set)\tMode: WarpWithDnsOverHttps\n"),
            Some("warp+doh")
        );
        assert_eq!(mode_of("Mode: Warp\n"), Some("warp"));
        assert_eq!(mode_of("Mode: WarpProxy on port 40000"), Some("proxy"));
        assert_eq!(mode_of("Mode: Algo"), None);
    }
}
