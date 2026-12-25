use crate::common::*;
use serde_json::{Value, json};
use std::{
    env, fs,
    io::{Read, Write},
    os::unix::fs::DirBuilderExt,
    path::{Path, PathBuf},
    process::Command,
    time::Duration,
};

/// `cortetsu-area-capture <geometry> <png> [--clipboard]` captures an area.
/// With --clipboard the image is copied and removed; otherwise it stays for
/// the shell's preview, which then runs one of the actions below on it.
pub fn area(args: &[String]) -> Result<i32> {
    if let [action, path] = args
        && let Some(code) = shot_action(action, Path::new(path))?
    {
        return Ok(code);
    }
    if let [flag, drawn, original] = args
        && flag == "--fit"
    {
        return fit_shot(Path::new(drawn), Path::new(original));
    }
    let clipboard = args.iter().any(|a| a == "--clipboard");
    let values: Vec<_> = args
        .iter()
        .filter(|a| a.as_str() != "--clipboard")
        .collect();
    if values.len() != 2 {
        return Ok(2);
    }
    let geometry = values[0];
    let path = PathBuf::from(values[1]);
    if !regex::Regex::new(r"^-?\d+,-?\d+ \d+x\d+$")?.is_match(geometry) {
        eprintln!("invalid capture geometry");
        return Ok(2);
    }
    if let Some(dir) = path.parent().filter(|d| !d.as_os_str().is_empty()) {
        fs::DirBuilder::new()
            .recursive(true)
            .mode(0o700)
            .create(dir)?;
    }
    let result = (|| -> Result<i32> {
        let status = Command::new("grim")
            .args(["-g", geometry])
            .arg(&path)
            .status()?;
        if !status.success() {
            return Ok(status.code().unwrap_or(1));
        }
        if !clipboard {
            return Ok(0);
        }
        let status = Command::new("wl-copy")
            .args(["--type", "image/png"])
            .stdin(fs::File::open(&path)?)
            .status()?;
        if !status.success() {
            return Ok(status.code().unwrap_or(1));
        }
        let _ = Command::new("notify-send")
            .args(["-a", "cortetsu", "-i"])
            .arg(&path)
            .args(["Captura hecha", "Copiada al portapapeles"])
            .status();
        Ok(0)
    })();
    // Only a kept preview image outlives this call.
    if clipboard || !matches!(result, Ok(0)) {
        let _ = fs::remove_file(&path);
    }
    result
}

fn is_shot(path: &Path) -> bool {
    let name = path.file_name().and_then(|n| n.to_str()).unwrap_or("");
    let ours = name.starts_with("cortetsu-shot-") && name.ends_with(".png") && path.is_file();
    if !ours {
        eprintln!("not a Cortetsu capture: {}", path.display());
    }
    ours
}

/// Width and height, from the header every PNG starts with.
fn png_size(path: &Path) -> Result<(u32, u32)> {
    let mut head = [0; 24];
    fs::File::open(path)?.read_exact(&mut head)?;
    if head[..8] != *b"\x89PNG\r\n\x1a\n" || head[12..16] != *b"IHDR" {
        return Err(format!("not a PNG: {}", path.display()).into());
    }
    let side = |at: usize| u32::from_be_bytes([head[at], head[at + 1], head[at + 2], head[at + 3]]);
    Ok((side(16), side(20)))
}

/// The capture that was drawn on, back to the exact size of `original`. With a
/// fractional scale the editor can only save the next size up, with an empty
/// edge on the right and below. Anything else is not that capture: the one
/// underneath must not be thrown away for it.
fn fit_shot(drawn: &Path, original: &Path) -> Result<i32> {
    if !is_shot(drawn) || !is_shot(original) {
        return Ok(2);
    }
    let (size, wanted) = (png_size(drawn)?, png_size(original)?);
    if size == wanted {
        return Ok(0);
    }
    let edge = |has: u32, wants: u32| (wants..=wants + 4).contains(&has);
    if !edge(size.0, wanted.0) || !edge(size.1, wanted.1) {
        eprintln!("the drawn capture is {size:?} and the original {wanted:?}");
        return Ok(1);
    }
    let status = Command::new("magick")
        .arg(drawn)
        .args([
            "-crop",
            &format!("{}x{}+0+0", wanted.0, wanted.1),
            "+repage",
        ])
        .arg(drawn)
        .status()?;
    Ok(i32::from(!status.success() || png_size(drawn)? != wanted))
}

