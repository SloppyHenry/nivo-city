//! Tickets and what they cost. A ticket hangs on the car; whoever drives it pays. Nobody is
//! ever locked in: what the money does not cover stays open until the next parking.

use serde::{Deserialize, Deserializer, Serialize};

use super::site::Rate;

/// After paying, this long (s) to get out without paying again (two game hours).
pub const LEAVE_S: f64 = 120.0;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Ticket {
    #[serde(rename = "auto")]
    pub car: String,
    #[serde(rename = "anlage")]
    pub site: String,
    #[serde(rename = "seit")]
    pub since: f64,
    /// Paid so far for the time, without the entry price.
    #[serde(default, rename = "bezahlt", deserialize_with = "whole")]
    pub paid: i64,
    #[serde(default, rename = "bezahlt_bis")]
    pub paid_until: f64,
    /// False between the button and the way through the barrier.
    #[serde(default, rename = "drin")]
    pub inside: bool,
}

/// Godot writes whole numbers it once read as `3.0`.
fn whole<'de, D: Deserializer<'de>>(d: D) -> Result<i64, D::Error> {
    Ok(f64::deserialize(d)? as i64)
}

impl Ticket {
    pub fn new(car: &str, site: &str, now: f64) -> Ticket {
        Ticket {
            car: car.to_string(),
            site: site.to_string(),
            since: now,
            paid: 0,
            paid_until: 0.0,
            inside: false,
        }
    }

    /// Still to pay at `now`.
    pub fn due(&self, rate: &Rate, now: f64) -> i64 {
        if !self.inside || now <= self.paid_until {
            return 0;
        }
        (rate.price(now - self.since) - self.paid).max(0)
    }

    pub fn pay(&mut self, amount: i64, now: f64) {
        self.paid += amount;
        self.paid_until = now + LEAVE_S;
    }
}

/// Money of the player at hand.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Funds {
    pub cash: i64,
    pub bank: i64,
}

/// A payment to book: cash first, then the account; `open` is what was not there.
#[derive(Clone, Copy, Debug, Default, PartialEq, Serialize)]
pub struct Payment {
    #[serde(rename = "bar")]
    pub cash: i64,
    #[serde(rename = "konto")]
    pub bank: i64,
    #[serde(rename = "offen")]
    pub open: i64,
}

#[cfg(test)]
impl Payment {
    pub fn total(&self) -> i64 {
        self.cash + self.bank
    }
}

impl Funds {
    pub fn total(&self) -> i64 {
        self.cash.max(0).saturating_add(self.bank.max(0))
    }

    pub fn split(&self, due: i64) -> Payment {
        let due = due.max(0);
        let cash = due.min(self.cash.max(0));
        let bank = (due - cash).min(self.bank.max(0));
        Payment {
            cash,
            bank,
            open: due - cash - bank,
        }
    }
}
