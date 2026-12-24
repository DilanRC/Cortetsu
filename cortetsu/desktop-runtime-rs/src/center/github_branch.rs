//! «Empezar a trabajar» on an issue: a local branch in the user's checkout,
//! and the way back. Nothing is pushed and nothing is written on GitHub.
use super::{Fail, Outcome, Prepared, branch_name, exec, github};
use crate::common::{expand, home};
use serde_json::{Value, json};
use std::{
    collections::BTreeSet,
    fs,
    path::{Path, PathBuf},
};

const SLUG_CHARS: usize = 48;
/// Kept in the repository's config: what `start` did, so undo only removes
/// what it made. `git branch -D` drops the section with the branch.
const BASE: &str = "cortetsubase";
const PREVIOUS: &str = "cortetsuprevious";

/// A branch suffix from an issue title: ASCII, lowercase, dashes.
pub fn slug(title: &str) -> String {
    let mut out = String::new();
    for c in title.to_lowercase().chars() {
        let plain = match c {
            'á' | 'à' | 'ä' | 'â' | 'ã' | 'å' => "a",
            'é' | 'è' | 'ë' | 'ê' => "e",
            'í' | 'ì' | 'ï' | 'î' => "i",
            'ó' | 'ò' | 'ö' | 'ô' | 'õ' => "o",
            'ú' | 'ù' | 'ü' | 'û' => "u",
            'ñ' => "n",
            'ç' => "c",
            'ß' => "ss",
            // A decomposed accent belongs to the letter before it.
            '\u{300}'..='\u{36f}' => continue,
            c if c.is_ascii_alphanumeric() => {
                out.push(c);
                continue;
            }
            _ => {
                if !out.is_empty() && !out.ends_with('-') {
                    out.push('-');
                }
                continue;
            }
        };
        out.push_str(plain);
    }
    if out.len() > SLUG_CHARS {
        let cut = out[..=SLUG_CHARS].rfind('-').unwrap_or(SLUG_CHARS);
        out.truncate(cut);
    }
    out.trim_end_matches('-').to_owned()
}

fn branch_for(number: &str, title: &str) -> String {
    match slug(title).as_str() {
        "" => format!("{number}-issue"),
        slug => format!("{number}-{slug}"),
    }
}

/// `owner/name` of a github.com remote in any of its spellings.
fn remote_repo(url: &str) -> Option<String> {
    let url = url.trim().trim_end_matches('/');
    let url = url.strip_suffix(".git").unwrap_or(url);
    let rest = if let Some(rest) = url.strip_prefix("git@github.com:") {
        rest
    } else {
        let (scheme, rest) = url.split_once("://")?;
        let (host, path) = rest.split_once('/')?;
        let host = host.rsplit_once('@').map_or(host, |(_, host)| host);
        if !matches!(scheme, "https" | "ssh" | "git") || !host.eq_ignore_ascii_case("github.com") {
            return None;
        }
        path
    };
    Some(rest.to_lowercase())
}

