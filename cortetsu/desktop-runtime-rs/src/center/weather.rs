//! The forecast (Open-Meteo, INT-INFO-01). Where to look follows
//! services/integrations/WeatherFeed.qml: the preference `weatherLocation`
//! ("lat,lon", a city, or empty to ask ip-api.com roughly where).
use super::{Args, Fail, Outcome, Task, array, enabled, map, parse, web};
use crate::common::{self, now, preferences_object};
use chrono::{DateTime, FixedOffset, SecondsFormat, TimeDelta};
use serde_json::{Value, json};
use url::form_urlencoded::Serializer;

/// An answer this recent is not asked again.
pub const FRESH: u64 = 15 * 60;
const BASE: &str = "CORTETSU_WEATHER_BASE";
const LIMIT: u64 = 2 << 20;
const HOURS: usize = 48;

fn query(url: &str, pairs: &[(&str, &str)]) -> String {
    format!(
        "{url}?{}",
        Serializer::new(String::new()).extend_pairs(pairs).finish()
    )
}
fn ask(url: &str, service: &str) -> Outcome {
    parse(&web::get(BASE, url, service, LIMIT)?)
}

fn location() -> String {
    preferences_object(&common::config().join("cortetsu/preferences.json"))
        .ok()
        .and_then(|p| p["weatherLocation"].as_str().map(|s| s.trim().to_owned()))
        .unwrap_or_default()
}
/// What, besides the arguments, the saved answer depends on.
pub fn key() -> Value {
    json!([location(), enabled("INT-INFO-02")])
}

fn point(lat: &str, lon: &str) -> Option<(f64, f64)> {
    let read = |text: &str, most: f64| text.trim().parse::<f64>().ok().filter(|n| n.abs() <= most);
    Some((read(lat, 90.0)?, read(lon, 180.0)?))
}

/// The place of the preference: its name, if known, and where it is.
fn here() -> Result<(Option<String>, f64, f64), Fail> {
    let wanted = location();
    let unknown = || {
        Fail::new(
            "not_found",
            "No se encuentra tu lugar; revisa «weatherLocation»",
        )
    };
    let name = |v: &Value| v.as_str().filter(|s| !s.is_empty()).map(str::to_owned);
    if wanted.is_empty() {
        let found = ask(
            "http://ip-api.com/json?fields=status,message,city,lat,lon",
            "ip-api.com",
        )?;
        return match (
            found["status"].as_str(),
            found["lat"].as_f64(),
            found["lon"].as_f64(),
        ) {
            (Some("success"), Some(lat), Some(lon)) => Ok((name(&found["city"]), lat, lon)),
            (Some(_), _, _) => Err(Fail::new(
                "not_found",
                "No se pudo situar este equipo; elige un lugar",
            )),
            _ => Err(Fail::bad()),
        };
    }
    // The same split as CortetsuRegional.parseLocationQuery.
    if let Some((first, rest)) = wanted.split_once(',')
        && first.trim().parse::<f64>().is_ok()
    {
        let (lat, lon) = point(first, rest).ok_or_else(unknown)?;
        // Names of coordinates come from OpenStreetMap, only with the map on;
        // without one the forecast still stands.
        let place = enabled("INT-INFO-02")
            .then(|| map::place_name(lat, lon))
            .flatten();
        return Ok((place, lat, lon));
    }
    let found = ask(
        &query(
            "https://geocoding-api.open-meteo.com/v1/search",
            &[
                ("name", &wanted),
                ("count", "1"),
                ("language", "en"),
                ("format", "json"),
            ],
        ),
        "Open-Meteo",
    )?;
    if !found.is_object() {
        return Err(Fail::bad());
    }
    let first = &found["results"][0];
    match (first["latitude"].as_f64(), first["longitude"].as_f64()) {
        (Some(lat), Some(lon)) => Ok((name(&first["name"]), lat, lon)),
        _ => Err(unknown()),
    }
}

/// WMO codes in the words the shell's feed uses.
fn condition(code: i64) -> &'static str {
    match code {
        0 | 1 => "Clear",
        2 => "Partly cloudy",
        3 => "Overcast",
        45 | 48 => "Fog",
        51 | 53 | 55 => "Drizzle",
        56 | 57 => "Freezing drizzle",
        61 | 66 | 80 => "Light rain",
        63 | 81 => "Rain",
        65 | 67 | 82 => "Heavy rain",
        71 => "Light snow",
        73 | 77 => "Snow",
        75 => "Heavy snow",
        85 => "Light snow showers",
        86 => "Heavy snow showers",
        95 => "Thunderstorm",
        96 | 99 => "Thunderstorm with hail",
        _ => "Unknown",
    }
}

/// Unix seconds as the place's time, with its offset.
fn local(value: &Value, offset: &FixedOffset) -> Result<DateTime<FixedOffset>, Fail> {
    value
        .as_i64()
        .and_then(|s| DateTime::from_timestamp(s, 0))
        .map(|at| at.with_timezone(offset))
        .ok_or_else(Fail::bad)
}
fn stamp(at: DateTime<FixedOffset>) -> String {
    at.to_rfc3339_opts(SecondsFormat::Secs, false)
}
fn code(value: &Value) -> Result<i64, Fail> {
    value.as_i64().ok_or_else(Fail::bad)
}

