#!/usr/bin/env python3
"""`cortetsu-center` against simulated GitHub and Vercel, with the real gh,
vercel and git. It reuses the bench of test-integrations-simulated.py: a network
namespace with no way out, a HOME of its own and invented credentials.

Covered: every verb, no network (with and without a cached answer), an expired
session, a rate limit, an answer that is not what the service documents, the
integration off (no process, no credential, no connection), a plan that writes
nothing, one application and a plan gone stale.

Usage: test-center-helper.py NATIVE_DIR [CASE ...]
"""
import ctypes
import importlib.util
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile
from pathlib import Path
from urllib.parse import parse_qs

_spec = importlib.util.spec_from_file_location("simulated", Path(__file__).with_name("test-integrations-simulated.py"))
SIM = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(SIM)

SHA = "a" * 40
OLD = "2020-01-01T00:00:00Z"
NEW = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 3600))
MS = int((time.time() - 3600) * 1000)
LOG = ["##[group]Run cargo test", "echo \"error: script, not output\"", "##[endgroup]",
       "\x1b[32mcompiling\x1b[0m", "error[E0425]: cannot find value `x`", "##[error]Process completed with exit code 101."]


def repo(name="o/r"):
    owner, short = name.split("/")
    return {"full_name": name, "name": short, "owner": {"login": owner}, "description": "demo\x1b]0;x\x07 repo", "private": True,
            "fork": False, "archived": False, "default_branch": "main", "stargazers_count": 3, "open_issues_count": 5,
            "pushed_at": NEW, "html_url": f"https://github.com/{name}"}


def issue(number, pull=False, title=None):
    value = {"number": number, "title": title or f"Arreglar acentuación {number}", "state": "open", "user": {"login": "ana"},
             "labels": [{"name": "bug", "color": "f00"}], "body": "linea\r\nsegunda <!-- oculto -->\u202e", "comments": 1,
             "created_at": OLD, "updated_at": NEW, "html_url": f"https://github.com/o/r/issues/{number}",
             "repository_url": "https://api.github.com/repos/o/r"}
    if pull:
        value["pull_request"] = {"merged_at": None}
    return value


def run(identifier=7, conclusion="failure", created=NEW, attempt=1, workflow=1):
    return {"id": identifier, "run_number": identifier, "run_attempt": attempt, "name": "CI", "display_title": "cambio",
            "head_branch": "main", "head_sha": SHA, "event": "push", "status": "completed", "conclusion": conclusion,
            "created_at": created, "updated_at": created, "workflow_id": workflow, "html_url": f"https://github.com/o/r/actions/runs/{identifier}",
            "url": f"https://api.github.com/repos/o/r/actions/runs/{identifier}",
            "jobs_url": f"https://api.github.com/repos/o/r/actions/runs/{identifier}/jobs",
            "logs_url": f"https://api.github.com/repos/o/r/actions/runs/{identifier}/logs"}


JOB = {"id": 70, "run_id": 7, "name": "build", "status": "completed", "conclusion": "failure", "started_at": "2026-01-01T00:00:00Z",
       "completed_at": "2026-01-01T00:01:30Z", "html_url": "https://github.com/o/r/actions/runs/7/job/70",
       "steps": [{"number": 1, "name": "Set up job", "status": "completed", "conclusion": "success",
                  "started_at": "2026-01-01T00:00:00Z", "completed_at": "2026-01-01T00:00:05Z"},
                 {"number": 2, "name": "Test", "status": "completed", "conclusion": "failure",
                  "started_at": "2026-01-01T00:00:05Z", "completed_at": "2026-01-01T00:01:30Z"}]}


def zipped_log():
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w") as archive:
        archive.writestr("build/1_Set up job.txt", "2026-01-01T00:00:00.0000000Z preparado\n")
        archive.writestr("build/2_Test.txt", "".join(f"2026-01-01T00:00:06.0000000Z {line}\n" for line in LOG))
    return out.getvalue()


