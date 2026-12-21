//! The session's notification server (Quickshell's `Notifs`, with action
//! buttons), seen from the alarm daemon.
//!
//! Delivery rules: an entry is marked announced only after the server accepted
//! it; a failure is retried with backoff for as long as the entry is still
//! current (`RING_EXPIRY_SECONDS`) and drops the connection so the next try
//! reconnects. Cards are tracked per alarm, so one that stops ringing is
//! closed even while another alarm still rings.
//!
//! Pressing a button snoozes or dismisses. Closing the card by clicking its
//! body only closes the card (the server reports `NotificationClosed`): the
//! alarm keeps ringing in the state and in the Calendar card until it is
//! answered there, with a button or with the CLI.
use super::core::*;
use std::{
    collections::{HashMap, HashSet},
    sync::{
        Arc, Mutex,
        atomic::{AtomicBool, Ordering},
    },
    thread,
};

const NOTIFICATIONS: &str = "org.freedesktop.Notifications";
const NOTIFICATIONS_PATH: &str = "/org/freedesktop/Notifications";
const BACKOFF_CAP_SECONDS: f64 = 60.0;

/// An announced entry: its alarm id and the bits of its `at` (an exact match).
pub type Key = (u32, u64);
pub fn key(r: &Ring) -> Key {
    (r.id, r.at.to_bits())
}
/// Markup-safe text: the server renders markup, a label is text, never tags.
pub fn escape_markup(text: &str) -> String {
    text.replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
}
/// Seconds to wait after the `attempts`-th failure: 2, 4, 8 ... up to a minute.
pub fn backoff(attempts: u32) -> f64 {
    2f64.powi(attempts.clamp(1, 16) as i32)
        .min(BACKOFF_CAP_SECONDS)
}

