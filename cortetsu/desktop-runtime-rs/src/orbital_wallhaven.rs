//! Wallhaven (INT-PERS-01) as an Orbital source: the public search API
//! (`wallhaven.cc/api/v1`), SFW only and without an account or API key, so no
//! secret is stored. `browse` emits the same `page`/`thumb`/`error` events as
//! the Workshop browser; `download` saves one wallpaper into the user's
//! wallpaper folder, where Orbital's catalog already looks.
//!
//! Wallhaven allows 45 API calls per minute; pages are cached for
//! `FRESH_SECS` and served stale when offline, thumbnails share the
//! Workshop's eviction policy under their own folder.

use crate::common::{self, Result};
use crate::orbital_workshop::{cache_read, cache_write, emit, evict, key};
use serde_json::{Value, json};
use std::fs;
use std::io::{self, Read, Write};
use std::path::{Path, PathBuf};
use std::time::Duration;

const FRESH_SECS: u64 = 30 * 60;
const MAX_JSON: u64 = 2 << 20;
const MAX_THUMB: u64 = 2 << 20;
const MAX_IMAGE: u64 = 60 << 20;
const THUMB_CACHE_BYTES: u64 = 128 << 20;
const SORTS: &[&str] = &[
    "relevance",
    "toplist",
    "date_added",
    "views",
    "favorites",
    "hot",
];

fn base() -> String {
    // Test servers only: a loopback base replaces the API host.
    std::env::var("CORTETSU_WALLHAVEN_BASE")
        .ok()
        .filter(|b| b.starts_with("http://127.0.0.1:"))
        .unwrap_or_else(|| "https://wallhaven.cc".into())
}
fn agent() -> ureq::Agent {
    ureq::AgentBuilder::new()
        .timeout_connect(Duration::from_secs(5))
        .timeout(Duration::from_secs(20))
        .user_agent("Cortetsu Orbital")
        // A redirect could leave the validated host.
        .redirects(0)
        .build()
}
fn get(url: &str, cap: u64) -> std::result::Result<Vec<u8>, (&'static str, String)> {
    let res = agent().get(url).call().map_err(|e| match e {
        ureq::Error::Status(429, _) => (
            "busy",
            "Wallhaven limita las consultas; reintenta en un minuto".to_string(),
        ),
        ureq::Error::Status(code, _) => ("http", format!("Wallhaven respondió {code}")),
        ureq::Error::Transport(t) => ("offline", t.to_string()),
    })?;
    let mut bytes = Vec::new();
    res.into_reader()
        .take(cap + 1)
        .read_to_end(&mut bytes)
        .map_err(|e| ("offline", e.to_string()))?;
    if bytes.len() as u64 > cap {
        return Err(("http", "la respuesta supera el límite de tamaño".into()));
    }
    Ok(bytes)
}

/// JPEG, PNG or WebP magic bytes.
fn is_image(bytes: &[u8]) -> bool {
    bytes.starts_with(&[0xFF, 0xD8, 0xFF])
        || bytes.starts_with(b"\x89PNG\r\n\x1a\n")
        || (bytes.len() >= 12 && &bytes[0..4] == b"RIFF" && &bytes[8..12] == b"WEBP")
}

/// Wallhaven ids are short lowercase alphanumerics.
fn valid_id(id: &str) -> bool {
    (4..=12).contains(&id.len())
        && id
            .bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit())
}
/// Only the image hosts Wallhaven documents; anything else is refused.
fn trusted_image(url: &str, host: &str) -> bool {
    url.strip_prefix(&format!("https://{host}/"))
        .is_some_and(|rest| {
            !rest.is_empty() && !rest.contains("..") && !rest.contains(char::is_whitespace)
        })
}

fn search_url(base: &str, search: &str, sort: &str, page: u64) -> String {
    let sort = if SORTS.contains(&sort) {
        sort
    } else {
        "relevance"
    };
    url::Url::parse_with_params(
        &format!("{base}/api/v1/search"),
        &[
            ("q", search),
            ("categories", "111"),
            ("purity", "100"),
            ("sorting", sort),
            ("order", "desc"),
            ("page", &page.max(1).to_string()),
        ],
    )
    .map(String::from)
    .unwrap_or_default()
}

/// One API result in the Workshop item shape the browser already draws.
fn item(raw: &Value) -> Option<Value> {
    let id = raw["id"].as_str().filter(|id| valid_id(id))?;
    let full = raw["path"]
        .as_str()
        .filter(|u| trusted_image(u, "w.wallhaven.cc"))?;
    let preview = raw["thumbs"]["large"]
        .as_str()
        .filter(|u| trusted_image(u, "th.wallhaven.cc"))?;
    Some(json!({
        "id": id,
        "title": raw["resolution"].as_str().unwrap_or(""),
        "resolution": raw["resolution"],
        "category": raw["category"],
        "fileSize": raw["file_size"].as_u64().unwrap_or(0),
        "fileType": raw["file_type"],
        "colors": raw["colors"],
        "pageUrl": format!("https://wallhaven.cc/w/{id}"),
        "fullUrl": full,
        "previewUrl": preview,
    }))
}

