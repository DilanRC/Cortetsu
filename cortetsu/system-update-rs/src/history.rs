//! The update history, read from pacman's own log (world-readable, written
//! by libalpm for every transaction, whoever ran it: pacman, yay, Ajustes).
//!
//!   [2026-12-08T01:42:13-0600] [PACMAN] Running 'pacman -Syu'
//!   [2026-12-08T01:42:20-0600] [ALPM] transaction started
//!   [2026-12-08T01:42:21-0600] [ALPM] upgraded bash (5.3-1 -> 5.3-2)
//!   [2026-12-08T01:42:30-0600] [ALPM] transaction completed
//!
//! A transaction that another one follows before it ends was interrupted;
//! the last one, still open, is reported as such ("open").
//!
//! snap-pac's hooks leave the number of the snapper snapshot they take there
//! too, right before and right after the transaction; no root is needed to know
//! where to go back to:
//!
//!   [2026-12-08T01:42:19-0600] [ALPM] running '05-snap-pac-pre.hook'...
//!   [2026-12-08T01:42:20-0600] [ALPM-SCRIPTLET] ==> root: 593

use crate::progress::needs_reboot;
use serde_json::{Value, json};

/// The command that started the next transaction: `[PACMAN] Running '…'`
/// or the line Ajustes writes before its own.
pub const CORTETSU_PREFIX: &str = "CORTETSU";
pub const CORTETSU_RUNNING: &str = "Running Cortetsu system upgrade (Ajustes)";

