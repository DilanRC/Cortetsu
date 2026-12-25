//! GitHub through `gh`: explicit GETs, and a POST only when a plan is applied.
use super::{
    Args, Fail, Outcome, Prepared, Task, array, branch_name, clean, github_branch, log, number_id,
    output, parse, repo_name,
};
use chrono::{DateTime, Utc};
use serde_json::{Value, json};
use std::{env, fs, thread};

const BODY_CHARS: usize = 8000;
/// Repositories whose default branch `attention` looks at, and red pull
/// requests whose run it looks for.
/// ponytail: the 5 last pushed; raise it if a red branch goes unnoticed.
const RECENT: usize = 5;
const RUN_STATUS: [&str; 14] = [
    "completed",
    "action_required",
    "cancelled",
    "failure",
    "neutral",
    "skipped",
    "stale",
    "success",
    "timed_out",
    "in_progress",
    "queued",
    "requested",
    "waiting",
    "pending",
];

pub fn get(path: &str, fields: &[(&str, &str)]) -> Outcome {
    let pairs: Vec<String> = fields.iter().map(|(k, v)| format!("{k}={v}")).collect();
    let mut args = vec!["api", path, "-X", "GET"];
    for pair in &pairs {
        args.extend(["-f", pair.as_str()]);
    }
    parse(&output("gh", &args, &[], 30)?)
}
pub fn account() -> Result<String, Fail> {
    get("user", &[])?["login"]
        .as_str()
        .map(str::to_owned)
        .ok_or_else(Fail::bad)
}
fn need(value: &Value, key: &str) -> Outcome {
    match &value[key] {
        Value::Null => Err(Fail::bad()),
        found => Ok(found.clone()),
    }
}
fn web(repo: &str) -> String {
    format!("https://github.com/{repo}")
}

fn repository(raw: &Value) -> Outcome {
    Ok(json!({
        "fullName": need(raw, "full_name")?, "name": raw["name"], "owner": raw["owner"]["login"],
        "description": raw["description"], "private": raw["private"], "fork": raw["fork"],
        "archived": raw["archived"], "defaultBranch": raw["default_branch"],
        "stars": raw["stargazers_count"], "openIssuesAndPulls": raw["open_issues_count"],
        "pushedAt": raw["pushed_at"], "url": raw["html_url"],
    }))
}

/// An issue or pull request of a list or a search.
fn summary(raw: &Value) -> Outcome {
    let repo = raw["repository_url"]
        .as_str()
        .and_then(|url| url.split_once("/repos/"))
        .map(|(_, repo)| repo);
    let labels: Vec<Value> = raw["labels"]
        .as_array()
        .into_iter()
        .flatten()
        .map(|l| json!({"name": l["name"], "color": l["color"]}))
        .collect();
    let pull = raw.get("pull_request").filter(|p| !p.is_null());
    let merged = pull.is_some_and(|p| !p["merged_at"].is_null());
    Ok(json!({
        "repo": repo, "number": need(raw, "number")?, "title": need(raw, "title")?,
        "kind": if pull.is_some() { "pr" } else { "issue" },
        "state": if merged { json!("merged") } else { raw["state"].clone() },
        "author": raw["user"]["login"], "labels": labels, "draft": raw["draft"] == json!(true),
        "comments": raw["comments"], "createdAt": raw["created_at"],
        "updatedAt": raw["updated_at"], "url": raw["html_url"],
    }))
}
fn search(query: &str, limit: &str) -> Result<(Value, Vec<Value>), Fail> {
    let found = get(
        "search/issues",
        &[("q", query), ("per_page", limit), ("sort", "updated")],
    )?;
    let items = array(&found["items"])?
        .iter()
        .map(summary)
        .collect::<Result<_, _>>()?;
    Ok((found["total_count"].clone(), items))
}

