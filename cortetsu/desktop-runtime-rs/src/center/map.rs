//! OpenStreetMap (INT-INFO-02): place search and tiles, within the usage
//! policies of Nominatim and of the tile servers (identified, cached, at most
//! one search a second and two downloads at once, nothing asked in advance).
use super::{Args, Fail, Outcome, Task, array, parse, web};
use crate::common;
use serde_json::{Value, json};
use std::{
    fs::{self, File, FileTimes, Permissions},
    io::{Read, Seek, Write},
    os::unix::fs::PermissionsExt,
    path::{Path, PathBuf},
    sync::{
        Mutex,
        atomic::{AtomicUsize, Ordering},
    },
    thread,
    time::{Duration, SystemTime, UNIX_EPOCH},
};
use url::form_urlencoded::Serializer;

const BASE: &str = "CORTETSU_OSM_BASE";
const NOMINATIM: &str = "https://nominatim.openstreetmap.org";
const SERVICE: &str = "OpenStreetMap";
pub const ATTRIBUTION: &str = "© colaboradores de OpenStreetMap";
/// Between two requests to Nominatim, from any process.
const PACE: Duration = Duration::from_millis(1100);
const SEARCH_FRESH: u64 = 7 * 86400;
const TILE_FRESH: Duration = Duration::from_secs(7 * 86400);
const MOST_TILES: u64 = 30;
const TILE_LIMIT: u64 = 1 << 20;
const CACHE_LIMIT: u64 = 200 << 20;
const PNG: [u8; 8] = [0x89, b'P', b'N', b'G', 0x0d, 0x0a, 0x1a, 0x0a];

/// One request at a time and not before `PACE` after the last one: the lock
/// file holds when that was.
fn nominatim(path: &str, pairs: &[(&str, &str)]) -> Outcome {
    let failed = |_| Fail::new("failed", "No se pudo preparar la consulta a OpenStreetMap");
    let mut file =
        common::lock(&common::cache().join("center-nominatim.lock"), false).map_err(failed)?;
    let since_epoch = || {
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap_or_default()
    };
    let mut text = String::new();
    let _ = file.read_to_string(&mut text);
    if let Ok(last) = text.trim().parse::<u64>() {
        let ready = Duration::from_millis(last) + PACE;
        // A clock set back never waits more than one interval.
        thread::sleep(ready.saturating_sub(since_epoch()).min(PACE));
    }
    let url = format!(
        "{NOMINATIM}{path}?{}",
        Serializer::new(String::new()).extend_pairs(pairs).finish()
    );
    let answer = web::get(BASE, &url, SERVICE, 2 << 20);
    let _ = file
        .set_len(0)
        .and_then(|()| file.rewind())
        .and_then(|()| write!(file, "{}", since_epoch().as_millis()));
    parse(&answer?)
}

/// The city of some coordinates, or nothing.
pub fn place_name(lat: f64, lon: f64) -> Option<String> {
    let found = nominatim(
        "/reverse",
        &[
            ("lat", &lat.to_string()),
            ("lon", &lon.to_string()),
            ("format", "geocodejson"),
            ("accept-language", "en"),
        ],
    )
    .ok()?;
    let props = &found["features"][0]["properties"]["geocoding"];
    let key = if props["type"] == "city" {
        "name"
    } else {
        "city"
    };
    props[key].as_str().map(str::to_owned)
}

fn place(raw: &Value) -> Outcome {
    let number = |key: &str| raw[key].as_str().and_then(|t| t.parse::<f64>().ok());
    let (Some(lat), Some(lon), Some(full)) =
        (number("lat"), number("lon"), raw["display_name"].as_str())
    else {
        return Err(Fail::bad());
    };
    let first = full.split(", ").next().unwrap_or(full);
    let name = raw["name"]
        .as_str()
        .filter(|n| !n.is_empty())
        .unwrap_or(first);
    let detail = full.strip_prefix(name).unwrap_or(full);
    Ok(json!({
        "name": name, "detail": detail.trim_start_matches([',', ' ']), "lat": lat, "lon": lon,
        "kind": raw["addresstype"].as_str().or(raw["type"].as_str()).unwrap_or(""),
        "ref": {"section": "weather", "lat": lat, "lon": lon, "name": name},
    }))
}