type Cards = Arc<Mutex<HashMap<u32, u32>>>;
pub struct Notifier {
    connection: Option<zbus::blocking::Connection>,
    /// False once the listener's stream ended: the bus went away.
    alive: Arc<AtomicBool>,
    /// Open cards: notification id -> alarm id.
    cards: Cards,
    on_action: Arc<dyn Fn(&str) + Send + Sync>,
    /// Failed deliveries: attempts so far and when to try again.
    retries: HashMap<Key, (u32, f64)>,
    /// Tests: every delivery fails, as with no server.
    #[cfg(test)]
    offline: bool,
}
impl Notifier {
    pub fn new(on_action: Arc<dyn Fn(&str) + Send + Sync>) -> Self {
        Notifier {
            connection: None,
            alive: Arc::default(),
            cards: Arc::default(),
            on_action,
            retries: HashMap::new(),
            #[cfg(test)]
            offline: false,
        }
    }
    fn connect(&mut self) -> Option<zbus::blocking::Connection> {
        if self.connection.is_some() && !self.alive.load(Ordering::SeqCst) {
            self.connection = None;
        }
        if self.connection.is_none() {
            let connection = zbus::blocking::Connection::session().ok()?;
            let rule = zbus::MatchRule::builder()
                .msg_type(zbus::message::Type::Signal)
                .interface(NOTIFICATIONS)
                .ok()?
                .build();
            let signals =
                zbus::blocking::MessageIterator::for_match_rule(rule, &connection, None).ok()?;
            let alive = Arc::new(AtomicBool::new(true));
            self.alive = alive.clone();
            let cards = self.cards.clone();
            let on_action = self.on_action.clone();
            thread::spawn(move || {
                for message in signals.flatten() {
                    let header = message.header();
                    match header.member().map(|m| m.as_str()) {
                        Some("ActionInvoked") => {
                            if let Ok((id, key)) = message.body().deserialize::<(u32, String)>()
                                && cards.lock().is_ok_and(|mut c| c.remove(&id).is_some())
                            {
                                on_action(&key);
                            }
                        }
                        Some("NotificationClosed") => {
                            if let Ok((id, _reason)) = message.body().deserialize::<(u32, u32)>()
                                && let Ok(mut c) = cards.lock()
                            {
                                c.remove(&id);
                            }
                        }
                        _ => {}
                    }
                }
                alive.store(false, Ordering::SeqCst);
            });
            self.connection = Some(connection);
        }
        self.connection.clone()
    }
    fn call(&mut self, summary: &str, body: &str, ring: bool) -> Option<u32> {
        #[cfg(test)]
        if self.offline {
            return None;
        }
        let connection = self.connect()?;
        let snooze_text = format!("Posponer {DEFAULT_SNOOZE_MINUTES} min");
        let actions: Vec<&str> = if ring {
            vec!["snooze", &snooze_text, "dismiss", "Descartar"]
        } else {
            Vec::new()
        };
        let mut hints: HashMap<&str, zbus::zvariant::Value> = HashMap::new();
        // Critical keeps the card on screen with its buttons until answered.
        hints.insert(
            "urgency",
            zbus::zvariant::Value::U8(if ring { 2 } else { 1 }),
        );
        hints.insert("category", "alarm".into());
        hints.insert("desktop-entry", "cortetsu".into());
        let reply = connection.call_method(
            Some(NOTIFICATIONS),
            NOTIFICATIONS_PATH,
            Some(NOTIFICATIONS),
            "Notify",
            &(
                "Cortetsu",
                0u32,
                "alarm-symbolic",
                summary,
                body,
                actions,
                hints,
                if ring { 0i32 } else { -1i32 },
            ),
        );
        match reply.ok().and_then(|r| r.body().deserialize::<u32>().ok()) {
            Some(id) => Some(id),
            None => {
                // A broken connection is rebuilt by the next attempt.
                self.connection = None;
                None
            }
        }
    }
    fn close(&self, ids: Vec<u32>) {
        if let Some(connection) = self.connection.clone() {
            for id in ids {
                let _ = connection.call_method(
                    Some(NOTIFICATIONS),
                    NOTIFICATIONS_PATH,
                    Some(NOTIFICATIONS),
                    "CloseNotification",
                    &(id,),
                );
            }
        }
    }
    /// Announces what has not been announced and is still current. Returns the
    /// entries the server accepted; the rest stay pending and come back after
    /// their backoff.
    pub fn announce(&mut self, state: &State, now: f64) -> (Vec<Key>, Vec<Key>) {
        let (mut rang, mut lost) = (Vec::new(), Vec::new());
        let current: HashSet<Key> = state.ringing.iter().chain(&state.missed).map(key).collect();
        self.retries.retain(|k, _| current.contains(k));
        for (entries, ring, done) in [
            (&state.ringing, true, &mut rang),
            (&state.missed, false, &mut lost),
        ] {
            for r in entries.iter().filter(|r| !r.notified) {
                // Too old to be worth a card now.
                if now - r.at >= RING_EXPIRY_SECONDS {
                    continue;
                }
                if self
                    .retries
                    .get(&key(r))
                    .is_some_and(|(_, next)| *next > now)
                {
                    continue;
                }
                let summary = if ring {
                    format!("Alarma {}", r.time)
                } else {
                    format!("Alarma perdida {}", r.time)
                };
                let label = escape_markup(&r.label);
                let body = match (label.is_empty(), ring) {
                    (false, true) => label,
                    (true, true) => "Es la hora".to_owned(),
                    (false, false) => format!("{label}: el equipo estaba apagado o suspendido"),
                    (true, false) => "El equipo estaba apagado o suspendido".to_owned(),
                };
                match self.call(&summary, &body, ring) {
                    Some(id) => {
                        self.retries.remove(&key(r));
                        if ring && let Ok(mut cards) = self.cards.lock() {
                            // A new ring of the same alarm replaces its old card.
                            let older: Vec<u32> = cards
                                .iter()
                                .filter(|(_, alarm)| **alarm == r.id)
                                .map(|(n, _)| *n)
                                .collect();
                            for n in &older {
                                cards.remove(n);
                            }
                            cards.insert(id, r.id);
                            drop(cards);
                            self.close(older);
                        }
                        done.push(key(r));
                    }
                    None => {
                        let attempts = self.retries.get(&key(r)).map_or(0, |(a, _)| *a) + 1;
                        self.retries
                            .insert(key(r), (attempts, now + backoff(attempts)));
                    }
                }
            }
        }
        (rang, lost)
    }
    /// When the earliest failed delivery may be tried again.
    pub fn next_retry(&self) -> Option<f64> {
        self.retries.values().map(|(_, t)| *t).reduce(f64::min)
    }
    /// Closes the cards of alarms that no longer ring (answered from the
    /// Calendar or the CLI, disabled, deleted), even if another one still rings.
    pub fn close_stale(&mut self, ringing: &HashSet<u32>) {
        let stale: Vec<u32> = self
            .cards
            .lock()
            .map(|mut cards| {
                let stale: Vec<u32> = cards
                    .iter()
                    .filter(|(_, alarm)| !ringing.contains(alarm))
                    .map(|(n, _)| *n)
                    .collect();
                for n in &stale {
                    cards.remove(n);
                }
                stale
            })
            .unwrap_or_default();
        self.close(stale);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    /// The daemon announces an entry it holds in memory and marks the one it
    /// reads back from disk. A parser that is off by one bit (serde_json
    /// without `float_roundtrip`) loses the entry: it stays unannounced and is
    /// shown again on the next pass.
    #[test]
    fn an_entry_keeps_its_key_through_the_state_file() {
        for step in 0..2000 {
            let ring = Ring {
                id: 1,
                time: "07:00".into(),
                label: String::new(),
                at: 1_797_892_856.351_249_7 + f64::from(step) * 0.013_7,
                notified: false,
            };
            let text = serde_json::json!({ "at": ring.at }).to_string();
            let read: serde_json::Value = serde_json::from_str(&text).unwrap();
            let back = Ring {
                at: read["at"].as_f64().unwrap(),
                ..ring.clone()
            };
            assert_eq!(key(&back), key(&ring), "{text}");
        }
    }
    #[test]
    fn labels_cannot_inject_markup() {
        assert_eq!(
            escape_markup("<b>a</b> & <img src=x>"),
            "&lt;b&gt;a&lt;/b&gt; &amp; &lt;img src=x&gt;"
        );
        assert_eq!(escape_markup("plain"), "plain");
    }
    #[test]
    fn backoff_grows_and_is_capped() {
        assert_eq!(
            [1, 2, 3, 4, 5, 6, 7, 100].map(backoff),
            [2.0, 4.0, 8.0, 16.0, 32.0, 60.0, 60.0, 60.0]
        );
    }
    #[test]
    fn a_failed_delivery_stays_pending_and_backs_off() {
        let mut n = Notifier::new(Arc::new(|_| {}));
        n.offline = true;
        let ring = |notified| Ring {
            id: 1,
            time: "07:00".into(),
            label: String::new(),
            at: 1000.0,
            notified,
        };
        let state = State {
            ringing: vec![ring(false)],
            ..State::default()
        };
        let (rang, _) = n.announce(&state, 1000.0);
        assert!(rang.is_empty(), "not marked announced without delivery");
        assert_eq!(n.retries[&key(&state.ringing[0])], (1, 1002.0));
        assert_eq!(n.next_retry(), Some(1002.0));
        // inside the backoff nothing is tried again
        let (_, _) = n.announce(&state, 1001.0);
        assert_eq!(n.retries[&key(&state.ringing[0])].0, 1);
        // after it, the second failure waits longer
        n.announce(&state, 1002.0);
        assert_eq!(n.retries[&key(&state.ringing[0])], (2, 1006.0));
        // an entry that expired is not retried; one that is gone is forgotten
        n.announce(&state, 1000.0 + RING_EXPIRY_SECONDS);
        assert_eq!(n.retries[&key(&state.ringing[0])].0, 2);
        n.announce(&State::default(), 1010.0);
        assert!(n.retries.is_empty());
    }
}