#[derive(Debug, Default, PartialEq)]
pub struct Transaction {
    pub started: String,
    pub finished: String,
    pub command: String,
    /// completed | failed | interrupted | open
    pub result: &'static str,
    /// (operation, name, from, to); from or to is "" when it does not apply.
    pub changes: Vec<(&'static str, String, String, String)>,
    /// The snapshots of the system before and after it, 0 without one.
    pub before: u32,
    pub after: u32,
    /// Configuration files whose new version was left beside the user's.
    pub pacnew: Vec<String>,
}

/// "==> root: 593", from snap-pac: `root` is the snapper configuration of /.
fn snapshot(message: &str) -> Option<u32> {
    message.strip_prefix("==> root: ")?.trim().parse().ok()
}

/// "[time] [source] message" -> (time, source, message).
fn split(line: &str) -> Option<(&str, &str, &str)> {
    let rest = line.strip_prefix('[')?;
    let (time, rest) = rest.split_once("] [")?;
    let (source, message) = rest.split_once("] ")?;
    Some((time, source, message.trim_end()))
}

/// "bash (5.3-1 -> 5.3-2)" or "bash (5.3-1)".
fn change(op: &'static str, rest: &str) -> Option<(&'static str, String, String, String)> {
    let (name, versions) = rest.split_once(" (")?;
    let versions = versions.strip_suffix(')')?;
    let (from, to) = match (op, versions.split_once(" -> ")) {
        (_, Some((a, b))) => (a, b),
        ("removed", None) => (versions, ""),
        (_, None) => ("", versions),
    };
    Some((op, name.to_string(), from.to_string(), to.to_string()))
}

/// The end of the log: at most `limit` bytes, from the first whole line.
/// 50 transactions fit many times over; a transaction cut at the start has
/// no "transaction started" and is left out by `parse`.
pub fn tail(bytes: &[u8], limit: usize) -> String {
    if bytes.len() <= limit {
        return String::from_utf8_lossy(bytes).into_owned();
    }
    // The byte before the cut says whether the kept part starts a line.
    let at = bytes.len() - limit;
    let cut = &bytes[at..];
    let start = if bytes[at - 1] == b'\n' {
        0
    } else {
        cut.iter()
            .position(|&b| b == b'\n')
            .map_or(cut.len(), |i| i + 1)
    };
    String::from_utf8_lossy(&cut[start..]).into_owned()
}

/// The end of pacman's log, read by seeking (the file only grows): one byte
/// more than kept, so `tail` knows whether the kept part starts a line.
pub fn read_tail(path: &std::path::Path, limit: u64) -> std::io::Result<String> {
    use std::io::{Read, Seek, SeekFrom};
    let mut file = std::fs::File::open(path)?;
    let len = file.metadata()?.len();
    file.seek(SeekFrom::Start(len.saturating_sub(limit + 1)))?;
    let mut bytes = Vec::new();
    file.read_to_end(&mut bytes)?;
    Ok(tail(&bytes, limit as usize))
}

pub fn parse(text: &str) -> Vec<Transaction> {
    let mut done = Vec::new();
    let mut open: Option<Transaction> = None;
    let mut command = String::new();
    // The snapshot of a transaction that has not started.
    let mut before = 0;
    // The snap-pac hook now running: the text of a hook is only text.
    let mut hook = "";
    for (time, source, message) in text.lines().filter_map(split) {
        if source != "ALPM-SCRIPTLET" {
            hook = match (source, message) {
                ("ALPM", m) if m.contains("snap-pac-pre.hook") => "pre",
                ("ALPM", m) if m.contains("snap-pac-post.hook") => "post",
                _ => "",
            };
        }
        match (source, message) {
            ("ALPM-SCRIPTLET", m) => match (hook, snapshot(m)) {
                ("pre", Some(number)) => before = number,
                ("post", Some(number)) => {
                    if let Some(t) = done.last_mut().filter(|t: &&mut Transaction| t.after == 0) {
                        t.after = number;
                    }
                }
                _ => {}
            },
            ("PACMAN", m) if m.starts_with("Running '") => {
                command = m
                    .trim_start_matches("Running '")
                    .trim_end_matches('\'')
                    .to_string();
                before = 0;
            }
            (CORTETSU_PREFIX, m) if m == CORTETSU_RUNNING => command = "Ajustes".to_string(),
            ("ALPM", "transaction started") => {
                if let Some(mut t) = open.take() {
                    t.result = "interrupted";
                    done.push(t);
                }
                open = Some(Transaction {
                    started: time.to_string(),
                    command: std::mem::take(&mut command),
                    before: std::mem::take(&mut before),
                    result: "open",
                    ..Default::default()
                });
            }
            (
                "ALPM",
                "transaction completed" | "transaction failed" | "transaction interrupted",
            ) => {
                if let Some(mut t) = open.take() {
                    t.finished = time.to_string();
                    t.result = match message {
                        "transaction completed" => "completed",
                        "transaction failed" => "failed",
                        _ => "interrupted",
                    };
                    done.push(t);
                }
            }
            ("ALPM", m) => {
                let parsed = [
                    ("upgraded ", "upgraded"),
                    ("downgraded ", "downgraded"),
                    ("installed ", "installed"),
                    ("reinstalled ", "reinstalled"),
                    ("removed ", "removed"),
                ]
                .into_iter()
                .find_map(|(prefix, op)| m.strip_prefix(prefix).and_then(|rest| change(op, rest)));
                let kept = m
                    .strip_prefix("warning: ")
                    .and_then(|rest| rest.split_once(" installed as "))
                    .filter(|(_, new)| new.ends_with(".pacnew"));
                if let Some(t) = open.as_mut() {
                    t.changes.extend(parsed);
                    t.pacnew.extend(kept.map(|(_, new)| new.to_string()));
                }
            }
            _ => {}
        }
    }
    done.extend(open);
    done
}

/// The newest `limit` transactions that changed something or failed,
/// newest first, and the .pacnew files `exists` still finds.
pub fn to_json(transactions: Vec<Transaction>, limit: usize, exists: fn(&str) -> bool) -> Value {
    let mut pacnew: Vec<String> = transactions
        .iter()
        .flat_map(|t| t.pacnew.iter().cloned())
        .collect();
    pacnew.sort();
    pacnew.dedup();
    pacnew.retain(|path| exists(path));
    let list: Vec<Value> = transactions
        .into_iter()
        .rev()
        .filter(|t| !t.changes.is_empty() || t.result != "completed")
        .take(limit)
        .map(|t| {
            json!({
                "started": t.started, "finished": t.finished, "command": t.command, "result": t.result,
                "before": t.before, "after": t.after,
                "reboot": t.changes.iter().filter(|c| c.0 != "removed" && needs_reboot(&c.1)).map(|c| &c.1).collect::<Vec<_>>(),
                "changes": t.changes.iter().map(|(op, name, from, to)|
                    json!({"op": op, "name": name, "from": from, "to": to})).collect::<Vec<_>>(),
            })
        })
        .collect();
    json!({"transactions": list, "pacnew": pacnew, "error": ""})
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tail_keeps_whole_lines_at_every_boundary() {
        assert_eq!(tail(b"ab\ncd\n", 6), "ab\ncd\n");
        assert_eq!(tail(b"ab\ncd\n", 3), "cd\n");
        assert_eq!(tail(b"ab\ncd\n", 4), "cd\n");
        assert_eq!(tail(b"ab\ncd\n", 2), "");
    }

    const LOG: &str = "\
[2026-12-01T10:00:00-0600] [PACMAN] Running 'pacman -Syu'
[2026-12-01T10:00:01-0600] [PACMAN] synchronizing package lists
[2026-12-01T10:00:05-0600] [ALPM] transaction started
[2026-12-01T10:00:06-0600] [ALPM] upgraded bash (5.3-1 -> 5.3-2)
[2026-12-01T10:00:06-0600] [ALPM-SCRIPTLET] some output (not a change)
[2026-12-01T10:00:07-0600] [ALPM] installed foo-bar (1.0-1)
[2026-12-01T10:00:07-0600] [ALPM] removed old (0.9-1)
[2026-12-01T10:00:08-0600] [ALPM] running '30-systemd-daemon-reload.hook'...
[2026-12-01T10:00:09-0600] [ALPM] transaction completed
[2026-12-02T09:00:00-0600] [PACMAN] Running 'pacman -S nothing'
[2026-12-02T09:00:01-0600] [ALPM] transaction started
[2026-12-02T09:00:02-0600] [ALPM] transaction completed
[2026-12-03T09:00:00-0600] [CORTETSU] Running Cortetsu system upgrade (Ajustes)
[2026-12-03T09:00:01-0600] [ALPM] transaction started
[2026-12-03T09:00:02-0600] [ALPM] downgraded mesa (2:26.1-1 -> 1:26.0-1)
[2026-12-03T09:10:00-0600] [ALPM] transaction started
[2026-12-03T09:10:01-0600] [ALPM] reinstalled zsh (5.9-5)
[2026-12-03T09:10:02-0600] [ALPM] transaction failed
garbage line
[2026-12-03T20:00:00-0600] [ALPM] transaction started
[2026-12-03T20:00:01-0600] [ALPM] upgraded git (2.50-1 -> 2.51-1)
[2026-12-03T20:00:02-0600] [ALPM] transaction interrupted
[2026-12-04T09:10:01-0600] [ALPM] transaction started
[2026-12-04T09:10:02-0600] [ALPM] upgraded vim (9.1-1 -> 9.1-2)
";

    #[test]
    fn groups_changes_by_transaction_and_names_the_command() {
        let t = parse(LOG);
        assert_eq!(t.len(), 6);
        assert_eq!(t[0].command, "pacman -Syu");
        assert_eq!(t[0].result, "completed");
        assert_eq!(t[0].finished, "2026-12-01T10:00:09-0600");
        assert_eq!(
            t[0].changes,
            [
                ("upgraded", "bash".into(), "5.3-1".into(), "5.3-2".into()),
                ("installed", "foo-bar".into(), "".into(), "1.0-1".into()),
                ("removed", "old".into(), "0.9-1".into(), "".into()),
            ]
        );
        assert_eq!(t[2].command, "Ajustes");
        assert_eq!(t[2].result, "interrupted");
        assert_eq!(
            t[2].changes[0],
            (
                "downgraded",
                "mesa".into(),
                "2:26.1-1".into(),
                "1:26.0-1".into()
            )
        );
        assert_eq!(
            t[3].command, "",
            "a command is used by one transaction only"
        );
        assert_eq!(t[3].result, "failed");
        assert_eq!(
            t[4].result, "interrupted",
            "libalpm writes 'transaction interrupted'"
        );
        assert_eq!(t[4].finished, "2026-12-03T20:00:02-0600");
        assert_eq!(t[5].result, "open");
    }

    #[test]
    fn says_where_to_go_back_to_and_what_was_left() {
        let t = parse(
            "\
[2026-12-01T10:00:00-0600] [PACMAN] Running 'pacman -S given-up'
[2026-12-01T10:00:01-0600] [ALPM] running '05-snap-pac-pre.hook'...
[2026-12-01T10:00:01-0600] [ALPM-SCRIPTLET] ==> root: 590
[2026-12-01T11:00:00-0600] [PACMAN] Running 'pacman -S without-snap-pac'
[2026-12-01T11:00:01-0600] [ALPM] transaction started
[2026-12-01T11:00:02-0600] [ALPM] installed foo (1-1)
[2026-12-01T11:00:02-0600] [ALPM-SCRIPTLET] ==> root: 666
[2026-12-01T11:00:03-0600] [ALPM] transaction completed
[2026-12-02T10:00:00-0600] [PACMAN] Running 'pacman -Syu'
[2026-12-02T10:00:01-0600] [ALPM] running '05-snap-pac-pre.hook'...
[2026-12-02T10:00:01-0600] [ALPM-SCRIPTLET] ==> root: 593
[2026-12-02T10:00:01-0600] [ALPM-SCRIPTLET] ==> home: 12
[2026-12-02T10:00:02-0600] [ALPM] transaction started
[2026-12-02T10:00:03-0600] [ALPM] upgraded linux-cachyos (1-1 -> 2-1)
[2026-12-02T10:00:03-0600] [ALPM] warning: /etc/a.conf installed as /etc/a.conf.pacnew
[2026-12-02T10:00:03-0600] [ALPM] warning: /etc/b.conf installed as /etc/b.conf.pacnew
[2026-12-02T10:00:04-0600] [ALPM] transaction completed
[2026-12-02T10:00:05-0600] [ALPM] running 'zz-snap-pac-post.hook'...
[2026-12-02T10:00:06-0600] [ALPM-SCRIPTLET] ==> root: 594
",
        );
        let numbers: Vec<_> = t.iter().map(|t| (t.before, t.after)).collect();
        assert_eq!(numbers, [(0, 0), (593, 594)]);
        let value = to_json(t, 5, |path| path == "/etc/b.conf.pacnew");
        assert_eq!(
            value["pacnew"],
            json!(["/etc/b.conf.pacnew"]),
            "a merged one is gone"
        );
        assert_eq!(value["transactions"][0]["reboot"], json!(["linux-cachyos"]));
        assert_eq!(value["transactions"][0]["before"], 593);
        assert_eq!(value["transactions"][1]["reboot"], json!([]));
    }

    #[test]
    fn tail_starts_at_a_whole_line_and_drops_a_cut_transaction() {
        let text = tail(LOG.as_bytes(), LOG.len() - 30);
        assert!(text.starts_with('['), "{text}");
        let t = parse(&text);
        assert_eq!(
            t[0].command, "",
            "the first transaction lost its Running line"
        );
        assert_eq!(tail(b"abc", 10), "abc");
        let cut = parse(&tail(LOG.as_bytes(), 120));
        assert!(cut.iter().all(|t| !t.started.is_empty()));
    }

    #[test]
    fn json_is_newest_first_and_skips_empty_completed_ones() {
        let value = to_json(parse(LOG), 3, |_| true);
        let list = value["transactions"].as_array().unwrap();
        let results: Vec<_> = list.iter().map(|t| t["result"].as_str().unwrap()).collect();
        assert_eq!(results, ["open", "interrupted", "failed"]);
        assert_eq!(list[0]["changes"][0]["name"], "vim");
        let all = to_json(parse(LOG), 50, |_| true);
        assert_eq!(
            all["transactions"].as_array().unwrap().len(),
            5,
            "the empty 'pacman -S' one is left out"
        );
    }
}