struct Checkout {
    dir: String,
}
impl Checkout {
    /// The command's trimmed output, or None when it says no.
    fn ask(&self, args: &[&str]) -> Result<Option<String>, Fail> {
        let mut full = vec!["-C", self.dir.as_str()];
        full.extend(args);
        let out = exec("git", &full, &[], 60)?;
        Ok(out
            .status
            .success()
            .then(|| String::from_utf8_lossy(&out.stdout).trim().to_owned()))
    }
    fn run(&self, args: &[&str]) -> Result<(), Fail> {
        let mut full = vec!["-C", self.dir.as_str()];
        full.extend(args);
        let out = exec("git", &full, &[], 60)?;
        if out.status.success() {
            return Ok(());
        }
        let text = String::from_utf8_lossy(&out.stderr).to_lowercase();
        if args[0] == "fetch"
            && [
                "could not resolve",
                "unable to access",
                "network",
                "connection",
            ]
            .iter()
            .any(|n| text.contains(n))
        {
            return Err(Fail::new("offline", "git no pudo conectar con origin"));
        }
        // git's own words may carry a remote URL with credentials: not repeated.
        Err(Fail::new(
            "failed",
            format!("Falló «git {}» en {}", args.join(" "), self.dir),
        )
        .next(
            "Abrir una terminal",
            format!("terminal:cd {}", shell_words::quote(&self.dir)),
        ))
    }
    /// The checkout of `repo` at `path`, with nothing uncommitted.
    fn open(path: &str, repo: &str) -> Result<Self, Fail> {
        let dir = expand(path);
        let pick = |message: String| {
            Fail::new("failed", message).next("Elegir otra carpeta", "choose-path")
        };
        if !dir.is_absolute() || !dir.is_dir() {
            return Err(pick(format!(
                "{} no es una carpeta (usa una ruta absoluta)",
                dir.display()
            )));
        }
        let checkout = Checkout {
            dir: dir.to_string_lossy().into_owned(),
        };
        if checkout
            .ask(&["rev-parse", "--is-inside-work-tree"])?
            .as_deref()
            != Some("true")
        {
            return Err(pick(format!("{} no es un repositorio git", checkout.dir)));
        }
        if !checkout.points_at(repo)? {
            return Err(pick(format!(
                "El remoto origin de {} no es {repo}",
                checkout.dir
            )));
        }
        if checkout
            .ask(&["status", "--porcelain"])?
            .is_none_or(|s| !s.is_empty())
        {
            return Err(Fail::new(
                "failed",
                format!(
                    "{} tiene cambios sin guardar; haz commit o stash antes",
                    checkout.dir
                ),
            )
            .next(
                "Abrir una terminal",
                format!("terminal:cd {}", shell_words::quote(&checkout.dir)),
            ));
        }
        Ok(checkout)
    }
    /// Whether origin is `repo`, as written or after git's rewrites.
    fn points_at(&self, repo: &str) -> Result<bool, Fail> {
        let wanted = repo.to_lowercase();
        let raw = self.ask(&["config", "--get", "remote.origin.url"])?;
        let resolved = self.ask(&["remote", "get-url", "origin"])?;
        Ok([raw, resolved]
            .iter()
            .flatten()
            .any(|url| remote_repo(url).as_deref() == Some(&wanted)))
    }
    /// The current branch, or the commit when HEAD is detached.
    fn current(&self) -> Result<String, Fail> {
        match self.ask(&["symbolic-ref", "--quiet", "--short", "HEAD"])? {
            Some(branch) => Ok(branch),
            None => self
                .ask(&["rev-parse", "HEAD"])?
                .ok_or_else(|| Fail::new("failed", "El repositorio no tiene commits")),
        }
    }
    fn exists(&self, branch: &str) -> Result<bool, Fail> {
        Ok(self
            .ask(&[
                "rev-parse",
                "--verify",
                "--quiet",
                &format!("refs/heads/{branch}"),
            ])?
            .is_some())
    }
}

/// Where checkouts usually live, under the home folder.
const ROOTS: [&str; 7] = [
    "Documentos/GitHub",
    "GitHub",
    "Projects",
    "Proyectos",
    "src",
    "dev",
    "code",
];
const CLONES: usize = 20;
/// ponytail: folders looked at per call; raise it if a clone goes unnoticed.
const CANDIDATES: usize = 400;

/// The checkouts of `repo` on this machine. Only reads: no network, and none
/// of the git commands used runs a hook or a command of the repository.
pub fn clones(repo: String, extra: Vec<String>) -> Outcome {
    let mut candidates: Vec<PathBuf> = extra
        .iter()
        .map(|dir| expand(dir))
        .filter(|dir| dir.is_absolute() && dir.is_dir())
        .collect();
    for root in ROOTS {
        let Ok(entries) = fs::read_dir(home().join(root)) else {
            continue;
        };
        let mut children: Vec<PathBuf> = entries
            .flatten()
            .map(|e| e.path())
            .filter(|p| p.join(".git").exists())
            .collect();
        children.sort();
        candidates.extend(children);
    }
    let (mut found, mut seen) = (Vec::new(), BTreeSet::new());
    for dir in candidates.into_iter().take(CANDIDATES) {
        if found.len() == CLONES {
            break;
        }
        let checkout = Checkout {
            dir: dir.to_string_lossy().into_owned(),
        };
        let Some(top) = checkout.ask(&["rev-parse", "--show-toplevel"])? else {
            continue;
        };
        let real = fs::canonicalize(&top).unwrap_or_else(|_| PathBuf::from(&top));
        if !seen.insert(real) {
            continue;
        }
        let checkout = Checkout { dir: top };
        if !checkout.points_at(&repo)? {
            continue;
        }
        let branch = checkout.current()?;
        found.push(json!({"path": checkout.dir, "branch": branch}));
    }
    Ok(json!({"repo": repo, "clones": found}))
}