def deployment(identifier, state, target="production", name="web", commit=SHA):
    return {"uid": identifier, "id": identifier, "name": name, "projectId": "prj_web", "state": state, "readyState": state,
            "target": "production" if target == "production" else None, "url": f"{name}-{identifier[4:]}.vercel.app",
            "created": MS, "createdAt": MS, "buildingAt": MS, "ready": MS + 42000, "errorMessage": "Command failed" if state == "ERROR" else None,
            "inspectorUrl": f"https://vercel.com/x/{identifier}", "creator": {"username": "prueba"},
            "meta": {"githubCommitRef": "main", "githubCommitSha": commit, "githubCommitMessage": "cambio",
                     "githubCommitOrg": "o", "githubCommitRepo": "r"}}


class Server(SIM.Server):
    def __init__(self, folder):
        super().__init__(folder)
        self.slow = self.slow_log = 0
        self.writes, self.unknown, self.issue_title, self.attempt, self.old, self.live = [], [], None, 1, False, "dpl_web1"
        # The runs of the head of pull request 2, newest first, and whether this login may repeat them.
        self.pull_runs, self.push = [run(17), run(16)], True
        outer = self
        for server in (self.plain, self.tls):
            base = server.RequestHandlerClass

            class Handler(base):
                def do_GET(self, base=base):
                    time.sleep(outer.slow)
                    body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
                    if self.command != "GET":
                        outer.writes.append((self.command, self.path, body.decode()))
                    self.rfile = io.BytesIO(body)
                    base.do_GET(self)
                do_POST = do_GET

            server.RequestHandlerClass = Handler

    def answer(self, host, url, form):
        path, query = url.path, parse_qs(url.query)
        if self.mode in ("malformed", "limit", "expired"):
            return super().answer(host, url, form)
        if host.startswith("api.vercel.com"):
            return self.vercel(path, query)
        if host.startswith("results.example") or path == "/logs.zip":
            return 200, {"Content-Type": "application/zip"}, zipped_log()
        if path == "/user":
            return 200, {}, {"login": "prueba"}
        if path == "/user/repos":
            return 200, {}, [repo()]
        if path == "/repos/o/r":
            return 200, {}, repo() | {"permissions": {"push": self.push}}
        if path == "/search/issues":
            q = query["q"][0]
            found = [] if "review-requested" in q else [issue(2, pull="is:pr" in q)]
            return 200, {}, {"total_count": 2 if "is:issue" in q else len(found), "items": found}
        if path == "/repos/o/r/issues/1":
            return 200, {}, issue(1, title=self.issue_title)
        if path == "/repos/o/r/issues/2":
            return 200, {}, issue(2, pull=True)
        if path == "/repos/o/r/pulls/2":
            return 200, {}, {"head": {"ref": "rama", "sha": SHA, "repo": {"full_name": "o/r"}}, "base": {"ref": "main"}}
        if path == f"/repos/o/r/commits/{SHA}/check-runs":
            return 200, {}, {"total_count": 1, "check_runs": [{"name": "build", "status": "completed", "conclusion": "failure",
                             "html_url": "https://github.com/o/r/runs/70", "details_url": "https://github.com/o/r/actions/runs/7/job/70"}]}
        if path == f"/repos/o/r/commits/{SHA}/status":
            return 200, {}, {"statuses": [{"context": "Vercel", "state": "success", "target_url": "https://vercel.com/x"}]}
        if path == "/notifications":
            return 200, {}, [{"id": "9", "unread": True, "reason": "mention", "updated_at": NEW, "repository": {"full_name": "o/r"},
                              "subject": {"title": "Aviso", "type": "PullRequest", "url": "https://api.github.com/repos/o/r/pulls/2"}}]
        if path == "/repos/o/r/actions/runs" and query.get("head_sha") == [SHA]:
            return 200, {}, {"total_count": len(self.pull_runs), "workflow_runs": self.pull_runs}
        if path == "/repos/o/r/actions/runs":
            return 200, {}, {"total_count": 2, "workflow_runs": [run(), run(6, "success")]}
        if path == "/repos/o/r/actions/runs/7":
            return 200, {}, run(created=OLD if self.old else NEW, attempt=self.attempt)
        if path in ("/repos/o/r/actions/runs/7/jobs", "/repos/o/r/actions/runs/7/attempts/1/jobs"):
            return 200, {}, {"total_count": 1, "jobs": [JOB]}
        time.sleep(self.slow_log if path.endswith("/logs") else 0)
        if path in ("/repos/o/r/actions/runs/7/logs", "/repos/o/r/actions/runs/7/attempts/1/logs"):
            return 200, {"Content-Type": "application/zip"}, zipped_log()
        if path.startswith("/repos/o/r/actions/runs/7/rerun"):
            return 201, {}, {}
        if path == "/repos/o/r/actions/workflows/1":
            return 200, {}, {"id": 1, "name": "CI"}
        if path.endswith("/annotations"):
            return 200, {}, []
        self.unknown.append(path)
        return 404, {}, {"message": "Not Found"}

    def vercel(self, path, query):
        if path == "/v2/user":
            return 200, {}, {"user": {"id": "u", "username": "prueba"}}
        if path == "/v9/projects":
            return 200, {}, {"projects": [{"id": "prj_web", "name": "web", "framework": "nextjs",
                             "link": {"type": "github", "org": "o", "repo": "r"},
                             "targets": {"production": deployment(self.live, "READY")}}]}
        if path in ("/v9/projects/prj_web", "/v9/projects/web"):
            return 200, {}, {"id": "prj_web", "name": "web", "targets": {"production": {"id": self.live}}}
        if path == "/v6/deployments":
            found = [deployment("dpl_web2", "ERROR", "preview"), deployment("dpl_web1", "READY"), deployment("dpl_api1", "ERROR", name="api"),
                     deployment("dpl_doc1", "BLOCKED", name="doc")]
            return 200, {}, {"deployments": found, "pagination": {"count": 3, "next": None, "prev": None}}
        if path == "/v13/deployments/dpl_web1":
            return 200, {}, deployment("dpl_web1", "READY")
        if path == "/v13/deployments/dpl_web2":
            return 200, {}, deployment("dpl_web2", "ERROR", "preview")
        if path == "/v13/deployments/dpl_doc1":
            blocked = deployment("dpl_doc1", "BLOCKED", name="doc") | {"errorMessage": None, "readyStateReason": "sin acceso",
                      "seatBlock": {"blockCode": "TEAM_ACCESS_REQUIRED"}, "errorLink": "https://vercel.com/docs"}
            return 200, {}, blocked
        if path == "/v13/deployments":
            return 200, {}, deployment("dpl_new1", "QUEUED")
        if path == "/v3/deployments/dpl_web2/events":
            return 200, {}, [{"type": "command", "created": MS, "text": "npm run build"},
                             {"type": "stdout", "created": MS, "text": "compiling\nType error: \x1b[31mboom\x1b[0m"},
                             {"type": "stderr", "created": MS, "text": "Error: Command \"npm run build\" exited with 1"}]
        self.unknown.append(path)
        return 404, {}, {"error": {"code": "not_found", "message": "Deployment not found"}}