fn seconds_between(start: &Value, end: &Value) -> Value {
    let time = |v: &Value| DateTime::parse_from_rfc3339(v.as_str()?).ok();
    match (time(start), time(end)) {
        (Some(start), Some(end)) => json!((end - start).num_seconds().max(0)),
        _ => Value::Null,
    }
}
/// GitHub only re-runs within 30 days of the first attempt.
fn too_old(created: &Value, now: DateTime<Utc>) -> bool {
    created
        .as_str()
        .and_then(|text| DateTime::parse_from_rfc3339(text).ok())
        .is_none_or(|at| (now - at.with_timezone(&Utc)).num_days() >= 30)
}
fn run_summary(raw: &Value) -> Outcome {
    Ok(json!({
        "id": need(raw, "id")?, "number": raw["run_number"], "attempt": raw["run_attempt"],
        "workflow": raw["name"], "title": raw["display_title"], "branch": raw["head_branch"],
        "sha": raw["head_sha"], "event": raw["event"], "status": need(raw, "status")?,
        "conclusion": raw["conclusion"], "createdAt": raw["created_at"],
        "updatedAt": raw["updated_at"], "url": raw["html_url"],
        "rerunnable": raw["status"] == "completed" && !too_old(&raw["created_at"], Utc::now()),
    }))
}

fn repo_header(repo: &str) -> Outcome {
    let raw = get(&format!("repos/{repo}"), &[])?;
    let mut header = repository(&raw)?;
    // GitHub counts pull requests as issues; one search tells them apart.
    let (issues, _) = search(&format!("repo:{repo} is:issue is:open"), "1")?;
    let all = header["openIssuesAndPulls"].as_i64().unwrap_or(0);
    header["openIssues"] = issues.clone();
    header["openPulls"] = json!((all - issues.as_i64().unwrap_or(0)).max(0));
    Ok(header)
}

fn checks_state(checks: &[Value]) -> &'static str {
    let bad = |c: &Value| {
        matches!(
            c["conclusion"].as_str(),
            Some(
                "failure"
                    | "timed_out"
                    | "cancelled"
                    | "action_required"
                    | "error"
                    | "startup_failure"
            )
        )
    };
    if checks.is_empty() {
        "none"
    } else if checks.iter().any(bad) {
        "failure"
    } else if checks.iter().any(|c| c["status"] != "completed") {
        "pending"
    } else {
        "success"
    }
}
/// Check runs and commit statuses (Vercel posts the latter) as one list.
fn checks(repo: &str, sha: &str) -> Result<Vec<Value>, Fail> {
    let runs = get(
        &format!("repos/{repo}/commits/{sha}/check-runs"),
        &[("per_page", "100")],
    )?;
    let status = get(
        &format!("repos/{repo}/commits/{sha}/status"),
        &[("per_page", "100")],
    )?;
    let mut list: Vec<Value> = array(&runs["check_runs"])?
        .iter()
        .map(|c| {
            let run = c["details_url"]
                .as_str()
                .and_then(|url| url.split_once("/actions/runs/"))
                .and_then(|(_, rest)| rest.split('/').next()?.parse::<u64>().ok());
            json!({"name": c["name"], "kind": "check", "status": c["status"],
                   "conclusion": c["conclusion"], "url": c["html_url"], "runId": run})
        })
        .collect();
    list.extend(array(&status["statuses"])?.iter().map(|s| {
        let pending = s["state"] == "pending";
        json!({"name": s["context"], "kind": "status",
               "status": if pending { "in_progress" } else { "completed" },
               "conclusion": if pending { Value::Null } else { s["state"].clone() },
               "url": s["target_url"], "runId": Value::Null})
    }));
    Ok(list)
}

/// Markdown as written, minus the hidden template comments.
fn body_text(raw: &str) -> (String, bool) {
    let mut text = String::new();
    let mut rest = raw;
    while let Some((before, after)) = rest.split_once("<!--") {
        text.push_str(before);
        rest = after.split_once("-->").map_or("", |(_, after)| after);
    }
    text.push_str(rest);
    // Cleaned before trimming, so nothing invisible is left at the ends.
    let text = clean(&text, true);
    let text = text.trim();
    let cut: String = text.chars().take(BODY_CHARS).collect();
    let truncated = cut.len() < text.len();
    (cut, truncated)
}

