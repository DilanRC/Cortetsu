//! Public Steam Workshop catalog for Wallpaper Engine (app 431960), without
//! a Steam account or Web API key.
//!
//! Browse: the public page `steamcommunity.com/workshop/browse/` gives the
//! item ids of one page (30, in Steam's order) and the total; details come
//! from `ISteamRemoteStorage/GetPublishedFileDetails`, which needs no key.
//! Subscribing and downloading stay with the official Steam client
//! (`steam://url/CommunityFilePage/<id>`): Wallpaper Engine's licence ties
//! items to the account that owns it, so Cortetsu never logs in. `status`
//! reports what Steam left on disk, measured, never estimated.
//!
//! Everything is cached under `$XDG_CACHE_HOME/cortetsu/orbital-workshop`:
//! pages and details for `FRESH_SECS` (served stale when offline) and
//! thumbnails up to `THUMB_CACHE_BYTES`, oldest evicted first.

use crate::common::{self, Result};
use regex::Regex;
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::collections::BTreeMap;
use std::fs;
use std::io::{self, Read, Write};
use std::path::{Path, PathBuf};
use std::sync::OnceLock;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

const APP_ID: &str = "431960";
const PAGE_SIZE: usize = 30;
/// Steam's public browse page stops at 1000 pages per query.
const MAX_PAGES: u64 = 1000;
const FRESH_SECS: u64 = 30 * 60;
const MAX_HTML: u64 = 4 << 20;
const MAX_JSON: u64 = 2 << 20;
const MAX_THUMB: u64 = 3 << 20;
const THUMB_CACHE_BYTES: u64 = 256 << 20;
const MAX_SEARCH: usize = 200;
const MAX_TAGS: usize = 24;

pub const SORTS: &[&str] = &[
    "trend",
    "toprated",
    "mostrecent",
    "lastupdated",
    "totaluniquesubscribers",
    "textsearch",
];

#[derive(Debug, Clone, PartialEq, Default)]
pub struct Query {
    pub search: String,
    pub sort: String,
    pub days: u32,
    pub page: u64,
    pub required: Vec<String>,
    pub excluded: Vec<String>,
}

/// Typed failure shown by the QML: `offline`, `busy`, `layout-changed`,
/// `http`, `invalid`.
#[derive(Debug)]
pub struct WorkshopError {
    pub code: &'static str,
    pub message: String,
}
impl std::fmt::Display for WorkshopError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}: {}", self.code, self.message)
    }
}
impl std::error::Error for WorkshopError {}
fn fail(code: &'static str, message: impl Into<String>) -> WorkshopError {
    WorkshopError {
        code,
        message: message.into(),
    }
}

fn valid_text(text: &str, max: usize) -> bool {
    text.chars().count() <= max && !text.chars().any(char::is_control)
}

impl Query {
    pub fn validate(&self) -> std::result::Result<(), WorkshopError> {
        if !SORTS.contains(&self.sort.as_str()) {
            return Err(fail("invalid", format!("unknown sort {}", self.sort)));
        }
        if !(1..=MAX_PAGES).contains(&self.page) {
            return Err(fail("invalid", "page must be between 1 and 1000"));
        }
        if !valid_text(&self.search, MAX_SEARCH) {
            return Err(fail(
                "invalid",
                "search text is too long or has control characters",
            ));
        }
        if self.required.len() + self.excluded.len() > MAX_TAGS
            || self
                .required
                .iter()
                .chain(&self.excluded)
                .any(|t| t.is_empty() || !valid_text(t, 40))
        {
            return Err(fail("invalid", "invalid tag filter"));
        }
        Ok(())
    }

