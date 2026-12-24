//! Build and CI logs: cleaned, bounded, with the line where to start reading.
use super::clean;
use regex::Regex;
use serde_json::{Value, json};
use std::sync::LazyLock;

const LIMIT: usize = 400;
/// Lines kept before the first error when the log does not fit.
const CONTEXT: usize = 100;
const LINE_CHARS: usize = 2000;

// gh prints the escapes of a log in caret notation: ^[[32m.
static CARET: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"\^\[\[[0-9;?]*[A-Za-z]").expect("valid"));
static STAMP: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"^\u{feff}?\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z ?").expect("valid")
});
static STRONG: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(concat!(
        r"##\[error\]|(?:^|[\s\[(])(?i:error)(\[[A-Z]?\d+\])?:|\b[A-Z][A-Za-z]*Error:",
        r"|\bERROR\b|\bERR!|(?i:^\s*npm error\b)",
        r"|\bFAILED\b|^\s*FAIL\b|panicked at|Traceback \(most recent call last\)|\bAssertionError\b",
        r"|^\s*fatal:|(?i:failed to compile|command .* exited with [1-9])",
    ))
    .expect("valid")
});
// The line GitHub adds to any failed step: only worth it if nothing else says more.
static WEAK: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)process completed with exit code [1-9]|exit(ed with)? (code|status) [1-9]")
        .expect("valid")
});

/// A line without its timestamp, escapes or controls.
pub fn line(text: &str) -> String {
    let text = STAMP.replace(text.trim_end_matches(['\r', '\n']), "");
    let text = clean(&CARET.replace_all(&text, ""), true).replace('\n', " ");
    text.chars().take(LINE_CHARS).collect()
}

/// Index of the line where the failure starts to show, if any.
pub fn first_error<'a>(lines: impl Iterator<Item = &'a str>) -> Option<usize> {
    let (mut weak, mut script) = (None, false);
    for (index, line) in lines.enumerate() {
        // GitHub echoes a step's script before running it: its text is not output.
        if line.starts_with("##[group]Run ") {
            script = true;
        } else if line.starts_with("##[endgroup]") {
            script = false;
        }
        if script {
            continue;
        }
        if line.starts_with("warning:") {
            continue;
        }
        if WEAK.is_match(line) {
            weak.get_or_insert(index);
        } else if STRONG.is_match(line) {
            return Some(index);
        }
    }
    weak
}

/// `lines`, `firstError` (an index into them), `total` and `truncated` from
/// (source, text) pairs: the window holds the first error, else the end.
pub fn view(all: Vec<(String, String)>) -> Value {
    let total = all.len();
    let error = first_error(all.iter().map(|(_, text)| text.as_str()));
    let latest = total.saturating_sub(LIMIT);
    let start = error.map_or(latest, |at| at.saturating_sub(CONTEXT).min(latest));
    let lines: Vec<Value> = all
        .into_iter()
        .skip(start)
        .take(LIMIT)
        .map(|(source, text)| json!({"source": source, "text": text}))
        .collect();
    json!({"lines": lines, "firstError": error.map(|at| at - start), "total": total,
           "truncated": total > LIMIT})
}