fn item(repo: &str, number: &str) -> Outcome {
    let raw = get(&format!("repos/{repo}/issues/{number}"), &[])?;
    let mut item = summary(&raw)?;
    let (body, truncated) = body_text(raw["body"].as_str().unwrap_or(""));
    item["repo"] = json!(repo);
    item["body"] = json!(body);
    item["bodyTruncated"] = json!(truncated);
    item["head"] = Value::Null;
    item["base"] = Value::Null;
    let mut list = Vec::new();
    if item["kind"] == "pr" {
        let pull = get(&format!("repos/{repo}/pulls/{number}"), &[])?;
        let sha = pull["head"]["sha"]
            .as_str()
            .filter(|s| !s.is_empty() && s.bytes().all(|b| b.is_ascii_hexdigit()))
            .ok_or_else(Fail::bad)?;
        item["head"] = json!({"ref": pull["head"]["ref"], "sha": sha,
                              "repo": pull["head"]["repo"]["full_name"]});
        item["base"] = pull["base"]["ref"].clone();
        list = checks(repo, sha)?;
    }
    item["checksState"] = json!(checks_state(&list));
    item["checks"] = json!(list);
    Ok(item)
}

fn runs(repo: &str, branch: Option<&str>, status: Option<&str>) -> Outcome {
    let mut fields = vec![("per_page", "30")];
    fields.extend(branch.map(|b| ("branch", b)));
    fields.extend(status.map(|s| ("status", s)));
    let found = get(&format!("repos/{repo}/actions/runs"), &fields)?;
    let list: Vec<Value> = array(&found["workflow_runs"])?
        .iter()
        .map(run_summary)
        .collect::<Result<_, _>>()?;
    Ok(json!({"repo": repo, "runs": list}))
}

fn run_detail(repo: &str, id: &str) -> Outcome {
    let mut run = run_summary(&get(&format!("repos/{repo}/actions/runs/{id}"), &[])?)?;
    let jobs = get(
        &format!("repos/{repo}/actions/runs/{id}/jobs"),
        &[("per_page", "100"), ("filter", "latest")],
    )?;
    let jobs: Vec<Value> = array(&jobs["jobs"])?
        .iter()
        .map(|job| {
            let steps: Vec<Value> = job["steps"]
                .as_array()
                .into_iter()
                .flatten()
                .map(|s| {
                    json!({"number": s["number"], "name": s["name"], "status": s["status"],
                           "conclusion": s["conclusion"],
                           "durationSeconds": seconds_between(&s["started_at"], &s["completed_at"])})
                })
                .collect();
            json!({"id": job["id"], "name": job["name"], "status": job["status"],
                   "conclusion": job["conclusion"], "url": job["html_url"],
                   "startedAt": job["started_at"],
                   "durationSeconds": seconds_between(&job["started_at"], &job["completed_at"]),
                   "steps": steps})
        })
        .collect();
    run["repo"] = json!(repo);
    run["jobs"] = json!(jobs);
    Ok(run)
}

/// Job name, step name, first and last second of a failed step.
type Window = (String, String, String, String);

fn failed_steps(repo: &str, id: &str) -> Result<Vec<Window>, Fail> {
    let jobs = get(
        &format!("repos/{repo}/actions/runs/{id}/jobs"),
        &[("per_page", "100"), ("filter", "latest")],
    )?;
    let second = |v: &Value| v.as_str().and_then(|t| t.get(..19)).map(str::to_owned);
    let mut windows = Vec::new();
    for job in array(&jobs["jobs"])? {
        for step in job["steps"].as_array().into_iter().flatten() {
            if let Some("failure" | "timed_out" | "cancelled") = step["conclusion"].as_str()
                && let (Some(from), Some(to)) =
                    (second(&step["started_at"]), second(&step["completed_at"]))
            {
                let name = |v: &Value| v["name"].as_str().unwrap_or("").to_owned();
                windows.push((name(job), name(step), from, to));
            }
        }
    }
    Ok(windows)
}

/// `job\tstep\ttimestamp text` lines as (source, text). Lines of an unknown
/// step are kept only inside a failed one, unless that would leave nothing.
fn log_lines(text: &str, windows: &[Window]) -> Vec<(String, String)> {
    let lines = |filter: bool| {
        text.lines().filter_map(move |raw| {
            let mut parts = raw.splitn(3, '\t');
            let (Some(job), Some(mut step), Some(rest)) =
                (parts.next(), parts.next(), parts.next())
            else {
                return Some((String::new(), log::line(raw)));
            };
            if step == "UNKNOWN STEP" {
                let at = rest.trim_start_matches('\u{feff}').get(..19);
                let window = windows.iter().find(|(name, _, from, to)| {
                    name == job && at.is_some_and(|at| at >= from.as_str() && at <= to.as_str())
                });
                match window {
                    Some(found) => step = &found.1,
                    None if filter => return None,
                    None => {}
                }
            }
            Some((format!("{job} · {step}"), log::line(rest)))
        })
    };
    let found: Vec<_> = lines(!windows.is_empty()).collect();
    if found.is_empty() {
        lines(false).collect()
    } else {
        found
    }
}