    pub fn url(&self, base: &str) -> String {
        let mut params: Vec<(&str, String)> = vec![
            ("appid", APP_ID.into()),
            ("section", "readytouseitems".into()),
            ("browsesort", self.sort.clone()),
            ("actualsort", self.sort.clone()),
            ("p", self.page.to_string()),
            ("numperpage", PAGE_SIZE.to_string()),
            ("l", "english".into()),
        ];
        if self.sort == "trend" {
            params.push(("days", self.days.clamp(1, 365).to_string()));
        }
        if !self.search.trim().is_empty() {
            params.push(("searchtext", self.search.trim().into()));
        }
        for tag in &self.required {
            params.push(("requiredtags[]", tag.clone()));
        }
        for tag in self.excluded.iter().filter(|t| !self.required.contains(t)) {
            params.push(("excludedtags[]", tag.clone()));
        }
        let query: String = url::form_urlencoded::Serializer::new(String::new())
            .extend_pairs(params.iter().map(|(k, v)| (*k, v.as_str())))
            .finish();
        format!("{base}/workshop/browse/?{query}")
    }
}

/// Item ids of a browse page, in Steam's order, without repeats.
pub fn page_ids(html: &str) -> Vec<String> {
    static RE: OnceLock<Regex> = OnceLock::new();
    let re = RE.get_or_init(|| Regex::new(r"filedetails/\?id=(\d{1,20})").unwrap());
    let mut ids: Vec<String> = Vec::new();
    for cap in re.captures_iter(html) {
        let id = cap[1].to_string();
        if !ids.contains(&id) {
            ids.push(id);
        }
        if ids.len() == PAGE_SIZE {
            break;
        }
    }
    ids
}

/// "1,226,910 entries matching filters" → 1226910.
pub fn page_total(html: &str) -> Option<u64> {
    static RE: OnceLock<Regex> = OnceLock::new();
    let re = RE.get_or_init(|| Regex::new(r"([\d,\.]+) entries matching").unwrap());
    re.captures(html)?[1]
        .chars()
        .filter(char::is_ascii_digit)
        .collect::<String>()
        .parse()
        .ok()
}

/// Steam answers an overloaded browse with an error page, not a status.
fn page_busy(html: &str) -> bool {
    html.contains("too many requests") || html.contains("The server is busy")
}

/// What the renderer can do with an item, decided from its Workshop type
/// tag before anything is downloaded. Scenes are only probable: the
/// supervisor inspects the installed project before applying it.
pub fn compatibility(kind: &str) -> (&'static str, &'static str) {
    match kind {
        "video" => (
            "supported",
            "Vídeo: lo reproduce linux-wallpaperengine con libmpv",
        ),
        "scene" => (
            "probable",
            "Escena: se comprueba el proyecto instalado antes de aplicarlo",
        ),
        "web" => (
            "unsupported",
            "Web: bloqueado, el motor ejecuta Chromium sin sandbox",
        ),
        "application" => ("unsupported", "Aplicación de Windows: no se puede ejecutar"),
        "preset" => (
            "unsupported",
            "Preajuste: necesita la escena de la que depende",
        ),
        _ => ("unknown", "Tipo no declarado por el autor"),
    }
}

pub fn item(detail: &Value) -> Option<Value> {
    if detail["result"].as_i64() != Some(1) || detail["consumer_app_id"].as_i64() != Some(431960) {
        return None;
    }
    let id = detail["publishedfileid"].as_str()?.to_string();
    if !id.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    let tags: Vec<String> = detail["tags"]
        .as_array()
        .map(|a| {
            a.iter()
                .filter_map(|t| t["tag"].as_str().map(str::to_string))
                .collect()
        })
        .unwrap_or_default();
    let kind = ["Scene", "Video", "Web", "Application", "Preset"]
        .iter()
        .find(|k| tags.iter().any(|t| t == *k))
        .map(|k| k.to_lowercase())
        .unwrap_or_default();
    let (compat, reason) = compatibility(&kind);
    let preview = detail["preview_url"]
        .as_str()
        .filter(|u| u.starts_with("https://"))
        .unwrap_or("");
    let description: String = detail["description"]
        .as_str()
        .unwrap_or("")
        .chars()
        .take(600)
        .collect();
    let number = |key: &str| -> u64 {
        detail[key]
            .as_u64()
            .or_else(|| detail[key].as_str().and_then(|s| s.parse().ok()))
            .unwrap_or(0)
    };
    Some(json!({
        "id": id,
        "title": detail["title"].as_str().unwrap_or("").chars().take(256).collect::<String>(),
        "description": description,
        "type": kind,
        "tags": tags,
        "previewUrl": preview,
        "fileSize": number("file_size"),
        "subscriptions": number("subscriptions"),
        "favorited": number("favorited"),
        "timeUpdated": number("time_updated"),
        "creator": detail["creator"].as_str().unwrap_or(""),
        "compatibility": compat,
        "reason": reason,
        "page": format!("https://steamcommunity.com/sharedfiles/filedetails/?id={id}"),
    }))
}