/// The preview's actions. Each takes only a capture this helper made, named
/// `cortetsu-shot-*.png`, so a wrong path never moves or deletes another file.
/// Returns None when `action` is not one of them.
fn shot_action(action: &str, path: &Path) -> Result<Option<i32>> {
    if !["--copy", "--save", "--discard", "--read"].contains(&action) {
        return Ok(None);
    }
    if !is_shot(path) {
        return Ok(Some(2));
    }
    let status = match action {
        "--copy" => Command::new("wl-copy")
            .args(["--type", "image/png"])
            .stdin(fs::File::open(path)?)
            .status()?,
        "--read" => {
            println!("{}", read_shot(path));
            return Ok(Some(0));
        }
        "--discard" => {
            fs::remove_file(path)?;
            return Ok(Some(0));
        }
        _ => {
            let dest = save_shot(path)?;
            println!("{}", dest.display());
            return Ok(Some(0));
        }
    };
    Ok(Some(status.code().unwrap_or(1)))
}

/// The languages to read, among those installed: the ones of this desktop and
/// of what programs say. Without any of them the engine uses its own.
fn languages() -> String {
    let folder = env::var_os("TESSDATA_PREFIX")
        .map_or_else(|| PathBuf::from("/usr/share/tessdata"), PathBuf::from);
    ["spa", "eng"]
        .into_iter()
        .filter(|name| folder.join(format!("{name}.traineddata")).is_file())
        .collect::<Vec<_>>()
        .join("+")
}

/// The lines of tesseract's table (block, paragraph, line, …, confidence, word)
/// it is sure of: out of a picture or the squares of a QR it also makes letters.
fn sure_lines(table: &str) -> String {
    let mut lines: Vec<([&str; 3], f64, usize, String)> = Vec::new();
    for row in table.lines() {
        let cells: Vec<&str> = row.splitn(12, '\t').collect();
        let ["5", _, block, paragraph, line, _, _, _, _, _, sure, word] = cells[..] else {
            continue;
        };
        let (Ok(sure), size) = (sure.parse::<f64>(), word.chars().count()) else {
            continue;
        };
        let place = [block, paragraph, line];
        if lines.last().is_none_or(|last| last.0 != place) {
            lines.push((place, 0.0, 0, String::new()));
        }
        let Some((_, total, letters, text)) = lines.last_mut() else {
            continue;
        };
        *total += sure * size as f64;
        *letters += size;
        if !text.is_empty() {
            text.push(' ');
        }
        text.push_str(word);
    }
    let mut text = String::new();
    let mut before: Option<[&str; 3]> = None;
    for (place, total, letters, line) in lines {
        // Measured: what is written reads at 80 or more, what is not at 50 or less.
        if letters == 0 || total / (letters as f64) < 65.0 {
            continue;
        }
        if let Some(before) = before {
            text.push_str(if before[..2] == place[..2] {
                "\n"
            } else {
                "\n\n"
            });
        }
        before = Some(place);
        text.push_str(&line);
    }
    text
}

/// What a capture says: `{text, codes, missing}`. Nothing leaves this computer
/// and nothing is written; `missing` names the programs it would have needed.
fn read_shot(path: &Path) -> Value {
    let mut missing = Vec::new();
    // Trailing blanks are the engine's, not the page's.
    let clean = |bytes: &[u8]| -> String {
        let text = String::from_utf8_lossy(bytes);
        text.trim_end()
            .chars()
            .filter(|c| !c.is_control() || matches!(c, '\n' | '\t'))
            .collect()
    };
    let said = |command: &mut Command, input: Option<&[u8]>| {
        run(command, input, Duration::from_secs(20))
            .ok()
            .filter(|out| out.status.success())
            .map(|out| out.stdout)
    };
    let mut codes = Vec::new();
    if let Some(zbar) = which("zbarimg") {
        // Only QR: in the middle of a text it finds bars that are not there.
        let scan = |form: &[&str]| {
            said(
                Command::new(&zbar)
                    .args(["-q", "-Sdisable", "-Sqrcode.enable"])
                    .args(form)
                    .arg(path),
                None,
            )
            .unwrap_or_default()
        };
        // It guesses the alphabet, and takes «ñ» for Chinese. The bytes as they
        // are do not say where one code ends, so they serve when there is one.
        // ponytail: two codes in one capture, with accents, keep the guess.
        match String::from_utf8_lossy(&scan(&["--xml"]))
            .matches("<symbol ")
            .count()
        {
            0 => {}
            1 => codes.push(clean(&scan(&["--raw", "-Sbinary"]))),
            _ => codes.extend(clean(&scan(&["--raw"])).lines().map(str::to_owned)),
        }
    } else {
        missing.push("zbar");
    }
    let mut text = String::new();
    if let Some(tesseract) = which("tesseract") {
        // Letters of a screen are a third as tall as the engine expects.
        let large = which("magick").and_then(|magick| {
            said(
                Command::new(magick).arg(path).args([
                    "-colorspace",
                    "Gray",
                    "-resize",
                    "300%",
                    "png:-",
                ]),
                None,
            )
        });
        if let Some(image) = large.or_else(|| fs::read(path).ok()) {
            // One block: a terminal or a page of code keeps its lines, where
            // the engine's own layout sees columns between aligned words.
            let mut command = Command::new(tesseract);
            command.args(["-", "-", "--psm", "6"]);
            let languages = languages();
            if !languages.is_empty() {
                command.args(["-l", &languages]);
            }
            let words = said(command.arg("tsv"), Some(&image)).unwrap_or_default();
            text = clean(sure_lines(&String::from_utf8_lossy(&words)).as_bytes());
        }
    } else {
        missing.push("tesseract");
    }
    json!({"text": text, "codes": codes, "missing": missing})
}