SIM.Server = Server


def strings(value):
    if isinstance(value, str):
        yield value
    for item in value.values() if isinstance(value, dict) else value if isinstance(value, list) else ():
        yield from strings(item)


class Bench(SIM.Bench):
    def __init__(self, folder, native):
        super().__init__(folder, native)
        self.native = native / "cortetsu-desktop-runtime"
        self.launched = folder / "launched.log"
        self.launched.touch()
        # Every tool the helper may start says so before running.
        for tool in ("gh", "vercel", "git"):
            real = shutil.which(tool)
            if real:
                shim = folder / "bin" / tool
                shim.write_text(f'#!/bin/sh\necho {tool} "$@" >> {self.launched}\nexec {real} "$@"\n')
                shim.chmod(0o755)
        self.preferences("INT-DEV-01", "INT-DEV-02")

    def preferences(self, *enabled):
        (self.home / ".config/cortetsu/preferences.json").write_text(
            json.dumps({"schema": 1, "integrationsRevision": 2, "enabledIntegrations": list(enabled)}))

    def raw(self, *words):
        self.network()
        result = subprocess.run([str(self.native), "cortetsu-center", *words], env=self.env, capture_output=True, text=True, timeout=90)
        self.transcript += result.stdout + result.stderr
        return result

    def center(self, *words, code=0, error=None):
        result = self.raw(*words, "--json")
        assert result.returncode == code, (words, result.returncode, result.stdout, result.stderr, self.server.unknown)
        answer = json.loads(result.stdout)
        assert set(answer) == {"schema", "ok", "fetchedAt", "stale", "data", "error"} and answer["schema"] == 1, answer
        found = answer["error"] and answer["error"]["code"]
        assert found == error, (words, answer, self.server.unknown)
        assert answer["ok"] == (error is None or answer["stale"]), answer
        if answer["error"]:
            assert answer["error"]["message"] and answer["error"]["next"]["label"] and answer["error"]["next"]["action"], answer
        assert not any(c in text for text in strings(answer) for c in "\x1b\x07\u202e\r"), answer
        return answer