// ---- cache ---------------------------------------------------------------

fn cache_dir() -> PathBuf {
    common::cache().join("orbital-workshop")
}
fn now() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}
pub(crate) fn key(text: &str) -> String {
    let digest = Sha256::digest(text.as_bytes());
    digest.iter().take(16).map(|b| format!("{b:02x}")).collect()
}

/// `(value, age in seconds)` of a cached JSON document.
pub(crate) fn cache_read(path: &Path) -> Option<(Value, u64)> {
    let text = fs::read_to_string(path).ok()?;
    let doc: Value = serde_json::from_str(&text).ok()?;
    let fetched = doc["fetched"].as_u64()?;
    Some((doc["value"].clone(), now().saturating_sub(fetched)))
}
pub(crate) fn cache_write(path: &Path, value: &Value) {
    if let Some(parent) = path.parent() {
        let _ = fs::create_dir_all(parent);
    }
    let doc = json!({"fetched": now(), "value": value});
    let _ = common::atomic(path, doc.to_string().as_bytes(), 0o600);
}

/// Removes the least recently used files until the folder is under 80% of
/// `cap`. Returns the bytes left.
pub fn evict(dir: &Path, cap: u64) -> u64 {
    let mut files: Vec<(SystemTime, u64, PathBuf)> = fs::read_dir(dir)
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|e| {
            let meta = e.metadata().ok()?;
            meta.is_file().then(|| {
                (
                    meta.accessed()
                        .or_else(|_| meta.modified())
                        .unwrap_or(UNIX_EPOCH),
                    meta.len(),
                    e.path(),
                )
            })
        })
        .collect();
    let mut total: u64 = files.iter().map(|f| f.1).sum();
    if total <= cap {
        return total;
    }
    files.sort_by_key(|f| f.0);
    for (_, size, path) in files {
        if total <= cap / 10 * 8 {
            break;
        }
        if fs::remove_file(&path).is_ok() {
            total -= size;
        }
    }
    total
}

// ---- network -------------------------------------------------------------

struct Net {
    agent: ureq::Agent,
    community: String,
    api: String,
}

impl Net {
    fn new() -> Self {
        // Test servers only: a loopback base replaces both Steam hosts.
        let test = std::env::var("CORTETSU_WORKSHOP_BASE")
            .ok()
            .filter(|b| b.starts_with("http://127.0.0.1:"));
        Net {
            agent: ureq::AgentBuilder::new()
                .timeout_connect(Duration::from_secs(5))
                .timeout(Duration::from_secs(12))
                .user_agent("Cortetsu Orbital")
                .build(),
            community: test.clone().unwrap_or("https://steamcommunity.com".into()),
            api: test.unwrap_or("https://api.steampowered.com".into()),
        }
    }

    fn read(res: ureq::Response, cap: u64) -> std::result::Result<Vec<u8>, WorkshopError> {
        let mut bytes = Vec::new();
        res.into_reader()
            .take(cap + 1)
            .read_to_end(&mut bytes)
            .map_err(|e| fail("offline", e.to_string()))?;
        if bytes.len() as u64 > cap {
            return Err(fail("http", "response exceeds the size limit"));
        }
        Ok(bytes)
    }

    fn map(e: ureq::Error) -> WorkshopError {
        match e {
            ureq::Error::Status(429 | 503, _) => {
                fail("busy", "Steam está saturado; reintenta en un momento")
            }
            ureq::Error::Status(code, _) => fail("http", format!("Steam respondió {code}")),
            ureq::Error::Transport(t) => fail("offline", t.to_string()),
        }
    }

    fn page(&self, url: &str) -> std::result::Result<String, WorkshopError> {
        let res = self.agent.get(url).call().map_err(Self::map)?;
        Ok(String::from_utf8_lossy(&Self::read(res, MAX_HTML)?).into_owned())
    }

