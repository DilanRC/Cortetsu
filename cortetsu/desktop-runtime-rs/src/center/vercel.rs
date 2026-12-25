//! Vercel through `vercel api`: GETs, and one POST when a redeploy is applied.
use super::{
    Args, Fail, Outcome, Prepared, Task, array, branch_name, deployment_id, log, output, parse,
    project_name,
};
use chrono::{DateTime, SecondsFormat};
use serde_json::{Value, json};
use url::form_urlencoded::Serializer;

const STATES: [&str; 7] = [
    "BLOCKED",
    "BUILDING",
    "ERROR",
    "INITIALIZING",
    "QUEUED",
    "READY",
    "CANCELED",
];

fn get(path: &str, query: &[(&str, &str)]) -> Outcome {
    let mut url = path.to_owned();
    if !query.is_empty() {
        url.push('?');
        url.push_str(&Serializer::new(String::new()).extend_pairs(query).finish());
    }
    match call(&url) {
        // The CLI says «Not authorized (403)» for a dead token and for a
        // resource of another scope alike: the user's own page tells them apart.
        Err(e) if e.code == "scope_missing" && call("/v2/user").is_err() => Err(Fail::new(
            "auth_required",
            "La sesión de Vercel no es válida",
        )
        .next("Iniciar sesión", "terminal:vercel login")),
        answer => answer,
    }
}
fn call(url: &str) -> Outcome {
    let args = ["api", url, "-X", "GET", "--raw", "--no-color", "--debug"];
    parse(&output("vercel", &args, &[], 25)?)
}
fn account() -> Result<String, Fail> {
    get("/v2/user", &[])?["user"]["username"]
        .as_str()
        .map(str::to_owned)
        .ok_or_else(Fail::bad)
}

/// Vercel counts milliseconds; every answer of the center speaks ISO 8601.
fn iso(value: &Value) -> Value {
    value
        .as_i64()
        .and_then(DateTime::from_timestamp_millis)
        .map_or(Value::Null, |at| {
            json!(at.to_rfc3339_opts(SecondsFormat::Secs, true))
        })
}
fn https(host: &Value) -> Value {
    match host.as_str() {
        Some(host) if !host.is_empty() && !host.contains("://") => json!(format!("https://{host}")),
        _ => host.clone(),
    }
}
fn first<'a>(raw: &'a Value, keys: &[&str]) -> &'a Value {
    keys.iter()
        .map(|k| &raw[*k])
        .find(|v| !v.is_null())
        .unwrap_or(&Value::Null)
}

fn first_of(values: &[&Value]) -> Value {
    let found = values.iter().find(|v| !v.is_null());
    found.map_or(Value::Null, |v| (*v).clone())
}

/// One deployment, from the list (`uid`, `state`) or its own page (`id`, `readyState`).
fn deployment(raw: &Value) -> Outcome {
    let id = first(raw, &["uid", "id"]);
    let state = first(raw, &["readyState", "state"]);
    if !id.is_string() || !state.is_string() {
        return Err(Fail::bad());
    }
    let meta = &raw["meta"];
    let repo = match (
        meta["githubCommitOrg"].as_str(),
        meta["githubCommitRepo"].as_str(),
    ) {
        (Some(org), Some(repo)) => json!(format!("{org}/{repo}")),
        _ => Value::Null,
    };
    Ok(json!({
        "id": id, "name": raw["name"], "projectId": raw["projectId"], "state": state,
        "target": if raw["target"] == "production" { "production" } else { "preview" },
        "url": https(&raw["url"]), "branch": meta["githubCommitRef"],
        "commit": meta["githubCommitSha"], "commitMessage": meta["githubCommitMessage"],
        "repo": repo, "createdAt": iso(first(raw, &["createdAt", "created"])),
        "inspectorUrl": raw["inspectorUrl"],
    }))
}
fn list(query: &[(&str, &str)]) -> Result<Vec<Value>, Fail> {
    array(&get("/v6/deployments", query)?["deployments"])?
        .iter()
        .map(deployment)
        .collect()
}

fn project(raw: &Value) -> Outcome {
    if !raw["id"].is_string() || !raw["name"].is_string() {
        return Err(Fail::bad());
    }
    let link = &raw["link"];
    let repo = match (link["org"].as_str(), link["repo"].as_str()) {
        (Some(org), Some(repo)) if link["type"] == "github" => json!(format!("{org}/{repo}")),
        _ => Value::Null,
    };
    let production = &raw["targets"]["production"];
    let production = if production.is_object() {
        let d = deployment(production)?;
        json!({"id": d["id"], "state": d["state"], "url": d["url"], "branch": d["branch"],
               "commit": d["commit"], "commitMessage": d["commitMessage"], "createdAt": d["createdAt"]})
    } else {
        Value::Null
    };
    Ok(
        json!({"id": raw["id"], "name": raw["name"], "framework": raw["framework"],
              "repo": repo, "production": production}),
    )
}