def failures(bench, words, cached, expected):
    """Each way the service fails, from a state with a cached answer."""
    good = bench.center(*words)
    cache = bench.home / ".cache/cortetsu/center"
    assert cache.stat().st_mode & 0o777 == 0o700 and all(f.stat().st_mode & 0o777 == 0o600 for f in cache.iterdir())
    time.sleep(1.1)
    bench.server.mode = "offline"
    stale = bench.center(*words, error="offline")
    assert stale["stale"] and stale["data"] == good["data"] and stale["fetchedAt"] == good["fetchedAt"], stale
    never = bench.center(*cached, code=1, error="offline")
    assert never["data"] == {} and not never["stale"], never
    for mode, code in expected:
        bench.server.mode = mode
        assert bench.center(*words, code=1, error=code)["data"] == {}, mode
        if code == "auth_required":
            # Without its session, what it read is not kept for the next visit.
            bench.server.mode = "offline"
            assert bench.center(*words, code=1, error="offline")["data"] == {}, "read with a session that is gone"
    bench.server.mode = "ok"
    assert bench.center(*words)["data"] == good["data"]


def github_read(bench):
    repos = bench.center("github", "repos")["data"]["repos"]
    assert repos[0]["fullName"] == "o/r" and repos[0]["description"].startswith("demo") and repos[0]["openIssuesAndPulls"] == 5, repos
    header = bench.center("github", "repo", "o/r")["data"]
    assert (header["openIssues"], header["openPulls"], header["defaultBranch"]) == (2, 3, "main"), header
    items = bench.center("github", "items", "o/r", "--kind", "pr", "--mine", "--search", "acentos")["data"]
    assert items["items"][0]["kind"] == "pr" and items["total"] == 1, items
    assert "author%3A%40me+acentos" in bench.server.seen[-1][1].replace("%20", "+"), bench.server.seen[-1]
    pull = bench.center("github", "item", "o/r", "2")["data"]
    assert pull["head"] == {"ref": "rama", "sha": SHA, "repo": "o/r"} and pull["base"] == "main", pull
    assert pull["checksState"] == "failure" and [c["runId"] for c in pull["checks"]] == [7, None], pull
    assert pull["body"] == "linea\nsegunda", pull
    assert bench.center("github", "item", "o/r", "1")["data"]["checksState"] == "none"
    assert [r["rerunnable"] for r in bench.center("github", "runs", "o/r", "--branch", "main", "--status", "completed")["data"]["runs"]] == [True, True]
    detail = bench.center("github", "run", "o/r", "7")["data"]
    assert detail["jobs"][0]["durationSeconds"] == 90 and detail["jobs"][0]["steps"][1]["conclusion"] == "failure", detail
    log = bench.center("github", "log", "o/r", "7")["data"]
    assert log["lines"][log["firstError"]] == {"source": "build · Test", "text": "error[E0425]: cannot find value `x`"}, log
    assert "preparado" not in json.dumps(log), "only the failed steps"
    attention = bench.center("github", "attention")["data"]
    assert attention["notifications"][0]["url"] == "https://github.com/o/r/pull/2", attention
    assert attention["failingPulls"] and attention["reviewRequests"] == [] and [r["id"] for r in attention["failingRuns"]] == [7], attention
    table = bench.raw("github", "repos")
    assert table.returncode == 0 and "Repositorios (1)" in table.stdout and "o/r" in table.stdout and "\x1b" not in table.stdout, table
    assert not bench.server.writes, "a read never writes"
    assert not list((bench.home / ".cache").rglob("run-log*")) and "cannot find value" not in "".join(
        f.read_text() for f in (bench.home / ".cache/cortetsu/center").iterdir()), "logs are never kept"