fn command_line(dir: &str, args: &[&str]) -> String {
    let words: Vec<_> = ["git", "-C", dir]
        .iter()
        .chain(args)
        .map(|w| shell_words::quote(w).into_owned())
        .collect();
    words.join(" ")
}

pub fn start(repo: String, number: String, path: &str) -> Result<Prepared, Fail> {
    let checkout = Checkout::open(path, &repo)?;
    let issue = github::get(&format!("repos/{repo}/issues/{number}"), &[])?;
    let title = issue["title"].as_str().ok_or_else(Fail::bad)?.to_owned();
    if issue.get("pull_request").is_some_and(|p| !p.is_null()) {
        return Err(Fail::new(
            "failed",
            format!("#{number} es un pull request, no un issue"),
        ));
    }
    let default = github::get(&format!("repos/{repo}"), &[])?["default_branch"]
        .as_str()
        .and_then(|b| branch_name(b).ok())
        .ok_or_else(Fail::bad)?;
    let branch = branch_for(&number, &title);
    let current = checkout.current()?;
    let exists = checkout.exists(&branch)?;
    let start_point = format!("origin/{default}");
    let steps: Vec<Vec<String>> = if current == branch {
        Vec::new()
    } else if exists {
        vec![vec!["switch".into(), branch.clone()]]
    } else {
        vec![
            vec!["fetch".into(), "origin".into(), default.clone()],
            vec![
                "switch".into(),
                "--create".into(),
                branch.clone(),
                "--no-track".into(),
                start_point.clone(),
            ],
        ]
    };
    let shown = steps
        .iter()
        .map(|args| {
            command_line(
                &checkout.dir,
                &args.iter().map(String::as_str).collect::<Vec<_>>(),
            )
        })
        .collect::<Vec<_>>();
    let undo = if exists {
        Value::Null
    } else {
        json!({"label": "Volver y borrar la rama", "args": ["github", "start-undo", repo, number, "--path", checkout.dir]})
    };
    let head = checkout.ask(&["rev-parse", "HEAD"])?;
    let state = json!({"title": title, "default": default, "current": current, "head": head, "exists": exists});
    Ok(Prepared {
        title: if current == branch {
            format!("Ya estás en la rama {branch}")
        } else if exists {
            format!("Cambiar a la rama {branch}")
        } else {
            format!("Crear la rama {branch} desde {start_point}")
        },
        account: github::account()?,
        target: format!("{repo}#{number} en {}", checkout.dir),
        steps: shown,
        undo,
        state,
        apply: Box::new(move || {
            for args in &steps {
                checkout.run(&args.iter().map(String::as_str).collect::<Vec<_>>())?;
            }
            if !exists && !steps.is_empty() {
                let base = checkout
                    .ask(&["rev-parse", "HEAD"])?
                    .ok_or_else(Fail::bad)?;
                checkout.run(&["config", &format!("branch.{branch}.{BASE}"), &base])?;
                checkout.run(&["config", &format!("branch.{branch}.{PREVIOUS}"), &current])?;
            }
            Ok(
                json!({"branch": branch, "path": checkout.dir, "created": !exists && !steps.is_empty(), "previous": current}),
            )
        }),
    })
}