fn detail(id: &str) -> Result<(Value, Value), Fail> {
    let raw = get(&format!("/v13/deployments/{id}"), &[])?;
    let mut d = deployment(&raw)?;
    // A blocked deployment (author without access) has no build and no error
    // fields: the reason is in these.
    d["errorCode"] = first_of(&[&raw["errorCode"], &raw["seatBlock"]["blockCode"]]);
    d["errorMessage"] = first_of(&[&raw["errorMessage"], &raw["readyStateReason"]]);
    d["errorLink"] = raw["errorLink"].clone();
    d["buildingAt"] = iso(&raw["buildingAt"]);
    d["readyAt"] = iso(&raw["ready"]);
    d["durationSeconds"] = match (raw["buildingAt"].as_i64(), raw["ready"].as_i64()) {
        (Some(start), Some(end)) => json!((end - start).max(0) / 1000),
        _ => Value::Null,
    };
    d["aliases"] = json!(
        raw["alias"]
            .as_array()
            .into_iter()
            .flatten()
            .map(https)
            .collect::<Vec<_>>()
    );
    d["creator"] = first(&raw["creator"], &["username", "email"]).clone();
    Ok((d, raw))
}

fn build_log(id: &str) -> Outcome {
    let found = get(
        &format!("/v3/deployments/{id}/events"),
        &[("builds", "1"), ("direction", "forward"), ("limit", "-1")],
    )?;
    let mut lines = Vec::new();
    for event in array(&found)? {
        let payload = if event["payload"].is_object() {
            &event["payload"]
        } else {
            event
        };
        let Some(text) = payload["text"].as_str() else {
            continue;
        };
        let source = event["type"].as_str().unwrap_or("").to_owned();
        lines.extend(text.lines().map(|line| (source.clone(), log::line(line))));
    }
    let mut view = log::view(lines);
    view["deploymentId"] = json!(id);
    Ok(view)
}

/// Projects whose latest production or preview deployment failed.
/// ponytail: the latest 100 deployments of the scope; a project quiet for longer
/// than those is not listed.
fn failed_latest(deployments: Vec<Value>) -> Vec<Value> {
    let mut seen = Vec::new();
    let mut failed = Vec::new();
    // The API lists newest first; a canceled build says nothing about the code.
    for mut d in deployments {
        if d["state"] == "CANCELED" {
            continue;
        }
        let key = (d["name"].clone(), d["target"].clone());
        if seen.contains(&key) {
            continue;
        }
        seen.push(key);
        if d["state"] == "ERROR" || d["state"] == "BLOCKED" {
            d["project"] = d["name"].clone();
            failed.push(d);
        }
    }
    failed
}

fn redeploy(id: String) -> Result<Prepared, Fail> {
    let (d, raw) = detail(&id)?;
    let name = d["name"].as_str().ok_or_else(Fail::bad)?.to_owned();
    let production = d["target"] == "production";
    let kind = if production {
        "producción"
    } else {
        "vista previa"
    };
    let mut steps = vec![format!(
        "vercel api -X POST /v13/deployments?forceNew=1 (deploymentId={id})"
    )];
    steps.push(format!(
        "Construye de nuevo el commit {}",
        d["commit"]
            .as_str()
            .map_or("de ese despliegue", |c| c.get(..7).unwrap_or(c))
    ));
    // Redeploying an older production build replaces what is live now.
    let mut current = Value::Null;
    if production {
        let project_id = raw["projectId"]
            .as_str()
            .and_then(|p| project_name(p).ok())
            .ok_or_else(Fail::bad)?;
        current =
            get(&format!("/v9/projects/{project_id}"), &[])?["targets"]["production"]["id"].clone();
        steps.push("Publica en producción".into());
        if let Some(live) = current.as_str()
            && live != id
        {
            steps.push(format!(
                "Atención: sustituirá al despliegue de producción actual, {live}"
            ));
        }
    }
    steps.push("No se puede deshacer desde aquí".into());
    let state = json!({"state": d["state"], "target": d["target"], "commit": d["commit"], "production": current});
    Ok(Prepared {
        title: format!("Volver a desplegar {name} en {kind}"),
        account: account()?,
        target: format!("{name} · {id} ({kind})"),
        steps,
        undo: Value::Null,
        state,
        apply: Box::new(move || {
            let mut args = vec![
                "api",
                "/v13/deployments?forceNew=1",
                "-X",
                "POST",
                "--raw",
                "--no-color",
                "--debug",
            ];
            let fields = [format!("deploymentId={id}"), format!("name={name}")];
            for field in &fields {
                args.extend(["-f", field.as_str()]);
            }
            if production {
                args.extend(["-f", "target=production"]);
            }
            let made = deployment(&parse(&output("vercel", &args, &[], 60)?)?)?;
            Ok(
                json!({"id": made["id"], "url": made["url"], "state": made["state"],
                      "target": made["target"], "inspectorUrl": made["inspectorUrl"]}),
            )
        }),
    })
}