/// The failed steps of a run, as `gh run view --log-failed` prints them.
fn run_log(repo: &str, id: &str) -> Outcome {
    // gh keeps downloaded logs in its cache: a directory that dies with the
    // call, or with the next one if this was ended halfway.
    const FOLDER: &str = "cortetsu-ci-log-";
    for entry in fs::read_dir(env::temp_dir())
        .into_iter()
        .flatten()
        .flatten()
    {
        let old = || entry.metadata().ok()?.modified().ok()?.elapsed().ok();
        if entry.file_name().to_string_lossy().starts_with(FOLDER)
            && old().is_some_and(|age| age.as_secs() > 300)
        {
            let _ = fs::remove_dir_all(entry.path());
        }
    }
    let cache = tempfile::Builder::new()
        .prefix(FOLDER)
        .tempdir()
        .map_err(|_| Fail::new("failed", "No se pudo crear un directorio temporal"))?;
    let out = output(
        "gh",
        &["run", "view", id, "--repo", repo, "--log-failed"],
        &[("XDG_CACHE_HOME", cache.path())],
        60,
    )?;
    let text = String::from_utf8_lossy(&out);
    // gh cannot always tell the steps of a log apart and hands over the whole
    // job as «UNKNOWN STEP»: the steps' own times say which lines failed.
    let windows = if text.contains("\tUNKNOWN STEP\t") {
        failed_steps(repo, id)?
    } else {
        Vec::new()
    };
    let lines = log_lines(&text, &windows);
    let mut view = log::view(lines);
    view["repo"] = json!(repo);
    view["runId"] = json!(id.parse::<u64>().ok());
    Ok(view)
}

fn web_url(api: &str, repo: &str) -> String {
    let path = api
        .strip_prefix("https://api.github.com/repos/")
        .unwrap_or("");
    let parts: Vec<&str> = path.split('/').collect();
    match parts.as_slice() {
        [owner, name, kind @ ("pulls" | "issues"), number] if number_id(number).is_ok() => {
            let kind = if *kind == "pulls" { "pull" } else { "issues" };
            format!("{}/{kind}/{number}", web(&format!("{owner}/{name}")))
        }
        _ => web(repo),
    }
}

/// The last run of each workflow, among those asked for, if it failed.
fn last_failed(repo: &str, fields: &[(&str, &str)]) -> Result<Vec<Value>, Fail> {
    let found = get(&format!("repos/{repo}/actions/runs"), fields)?;
    let mut seen = Vec::new();
    let mut failed = Vec::new();
    for raw in array(&found["workflow_runs"])? {
        if seen.contains(&raw["workflow_id"]) {
            continue;
        }
        seen.push(raw["workflow_id"].clone());
        if failed_run(raw) {
            let mut run = run_summary(raw)?;
            run["repo"] = json!(repo);
            failed.push(run);
        }
    }
    Ok(failed)
}

pub(super) fn failed_run(run: &Value) -> bool {
    matches!(
        run["conclusion"].as_str(),
        Some("failure" | "timed_out" | "startup_failure")
    )
}

/// Whether a notification only repeats that `run` failed, in its branch.
fn tells_of(note: &Value, run: &Value) -> bool {
    note["type"] == "CheckSuite"
        && note["repo"] == run["repo"]
        && note["title"].as_str().is_some_and(|title| {
            let said = |key: &str| run[key].as_str().unwrap_or_default();
            title.strip_prefix(said("workflow")).is_some_and(|rest| {
                rest.starts_with(" workflow run failed")
                    && rest.ends_with(&format!(" for {} branch", said("branch")))
            })
        })
}

