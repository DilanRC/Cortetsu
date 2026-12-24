use super::args::sanitize;
use super::cli::classify;
use super::*;

#[test]
fn the_gate_reads_preferences_as_the_shell_does() {
    let on = |preferences: Value, id: &str| integration_enabled(&preferences, id);
    let chosen =
        json!({"integrationsRevision": 2, "enabledIntegrations": ["INT-DEV-01", "INT-PROD-02"]});
    assert!(on(chosen.clone(), "INT-DEV-01"));
    assert!(!on(chosen.clone(), "INT-DEV-02"));
    assert!(!on(chosen, "INT-PROD-02"), "its parent is off");
    let old = json!({"vpn": {"providers": ["warp", {"name": "tailscale"}]}});
    for id in ["INT-PROD-01", "INT-INFO-02", "INT-DEV-03", "INT-DISP-05"] {
        assert!(on(old.clone(), id), "{id} worked without a switch");
    }
    assert!(!on(old, "INT-DEV-01"));
    assert!(!on(json!({"integrationsRevision": 2}), "INT-PROD-01"));
    assert!(!on(
        json!({"enabledIntegrations": "INT-DEV-01", "integrationsRevision": 2}),
        "INT-DEV-01"
    ));
}

#[test]
fn a_plan_digest_ignores_key_order_and_sees_every_change() {
    let a: Value = serde_json::from_str(r#"{"b":1,"a":{"d":2,"c":[1,2]}}"#).unwrap();
    let b: Value = serde_json::from_str(r#"{"a":{"c":[1,2],"d":2},"b":1}"#).unwrap();
    assert_eq!(digest(&a), digest(&b));
    assert_eq!(digest(&a).len(), 64);
    let changed = json!({"b": 1, "a": {"d": 2, "c": [2, 1]}});
    assert_ne!(digest(&a), digest(&changed));
}

#[test]
fn nothing_that_reaches_a_command_line_can_be_an_option_or_a_path() {
    assert!(repo_name("DilanRC/Cortetsu.qml_x-1").is_ok());
    for bad in [
        "o", "o/r/x", "../r", "o/..", "-o/r", "o/-r", "o/r;rm", "o /r", "",
    ] {
        assert!(repo_name(bad).is_err(), "{bad}");
    }
    assert!(number_id("42").is_ok() && number_id("4a").is_err() && number_id("").is_err());
    assert!(deployment_id("dpl_Ab12").is_ok());
    for bad in ["dpl_", "dpl_a/b", "a", "dpl_a?x=1"] {
        assert!(deployment_id(bad).is_err(), "{bad}");
    }
    assert!(branch_name("feat/ñ-1").is_ok());
    for bad in ["-x", "a..b", "a b", "a~1", "a\n"] {
        assert!(branch_name(bad).is_err(), "{bad}");
    }
    let words = |list: &[&str]| list.iter().map(|w| w.to_string()).collect::<Vec<_>>();
    for bad in [["--path", "-x"], ["--other", "x"], ["-v", "x"]] {
        assert!(
            Args::parse(&words(&bad), &["path"], &[]).is_err(),
            "{bad:?}"
        );
    }
}

#[test]
fn third_party_text_loses_controls_and_escapes() {
    let dirty = "a\u{1b}[31mb\u{1b}]0;título\u{7}c\u{202e}d\u{8}\r\ne\tf";
    assert_eq!(clean(dirty, false), "abcd e f");
    assert_eq!(clean(dirty, true), "abcd\ne\tf");
    let mut value = json!({"title": "x\ny", "body": "x\ny", "list": ["\u{9b}z"]});
    sanitize(&mut value, "");
    assert_eq!(
        value,
        json!({"title": "x y", "body": "x\ny", "list": ["z"]})
    );
}

#[test]
fn the_first_error_is_the_cause_and_not_the_exit_line() {
    let at = |lines: &[&str]| log::first_error(lines.iter().copied());
    let github = [
        "##[group]Run echo \"error: not yet\"",
        "echo \"error: not yet\"",
        "##[endgroup]",
        "compiling 0 errors, 0 warnings",
        "cargo test -- -D warnings error_count=0",
        "error[E0425]: cannot find value `x`",
        "##[error]Process completed with exit code 101.",
    ];
    assert_eq!(at(&github), Some(5));
    assert_eq!(
        at(&["ok", "##[error]Process completed with exit code 1."]),
        Some(1)
    );
    assert_eq!(at(&["a", "npm ERR! code 1"]), Some(1));
    assert_eq!(at(&["a", "Type error: no overload"]), Some(1));
    assert_eq!(at(&["a", "TypeError: x is undefined"]), Some(1));
    assert_eq!(at(&["src/a.c:3:1: error: expected ';'"]), Some(0));
    assert_eq!(
        at(&["warning: libgpg-error: downgrading", "libgpg-error: 1.62"]),
        None
    );
    assert_eq!(at(&["todo bien", "Build completed"]), None);
    assert_eq!(
        log::line("\u{feff}2026-12-24T17:28:22.1234567Z \u{1b}[1mhola\u{1b}[0m\r"),
        "hola"
    );
}

#[test]
fn a_log_loses_caret_escapes() {
    assert_eq!(log::line("^[[32;1mverde^[[0m x^2"), "verde x^2");
}

#[test]
fn a_long_log_keeps_the_window_around_the_error() {
    let lines = |error: usize| {
        (0..1000)
            .map(|n| {
                (
                    "s".to_owned(),
                    if n == error {
                        "ERROR boom".to_owned()
                    } else {
                        n.to_string()
                    },
                )
            })
            .collect::<Vec<_>>()
    };
    let view = log::view(lines(500));
    assert_eq!(
        (
            view["lines"].as_array().unwrap().len(),
            view["total"].as_u64()
        ),
        (400, Some(1000))
    );
    let at = view["firstError"].as_u64().unwrap() as usize;
    assert_eq!(view["lines"][at]["text"], "ERROR boom");
    let end = log::view(lines(990));
    assert_eq!(end["lines"][399]["text"], "999");
    assert_eq!(
        end["lines"][end["firstError"].as_u64().unwrap() as usize]["text"],
        "ERROR boom"
    );
    let none = log::view(lines(5000));
    assert_eq!(none["lines"][0]["text"], "600");
    assert!(none["firstError"].is_null());
}

#[test]
fn a_cli_failure_says_what_to_do() {
    let code = |tool, stderr| classify(tool, "", stderr).code;
    assert_eq!(
        code("gh", "gh: Bad credentials (HTTP 401)"),
        "auth_required"
    );
    assert_eq!(
        code(
            "gh",
            "To get started with GitHub CLI, please run:  gh auth login"
        ),
        "auth_required"
    );
    assert_eq!(
        code("gh", "gh: API rate limit exceeded for user (HTTP 403)"),
        "rate_limited"
    );
    assert_eq!(code("gh", "error connecting to api.github.com"), "offline");
    assert_eq!(
        code("gh", "gh: Must have admin rights to Repository. (HTTP 403)"),
        "scope_missing"
    );
    assert_eq!(code("gh", "gh: Not Found (HTTP 404)"), "not_found");
    assert_eq!(
        code("vercel", "Error: Deployment not found (404)"),
        "not_found"
    );
    assert_eq!(
        code("vercel", "Error: getaddrinfo ENOTFOUND api.vercel.com"),
        "offline"
    );
    assert_eq!(code("vercel", "algo raro"), "failed");
    let debug = "> [debug] #1 → GET https://x/rate_limit\n> [debug] #1 ← 429 Too Many Requests: null\n    at x (y:1)";
    assert_eq!(code("vercel", debug), "rate_limited");
    let quiet = "> [debug] #1 → GET https://api.vercel.com/x (401)";
    assert_eq!(code("vercel", quiet), "failed");
}
