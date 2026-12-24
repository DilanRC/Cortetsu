use super::*;
use chrono::FixedOffset;

/// Thursday 24 December 2026, 10:00 at -06:00.
const NOW: &str = "2026-12-24T10:00:00-06:00";

fn at(now: &str, text: &str) -> Value {
    let now: DateTime<FixedOffset> = DateTime::parse_from_rfc3339(now).unwrap();
    parse(text, &now)
}
fn read(text: &str) -> Value {
    at(NOW, text)
}
fn date(text: &str) -> Value {
    read(text)["date"].clone()
}
fn times(text: &str) -> (String, String) {
    let found = read(text);
    let get = |k: &str| found[k].as_str().unwrap_or("").to_owned();
    (get("time"), get("endTime"))
}
fn pair(a: &str, b: &str) -> (String, String) {
    (a.to_owned(), b.to_owned())
}

#[test]
fn a_whole_phrase_becomes_an_event() {
    let found = read("Dentista mañana a las 4");
    assert_eq!(found["kind"], "event");
    assert_eq!(found["title"], "Dentista");
    assert_eq!(found["date"], "2026-12-25");
    assert_eq!(found["start"], "2026-12-25T16:00:00-06:00");
    assert_eq!(found["end"], "2026-12-25T17:00:00-06:00");
    assert_eq!(found["allDay"], false);
    assert_eq!(
        found["understood"],
        json!([{"text": "mañana", "as": "date"}, {"text": "a las 4", "as": "time"}])
    );
}

#[test]
fn relative_days_and_weekdays() {
    assert_eq!(date("x hoy"), "2026-12-24");
    assert_eq!(date("x mañana"), "2026-12-25");
    assert_eq!(date("x pasado mañana"), "2026-12-26");
    assert_eq!(date("x el viernes"), "2026-12-25");
    // Today is Thursday: alone it is next week, "este" is today.
    assert_eq!(date("x el jueves"), "2026-12-31");
    assert_eq!(date("x este jueves"), "2026-12-24");
    assert_eq!(date("x el próximo miércoles"), "2026-12-30");
    assert_eq!(date("x el sábado que viene"), "2026-12-26");
    for no in ["clase los lunes", "ir por la mañana", "cada mañana"] {
        assert!(date(no).is_null(), "{no}");
        assert_eq!(read(no)["title"], no);
    }
}

#[test]
fn written_dates_and_the_edges_of_the_calendar() {
    assert_eq!(date("cena el 31 de diciembre"), "2026-12-31");
    assert_eq!(date("x el 5 de enero"), "2027-01-05");
    assert_eq!(date("x 5/1"), "2027-01-05");
    assert_eq!(date("x el viernes 1/1"), "2027-01-01");
    assert_eq!(date("x 24/12"), "2026-12-24");
    assert_eq!(date("x 23/12"), "2027-12-23");
    assert_eq!(date("x 5 de enero de 2030"), "2030-01-05");
    assert_eq!(date("x 29 de febrero"), "2028-02-29");
    assert_eq!(date("x 29/2/2028"), "2028-02-29");
    for no in ["x 31/2", "x 29/2/2027", "x 31 de abril", "x 1/13"] {
        assert!(date(no).is_null(), "{no}");
        assert_eq!(read(no)["title"], no);
    }
    // End of month and of year.
    let last = "2027-01-31T23:00:00-06:00";
    assert_eq!(at(last, "x mañana")["date"], "2027-02-01");
    let eve = "2026-12-31T23:30:00-06:00";
    assert_eq!(at(eve, "x mañana")["date"], "2027-01-01");
    let late = at(eve, "fiesta hoy a las 23:30");
    assert_eq!(late["end"], "2027-01-01T00:30:00-06:00");
}