/// Moves a capture to the configured screenshot directory or <Pictures>/Capturas.
fn save_shot(path: &Path) -> Result<PathBuf> {
    let pictures = run(
        Command::new("xdg-user-dir").arg("PICTURES"),
        None,
        Duration::from_secs(5),
    )
    .ok()
    .filter(|o| o.status.success())
    .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_owned())
    .filter(|p| !p.is_empty())
    .map(PathBuf::from)
    .unwrap_or_else(|| home().join("Pictures"));
    let preferences = json_load(&config().join("cortetsu/preferences.json"), Value::Null);
    let configured = preferences
        .get("screenSnipSavePath")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|path| !path.is_empty())
        .map(expand)
        .filter(|path| path.is_absolute());
    let dir = configured.unwrap_or_else(|| pictures.join("Capturas"));
    fs::create_dir_all(&dir)?;
    let stamp = chrono::Local::now().format("Captura_%Y-%m-%d_%H-%M-%S");
    let mut dest = dir.join(format!("{stamp}.png"));
    let mut n = 2;
    while dest.exists() {
        dest = dir.join(format!("{stamp}_{n}.png"));
        n += 1;
    }
    // The capture lives on the runtime tmpfs, so a rename would cross devices.
    fs::copy(path, &dest)?;
    fs::remove_file(path)?;
    Ok(dest)
}

fn emoji_path(fetch: bool) -> PathBuf {
    if let Some(path) = env::var_os("CORTETSU_EMOJI_DATA") {
        return PathBuf::from(path);
    }
    let cached = cache().join("emojis.txt");
    if fetch || cached.is_file() {
        cached
    } else {
        resources().join("data/emojis.txt")
    }
}
pub fn emoji(args: &[String]) -> Result<i32> {
    let path = emoji_path(args.iter().any(|a| a == "-f" || a == "--fetch"));
    let a: Vec<_> = args.iter().map(String::as_str).collect();
    match a.as_slice() {
        [] => match fs::read(&path) {
            Ok(data) => std::io::stdout().lock().write_all(&data)?,
            Err(_) => {
                eprintln!("cortetsu-emoji: no such data file: {}", path.display());
                return Ok(1);
            }
        },
        ["-f"] | ["--fetch"] => {
            let agent = ureq::AgentBuilder::new()
                .timeout(Duration::from_secs(30))
                .build();
            let mut data: Vec<String> = serde_json::from_str(include_str!("emoji-static.json"))?;
            let emojis:Value=agent.get("https://raw.githubusercontent.com/milesj/emojibase/refs/heads/master/packages/data/en/compact.raw.json").call()?.into_json()?;
            for emoji in emojis.as_array().ok_or("invalid emoji data")? {
                let mut line = vec![
                    emoji["unicode"]
                        .as_str()
                        .ok_or("missing emoji glyph")?
                        .to_owned(),
                ];
                if let Some(s) = emoji["emoticon"].as_str() {
                    line.push(s.to_owned());
                } else if let Some(values) = emoji["emoticon"].as_array() {
                    line.extend(values.iter().filter_map(Value::as_str).map(str::to_owned));
                }
                line.push(
                    emoji["label"]
                        .as_str()
                        .ok_or("missing emoji label")?
                        .to_owned(),
                );
                if let Some(tags) = emoji["tags"].as_array() {
                    line.extend(tags.iter().filter_map(Value::as_str).map(str::to_owned));
                }
                data.push(line.join(" "));
            }
            let glyphs:Value=agent.get("https://raw.githubusercontent.com/ryanoasis/nerd-fonts/refs/heads/master/glyphnames.json").call()?.into_json()?;
            let mut buckets: Vec<(String, Vec<String>)> = Vec::new();
            for (name, glyph) in glyphs.as_object().ok_or("invalid Nerd Fonts data")? {
                if name == "METADATA" {
                    continue;
                }
                let c = glyph["char"].as_str().ok_or("missing Nerd Fonts glyph")?;
                if let Some((_, names)) = buckets.iter_mut().find(|(ch, _)| ch == c) {
                    names.push(format!("nf-{name}"));
                } else {
                    buckets.push((c.to_owned(), vec![format!("nf-{name}")]));
                }
            }
            for (c, names) in buckets {
                data.push(format!("{c}  {}", names.join(" ")));
            }
            atomic(&path, format!("{}\n", data.join("\n")).as_bytes(), 0o600)?;
            println!(
                "cortetsu-emoji: fetched {} entries -> {}",
                data.len(),
                path.display()
            );
        }
        _ => return Ok(2),
    }
    Ok(0)
}