    fn details(&self, ids: &[String]) -> std::result::Result<Vec<Value>, WorkshopError> {
        if ids.is_empty() {
            return Ok(Vec::new());
        }
        let count = ids.len().to_string();
        let names: Vec<String> = (0..ids.len())
            .map(|i| format!("publishedfileids[{i}]"))
            .collect();
        let mut form: Vec<(&str, &str)> = vec![("itemcount", &count)];
        form.extend(
            names
                .iter()
                .map(String::as_str)
                .zip(ids.iter().map(String::as_str)),
        );
        let res = self
            .agent
            .post(&format!(
                "{}/ISteamRemoteStorage/GetPublishedFileDetails/v1/",
                self.api
            ))
            .send_form(&form)
            .map_err(Self::map)?;
        let doc: Value = serde_json::from_slice(&Self::read(res, MAX_JSON)?)
            .map_err(|_| fail("layout-changed", "Steam devolvió detalles ilegibles"))?;
        Ok(doc["response"]["publishedfiledetails"]
            .as_array()
            .cloned()
            .unwrap_or_default())
    }

    fn thumb(&self, url: &str) -> std::result::Result<Vec<u8>, WorkshopError> {
        let res = self.agent.get(url).call().map_err(Self::map)?;
        Self::read(res, MAX_THUMB)
    }
}

/// Small letterboxed thumbnail from Steam's image CDN.
fn thumb_url(preview: &str) -> String {
    let sep = if preview.contains('?') { '&' } else { '?' };
    format!("{preview}{sep}imw=480&imh=270&ima=fit&impolicy=Letterbox")
}

pub(crate) fn emit(out: &mut impl Write, value: &Value) -> io::Result<()> {
    writeln!(out, "{value}")?;
    out.flush()
}

fn installed_ids(home: &Path) -> BTreeMap<String, PathBuf> {
    let mut map = BTreeMap::new();
    for root in steam_roots(home) {
        let content = root.join("steamapps/workshop/content").join(APP_ID);
        for entry in fs::read_dir(&content).into_iter().flatten().flatten() {
            if let Some(name) = entry.file_name().to_str()
                && name.bytes().all(|b| b.is_ascii_digit())
            {
                map.entry(name.to_string()).or_insert(entry.path());
            }
        }
    }
    map
}

fn steam_roots(home: &Path) -> Vec<PathBuf> {
    let mut roots: Vec<PathBuf> = Vec::new();
    for relative in [
        ".local/share/Steam",
        ".steam/steam",
        ".var/app/com.valvesoftware.Steam/.local/share/Steam",
    ] {
        if let Ok(root) = home.join(relative).canonicalize()
            && !roots.contains(&root)
        {
            roots.push(root);
        }
    }
    roots
}