fn unreadable() -> (&'static str, String) {
    (
        "layout-changed",
        "Wallhaven devolvió datos ilegibles".into(),
    )
}

/// The search API's JSON reduced to the Workshop page shape.
fn parse_page(bytes: &[u8]) -> std::result::Result<Value, (&'static str, String)> {
    let raw: Value = serde_json::from_slice(bytes).map_err(|_| unreadable())?;
    let items: Vec<Value> = raw["data"]
        .as_array()
        .ok_or_else(unreadable)?
        .iter()
        .filter_map(item)
        .collect();
    Ok(json!({
        "items": items,
        "pages": raw["meta"]["last_page"].as_u64().unwrap_or(0),
        "total": raw["meta"]["total"].as_u64().unwrap_or(0),
    }))
}

fn cache_dir() -> PathBuf {
    common::cache().join("orbital-wallhaven")
}

fn browse(search: &str, sort: &str, page: u64, out: &mut impl Write) -> Result<()> {
    if search.chars().count() > 200 {
        emit(
            out,
            &json!({"event": "error", "code": "invalid", "message": "Búsqueda demasiado larga"}),
        )?;
        return Ok(());
    }
    let url = search_url(&base(), search.trim(), sort, page);
    let dir = cache_dir();
    let page_path = dir.join("pages").join(format!("{}.json", key(&url)));
    let cached = cache_read(&page_path);
    let fresh = cached
        .as_ref()
        .filter(|(_, age)| *age < FRESH_SECS)
        .map(|(v, _)| v.clone());
    let (mut doc, stale, warning) = match fresh {
        Some(v) => (v, false, Value::Null),
        None => match get(&url, MAX_JSON).and_then(|b| parse_page(&b)) {
            Ok(v) => {
                cache_write(&page_path, &v);
                (v, false, Value::Null)
            }
            Err((code, message)) => match cached {
                Some((v, _)) => (v, true, json!({"code": code, "message": message})),
                None => {
                    emit(
                        out,
                        &json!({"event": "error", "code": code, "message": message}),
                    )?;
                    return Ok(());
                }
            },
        },
    };
    let thumbs = dir.join("thumbs");
    let mut missing = Vec::new();
    for it in doc["items"].as_array_mut().into_iter().flatten() {
        let id = it["id"].as_str().unwrap_or("").to_string();
        let path = thumbs.join(format!("{id}.img"));
        let cached = path.is_file();
        it["thumbnail"] = json!(if cached {
            path.to_string_lossy().into_owned()
        } else {
            String::new()
        });
        if !cached {
            missing.push((
                id,
                it["previewUrl"].as_str().unwrap_or("").to_string(),
                path,
            ));
        }
    }
    doc["event"] = json!("page");
    doc["stale"] = json!(stale);
    doc["warning"] = warning;
    emit(out, &doc)?;
    if stale || missing.is_empty() {
        return Ok(());
    }
    let _ = fs::create_dir_all(&thumbs);
    // Sequential: 24 small images, well inside Wallhaven's limits.
    for (id, preview, path) in missing {
        if let Ok(bytes) = get(&preview, MAX_THUMB)
            && common::atomic(&path, &bytes, 0o600).is_ok()
        {
            emit(
                out,
                &json!({"event": "thumb", "id": id, "path": path.to_string_lossy()}),
            )?;
        }
    }
    evict(&thumbs, THUMB_CACHE_BYTES);
    Ok(())
}

/// Saves `wallhaven-<id>.<ext>` into `dir` (created if missing); an existing
/// file is reused, never overwritten.
fn download(id: &str, dir: &Path, out: &mut impl Write) -> Result<()> {
    let fail = |out: &mut dyn Write, code: &str, message: String| -> io::Result<()> {
        writeln!(
            out,
            "{}",
            json!({"event": "error", "code": code, "message": message})
        )?;
        out.flush()
    };
    if !valid_id(id) || !dir.is_absolute() {
        fail(out, "invalid", "Identificador o carpeta no válidos".into())?;
        return Ok(());
    }
    let info = match get(&format!("{}/api/v1/w/{id}", base()), MAX_JSON).and_then(|b| {
        serde_json::from_slice::<Value>(&b).map_err(|_| {
            (
                "layout-changed",
                "Wallhaven devolvió datos ilegibles".into(),
            )
        })
    }) {
        Ok(v) => v,
        Err((code, message)) => {
            fail(out, code, message)?;
            return Ok(());
        }
    };
    let data = &info["data"];
    if data["purity"].as_str() != Some("sfw") {
        fail(out, "invalid", "Solo se descargan fondos SFW".into())?;
        return Ok(());
    }
    let Some(full) = data["path"]
        .as_str()
        .filter(|u| trusted_image(u, "w.wallhaven.cc"))
    else {
        fail(
            out,
            "layout-changed",
            "Wallhaven no dio una imagen válida".into(),
        )?;
        return Ok(());
    };
    let ext = match full.rsplit('.').next() {
        Some(e @ ("jpg" | "jpeg" | "png" | "webp")) => e,
        _ => {
            fail(out, "invalid", "Formato de imagen no admitido".into())?;
            return Ok(());
        }
    };
    let target = dir.join(format!("wallhaven-{id}.{ext}"));
    if !target.is_file() {
        let bytes = match get(full, MAX_IMAGE) {
            Ok(b) => b,
            Err((code, message)) => {
                fail(out, code, message)?;
                return Ok(());
            }
        };
        if !is_image(&bytes) {
            fail(out, "invalid", "Wallhaven no devolvió una imagen".into())?;
            return Ok(());
        }
        fs::create_dir_all(dir)?;
        common::atomic(&target, &bytes, 0o644)?;
    }
    emit(
        out,
        &json!({"event": "downloaded", "id": id, "path": target.to_string_lossy()}),
    )?;
    Ok(())
}

