//! Verb arguments and their validation, and the cleaning of third-party text.
use serde_json::{Value, json};
use std::collections::BTreeMap;

/// Arguments of one verb. A value that starts with `-` is accepted only where
/// it cannot reach a command line, so nothing the user or a remote item carries can turn into an option of gh,
/// vercel or git.
#[derive(Default)]
pub struct Args {
    positional: Vec<String>,
    flags: BTreeMap<String, String>,
}
impl Args {
    pub fn parse(raw: &[String], values: &[&str], switches: &[&str]) -> Result<Self, String> {
        let mut args = Args::default();
        let mut rest = raw.iter();
        while let Some(word) = rest.next() {
            if let Some(name) = word.strip_prefix("--") {
                let value = if switches.contains(&name) {
                    String::new()
                } else if values.contains(&name) {
                    rest.next()
                        // A coordinate west or south is a negative number; a
                        // text for Google goes in a JSON body, never to a CLI.
                        .filter(|v| {
                            !v.is_empty()
                                && (!v.starts_with('-')
                                    || matches!(name, "lat" | "lon") && v.parse::<f64>().is_ok()
                                    || matches!(
                                        name,
                                        "title" | "notes" | "description" | "location"
                                    ))
                        })
                        .ok_or_else(|| {
                            format!("--{name} necesita un valor que no empiece por «-»")
                        })?
                        .clone()
                } else {
                    return Err(format!("opción desconocida: --{name}"));
                };
                // `--in` may be given more than once; NUL cannot be part of
                // an argument.
                match args.flags.get_mut(name) {
                    Some(all) if name == "in" => {
                        all.push('\0');
                        all.push_str(&value);
                    }
                    _ => {
                        args.flags.insert(name.to_owned(), value);
                    }
                }
            } else if word.starts_with('-') || word.is_empty() {
                return Err(format!("argumento no admitido: «{word}»"));
            } else {
                args.positional.push(word.clone());
            }
        }
        Ok(args)
    }
    pub fn positional<const N: usize>(&self) -> Result<[&str; N], String> {
        let list: Vec<&str> = self.positional.iter().map(String::as_str).collect();
        list.try_into()
            .map_err(|_| format!("este verbo lleva {N} argumento(s)"))
    }
    pub fn get(&self, name: &str) -> Option<&str> {
        self.flags.get(name).map(String::as_str)
    }
    /// Every value of a repeatable option.
    pub fn all(&self, name: &str) -> Vec<String> {
        self.get(name)
            .map(|all| all.split('\0').map(str::to_owned).collect())
            .unwrap_or_default()
    }
    pub fn has(&self, name: &str) -> bool {
        self.flags.contains_key(name)
    }
    pub fn one_of(&self, name: &str, allowed: &[&str]) -> Result<Option<&str>, String> {
        match self.get(name) {
            Some(value) if !allowed.contains(&value) => {
                Err(format!("--{name} admite: {}", allowed.join(", ")))
            }
            value => Ok(value),
        }
    }
    pub fn fingerprint(&self) -> Value {
        json!({"positional": self.positional, "flags": self.flags})
    }
}

fn check(ok: bool, what: &str, value: &str) -> Result<String, String> {
    if ok {
        Ok(value.to_owned())
    } else {
        Err(format!("{what} no válido: «{}»", clean(value, false)))
    }
}
fn word(c: char) -> bool {
    c.is_ascii_alphanumeric() || "_.-".contains(c)
}
pub fn repo_name(value: &str) -> Result<String, String> {
    let ok = value.split_once('/').is_some_and(|(owner, name)| {
        [owner, name]
            .iter()
            .all(|part| !part.is_empty() && !part.starts_with('-') && part.chars().all(word))
    }) && !value.contains("..");
    check(ok, "repositorio (owner/nombre)", value)
}
pub fn number_id(value: &str) -> Result<String, String> {
    let ok = !value.is_empty() && value.len() <= 19 && value.bytes().all(|b| b.is_ascii_digit());
    check(ok, "número", value)
}
pub fn deployment_id(value: &str) -> Result<String, String> {
    let ok = value
        .strip_prefix("dpl_")
        .is_some_and(|id| !id.is_empty() && id.bytes().all(|b| b.is_ascii_alphanumeric()));
    check(ok, "despliegue (dpl_…)", value)
}
pub fn project_name(value: &str) -> Result<String, String> {
    let ok = !value.is_empty() && !value.starts_with('-') && value.chars().all(word);
    check(ok, "proyecto", value)
}
pub fn branch_name(value: &str) -> Result<String, String> {
    let ok = !value.is_empty()
        && !value.starts_with(['-', '/'])
        && !value.ends_with(['/', '.'])
        && !value.contains("..")
        && !value
            .chars()
            .any(|c| c.is_control() || c.is_whitespace() || "~^:?*[\\".contains(c));
    check(ok, "rama", value)
}

// Third-party text never carries terminal controls, escape sequences or
// direction overrides, neither into the table nor into the JSON.
pub fn clean(text: &str, multiline: bool) -> String {
    let mut out = String::with_capacity(text.len());
    let mut chars = text.chars().peekable();
    while let Some(c) = chars.next() {
        match c {
            '\u{1b}' => match chars.next() {
                // CSI ends at a letter or ~; OSC at BEL or ESC \.
                Some('[') => {
                    for c in chars.by_ref() {
                        if ('\u{40}'..='\u{7e}').contains(&c) {
                            break;
                        }
                    }
                }
                Some(']') => {
                    while let Some(c) = chars.next() {
                        if c == '\u{7}' || (c == '\u{1b}' && chars.next_if_eq(&'\\').is_some()) {
                            break;
                        }
                    }
                }
                _ => {}
            },
            '\n' | '\t' if multiline => out.push(c),
            '\n' | '\t' => out.push(' '),
            '\u{200e}' | '\u{200f}' | '\u{2028}' | '\u{2029}' | '\u{feff}' => {}
            '\u{202a}'..='\u{202e}' | '\u{2066}'..='\u{2069}' => {}
            c if c.is_control() => {}
            c => out.push(c),
        }
    }
    out
}
pub fn sanitize(value: &mut Value, key: &str) {
    match value {
        // Bodies keep their lines; a log line keeps its tabs.
        Value::String(text) => {
            *text = clean(
                text,
                matches!(
                    key,
                    "body" | "text" | "description" | "notes" | "details" | "diff"
                ),
            )
        }
        Value::Array(items) => items.iter_mut().for_each(|item| sanitize(item, key)),
        Value::Object(map) => map.iter_mut().for_each(|(k, v)| sanitize(v, k)),
        _ => {}
    }
}