#[test]
fn hours_follow_the_daytime_rule_unless_told() {
    assert_eq!(times("x a las 3"), pair("15:00", "16:00"));
    assert_eq!(times("x a la 1"), pair("13:00", "14:00"));
    assert_eq!(times("x a las 8"), pair("08:00", "09:00"));
    assert_eq!(times("x a las 12"), pair("12:00", "13:00"));
    assert_eq!(times("x a las 3 de la mañana").0, "03:00");
    assert_eq!(times("x a las 9 de la noche").0, "21:00");
    assert_eq!(times("x a las 03:00").0, "03:00");
    assert_eq!(times("x 15:30").0, "15:30");
    assert_eq!(times("x 3pm").0, "15:00");
    assert_eq!(times("x 9 am").0, "09:00");
    assert_eq!(times("x a las 3 y media").0, "15:30");
    assert_eq!(times("x a las 5 menos cuarto").0, "16:45");
    assert_eq!(times("x por la mañana a las 7").0, "07:00");
    assert_eq!(times("x al mediodía").0, "12:00");
    assert_eq!(read("x esta tarde a las 9")["date"], "2026-12-24");
    for no in ["comprar 3 cosas", "capítulo 5h del libro", "marcador 1-2"] {
        assert!(read(no)["time"].is_null(), "{no}");
        assert_eq!(read(no)["title"], no);
    }
}

#[test]
fn ranges_and_durations() {
    assert_eq!(times("x de 3 a 5"), pair("15:00", "17:00"));
    assert_eq!(times("x de 9 a 5"), pair("09:00", "17:00"));
    assert_eq!(times("x de 11 a 1 de la tarde"), pair("11:00", "13:00"));
    assert_eq!(times("x 15:00-17:30"), pair("15:00", "17:30"));
    assert_eq!(times("x desde las 3 hasta las 5"), pair("15:00", "17:00"));
    assert_eq!(times("x a las 3 durante 2 horas"), pair("15:00", "17:00"));
    assert_eq!(
        times("x a las 3 durante 45 minutos"),
        pair("15:00", "15:45")
    );
    assert_eq!(
        times("x a las 3 durante hora y media"),
        pair("15:00", "16:30")
    );
    let night = read("guardia hoy de 10 de la noche a 2 de la mañana");
    assert_eq!(night["title"], "guardia");
    assert_eq!(night["start"], "2026-12-24T22:00:00-06:00");
    assert_eq!(night["end"], "2026-12-25T02:00:00-06:00");
    let overnight = read("guardia hoy de 23:00 a 01:00");
    assert_eq!(overnight["end"], "2026-12-25T01:00:00-06:00");
    // A duration without a time says nothing that can be used: it stays.
    assert_eq!(
        read("ayunar durante 2 horas")["title"],
        "ayunar durante 2 horas"
    );
    let days = read("viaje del 3 al 5 de enero");
    assert!(days["time"].is_null(), "{days}");
}

#[test]
fn a_date_is_never_made_up() {
    let found = read("llamar a las 5");
    assert!(found["date"].is_null() && found["start"].is_null() && found["end"].is_null());
    assert_eq!(
        (found["time"].as_str(), found["title"].as_str()),
        (Some("17:00"), Some("llamar"))
    );
    assert_eq!(found["allDay"], false);
    for empty in ["", "   "] {
        let found = read(empty);
        assert_eq!(found["title"], "");
        assert!(found["date"].is_null() && found["understood"] == json!([]));
    }
    let day = read("Feria todo el día el sábado");
    assert_eq!(
        (day["allDay"].as_bool(), day["date"].as_str()),
        (Some(true), Some("2026-12-26"))
    );
    assert!(day["start"].is_null());
}

#[test]
fn prefixes_make_a_task() {
    for (text, title) in [
        ("tarea: comprar pan", "comprar pan"),
        ("Tarea:comprar pan", "comprar pan"),
        ("Recordar pagar la luz mañana", "pagar la luz"),
        ("recuérdame que llame", "llame"),
        ("Entregar informe el viernes", "Entregar informe"),
        ("entrega de redes el viernes 23:59", "entrega de redes"),
    ] {
        let found = read(text);
        assert_eq!(
            (found["kind"].as_str(), found["title"].as_str()),
            (Some("task"), Some(title)),
            "{text}"
        );
    }
    assert_eq!(read("tarea de mates")["kind"], "event");
    assert_eq!(read("entrega de redes el viernes 23:59")["time"], "23:59");
}
