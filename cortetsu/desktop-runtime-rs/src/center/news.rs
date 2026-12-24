//! Arch news through `cortetsu-arch-news`, and which installed packages each
//! item names.
use super::{Args, Fail, Outcome, Task, array, helper, installed};
use serde_json::{Value, json};
use std::collections::BTreeSet;

const SUMMARY_CHARS: usize = 200;
const BODY_CHARS: usize = 8000;
/// Words of a quoted command that are the command, not what it is about.
const COMMANDS: [&str; 4] = ["pacman", "sudo", "systemctl", "yay"];

fn failure(text: &str) -> Fail {
    if text.contains("limita") {
        Fail::new("rate_limited", text)
    } else if text.contains("descargar") {
        Fail::new("offline", "Sin conexión con archlinux.org")
    } else if let Some(tool) = ["jq", "xmllint"]
        .iter()
        .find(|t| text.starts_with(&format!("Falta {t}")))
    {
        let package = if *tool == "jq" { "jq" } else { "libxml2" };
        Fail::new("missing_tool", text).next("Instalar", format!("install:{package}"))
    } else {
        Fail::bad()
    }
}

fn entity(name: &str) -> Option<char> {
    Some(match name {
        "amp" => '&',
        "lt" => '<',
        "gt" => '>',
        "quot" => '"',
        "apos" | "#39" => '\'',
        "nbsp" => ' ',
        _ => {
            let code = name.strip_prefix('#')?;
            let number = match code.strip_prefix(['x', 'X']) {
                Some(hex) => u32::from_str_radix(hex, 16).ok()?,
                None => code.parse().ok()?,
            };
            char::from_u32(number)?
        }
    })
}

/// The feed's HTML as plain paragraphs, and what it quotes as code.
fn plain(html: &str) -> (String, Vec<String>) {
    let (mut text, mut code, mut quoted) = (String::new(), Vec::new(), None::<usize>);
    let mut rest = html;
    while !rest.is_empty() {
        let at = rest.find(['<', '&']).unwrap_or(rest.len());
        text.push_str(&rest[..at]);
        rest = &rest[at..];
        if let Some(tag) = rest.strip_prefix('<') {
            let Some((tag, after)) = tag.split_once('>') else {
                break;
            };
            let closing = tag.starts_with('/');
            let name = tag
                .trim_start_matches('/')
                .split([' ', '/'])
                .next()
                .unwrap_or("")
                .to_ascii_lowercase();
            match name.as_str() {
                "code" if !closing => quoted = Some(text.len()),
                "code" => {
                    if let Some(from) = quoted.take() {
                        code.push(text[from..].to_owned());
                    }
                }
                "br" => text.push('\n'),
                "li" if !closing => text.push_str("\n- "),
                "p" | "pre" | "ul" | "ol" if closing => text.push_str("\n\n"),
                _ => {}
            }
            rest = after;
        } else if let Some(tail) = rest.strip_prefix('&') {
            match tail
                .split_once(';')
                .and_then(|(name, after)| Some((entity(name)?, after)))
            {
                Some((c, after)) => {
                    text.push(c);
                    rest = after;
                }
                None => {
                    text.push('&');
                    rest = tail;
                }
            }
        }
    }
    let mut lines: Vec<&str> = text.lines().map(str::trim_end).collect();
    lines.dedup_by(|a, b| a.is_empty() && b.is_empty());
    (lines.join("\n").trim().to_owned(), code)
}

fn words(text: &str) -> impl Iterator<Item = &str> {
    text.split(|c: char| !(c.is_alphanumeric() || "@._+-".contains(c)))
        .map(|w| w.trim_matches(['.', '-']))
        .filter(|w| !w.is_empty())
}

/// Installed packages the item names. Many package names are plain words
/// ("which", "make", "file"), so in running text only one with a digit or a
/// dash counts; the title and quoted code count whole.
fn named(title: &str, body: &str, code: &[String], local: &BTreeSet<&str>) -> Vec<String> {
    let plain_word = words(body).filter(|w| w.contains(|c: char| c == '-' || c.is_ascii_digit()));
    let quoted = code
        .iter()
        .flat_map(|c| words(c))
        .filter(|w| !COMMANDS.contains(w));
    let found: BTreeSet<&str> = words(title)
        .chain(quoted)
        .chain(plain_word)
        .filter(|w| local.contains(w))
        .collect();
    found.into_iter().map(str::to_owned).collect()
}

pub fn items() -> Outcome {
    let feed = helper("cortetsu-arch-news", &["--body"], 45)?;
    if let Some(error) = feed["error"].as_str().filter(|e| !e.is_empty()) {
        return Err(failure(error));
    }
    let local = installed("-Q")?;
    let local: BTreeSet<&str> = local.keys().map(String::as_str).collect();
    let items: Vec<Value> = array(&feed["news"])?
        .iter()
        .map(|item| {
            let title = item["title"].as_str().ok_or_else(Fail::bad)?;
            let url = item["link"].as_str().ok_or_else(Fail::bad)?;
            let (body, code) = plain(item["body"].as_str().unwrap_or(""));
            let flat = body.split_whitespace().collect::<Vec<_>>().join(" ");
            let mut summary: String = flat.chars().take(SUMMARY_CHARS).collect();
            if summary.len() < flat.len() {
                summary.push('…');
            }
            Ok(json!({
                "title": title, "url": url, "published": item["date"], "summary": summary,
                "packages": named(title, &body, &code, &local),
                "body": body.chars().take(BODY_CHARS).collect::<String>(),
                "recent": item["unread"] == true,
                "ref": {"section": "news", "view": "item", "url": url},
            }))
        })
        .collect::<Result<_, Fail>>()?;
    Ok(json!({"items": items}))
}

pub fn task(verb: &str, args: &Args) -> Result<Task, String> {
    args.positional::<0>()?;
    match verb {
        "list" => Ok(Task::read(items)),
        _ => Err(format!("verbo de news desconocido: «{verb}»")),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_news_body_is_text_and_names_only_what_it_means() {
        let (body, code) = plain(
            "<p>Please make sure which file &amp; run <code>pacman -Qi gcc-libs</code>.</p>\n<ul><li>lib32-x &#8594; y</li></ul>",
        );
        assert_eq!(
            body,
            "Please make sure which file & run pacman -Qi gcc-libs.\n\n\n- lib32-x → y"
                .replace("\n\n\n", "\n\n")
        );
        let local = [
            "make", "which", "file", "pacman", "gcc-libs", "lib32-x", "vim",
        ]
        .into_iter()
        .collect();
        assert_eq!(
            named("vim changes", &body, &code, &local),
            ["gcc-libs", "lib32-x", "vim"]
        );
        assert_eq!(plain("a < b").0, "a");
        assert_eq!(plain("R&D &nope; x").0, "R&D &nope; x");
    }
}