def github_failures(bench):
    failures(bench, ("github", "repos"), ("github", "items", "o/r", "--kind", "issue"),
             (("expired", "auth_required"), ("limit", "rate_limited"), ("malformed", "bad_response")))


def github_write(bench):
    plan = bench.center("github", "rerun", "o/r", "7", "--failed")["data"]["plan"]
    assert plan["account"] == "prueba" and plan["undo"] is None and "rerun-failed-jobs" in plan["steps"][0], plan
    assert "why" not in plan, "asked for only where the failure is not on screen"
    why = ("github", "rerun", "o/r", "7", "--failed", "--why")
    explained = bench.center(*why)["data"]["plan"]
    assert explained["why"] == "build · Test: error[E0425]: cannot find value `x`" and explained["steps"] == plan["steps"], explained
    # A log that does not arrive costs the reason, not the plan.
    bench.server.slow_log = 9
    start = time.monotonic()
    late = bench.center(*why)["data"]["plan"]
    took = time.monotonic() - start
    assert "why" not in late and late["steps"] == plan["steps"] and 5 < took < 8, f"{took:.1f} s: {late}"
    bench.server.slow_log = 0
    bench.server.unknown.clear()
    assert not bench.server.writes, "a plan writes nothing"
    bench.server.attempt = 2
    stale = bench.center("github", "rerun", "o/r", "7", "--failed", "--apply", plan["token"], code=1, error="plan_stale")
    assert stale["data"]["plan"]["token"] != plan["token"] and not bench.server.writes, stale
    other = bench.center("github", "rerun", "o/r", "7", "--apply", stale["data"]["plan"]["token"], code=1, error="plan_stale")
    assert not bench.server.writes, other
    applied = bench.center("github", "rerun", "o/r", "7", "--failed", "--apply", stale["data"]["plan"]["token"])["data"]
    assert applied["applied"] and applied["result"] == {"runId": 7, "failedOnly": True}, applied
    assert [(m, p) for m, p, _ in bench.server.writes] == [("POST", "/repos/o/r/actions/runs/7/rerun-failed-jobs")], bench.server.writes
    bench.server.old = True
    refused = bench.center("github", "rerun", "o/r", "7", code=1, error="failed")
    assert "30 días" in refused["error"]["message"], refused
    for words in (("repo", "o/../r"), ("repo", "-o/r"), ("run", "o/r", "7;x"), ("runs", "o/r", "--branch", "-x"), ("rerun", "o/r")):
        bench.center("github", *words, code=2, error="failed")
    assert bench.raw("github", "repos", "--apply", plan["token"]).returncode == 2
    assert len(bench.server.writes) == 1


