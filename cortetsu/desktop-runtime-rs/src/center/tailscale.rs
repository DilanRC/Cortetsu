//! Tailscale through its own client: the machines of the tailnet, a ping and
//! the connection of this one. It talks to the local service only.
use super::{Args, Fail, Outcome, Prepared, Task, clean, exec, parse};
use serde_json::{Value, json};
use std::process::Output;

fn run(args: &[&str], seconds: u64) -> Result<Output, Fail> {
    exec("tailscale", args, &[], seconds)
}
fn said(out: &Output) -> String {
    format!(
        "{}\n{}",
        String::from_utf8_lossy(&out.stderr),
        String::from_utf8_lossy(&out.stdout)
    )
}
fn refused(out: &Output) -> Fail {
    let text = said(out);
    let low = text.to_lowercase();
    if low.contains("access denied") {
        Fail::new(
            "scope_missing",
            "Tu usuario no puede manejar el servicio de Tailscale",
        )
        .next(
            "Permitirlo en una terminal",
            "terminal:sudo tailscale set --operator=$USER",
        )
    } else if low.contains("failed to connect to local tailscale") {
        Fail::new("failed", "El servicio tailscaled no está en marcha").next(
            "Arrancarlo en una terminal",
            "terminal:sudo systemctl start tailscaled",
        )
    } else {
        let line = text.lines().find(|l| !l.trim().is_empty()).unwrap_or("");
        let line: String = clean(line, false).chars().take(200).collect();
        Fail::new("failed", format!("Tailscale falló: {line}"))
    }
}

fn machine(raw: &Value, users: &Value, me: bool) -> Value {
    let dns = raw["DNSName"].as_str().unwrap_or("").trim_end_matches('.');
    let name = dns
        .split('.')
        .next()
        .filter(|n| !n.is_empty())
        .or_else(|| raw["HostName"].as_str())
        .unwrap_or("");
    let text = |key: &str| raw[key].as_str().unwrap_or("").to_owned();
    let flag = |key: &str| raw[key] == true;
    let user = raw["UserID"]
        .as_i64()
        .map(|id| users[id.to_string()]["LoginName"].clone())
        .unwrap_or(Value::Null);
    // Go's zero time means never or right now.
    let seen = raw["LastSeen"]
        .as_str()
        .filter(|at| !at.starts_with("0001-"));
    json!({
        "id": raw["ID"], "name": name, "dnsName": dns, "ips": raw["TailscaleIPs"].as_array().cloned().unwrap_or_default(),
        "os": text("OS"), "online": flag("Online"), "lastSeen": seen, "self": me,
        "exitNode": flag("ExitNode"), "exitNodeOption": flag("ExitNodeOption"), "relay": text("Relay"),
        "user": user, "active": flag("Active"),
        "ref": {"section": "tailscale", "view": "machine", "id": raw["ID"]},
    })
}

fn view(raw: &Value) -> Outcome {
    let state = raw["BackendState"].as_str().ok_or_else(Fail::bad)?;
    let users = &raw["User"];
    let own = raw["Self"]
        .is_object()
        .then(|| machine(&raw["Self"], users, true));
    let mut peers: Vec<Value> = raw["Peer"]
        .as_object()
        .into_iter()
        .flat_map(|map| map.values())
        .map(|peer| machine(peer, users, false))
        .collect();
    peers.sort_by_key(|m| {
        (
            m["online"] != true,
            m["name"].as_str().unwrap_or("").to_lowercase(),
        )
    });
    let machines: Vec<Value> = own.iter().cloned().chain(peers).collect();
    Ok(
        json!({"state": state, "tailnet": raw["CurrentTailnet"]["Name"], "self": own, "machines": machines}),
    )
}

fn status() -> Outcome {
    let out = run(&["status", "--json"], 15)?;
    // Logged out or stopped still prints its state.
    match parse(&out.stdout) {
        Ok(raw) => view(&raw),
        Err(_) if !out.status.success() => Err(refused(&out)),
        Err(bad) => Err(bad),
    }
}

/// `pong from host (100.x.y.z) via 1.2.3.4:41641 in 3ms`, the last one.
fn pong(text: &str) -> Option<(f64, String)> {
    let line = text.lines().rfind(|l| l.starts_with("pong from "))?;
    let (_, rest) = line.split_once(" via ")?;
    let (via, time) = rest.rsplit_once(" in ")?;
    let time = time.trim();
    let latency = match time.strip_suffix("ms") {
        Some(ms) => ms.parse().ok()?,
        None => time.strip_suffix('s')?.parse::<f64>().ok()? * 1000.0,
    };
    Some((latency, via.to_owned()))
}