/// The one failed run of a pull request that this login can repeat. Two are
/// not one button, and without an answer the row still opens the pull request.
fn retry_of(pull: &Value) -> Option<Value> {
    let repo = repo_name(pull["repo"].as_str()?).ok()?;
    let mine = get(&format!("repos/{repo}"), &[]).ok()?;
    if mine["permissions"]["push"] != true {
        return None;
    }
    let raw = get(&format!("repos/{repo}/pulls/{}", pull["number"]), &[]).ok()?;
    let sha = raw["head"]["sha"].as_str()?;
    let failed = last_failed(&repo, &[("head_sha", sha), ("per_page", "50")]).ok()?;
    match failed.as_slice() {
        [run] if run["rerunnable"] == true => Some(run["id"].clone()),
        _ => None,
    }
}

fn joined<T>(handle: thread::ScopedJoinHandle<'_, Result<T, Fail>>) -> Result<T, Fail> {
    handle
        .join()
        .unwrap_or_else(|_| Err(Fail::new("failed", "Se interrumpió una consulta")))
}

fn attention() -> Outcome {
    let (notifications, reviews, mut failing, recent) = thread::scope(|scope| {
        let notifications = scope.spawn(|| get("notifications", &[("per_page", "30")]));
        let reviews =
            scope.spawn(|| search("is:pr is:open archived:false review-requested:@me", "20"));
        let failing = scope.spawn(|| {
            search(
                "is:pr is:open archived:false author:@me status:failure",
                "20",
            )
        });
        let recent = scope.spawn(|| get("user/repos", &[("sort", "pushed"), ("per_page", "10")]));
        Ok::<_, Fail>((
            joined(notifications)?,
            joined(reviews)?.1,
            joined(failing)?.1,
            joined(recent)?,
        ))
    })?;
    let mut notifications: Vec<Value> = array(&notifications)?
        .iter()
        .filter(|n| n["unread"] != json!(false))
        .map(|n| {
            let repo = n["repository"]["full_name"].as_str().unwrap_or("");
            json!({"id": n["id"], "repo": repo, "title": n["subject"]["title"],
                   "type": n["subject"]["type"], "reason": n["reason"],
                   "updatedAt": n["updated_at"],
                   "url": web_url(n["subject"]["url"].as_str().unwrap_or(""), repo)})
        })
        .collect();
    let targets: Vec<(String, String)> = array(&recent)?
        .iter()
        .filter(|r| r["archived"] != json!(true))
        .filter_map(|r| {
            Some((
                repo_name(r["full_name"].as_str()?).ok()?,
                branch_name(r["default_branch"].as_str()?).ok()?,
            ))
        })
        .take(RECENT)
        .collect();
    let (failing_runs, retries) = thread::scope(|scope| {
        let pulls: Vec<_> = failing
            .iter()
            .take(RECENT)
            .map(|pull| scope.spawn(|| retry_of(pull)))
            .collect();
        let handles: Vec<_> = targets
            .iter()
            .map(|(repo, branch)| {
                scope.spawn(move || {
                    let done = ("status", "completed");
                    last_failed(repo, &[("branch", branch), done, ("per_page", "20")])
                })
            })
            .collect();
        let mut failed = Vec::new();
        for handle in handles {
            match joined(handle) {
                Ok(runs) => failed.extend(runs),
                // A repository without Actions, or closed to this login.
                Err(e) if matches!(e.code, "not_found" | "scope_missing") => {}
                Err(e) => return Err(e),
            }
        }
        let retries: Vec<_> = pulls
            .into_iter()
            .map(|handle| handle.join().ok().flatten())
            .collect();
        Ok((failed, retries))
    })?;
    for (pull, run) in failing.iter_mut().zip(retries) {
        pull["retryRun"] = json!(run);
    }
    notifications.retain(|note| !failing_runs.iter().any(|run| tells_of(note, run)));
    Ok(
        json!({"notifications": notifications, "reviewRequests": reviews,
               "failingPulls": failing, "failingRuns": failing_runs}),
    )
}

/// «job · step: the first line with the error».
fn why(repo: &str, id: &str) -> Option<String> {
    let log = run_log(repo, id).ok()?;
    let line = &log["lines"][usize::try_from(log["firstError"].as_u64()?).ok()?];
    let said: String = line["text"].as_str()?.trim().chars().take(200).collect();
    Some(format!("{}: {said}", line["source"].as_str()?))
}

