//! One bounded HTTPS GET of the public services behind `weather` and `map`.
//! The URL may carry coordinates or a place: it never reaches a message.
use super::Fail;
use crate::common;
use std::{io::Read, time::Duration};

/// `variable` names the loopback server of the tests.
pub fn get(variable: &str, url: &str, service: &str, limit: u64) -> Result<Vec<u8>, Fail> {
    let request = ureq::AgentBuilder::new()
        .timeout(Duration::from_secs(10))
        .user_agent("Cortetsu")
        .build()
        .get(&common::endpoint(variable, url));
    let response = match request.call() {
        Ok(response) => response,
        Err(ureq::Error::Status(429, _)) => {
            return Err(Fail::new(
                "rate_limited",
                format!("{service} limita las consultas; espera unos minutos"),
            ));
        }
        Err(ureq::Error::Status(status, _)) => {
            return Err(Fail::new(
                "failed",
                format!("{service} falló (HTTP {status})"),
            ));
        }
        Err(ureq::Error::Transport(_)) => {
            return Err(Fail::new("offline", format!("Sin conexión con {service}")));
        }
    };
    let mut bytes = Vec::new();
    response
        .into_reader()
        .take(limit + 1)
        .read_to_end(&mut bytes)
        .map_err(|_| Fail::new("offline", format!("{service} cortó la respuesta")))?;
    if bytes.len() as u64 > limit {
        return Err(Fail::bad());
    }
    Ok(bytes)
}