fn flag<'a>(args: &'a [String], name: &str) -> Option<&'a str> {
    args.windows(2)
        .find(|w| w[0] == name)
        .map(|w| w[1].as_str())
}

pub fn main(args: &[String]) -> Result<i32> {
    let stdout = io::stdout();
    let mut out = stdout.lock();
    match args.first().map(String::as_str) {
        Some("browse") => {
            browse(
                flag(args, "--search").unwrap_or(""),
                flag(args, "--sort").unwrap_or("relevance"),
                flag(args, "--page").and_then(|p| p.parse().ok()).unwrap_or(1),
                &mut out,
            )?;
            Ok(0)
        }
        Some("download") => {
            let (Some(id), Some(dir)) = (args.get(1), flag(args, "--dir")) else {
                return Err("usage: cortetsu-orbital wallhaven download ID --dir ABSOLUTE_DIR".into());
            };
            download(id, Path::new(dir), &mut out)?;
            Ok(0)
        }
        _ => Err("usage: cortetsu-orbital wallhaven browse [--search T] [--sort S] [--page N] | download ID --dir DIR".into()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn page_parses_and_rejects_garbage() {
        let page = parse_page(br#"{"data":[],"meta":{"last_page":3,"total":70}}"#).unwrap();
        assert_eq!(page["pages"], 3);
        assert!(parse_page(b"<html>").is_err());
        assert!(parse_page(b"{}").is_err());
    }

    #[test]
    fn only_image_bytes_are_saved() {
        assert!(is_image(&[0xFF, 0xD8, 0xFF, 0xE0]));
        assert!(is_image(b"\x89PNG\r\n\x1a\nrest"));
        assert!(is_image(b"RIFF\0\0\0\0WEBPVP8 "));
        assert!(!is_image(b"<!DOCTYPE html>"));
    }

    #[test]
    fn ids_and_hosts_are_strict() {
        assert!(
            valid_id("gjxzk7") && !valid_id("../etc") && !valid_id("ABC123") && !valid_id("abc")
        );
        assert!(trusted_image(
            "https://w.wallhaven.cc/full/gj/wallhaven-gjxzk7.jpg",
            "w.wallhaven.cc"
        ));
        assert!(!trusted_image(
            "https://w.wallhaven.cc.evil/x.jpg",
            "w.wallhaven.cc"
        ));
        assert!(!trusted_image(
            "http://w.wallhaven.cc/x.jpg",
            "w.wallhaven.cc"
        ));
        assert!(!trusted_image(
            "https://w.wallhaven.cc/../x.jpg",
            "w.wallhaven.cc"
        ));
    }

    #[test]
    fn search_is_sfw_and_sort_is_whitelisted() {
        let url = search_url("https://wallhaven.cc", "a b&c", "nsfw", 0);
        assert!(
            url.contains("purity=100")
                && url.contains("sorting=relevance")
                && url.contains("page=1")
        );
        assert!(url.contains("q=a+b%26c"));
    }

    #[test]
    fn items_take_the_workshop_shape_and_drop_foreign_hosts() {
        let raw = json!({"id":"gjxzk7","path":"https://w.wallhaven.cc/full/gj/wallhaven-gjxzk7.jpg",
            "thumbs":{"large":"https://th.wallhaven.cc/lg/gj/gjxzk7.jpg"},"resolution":"4000x3000","file_size":10});
        let it = item(&raw).unwrap();
        assert_eq!(it["previewUrl"], "https://th.wallhaven.cc/lg/gj/gjxzk7.jpg");
        assert_eq!(it["fileSize"], 10);
        let mut bad = raw.clone();
        bad["path"] = json!("https://example.com/x.jpg");
        assert!(item(&bad).is_none());
    }
}