fn ping(wanted: &str) -> Outcome {
    let found = status()?;
    let lower = wanted.trim_end_matches('.').to_lowercase();
    let is = |v: &Value| v.as_str().is_some_and(|s| s.to_lowercase() == lower);
    let machine = found["machines"]
        .as_array()
        .into_iter()
        .flatten()
        .find(|m| {
            ["id", "name", "dnsName"].iter().any(|k| is(&m[*k]))
                || m["ips"].as_array().into_iter().flatten().any(is)
        })
        .ok_or_else(|| Fail::new("not_found", "Esa máquina no está en tu red de Tailscale"))?;
    // Only an address Tailscale itself listed reaches the command line.
    let ip = machine["ips"][0]
        .as_str()
        .filter(|ip| ip.parse::<std::net::IpAddr>().is_ok())
        .ok_or_else(Fail::bad)?;
    let out = run(
        &[
            "ping",
            "--c",
            "1",
            "--timeout",
            "5s",
            "--until-direct=false",
            ip,
        ],
        10,
    )?;
    let text = String::from_utf8_lossy(&out.stdout);
    match pong(&text) {
        Some((latency, via)) => Ok(json!({"latencyMs": latency, "via": via})),
        None if said(&out).contains("timed out") || said(&out).contains("no reply") => {
            Err(Fail::new("failed", "La máquina no responde"))
        }
        None if out.status.success() => Err(Fail::bad()),
        None => Err(refused(&out)),
    }
}

fn switch(up: bool) -> Result<Prepared, Fail> {
    let found = status()?;
    let state = found["state"].as_str().unwrap_or("").to_owned();
    if up && matches!(state.as_str(), "NeedsLogin" | "NeedsMachineAuth") {
        return Err(Fail::new(
            "auth_required",
            "Tailscale pide iniciar sesión en este equipo",
        )
        .next("Iniciar sesión en una terminal", "terminal:tailscale up"));
    }
    let done = (state == "Running") == up;
    let verb = if up { "up" } else { "down" };
    let back = if up { "disconnect" } else { "connect" };
    let mut steps = Vec::new();
    if !done {
        steps.push(format!("tailscale {verb}"));
        if !up {
            steps.push("Se cortan las conexiones que pasan por Tailscale".into());
        }
    }
    let text = |v: &Value| v.as_str().map(str::to_owned);
    Ok(Prepared {
        title: match (done, up) {
            (true, true) => "Tailscale ya está conectado".into(),
            (true, false) => "Tailscale ya está desconectado".into(),
            (false, true) => "Conectar Tailscale".into(),
            (false, false) => "Desconectar Tailscale".into(),
        },
        account: text(&found["self"]["user"]).unwrap_or_else(|| "local".into()),
        target: text(&found["tailnet"]).unwrap_or_else(|| "este equipo".into()),
        steps,
        undo: if done {
            Value::Null
        } else {
            let label = if up {
                "Desconectar"
            } else {
                "Volver a conectar"
            };
            json!({"label": label, "args": ["tailscale", back]})
        },
        state: json!({"state": state}),
        apply: Box::new(move || {
            if !done {
                let out = run(&[verb], 40)?;
                if !out.status.success() {
                    return Err(refused(&out));
                }
            }
            status()
        }),
    })
}

pub fn task(verb: &str, args: &Args) -> Result<Task, String> {
    // The state of a local service is never served from a cache.
    let live = |run: Box<dyn FnOnce() -> Outcome>| Task::Read { cache: false, run };
    Ok(match verb {
        "status" => {
            args.positional::<0>()?;
            live(Box::new(status))
        }
        "ping" => {
            let wanted = args.positional::<1>()?[0].to_owned();
            live(Box::new(move || ping(&wanted)))
        }
        "connect" | "disconnect" => {
            args.positional::<0>()?;
            let up = verb == "connect";
            Task::write(move || switch(up))
        }
        _ => return Err(format!("verbo de tailscale desconocido: «{verb}»")),
    })
}

#[cfg(test)]
mod tests {
    use super::pong;

    #[test]
    fn the_last_pong_says_how_long_and_by_where() {
        let text = "pong from a (100.0.0.1) via DERP(mia) in 45ms\npong from a (100.0.0.1) via 10.0.0.2:41641 in 1.5s\n";
        assert_eq!(pong(text), Some((1500.0, "10.0.0.2:41641".into())));
        assert_eq!(
            pong("pong from a (100.0.0.1) via DERP(mia) in 45ms"),
            Some((45.0, "DERP(mia)".into()))
        );
        assert_eq!(pong("ping \"100.0.0.1\" timed out"), None);
    }
}