fn search(text: &str) -> Outcome {
    let found = nominatim(
        "/search",
        &[
            ("q", text),
            ("format", "jsonv2"),
            ("limit", "8"),
            ("accept-language", "es"),
        ],
    )?;
    let places: Vec<Value> = array(&found)?.iter().map(place).collect::<Result<_, _>>()?;
    Ok(json!({"places": places}))
}

/// A real directory of ours, never a link to somewhere else.
fn directory(path: &Path) -> Result<(), Fail> {
    if fs::symlink_metadata(path).is_err() {
        let _ = fs::create_dir_all(path);
    }
    if fs::symlink_metadata(path).is_ok_and(|m| m.is_dir()) {
        Ok(())
    } else {
        Err(Fail::new(
            "failed",
            "La caché del mapa no es una carpeta normal; bórrala y reintenta",
        ))
    }
}

/// Marked by access time (set here, so mount options do not matter); the
/// modification time stays the day it was downloaded.
fn touch(path: &Path) {
    if let Ok(file) = File::options().write(true).open(path) {
        let _ = file.set_times(FileTimes::new().set_accessed(SystemTime::now()));
    }
}

struct Tile {
    x: u64,
    y: u64,
    path: PathBuf,
    saved: bool,
    fresh: bool,
}

fn download(z: u32, tile: &Tile) -> Result<(), Fail> {
    let url = format!(
        "https://tile.openstreetmap.org/{z}/{}/{}.png",
        tile.x, tile.y
    );
    let bytes = web::get(BASE, &url, SERVICE, TILE_LIMIT)?;
    if !bytes.starts_with(&PNG) {
        return Err(Fail::bad());
    }
    common::atomic(&tile.path, &bytes, 0o600)
        .map_err(|_| Fail::new("failed", "No se pudo guardar el mapa"))
}

/// Files of the cache as (last use, size, path); links are not followed.
fn saved_files(folder: &Path, out: &mut Vec<(SystemTime, u64, PathBuf)>) {
    for entry in fs::read_dir(folder).into_iter().flatten().flatten() {
        let Ok(meta) = entry.metadata() else { continue };
        if meta.is_dir() {
            saved_files(&entry.path(), out);
        } else if meta.is_file() {
            let used = meta.accessed().unwrap_or(UNIX_EPOCH);
            out.push((used, meta.len(), entry.path()));
        }
    }
}

/// Past the limit the least used go, down to nine tenths of it.
fn prune(root: &Path, limit: u64, keep: &[PathBuf]) {
    let mut files = Vec::new();
    saved_files(root, &mut files);
    let mut total: u64 = files.iter().map(|f| f.1).sum();
    if total <= limit {
        return;
    }
    files.sort();
    for (_, size, path) in files {
        if total <= limit / 10 * 9 {
            break;
        }
        if !keep.contains(&path) && fs::remove_file(&path).is_ok() {
            total -= size;
        }
    }
}

fn tiles(z: u32, columns: (u64, u64), rows: (u64, u64)) -> Outcome {
    let root = common::cache().join("center/tiles");
    directory(&root)?;
    // What was looked at is nobody else's business.
    let _ = fs::set_permissions(&root, Permissions::from_mode(0o700));
    let mut wanted = Vec::new();
    for x in columns.0..=columns.1 {
        let level = root.join(z.to_string());
        let folder = level.join(x.to_string());
        directory(&level)?;
        directory(&folder)?;
        for y in rows.0..=rows.1 {
            let path = folder.join(format!("{y}.png"));
            let meta = fs::symlink_metadata(&path).ok().filter(|m| m.is_file());
            let age = meta
                .as_ref()
                .and_then(|m| m.modified().ok()?.elapsed().ok());
            wanted.push(Tile {
                x,
                y,
                saved: meta.is_some(),
                fresh: age.is_some_and(|a| a < TILE_FRESH),
                path,
            });
        }
    }
    let missing: Vec<usize> = (0..wanted.len()).filter(|n| !wanted[*n].fresh).collect();
    let (next, errors) = (AtomicUsize::new(0), Mutex::new(Vec::new()));
    let done = Mutex::new(vec![false; wanted.len()]);
    thread::scope(|scope| {
        for _ in 0..2 {
            scope.spawn(|| {
                while let Some(&n) = missing.get(next.fetch_add(1, Ordering::Relaxed)) {
                    // Without network, or told to slow down, asking on is no use.
                    let stop = errors
                        .lock()
                        .is_ok_and(|e: std::sync::MutexGuard<Vec<Fail>>| {
                            e.iter().any(|f| f.code == "rate_limited")
                                || e.iter().filter(|f| f.code == "offline").count() >= 3
                        });
                    if stop {
                        break;
                    }
                    match download(z, &wanted[n]) {
                        Ok(()) => {
                            if let Ok(mut done) = done.lock() {
                                done[n] = true;
                            }
                        }
                        Err(fail) => {
                            if let Ok(mut errors) = errors.lock() {
                                errors.push(fail);
                            }
                        }
                    }
                }
            });
        }
    });
    let done = done.into_inner().unwrap_or_default();
    let downloaded = done.iter().any(|d| *d);
    let mut list = Vec::new();
    let mut paths = Vec::new();
    for (tile, new) in wanted.iter().zip(done) {
        // An old tile is better than a hole.
        if new || tile.saved {
            touch(&tile.path);
            list.push(json!({"x": tile.x, "y": tile.y, "path": tile.path}));
            paths.push(tile.path.clone());
        }
    }
    if list.is_empty() {
        let errors = errors.into_inner().unwrap_or_default();
        return Err(errors.into_iter().next().unwrap_or_else(Fail::bad));
    }
    if downloaded {
        prune(&root, CACHE_LIMIT, &paths);
    }
    Ok(json!({"tiles": list, "attribution": ATTRIBUTION}))
}