def github_local(bench):
    """start and start-undo on a real checkout whose origin is a local bare repo."""
    bare, work = bench.folder / "origin.git", bench.home / "work"
    (bench.home / ".gitconfig").write_text(
        f'[user]\n name = Prueba\n email = p@example.invalid\n[init]\n defaultBranch = main\n[url "{bare}"]\n insteadOf = https://github.com/o/r.git\n')

    def git(*words, cwd=work):
        return subprocess.run(["git", "-C", cwd, *words], env=bench.env, check=True, capture_output=True, text=True).stdout.strip()

    git("init", "--bare", bare, cwd=bench.folder)
    git("init", work, cwd=bench.folder)
    git("commit", "--allow-empty", "-m", "uno")
    git("remote", "add", "origin", "https://github.com/o/r.git")
    git("push", "origin", "main")
    git("switch", "-c", "antes")
    start = ("github", "start", "o/r", "1", "--path", str(work))
    branch = "1-arreglar-acentuacion-1"
    plan = bench.center(*start)["data"]["plan"]
    assert any(f"switch --create {branch} --no-track origin/main" in step for step in plan["steps"]), plan
    assert any("fetch origin main" in step for step in plan["steps"]) and plan["undo"]["args"][1] == "start-undo", plan
    assert git("branch", "--show-current") == "antes" and branch not in git("branch"), "a plan changes nothing"
    bench.server.issue_title = "Otro título"
    stale = bench.center(*start, "--apply", plan["token"], code=1, error="plan_stale")
    assert "1-otro-titulo" in stale["data"]["plan"]["title"] and branch not in git("branch"), stale
    bench.server.issue_title = None
    done = bench.center(*start, "--apply", plan["token"])["data"]["result"]
    assert done == {"branch": branch, "path": str(work), "created": True, "previous": "antes"}, done
    assert git("branch", "--show-current") == branch
    again = bench.center(*start)["data"]["plan"]
    assert again["steps"] == [] and again["undo"] is None, again
    assert bench.center(*start, "--apply", again["token"])["data"]["result"]["created"] is False
    bench.center("github", "start-undo", "o/r", "9", "--path", str(work), code=1, error="not_found")
    undo = ("github", "start-undo", "o/r", "1", "--path", str(work))
    (work / "suelto").write_text("x")
    dirty = bench.center(*undo, code=1, error="failed")
    assert "sin guardar" in dirty["error"]["message"], dirty
    bench.center(*start, code=1, error="failed")
    (work / "suelto").unlink()
    token = bench.center(*undo)["data"]["plan"]["token"]
    result = bench.center(*undo, "--apply", token)["data"]["result"]
    assert result["deleted"] and result["switchedTo"] == "antes" and branch not in git("branch"), result
    # With a commit of its own the branch stays.
    bench.center(*start, "--apply", bench.center(*start)["data"]["plan"]["token"])
    git("commit", "--allow-empty", "-m", "propio")
    kept = bench.center(*undo)["data"]["plan"]
    assert any("se conserva" in step for step in kept["steps"]), kept
    result = bench.center(*undo, "--apply", kept["token"])["data"]["result"]
    assert not result["deleted"] and git("branch", "--show-current") == "antes" and branch in git("branch"), result
    bench.center("github", "start", "x/y", "1", "--path", str(work), code=1, error="failed")
    bench.center("github", "start", "o/r", "2", "--path", str(work), code=1, error="failed")
    bench.center("github", "start", "o/r", "1", "--path", str(bench.home), code=1, error="failed")
    assert not bench.server.writes, "nothing is written on GitHub"


def vercel_read(bench):
    project = bench.center("vercel", "projects")["data"]["projects"][0]
    assert project["repo"] == "o/r" and project["production"]["state"] == "READY" and project["production"]["commit"] == SHA, project
    found = bench.center("vercel", "deployments", "--project", "web", "--target", "preview", "--branch", "main")["data"]["deployments"]
    assert [d["id"] for d in found] == ["dpl_web2"] and found[0]["url"] == "https://web-web2.vercel.app", found
    assert "projectId=prj_web" in bench.server.seen[-1][1], bench.server.seen[-1]
    detail = bench.center("vercel", "deployment", "dpl_web1")["data"]
    assert detail["durationSeconds"] == 42 and detail["createdAt"].endswith("Z") and detail["creator"] == "prueba", detail
    log = bench.center("vercel", "log", "dpl_web2")["data"]
    assert log["lines"][log["firstError"]] == {"source": "stdout", "text": "Type error: boom"} and log["total"] == 4, log
    attention = bench.center("vercel", "attention")["data"]["deployments"]
    assert [(d["project"], d["target"]) for d in attention] == [("web", "preview"), ("api", "production"), ("doc", "production")], attention
    blocked = bench.center("vercel", "deployment", "dpl_doc1")["data"]
    assert (blocked["state"], blocked["errorCode"], blocked["errorMessage"]) == ("BLOCKED", "TEAM_ACCESS_REQUIRED", "sin acceso"), blocked
    missing = bench.center("vercel", "deployment", "dpl_nada", code=1, error="not_found")
    assert missing["data"] == {}
    bench.center("vercel", "deployment", "dpl_a/../x", code=2, error="failed")
    assert not bench.server.writes