/// Browse one page. Prints the page first, then one `thumb` line per
/// thumbnail as it lands in the cache, so the grid never waits on images.
fn browse(query: &Query, out: &mut impl Write) -> Result<()> {
    query.validate()?;
    let net = Net::new();
    let dir = cache_dir();
    let url = query.url(&net.community);
    let page_path = dir.join("pages").join(format!("{}.json", key(&url)));
    let cached = cache_read(&page_path);
    let installed = installed_ids(&common::home());

    let fresh = cached.as_ref().filter(|(_, age)| *age < FRESH_SECS);
    let (mut page, stale, error) = if let Some((value, _)) = fresh {
        (value.clone(), false, Value::Null)
    } else {
        match fetch_page(&net, &url, query.page) {
            Ok(value) => {
                cache_write(&page_path, &value);
                (value, false, Value::Null)
            }
            Err(e) => match cached {
                Some((value, _)) => (value, true, json!({"code": e.code, "message": e.message})),
                None => {
                    emit(
                        out,
                        &json!({"event": "error", "code": e.code, "message": e.message}),
                    )?;
                    return Ok(());
                }
            },
        }
    };
    let thumbs = dir.join("thumbs");
    if let Some(items) = page["items"].as_array_mut() {
        for item in items.iter_mut() {
            let id = item["id"].as_str().unwrap_or("").to_string();
            item["installed"] = json!(installed.contains_key(&id));
            let path = thumbs.join(format!("{id}.img"));
            item["thumbnail"] = json!(if path.is_file() {
                path.to_string_lossy().into_owned()
            } else {
                String::new()
            });
        }
    }
    page["event"] = json!("page");
    page["stale"] = json!(stale);
    page["warning"] = error;
    emit(out, &page)?;

    // Missing thumbnails, a few at a time; failures leave the placeholder.
    let missing: Vec<(String, String)> = page["items"]
        .as_array()
        .into_iter()
        .flatten()
        .filter(|i| i["thumbnail"].as_str() == Some("") && i["previewUrl"].as_str() != Some(""))
        .map(|i| {
            (
                i["id"].as_str().unwrap_or("").to_string(),
                i["previewUrl"].as_str().unwrap_or("").to_string(),
            )
        })
        .collect();
    if missing.is_empty() || stale {
        return Ok(());
    }
    let _ = fs::create_dir_all(&thumbs);
    let (tx, rx) = std::sync::mpsc::channel();
    let net = std::sync::Arc::new(net);
    for chunk in missing.chunks(missing.len().div_ceil(6)) {
        let chunk = chunk.to_vec();
        let tx = tx.clone();
        let net = net.clone();
        let thumbs = thumbs.clone();
        std::thread::spawn(move || {
            for (id, preview) in chunk {
                if let Ok(bytes) = net.thumb(&thumb_url(&preview)) {
                    let path = thumbs.join(format!("{id}.img"));
                    if common::atomic(&path, &bytes, 0o600).is_ok() {
                        let _ = tx.send((id, path));
                    }
                }
            }
        });
    }
    drop(tx);
    for (id, path) in rx {
        emit(
            out,
            &json!({"event": "thumb", "id": id, "path": path.to_string_lossy()}),
        )?;
    }
    evict(&thumbs, THUMB_CACHE_BYTES);
    Ok(())
}

fn fetch_page(net: &Net, url: &str, number: u64) -> std::result::Result<Value, WorkshopError> {
    let html = net.page(url)?;
    if page_busy(&html) {
        return Err(fail("busy", "Steam está saturado; reintenta en un momento"));
    }
    let ids = page_ids(&html);
    let total = page_total(&html);
    if ids.is_empty() && total.unwrap_or(1) != 0 && !html.contains("No items matching") {
        return Err(fail(
            "layout-changed",
            "La página pública del Workshop cambió y no se pudo leer",
        ));
    }
    let details = net.details(&ids)?;
    let by_id: BTreeMap<String, Value> = details
        .iter()
        .filter_map(item)
        .map(|v| (v["id"].as_str().unwrap_or("").to_string(), v))
        .collect();
    let items: Vec<Value> = ids.iter().filter_map(|id| by_id.get(id).cloned()).collect();
    let total = total.unwrap_or(((number - 1) as usize * PAGE_SIZE + items.len()) as u64);
    let pages = total.div_ceil(PAGE_SIZE as u64).clamp(1, MAX_PAGES);
    Ok(json!({
        "schemaVersion": 1,
        "page": number,
        "pages": pages,
        "total": total,
        "items": items,
    }))
}

/// What Steam left on disk for each id: `installed` (content folder),
/// `downloading` (bytes written so far in its download folder, against the
/// size Steam published) or `absent`. Subscription itself is not visible
/// here: Steam only shows it once the download starts.
pub fn status(home: &Path, ids: &[String], sizes: &BTreeMap<String, u64>) -> Value {
    let installed = installed_ids(home);
    let roots = steam_roots(home);
    let mut out = serde_json::Map::new();
    for id in ids.iter().filter(|i| i.bytes().all(|b| b.is_ascii_digit())) {
        let state = if let Some(path) = installed.get(id) {
            json!({"state": "installed", "location": path.to_string_lossy()})
        } else if let Some(dir) = roots
            .iter()
            .map(|r| r.join("steamapps/workshop/downloads").join(APP_ID).join(id))
            .find(|p| p.is_dir())
        {
            json!({"state": "downloading", "bytes": dir_size(&dir, 0), "total": sizes.get(id).copied().unwrap_or(0)})
        } else {
            json!({"state": "absent"})
        };
        out.insert(id.clone(), state);
    }
    Value::Object(out)
}