fn shape(raw: &Value, at: f64) -> Outcome {
    let offset = raw["utc_offset_seconds"]
        .as_i64()
        .and_then(|s| FixedOffset::east_opt(i32::try_from(s).ok()?))
        .ok_or_else(Fail::bad)?;
    let current = &raw["current"];
    let sky = code(&current["weather_code"])?;
    let now = json!({
        "time": stamp(local(&current["time"], &offset)?),
        "temp": current["temperature_2m"].as_f64().ok_or_else(Fail::bad)?,
        "feels": current["apparent_temperature"], "code": sky, "condition": condition(sky),
        "wind": current["wind_speed_10m"], "humidity": current["relative_humidity_2m"],
        "isDay": current["is_day"] != 0,
    });
    let hourly = &raw["hourly"];
    let mut hours = Vec::new();
    for (n, time) in array(&hourly["time"])?.iter().enumerate() {
        let time = local(time, &offset)?;
        // The hour that is running counts.
        if (time.timestamp() as f64) + 3600.0 <= at || hours.len() == HOURS {
            continue;
        }
        let sky = code(&hourly["weather_code"][n])?;
        hours.push(json!({
            "time": stamp(time), "temp": hourly["temperature_2m"][n],
            "rain": hourly["precipitation_probability"][n], "code": sky,
            "condition": condition(sky), "wind": hourly["wind_speed_10m"][n],
            "isDay": hourly["is_day"][n] != 0,
        }));
    }
    let daily = &raw["daily"];
    let mut days = Vec::new();
    for (n, time) in array(&daily["time"])?.iter().enumerate() {
        // Local midnight under one offset: noon keeps the day across a
        // daylight saving change.
        let day = (local(time, &offset)? + TimeDelta::hours(12)).date_naive();
        let sky = code(&daily["weather_code"][n])?;
        days.push(json!({
            "date": day.to_string(), "min": daily["temperature_2m_min"][n],
            "max": daily["temperature_2m_max"][n],
            "rain": daily["precipitation_probability_max"][n], "code": sky,
            "condition": condition(sky),
            "sunrise": stamp(local(&daily["sunrise"][n], &offset)?),
            "sunset": stamp(local(&daily["sunset"][n], &offset)?),
        }));
    }
    Ok(json!({
        "units": {"temperature": "°C", "wind": "km/h", "rain": "%"},
        "current": now, "hourly": hours, "daily": days,
    }))
}

fn forecast(at: Option<(f64, f64)>) -> Outcome {
    let (place, lat, lon) = match at {
        Some((lat, lon)) => (None, lat, lon),
        None => here()?,
    };
    let (latitude, longitude) = (lat.to_string(), lon.to_string());
    let url = query(
        "https://api.open-meteo.com/v1/forecast",
        &[
            ("latitude", latitude.as_str()),
            ("longitude", longitude.as_str()),
            (
                "current",
                "temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m",
            ),
            (
                "hourly",
                "temperature_2m,weather_code,precipitation_probability,wind_speed_10m,is_day",
            ),
            (
                "daily",
                "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunrise,sunset",
            ),
            ("timezone", "auto"),
            ("timeformat", "unixtime"),
            ("forecast_days", "10"),
        ],
    );
    let mut data = shape(&ask(&url, "Open-Meteo")?, now())?;
    data["place"] = json!(place);
    data["lat"] = json!(lat);
    data["lon"] = json!(lon);
    Ok(data)
}

pub fn task(verb: &str, args: &Args) -> Result<Task, String> {
    args.positional::<0>()?;
    if verb != "forecast" {
        return Err(format!("verbo de weather desconocido: «{verb}»"));
    }
    let at = match (args.get("lat"), args.get("lon")) {
        (None, None) => None,
        (Some(lat), Some(lon)) => Some(point(lat, lon).ok_or("coordenadas fuera de rango")?),
        _ => return Err("--lat y --lon van juntas".into()),
    };
    Ok(Task::Fresh {
        seconds: FRESH,
        run: Box::new(move || forecast(at)),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_point_is_inside_the_world() {
        assert_eq!(point(" -33.4 ", "-70.6"), Some((-33.4, -70.6)));
        for (lat, lon) in [("91", "0"), ("0", "181"), ("NaN", "0"), ("x", "0")] {
            assert!(point(lat, lon).is_none(), "{lat},{lon}");
        }
    }

    #[test]
    fn times_carry_the_place_offset_and_past_hours_are_left_out() {
        let raw = json!({
            "utc_offset_seconds": -21600,
            "current": {"time": 7200, "temperature_2m": 1.5, "weather_code": 3, "is_day": 0},
            "hourly": {"time": [0, 3600, 7200], "weather_code": [0, 0, 61]},
            "daily": {"time": [21600], "weather_code": [95], "sunrise": [50000], "sunset": [80000]},
        });
        let data = shape(&raw, 7200.0).unwrap();
        assert_eq!(data["current"]["time"], "1969-12-31T20:00:00-06:00");
        assert_eq!(data["current"]["isDay"], false);
        assert_eq!(data["hourly"].as_array().unwrap().len(), 1);
        assert_eq!(data["hourly"][0]["condition"], "Light rain");
        assert_eq!(data["daily"][0]["date"], "1970-01-01");
    }
}