pub fn task(verb: &str, args: &Args) -> Result<Task, String> {
    let id = || -> Result<String, String> { deployment_id(args.positional::<1>()?[0]) };
    Ok(match verb {
        "projects" => {
            args.positional::<0>()?;
            Task::read(|| {
                let found = get("/v9/projects", &[("limit", "100")])?;
                let list: Vec<Value> = array(&found["projects"])?
                    .iter()
                    .map(project)
                    .collect::<Result<_, _>>()?;
                Ok(json!({"projects": list}))
            })
        }
        "deployments" => {
            args.positional::<0>()?;
            let name = args.get("project").map(project_name).transpose()?;
            let state = args.one_of("state", &STATES)?.map(str::to_owned);
            let target = args
                .one_of("target", &["production", "preview"])?
                .map(str::to_owned);
            let branch = args.get("branch").map(branch_name).transpose()?;
            Task::read(move || {
                let mut query = vec![("limit", "40")];
                // By id: a deployment's own name need not be its project's.
                let id = match &name {
                    Some(name) if !name.starts_with("prj_") => Some(
                        get(&format!("/v9/projects/{name}"), &[])?["id"]
                            .as_str()
                            .map(str::to_owned)
                            .ok_or_else(Fail::bad)?,
                    ),
                    other => other.clone(),
                };
                query.extend(id.as_deref().map(|id| ("projectId", id)));
                query.extend(state.as_deref().map(|s| ("state", s)));
                if target.as_deref() == Some("production") {
                    query.push(("target", "production"));
                }
                query.extend(branch.as_deref().map(|b| ("branch", b)));
                // The API has no "preview" filter and may ignore `branch`.
                let mut found = list(&query)?;
                found.retain(|d| {
                    target.as_deref().is_none_or(|t| d["target"] == t)
                        && branch.as_deref().is_none_or(|b| d["branch"] == b)
                });
                Ok(json!({"deployments": found}))
            })
        }
        "deployment" => {
            let id = id()?;
            Task::read(move || Ok(detail(&id)?.0))
        }
        "log" => {
            let id = id()?;
            Task::Read {
                cache: false,
                run: Box::new(move || build_log(&id)),
            }
        }
        "attention" => {
            args.positional::<0>()?;
            Task::read(|| Ok(json!({"deployments": failed_latest(list(&[("limit", "100")])?)})))
        }
        "redeploy" => {
            let id = id()?;
            let explained = args.has("why").then(|| {
                let id = id.clone();
                Box::new(move || {
                    detail(&id).ok()?.0["errorMessage"]
                        .as_str()
                        .map(str::to_owned)
                }) as super::Why
            });
            Task::Write {
                prepare: Box::new(move || redeploy(id)),
                why: explained,
            }
        }
        _ => {
            return Err(format!(
                "verbo de vercel desconocido: «{}»",
                super::clean(verb, false)
            ));
        }
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_the_latest_deployment_of_each_target_counts() {
        let d = |name: &str, target: &str, state: &str| json!({"name": name, "target": target, "state": state});
        let failed = failed_latest(vec![
            d("a", "production", "CANCELED"),
            d("a", "production", "ERROR"),
            d("a", "preview", "READY"),
            d("a", "preview", "ERROR"),
            d("b", "production", "READY"),
        ]);
        assert_eq!(failed.len(), 1);
        assert_eq!(failed[0]["project"], "a");
    }

    #[test]
    fn times_are_iso_and_hosts_are_urls() {
        assert_eq!(iso(&json!(0)), json!("1970-01-01T00:00:00Z"));
        assert_eq!(https(&json!("a.vercel.app")), json!("https://a.vercel.app"));
    }
}