fn dir_size(dir: &Path, depth: u32) -> u64 {
    if depth > 8 {
        return 0;
    }
    fs::read_dir(dir)
        .into_iter()
        .flatten()
        .flatten()
        .map(|e| match e.file_type() {
            Ok(t) if t.is_dir() => dir_size(&e.path(), depth + 1),
            Ok(t) if t.is_file() => e.metadata().map(|m| m.len()).unwrap_or(0),
            _ => 0,
        })
        .sum()
}

fn flag_values(args: &[String], name: &str) -> Vec<String> {
    args.windows(2)
        .filter(|w| w[0] == name)
        .map(|w| w[1].clone())
        .collect()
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
            let query = Query {
                search: flag(args, "--search").unwrap_or("").to_string(),
                sort: flag(args, "--sort").unwrap_or("trend").to_string(),
                days: flag(args, "--days").and_then(|d| d.parse().ok()).unwrap_or(7),
                page: flag(args, "--page").and_then(|d| d.parse().ok()).unwrap_or(1),
                required: flag_values(args, "--tag"),
                excluded: flag_values(args, "--exclude"),
            };
            if let Err(e) = browse(&query, &mut out) {
                let (code, message) = match e.downcast_ref::<WorkshopError>() {
                    Some(w) => (w.code, w.message.clone()),
                    None => ("http", e.to_string()),
                };
                emit(&mut out, &json!({"event": "error", "code": code, "message": message}))?;
            }
            Ok(0)
        }
        Some("status") => {
            // `status ID[:SIZE] ...`
            let mut ids = Vec::new();
            let mut sizes = BTreeMap::new();
            for arg in &args[1..] {
                let (id, size) = arg.split_once(':').unwrap_or((arg, ""));
                ids.push(id.to_string());
                if let Ok(size) = size.parse() {
                    sizes.insert(id.to_string(), size);
                }
            }
            emit(&mut out, &json!({"event": "status", "items": status(&common::home(), &ids, &sizes)}))?;
            Ok(0)
        }
        _ => Err("usage: cortetsu-orbital workshop browse [--search T] [--sort S] [--days N] [--page N] [--tag T]... [--exclude T]... | status ID[:SIZE]...".into()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ids_keep_steam_order_without_repeats_and_stop_at_a_page() {
        let mut html = String::from(
            r#"<a href="https://steamcommunity.com/sharedfiles/filedetails/?id=22&searchtext=">x</a>
               <a href="https://steamcommunity.com/sharedfiles/filedetails/?id=11">y</a>
               <a href="https://steamcommunity.com/sharedfiles/filedetails/?id=22">z</a>"#,
        );
        assert_eq!(page_ids(&html), vec!["22", "11"]);
        for i in 100..140 {
            html.push_str(&format!("filedetails/?id={i} "));
        }
        assert_eq!(page_ids(&html).len(), PAGE_SIZE);
    }

    #[test]
    fn total_reads_thousands_separators() {
        assert_eq!(
            page_total("<div>1,226,910 entries matching filters</div>"),
            Some(1_226_910)
        );
        assert_eq!(page_total("nothing"), None);
    }

    #[test]
    fn url_encodes_search_and_tags_and_drops_contradictions() {
        let q = Query {
            search: "rain & snow+".into(),
            sort: "trend".into(),
            days: 900,
            page: 2,
            required: vec!["Anime".into()],
            excluded: vec!["Anime".into(), "Mature".into()],
        };
        let url = q.url("https://steamcommunity.com");
        assert!(url.contains("searchtext=rain+%26+snow%2B"), "{url}");
        assert!(url.contains("days=365"));
        assert!(url.contains("requiredtags%5B%5D=Anime"));
        assert!(url.contains("excludedtags%5B%5D=Mature"));
        assert!(!url.contains("excludedtags%5B%5D=Anime"));
        assert!(url.contains("p=2"));
    }

    #[test]
    fn validation_rejects_bad_input() {
        let ok = Query {
            sort: "trend".into(),
            page: 1,
            ..Default::default()
        };
        assert!(ok.validate().is_ok());
        assert!(
            Query {
                sort: "votes".into(),
                ..ok.clone()
            }
            .validate()
            .is_err()
        );
        assert!(
            Query {
                page: 1001,
                ..ok.clone()
            }
            .validate()
            .is_err()
        );
        assert!(
            Query {
                search: "a\nb".into(),
                ..ok.clone()
            }
            .validate()
            .is_err()
        );
        assert!(
            Query {
                required: vec![String::new()],
                ..ok
            }
            .validate()
            .is_err()
        );
    }

    #[test]
    fn details_map_to_items_with_real_compatibility() {
        let detail = json!({
            "publishedfileid": "3849766831", "result": 1, "consumer_app_id": 431960,
            "file_size": "47686057", "preview_url": "https://images.steamusercontent.com/ugc/1/F",
            "title": "Drifting Away", "time_updated": 1796239821, "subscriptions": 2942,
            "tags": [{"tag": "Video"}, {"tag": "Relaxing"}]
        });
        let item = item(&detail).unwrap();
        assert_eq!(item["type"], "video");
        assert_eq!(item["compatibility"], "supported");
        assert_eq!(item["fileSize"], 47686057);
        let web = json!({"publishedfileid": "1", "result": 1, "consumer_app_id": 431960, "tags": [{"tag": "Web"}]});
        assert_eq!(super::item(&web).unwrap()["compatibility"], "unsupported");
        let other = json!({"publishedfileid": "1", "result": 1, "consumer_app_id": 4000});
        assert!(super::item(&other).is_none());
        let missing = json!({"publishedfileid": "1", "result": 9, "consumer_app_id": 431960});
        assert!(super::item(&missing).is_none());
    }

    #[test]
    fn eviction_removes_oldest_until_under_the_cap() {
        let dir = tempfile::tempdir().unwrap();
        for (i, name) in ["a", "b", "c", "d"].iter().enumerate() {
            let path = dir.path().join(name);
            fs::write(&path, vec![0u8; 100]).unwrap();
            let t = SystemTime::UNIX_EPOCH + Duration::from_secs(1_000 + i as u64);
            fs::File::options()
                .write(true)
                .open(&path)
                .unwrap()
                .set_times(fs::FileTimes::new().set_accessed(t).set_modified(t))
                .unwrap();
        }
        assert_eq!(evict(dir.path(), 400), 400);
        assert_eq!(evict(dir.path(), 300), 200);
        assert!(!dir.path().join("a").exists() && !dir.path().join("b").exists());
        assert!(dir.path().join("d").exists());
    }

    #[test]
    fn status_reports_installed_downloading_and_absent() {
        let home = tempfile::tempdir().unwrap();
        let ws = home.path().join(".local/share/Steam/steamapps/workshop");
        fs::create_dir_all(ws.join("content/431960/10")).unwrap();
        fs::create_dir_all(ws.join("downloads/431960/20/sub")).unwrap();
        fs::write(ws.join("downloads/431960/20/sub/f"), vec![0u8; 250]).unwrap();
        let sizes = BTreeMap::from([("20".to_string(), 1000)]);
        let s = status(
            home.path(),
            &["10".into(), "20".into(), "30".into(), "../x".into()],
            &sizes,
        );
        assert_eq!(s["10"]["state"], "installed");
        assert_eq!(s["20"]["state"], "downloading");
        assert_eq!(s["20"]["bytes"], 250);
        assert_eq!(s["20"]["total"], 1000);
        assert_eq!(s["30"]["state"], "absent");
        assert!(s.get("../x").is_none());
    }

    #[test]
    fn thumbnails_ask_steam_for_a_small_letterboxed_copy() {
        assert_eq!(
            thumb_url("https://i/x"),
            "https://i/x?imw=480&imh=270&ima=fit&impolicy=Letterbox"
        );
        assert!(thumb_url("https://i/x?a=1").contains("?a=1&imw="));
    }
}