fn rerun(repo: String, id: String, failed: bool) -> Result<Prepared, Fail> {
    let raw = get(&format!("repos/{repo}/actions/runs/{id}"), &[])?;
    let run = run_summary(&raw)?;
    let url = run["url"]
        .as_str()
        .map_or_else(|| web(&repo), str::to_owned);
    let refuse = |message: &str| {
        Err(Fail::new("failed", message).next("Abrir en GitHub", format!("url:{url}")))
    };
    if run["status"] != "completed" {
        return refuse("La ejecución sigue en curso; espera a que termine");
    }
    if too_old(&run["createdAt"], Utc::now()) {
        return refuse(
            "La ejecución tiene más de 30 días y GitHub ya no permite repetirla; haz un commit nuevo",
        );
    }
    if failed && run["conclusion"] == "success" {
        return refuse("La ejecución terminó bien: no hay trabajos fallidos que repetir");
    }
    let path = format!(
        "repos/{repo}/actions/runs/{id}/{}",
        if failed { "rerun-failed-jobs" } else { "rerun" }
    );
    let what = if failed {
        "los trabajos fallidos"
    } else {
        "todos los trabajos"
    };
    let name = run["workflow"]
        .as_str()
        .unwrap_or("la ejecución")
        .to_owned();
    Ok(Prepared {
        title: format!("Repetir {what} de {name} #{}", run["number"]),
        account: account()?,
        target: format!("{repo} · ejecución {id}"),
        steps: vec![
            format!("gh api -X POST {path}"),
            "No se puede deshacer".into(),
        ],
        undo: Value::Null,
        state: json!({"status": run["status"], "conclusion": run["conclusion"],
                      "attempt": run["attempt"], "sha": run["sha"]}),
        apply: Box::new(move || {
            output("gh", &["api", &path, "-X", "POST"], &[], 30)?;
            Ok(json!({"runId": id.parse::<u64>().ok(), "failedOnly": failed}))
        }),
    })
}