/// Zoom, columns and rows of one order.
type Area = (u32, (u64, u64), (u64, u64));

/// "Z X0 Y0 X1 Y1": inside the world and at most `MOST_TILES`.
fn area(words: [&str; 5]) -> Result<Area, String> {
    let mut n = [0u64; 5];
    for (slot, word) in n.iter_mut().zip(words) {
        *slot = word.parse().map_err(|_| "Z X0 Y0 X1 Y1 son enteros")?;
    }
    let [z, x0, y0, x1, y1] = n;
    if !(2..=17).contains(&z) {
        return Err("el zoom va de 2 a 17".into());
    }
    let side = 1u64 << z;
    if x0 > x1 || y0 > y1 || x1 >= side || y1 >= side {
        return Err("esos azulejos no existen en ese zoom".into());
    }
    if (x1 - x0 + 1).saturating_mul(y1 - y0 + 1) > MOST_TILES {
        return Err(format!("como mucho {MOST_TILES} azulejos por orden"));
    }
    Ok((z as u32, (x0, x1), (y0, y1)))
}

pub fn task(verb: &str, args: &Args) -> Result<Task, String> {
    Ok(match verb {
        "search" => {
            let [text] = args.positional()?;
            let text = text.split_whitespace().collect::<Vec<_>>().join(" ");
            if !(2..=200).contains(&text.chars().count()) {
                return Err("escribe entre 2 y 200 caracteres".into());
            }
            Task::Fresh {
                seconds: SEARCH_FRESH,
                run: Box::new(move || search(&text)),
            }
        }
        "tiles" => {
            let (z, columns, rows) = area(args.positional()?)?;
            Task::Read {
                cache: false,
                run: Box::new(move || tiles(z, columns, rows)),
            }
        }
        _ => return Err(format!("verbo de map desconocido: «{verb}»")),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_order_of_tiles_stays_in_the_world_and_under_thirty() {
        assert!(area(["2", "0", "0", "3", "3"]).is_ok());
        assert!(area(["17", "0", "0", "5", "4"]).is_ok());
        for bad in [
            ["1", "0", "0", "0", "0"],
            ["18", "0", "0", "0", "0"],
            ["2", "0", "0", "4", "0"],
            ["2", "1", "0", "0", "0"],
            ["9", "0", "0", "30", "0"],
        ] {
            assert!(area(bad).is_err(), "{bad:?}");
        }
    }

    #[test]
    fn the_least_used_tiles_leave_first() {
        let folder = tempfile::tempdir().unwrap();
        let make = |name: &str, age: u64| {
            let path = folder.path().join(name);
            let file = File::create(&path).unwrap();
            file.set_len(100).unwrap();
            let at = SystemTime::now() - Duration::from_secs(age);
            file.set_times(FileTimes::new().set_accessed(at)).unwrap();
            path
        };
        let (old, mid, new) = (make("old", 300), make("mid", 200), make("new", 100));
        prune(folder.path(), 250, std::slice::from_ref(&old));
        assert!(old.exists() && !mid.exists() && new.exists());
    }
}