def vercel_failures(bench, mode):
    words, never = ("vercel", "attention"), ("vercel", "projects")
    if mode == "offline":
        failures(bench, words, never, ())
    else:
        code = {"expired": "auth_required", "limit": "rate_limited", "malformed": "bad_response"}[mode]
        bench.center(*words)
        bench.server.mode = mode
        bench.center(*words, code=1, error=code)


def vercel_write(bench):
    redeploy = ("vercel", "redeploy", "dpl_web1")
    bench.server.live = "dpl_web9"
    plan = bench.center(*redeploy)["data"]["plan"]
    assert "producción" in plan["title"] and plan["undo"] is None and any("dpl_web9" in step for step in plan["steps"]), plan
    assert not bench.server.writes, "a plan writes nothing"
    assert bench.center("vercel", "redeploy", "dpl_web2", "--why")["data"]["plan"]["why"] == "Command failed"
    bench.server.live = "dpl_web1"
    stale = bench.center(*redeploy, "--apply", plan["token"], code=1, error="plan_stale")
    assert not bench.server.writes
    result = bench.center(*redeploy, "--apply", stale["data"]["plan"]["token"])["data"]["result"]
    assert result["id"] == "dpl_new1" and result["state"] == "QUEUED", result
    (method, path, body), = bench.server.writes
    assert method == "POST" and path.startswith("/v13/deployments?forceNew=1"), (path, body)
    assert json.loads(body) == {"deploymentId": "dpl_web1", "name": "web", "target": "production"}, body


def watch_credentials(bench):
    """A function that says whether anyone opened a credential file (inotify IN_OPEN)."""
    hosts = bench.home / ".config/gh/hosts.yml"
    hosts.parent.mkdir(parents=True, exist_ok=True)
    hosts.write_text("github.com:\n    oauth_token: sim-token-github\n    user: prueba\n")
    libc = ctypes.CDLL(None, use_errno=True)
    watch = libc.inotify_init1(os.O_NONBLOCK)
    for path in (hosts, bench.home / ".local/share/com.vercel.cli/auth.json"):
        assert libc.inotify_add_watch(watch, os.fsencode(path), 0x20) >= 0, path

    def opened():
        try:
            return bool(os.read(watch, 65536))
        except BlockingIOError:
            return False
    return opened


def switched_off(bench):
    opened = watch_credentials(bench)
    words = (("github", "repos"), ("github", "attention"), ("github", "rerun", "o/r", "7"), ("vercel", "projects"),
             ("vercel", "redeploy", "dpl_web1"), ("github", "start", "o/r", "1", "--path", "/tmp"))
    for enabled in ((), ("INT-DEV-05",)):
        bench.preferences(*enabled)
        for one in words:
            off = bench.center(*one, code=4, error="disabled")
            assert off["error"]["next"]["action"].startswith("enable:INT-DEV-0"), off
    (bench.home / ".config/cortetsu/preferences.json").write_text("{dañado")
    bench.center("github", "repos", code=4, error="disabled")
    (bench.home / ".config/cortetsu/preferences.json").unlink()
    bench.center("github", "repos", code=4, error="disabled")
    assert bench.raw("github", "repos").returncode == 4
    assert bench.launched.read_text() == "" and not bench.server.seen, bench.launched.read_text()
    assert not (bench.home / ".cache/cortetsu/center").exists()
    assert not opened(), "a credential file was opened while off"
    # One on, the other stays off.
    bench.preferences("INT-DEV-02")
    bench.center("vercel", "projects")
    bench.center("github", "repos", code=4, error="disabled")
    assert opened(), "the watch itself works: vercel read its token once it was on"