pub fn task(verb: &str, args: &Args) -> Result<Task, String> {
    let repo_and = || -> Result<(String, String), String> {
        let [repo, id] = args.positional()?;
        Ok((repo_name(repo)?, number_id(id)?))
    };
    Ok(match verb {
        "repos" => {
            args.positional::<0>()?;
            Task::read(|| {
                let found = get("user/repos", &[("sort", "pushed"), ("per_page", "100")])?;
                let list: Vec<Value> = array(&found)?
                    .iter()
                    .map(repository)
                    .collect::<Result<_, _>>()?;
                Ok(json!({"repos": list}))
            })
        }
        "repo" => {
            let repo = repo_name(args.positional::<1>()?[0])?;
            Task::read(move || repo_header(&repo))
        }
        "items" => {
            let repo = repo_name(args.positional::<1>()?[0])?;
            let kind = args
                .one_of("kind", &["pr", "issue"])?
                .ok_or("falta --kind pr|issue")?
                .to_owned();
            let state = args
                .one_of("state", &["open", "closed", "all"])?
                .unwrap_or("open")
                .to_owned();
            let mut query = format!("repo:{repo} is:{kind}");
            if state != "all" {
                query.push_str(&format!(" is:{state}"));
            }
            if args.has("mine") {
                query.push_str(" author:@me");
            }
            if let Some(text) = args.get("search") {
                query.push(' ');
                query.push_str(text);
            }
            Task::read(move || {
                let (total, items) = search(&query, "50")?;
                Ok(
                    json!({"repo": repo, "kind": kind, "state": state, "total": total, "items": items}),
                )
            })
        }
        "item" => {
            let (repo, number) = repo_and()?;
            Task::read(move || item(&repo, &number))
        }
        "runs" => {
            let repo = repo_name(args.positional::<1>()?[0])?;
            let branch = args.get("branch").map(branch_name).transpose()?;
            let status = args.one_of("status", &RUN_STATUS)?.map(str::to_owned);
            Task::read(move || runs(&repo, branch.as_deref(), status.as_deref()))
        }
        "run" => {
            let (repo, id) = repo_and()?;
            Task::read(move || run_detail(&repo, &id))
        }
        "log" => {
            let (repo, id) = repo_and()?;
            Task::Read {
                cache: false,
                run: Box::new(move || run_log(&repo, &id)),
            }
        }
        "clones" => {
            let repo = repo_name(args.positional::<1>()?[0])?;
            let extra = args.all("in");
            Task::Read {
                cache: false,
                run: Box::new(move || github_branch::clones(repo, extra)),
            }
        }
        "attention" => {
            args.positional::<0>()?;
            Task::read(attention)
        }
        "rerun" => {
            let (repo, id) = repo_and()?;
            let failed = args.has("failed");
            let explained = args.has("why").then(|| {
                let (repo, id) = (repo.clone(), id.clone());
                Box::new(move || why(&repo, &id)) as super::Why
            });
            Task::Write {
                prepare: Box::new(move || rerun(repo, id, failed)),
                why: explained,
            }
        }
        "start" | "start-undo" => {
            let (repo, number) = repo_and()?;
            let path = args.get("path").ok_or("falta --path DIR")?.to_owned();
            if verb == "start" {
                Task::write(move || github_branch::start(repo, number, &path))
            } else {
                Task::write(move || github_branch::undo(repo, number, &path))
            }
        }
        _ => {
            return Err(format!(
                "verbo de github desconocido: «{}»",
                clean(verb, false)
            ));
        }
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_notification_of_a_failure_already_shown_is_dropped() {
        let run = json!({"repo": "o/r", "workflow": "CI", "branch": "main"});
        let note = |repo: &str, kind: &str, title: &str| json!({"repo": repo, "type": kind, "title": title});
        let failed = "CI workflow run failed for main branch";
        assert!(tells_of(&note("o/r", "CheckSuite", failed), &run));
        for other in [
            note("o/x", "CheckSuite", failed),
            note("o/r", "Issue", failed),
            note(
                "o/r",
                "CheckSuite",
                "CI workflow run succeeded for main branch",
            ),
            note(
                "o/r",
                "CheckSuite",
                "CI2 workflow run failed for main branch",
            ),
            note(
                "o/r",
                "CheckSuite",
                "CI workflow run failed for feature-main branch",
            ),
        ] {
            assert!(!tells_of(&other, &run), "{other}");
        }
    }

    #[test]
    fn a_run_is_rerunnable_for_thirty_days() {
        let now = DateTime::parse_from_rfc3339("2026-12-31T00:00:00Z")
            .unwrap()
            .with_timezone(&Utc);
        assert!(!too_old(&json!("2026-12-02T00:00:00Z"), now));
        assert!(too_old(&json!("2026-12-01T00:00:00Z"), now));
        assert!(too_old(&Value::Null, now));
    }

    #[test]
    fn a_body_loses_hidden_comments_and_is_bounded() {
        assert_eq!(
            body_text("a <!-- plantilla --> b\r\nVec<String> <!-- sin cerrar"),
            ("a  b\nVec<String>".into(), false)
        );
        let (text, truncated) = body_text(&"ñ".repeat(BODY_CHARS + 1));
        assert_eq!((text.chars().count(), truncated), (BODY_CHARS, true));
    }

    #[test]
    fn an_unknown_step_is_cut_to_the_failed_one_by_time() {
        let text = "j\tUNKNOWN STEP\t2026-01-01T00:00:01.0Z antes\nj\tUNKNOWN STEP\t2026-01-01T00:00:05.9Z fallo\n";
        let window =
            |from: &str, to: &str| vec![("j".into(), "Test".into(), from.into(), to.into())];
        let found = log_lines(text, &window("2026-01-01T00:00:05", "2026-01-01T00:00:05"));
        assert_eq!(found, [("j · Test".to_owned(), "fallo".to_owned())]);
        assert_eq!(
            log_lines(text, &window("2030-01-01T00:00:00", "2030-01-01T00:00:00")).len(),
            2
        );
    }

    #[test]
    fn a_notification_links_to_its_web_page() {
        let url = "https://api.github.com/repos/o/pulls/pulls/7";
        assert_eq!(web_url(url, "o/pulls"), "https://github.com/o/pulls/pull/7");
        assert_eq!(
            web_url("https://evil.example/x", "o/r"),
            "https://github.com/o/r"
        );
    }
}