/// The branch `start` made for this issue, with its base and where it came from.
/// Found by its own mark, so a retitled issue or no network change nothing.
fn started(checkout: &Checkout, number: &str) -> Result<(String, String, String), Fail> {
    let pattern = format!(r"^branch\.{number}-.*\.{BASE}$");
    let found = checkout
        .ask(&["config", "--get-regexp", &pattern])?
        .unwrap_or_default();
    for line in found.lines() {
        let Some((key, base)) = line.split_once(' ') else {
            continue;
        };
        let branch = key
            .strip_prefix("branch.")
            .and_then(|k| k.strip_suffix(&format!(".{BASE}")));
        let Some(branch) = branch.and_then(|b| branch_name(b).ok()) else {
            continue;
        };
        if !checkout.exists(&branch)? {
            continue;
        }
        let previous = checkout
            .ask(&["config", "--get", &format!("branch.{branch}.{PREVIOUS}")])?
            .and_then(|p| branch_name(&p).ok());
        if let Some(previous) = previous
            && base.bytes().all(|b| b.is_ascii_hexdigit())
        {
            return Ok((branch, base.to_owned(), previous));
        }
    }
    Err(Fail::new(
        "not_found",
        format!("No hay una rama creada desde Cortetsu para el issue #{number}"),
    ))
}

pub fn undo(repo: String, number: String, path: &str) -> Result<Prepared, Fail> {
    let checkout = Checkout::open(path, &repo)?;
    let (branch, base, previous) = started(&checkout, &number)?;
    let own: u64 = checkout
        .ask(&[
            "rev-list",
            "--count",
            &format!("{base}..refs/heads/{branch}"),
        ])?
        .and_then(|n| n.parse().ok())
        .ok_or_else(|| Fail::new("failed", "No se pudo contar los commits de la rama"))?;
    let delete = own == 0;
    let detached = !checkout.exists(&previous)?;
    let back: Vec<String> = if detached {
        vec!["switch".into(), "--detach".into(), previous.clone()]
    } else {
        vec!["switch".into(), previous.clone()]
    };
    let current = checkout.current()?;
    let mut steps = Vec::new();
    if current == branch {
        steps.push(command_line(
            &checkout.dir,
            &back.iter().map(String::as_str).collect::<Vec<_>>(),
        ));
    }
    if delete {
        steps.push(command_line(&checkout.dir, &["branch", "-D", &branch]));
    } else {
        steps.push(format!(
            "La rama {branch} se conserva: tiene {own} commit(s) propios"
        ));
    }
    let tip = checkout.ask(&["rev-parse", &format!("refs/heads/{branch}")])?;
    Ok(Prepared {
        title: if delete {
            format!("Deshacer la rama {branch}")
        } else {
            format!("Salir de la rama {branch}")
        },
        account: "local".into(),
        target: format!("{repo}#{number} en {}", checkout.dir),
        steps,
        undo: Value::Null,
        state: json!({"current": current, "tip": tip, "previous": previous, "own": own}),
        apply: Box::new(move || -> Outcome {
            if current == branch {
                checkout.run(&back.iter().map(String::as_str).collect::<Vec<_>>())?;
            }
            if delete {
                checkout.run(&["branch", "-D", &branch])?;
            }
            let now = checkout.current()?;
            Ok(
                json!({"branch": branch, "path": Path::new(&checkout.dir), "switchedTo": now, "deleted": delete}),
            )
        }),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_title_with_accents_becomes_a_branch() {
        assert_eq!(
            branch_for("7", "Añadir acentuación: ¿Ñandú & café?"),
            "7-anadir-acentuacion-nandu-cafe"
        );
        assert_eq!(branch_for("7", "Cafe\u{301} solo"), "7-cafe-solo");
        assert_eq!(branch_for("7", "¡¿…?! 日本"), "7-issue");
        assert_eq!(branch_for("7", "--force ../x"), "7-force-x");
        let long = slug(&"palabra ".repeat(20));
        assert!(
            long.len() <= SLUG_CHARS && long.ends_with("palabra"),
            "{long}"
        );
    }

    #[test]
    fn only_a_github_remote_names_a_repository() {
        for url in [
            "git@github.com:O/R.git",
            "https://github.com/o/r",
            "ssh://git@github.com/o/r.git/",
            "https://x:y@GitHub.com/o/r.git",
        ] {
            assert_eq!(remote_repo(url).as_deref(), Some("o/r"), "{url}");
        }
        for url in [
            "https://example.org/o/r.git",
            "file:///o/r",
            "git@gitlab.com:o/r",
        ] {
            assert_eq!(remote_repo(url), None, "{url}");
        }
    }
}