def closed_half_way(bench):
    """The window closes while gh is still answering: gh goes too."""
    gh, born = bench.folder / "bin/gh", bench.folder / "gh.pid"
    gh.write_text(f'#!/bin/sh\necho $$ > {born}.new; mv {born}.new {born}\nexec sleep 60\n')
    helper = subprocess.Popen([str(bench.native), "cortetsu-center", "github", "repos", "--json"], env=bench.env, stdout=subprocess.DEVNULL)
    until = time.monotonic() + 10
    while not born.exists() and time.monotonic() < until:
        time.sleep(0.05)
    child = Path("/proc") / born.read_text().strip()
    assert child.exists()
    helper.terminate()
    helper.wait(5)
    while child.exists() and time.monotonic() < until:
        time.sleep(0.05)
    assert not child.exists(), "gh outlived the Center"


CASES = {"apagada": (switched_off,), "github-read": (github_read,), "github-failures": (github_failures,),
         "github-write": (github_write,), "github-local": (github_local,), "github-closed": (closed_half_way,), "vercel-read": (vercel_read,),
         "vercel-write": (vercel_write,)} | {f"vercel-{mode}": (vercel_failures, mode) for mode in SIM.FAILURES}


def inside(native, name):
    """One case, already in its own user, mount and network namespaces."""
    with tempfile.TemporaryDirectory(prefix="cortetsu-center-") as temporary:
        folder = Path(temporary)
        (folder / "hosts").touch()
        (folder / "nsswitch").write_text("hosts: files\npasswd: files\ngroup: files\n")
        for source, target in (("hosts", "/etc/hosts"), ("nsswitch", "/etc/nsswitch.conf")):
            subprocess.run(["mount", "--bind", folder / source, target], check=True)
        subprocess.run(["openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1", "-nodes", "-days", "2",
                        "-keyout", folder / "key.pem", "-out", folder / "cert.pem", "-subj", "/CN=simulado",
                        "-addext", "subjectAltName=" + ",".join(f"DNS:{host}" for host in SIM.HOSTS)], check=True, capture_output=True)
        bench = Bench(folder, native)
        function, *arguments = CASES[name]
        function(bench, *arguments)
        written = bench.transcript + "".join(f.read_text(errors="replace") for f in (bench.home / ".cache").rglob("*") if f.is_file())
        leaked = [secret for secret in SIM.SECRETS if secret in written]
        assert not leaked, f"credentials in the output or the cache: {leaked}"


def main(script=__file__, needs=lambda name: "vercel" if name.startswith("vercel") else "git" if name == "github-local" else "gh",
         label="GitHub and Vercel"):
    if len(sys.argv) > 1 and sys.argv[1] == "--inside":
        inside(Path(sys.argv[2]), sys.argv[3])
        return
    if len(sys.argv) < 2 or not (Path(sys.argv[1]) / "cortetsu-desktop-runtime").is_file():
        sys.exit(f"usage: {Path(script).name} NATIVE_DIR [CASE ...]")
    missing = [tool for tool in ("gh", "vercel", "git") if not shutil.which(tool)]
    native, running, skipped = Path(sys.argv[1]).resolve(), {}, []
    for name in sys.argv[2:] or CASES:
        if needs(name) in missing:
            skipped.append(f"{name} (falta {needs(name)})")
            continue
        running[name] = subprocess.Popen(
            ["unshare", "--user", "--map-root-user", "--net", "--mount", sys.executable, script, "--inside", str(native), name],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    failed = []
    for name, process in running.items():
        output = process.communicate(timeout=240)[0]
        if process.returncode:
            failed.append(f"{name}: {output[-4000:]}")
    if failed:
        sys.exit("\n\n".join(["FAIL: cortetsu-center"] + failed))
    if skipped:
        print("SIN COMPROBAR: " + ", ".join(skipped))
    print(f"PASS: {len(running)} cortetsu-center cases against simulated {label}")


if __name__ == "__main__":
    main()
