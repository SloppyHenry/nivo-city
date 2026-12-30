//! A stay from the button at the entrance to the way out: ticket, price and open rests.

use serde_json::{Value, json};

use super::Refusal;
use super::occupancy::Wish;
use super::site::{Gate, Site, Size, Way};
use super::state::{
    Driver, Event, MAX_DEBT, MAX_DEBTORS, MAX_TICKETS, Parking, Seen, Spot, between, half_of,
};
use super::ticket::{Payment, Ticket};

/// A car may ask at the machine from this far before to this far behind the boom (m).
const ASK: (f64, f64) = (-10.0, 1.5);

impl Parking {
    pub(super) fn ticket(&self, car: &str) -> Option<usize> {
        self.tickets.iter().position(|t| t.car == car)
    }

    pub(super) fn debt(&self, driver: &str) -> i64 {
        self.debts.get(driver).copied().unwrap_or(0)
    }

    /// Takes `due` and the open rest from before; what is not there stays open.
    pub(super) fn charge(&mut self, driver: &Driver, due: i64) -> Payment {
        let pay = driver.funds.split(due.saturating_add(self.debt(driver.id)));
        self.debts.remove(driver.id);
        if pay.open > 0 && self.debts.len() < MAX_DEBTORS {
            self.debts
                .insert(driver.id.to_string(), pay.open.min(MAX_DEBT));
        }
        pay
    }

    /// Free bays for new cars: those that are empty, less the cars still looking for one.
    pub fn free_for(&self, site: &Site, size: Option<Size>, but: &str) -> usize {
        let wish = Wish {
            size,
            ..Wish::default()
        };
        let looking = (self.tickets.iter())
            .filter(|t| {
                t.site == site.key && t.car != but && self.occupancy.bay_of(&t.car).is_none()
            })
            .count();
        self.occupancy
            .free(site, wish)
            .count()
            .saturating_sub(looking)
    }

    /// The button at the entrance. Opens the barrier; without one the ticket counts at once.
    pub fn enter(
        &mut self,
        key: &str,
        driver: &Driver,
        spot: Spot,
        size: Size,
        now: f64,
    ) -> Result<Payment, Refusal> {
        let i = self.index(key)?;
        let site = &self.sites[i];
        let gate = asked(site, Way::In, spot)?;
        if site.clearance.is_some_and(|c| size.height > c) {
            return Err(Refusal::TooTall);
        }
        let known = self.ticket(driver.car);
        if known.is_some_and(|t| self.tickets[t].site == key && self.tickets[t].inside) {
            return Err(Refusal::TooMany);
        }
        if self.free_for(site, Some(size), driver.car) == 0 {
            return Err(Refusal::Full);
        }
        let debt = self.debt(driver.id);
        let entry = site.rate.map_or(0, |r| r.entry);
        if driver.funds.total() < debt {
            return Err(Refusal::DebtOpen);
        }
        if driver.funds.total() < debt.saturating_add(entry) {
            return Err(Refusal::NotEnoughMoney);
        }
        // A ticket from elsewhere: that car is no longer there.
        if let Some(t) = known {
            self.tickets.remove(t);
        }
        if self.tickets.len() >= MAX_TICKETS {
            return Err(Refusal::TooMany);
        }
        self.tickets.push(Ticket::new(driver.car, key, now));
        self.changed = true;
        match gate {
            Some(g) => {
                self.barriers[i][g].open_for(driver.car);
                Ok(Payment::default())
            }
            None => Ok(self.admit(i, driver, now)),
        }
    }

    /// The car is inside now: the time runs, entry price and open rest are due.
    pub(super) fn admit(&mut self, i: usize, driver: &Driver, now: f64) -> Payment {
        let site = self.sites[i].key.clone();
        let entry = self.sites[i].rate.map_or(0, |r| r.entry);
        self.tickets.retain(|t| t.car != driver.car);
        if self.tickets.len() < MAX_TICKETS {
            let mut t = Ticket::new(driver.car, &site, now);
            t.inside = true;
            self.tickets.push(t);
        }
        self.changed = true;
        self.charge(driver, entry)
    }

    /// Pays at a machine inside, on foot or in the car: all of it or nothing.
    pub fn pay(
        &mut self,
        key: &str,
        driver: &Driver,
        spot: Spot,
        now: f64,
    ) -> Result<Payment, Refusal> {
        let i = self.index(key)?;
        if !self.sites[i].near(spot.at) {
            return Err(Refusal::TooFar);
        }
        let t = (self.ticket(driver.car))
            .filter(|t| self.tickets[*t].site == key && self.tickets[*t].inside)
            .ok_or(Refusal::NoTicket)?;
        let due = self.tickets[t].due(&self.sites[i].rate.unwrap_or_default(), now);
        let all = due.saturating_add(self.debt(driver.id));
        if all == 0 {
            return Err(Refusal::NothingDue);
        }
        if driver.funds.total() < all {
            return Err(Refusal::NotEnoughMoney);
        }
        self.tickets[t].pay(due, now);
        Ok(self.charge(driver, due))
    }

    /// The button at the way out. It always opens; a rest the money does not cover stays open.
    pub fn leave(
        &mut self,
        key: &str,
        driver: &Driver,
        spot: Spot,
        now: f64,
    ) -> Result<Payment, Refusal> {
        let i = self.index(key)?;
        let gate = asked(&self.sites[i], Way::Out, spot)?;
        let pay = self.settle(i, driver, now);
        match gate {
            Some(g) => self.barriers[i][g].open_for(driver.car),
            None => self.finish(driver.car),
        }
        self.changed = true;
        Ok(pay)
    }

    /// Pays what the ticket of site `i` costs at `now`; nothing without a ticket.
    pub(super) fn settle(&mut self, i: usize, driver: &Driver, now: f64) -> Payment {
        let site = &self.sites[i];
        let Some(t) = (self.ticket(driver.car)).filter(|t| self.tickets[*t].site == site.key)
        else {
            return Payment::default();
        };
        let due = self.tickets[t].due(&site.rate.unwrap_or_default(), now);
        if due == 0 {
            return Payment::default();
        }
        self.tickets[t].pay(due, now);
        self.charge(driver, due)
    }

    /// The stay is over: ticket and bay are free.
    pub(super) fn finish(&mut self, car: &str) {
        self.tickets.retain(|t| t.car != car);
        self.occupancy.release(car);
        self.changed = true;
    }

    /// A driven car moved from `from` to `to`.
    pub fn drive(
        &mut self,
        driver: &Driver,
        from: [f64; 2],
        to: Spot,
        length: f64,
        now: f64,
    ) -> Vec<Event> {
        let half = half_of(length);
        let car = driver.car.to_string();
        self.in_the_way.remove(&car);
        let mut out = Vec::new();
        if self.sites.iter().any(|s| s.near(to.at)) {
            self.cars.insert(
                car.clone(),
                Seen {
                    at: to.at,
                    y: to.y,
                    half,
                },
            );
        } else {
            self.cars.remove(&car);
        }
        if from != to.at && self.occupancy.release(&car) {
            self.changed = true;
        }
        for i in 0..self.sites.len() {
            if !self.sites[i].near(to.at) {
                continue;
            }
            for g in 0..self.sites[i].gates.len() {
                let gate = &self.sites[i].gates[g];
                let Some(ahead) = through(gate, from, to, half) else {
                    continue;
                };
                let inwards = ahead == (gate.way == Way::In);
                self.barriers[i][g].passed(&car);
                let site = self.sites[i].key.clone();
                if inwards {
                    if !self.has_ticket_inside(&car, &site) {
                        let pay = self.admit(i, driver, now);
                        out.push(Event::In {
                            car: car.clone(),
                            site,
                            pay,
                        });
                    }
                } else if self.has_ticket_inside(&car, &site) {
                    let pay = self.settle(i, driver, now);
                    self.finish(&car);
                    out.push(Event::Out {
                        car: car.clone(),
                        site,
                        pay,
                    });
                }
            }
        }
        out.extend(self.left_behind(driver, to.at, now));
        out
    }

    pub(super) fn has_ticket_inside(&self, car: &str, site: &str) -> bool {
        (self.ticket(car)).is_some_and(|t| self.tickets[t].inside && self.tickets[t].site == site)
    }

    /// Away from the site without passing a barrier (none there, or a jump): the stay ends too.
    pub(super) fn left_behind(&mut self, driver: &Driver, at: [f64; 2], now: f64) -> Option<Event> {
        let t = self.ticket(driver.car)?;
        let i = self.index(&self.tickets[t].site).ok()?;
        if self.sites[i].near(at) {
            return None;
        }
        let pay = self.settle(i, driver, now);
        self.finish(driver.car);
        let (car, site) = (driver.car.to_string(), self.sites[i].key.clone());
        Some(Event::Out { car, site, pay })
    }

    /// Someone else took the car away (tow service): what the stay cost is due.
    pub fn towed(&mut self, driver: &Driver, now: f64) -> Payment {
        let site = self
            .ticket(driver.car)
            .map(|t| self.tickets[t].site.clone());
        let pay = match site.and_then(|s| self.index(&s).ok()) {
            Some(i) => self.settle(i, driver, now),
            None => Payment::default(),
        };
        self.gone(driver.car);
        pay
    }

    /// The ticket of `car` and what `driver` owes: `{anlage, seit, betrag, frei_bis, offen}`.
    pub fn ticket_view(&self, driver: &str, car: &str, now: f64) -> Value {
        let open = self.debt(driver);
        let ticket = self
            .ticket(car)
            .map(|t| &self.tickets[t])
            .filter(|t| t.inside);
        let Some(t) = ticket else {
            return json!({ "offen": open });
        };
        let rate = self.site(&t.site).and_then(|s| s.rate).unwrap_or_default();
        json!({
            "anlage": t.site,
            "seit": t.since,
            "betrag": t.due(&rate, now),
            "frei_bis": t.paid_until.max(t.since + rate.free_s),
            "offen": open,
        })
    }
}

/// The gate a car at `spot` stands at; Ok(None) if the site has none that way.
pub(super) fn asked(site: &Site, way: Way, spot: Spot) -> Result<Option<usize>, Refusal> {
    if !site.gates.iter().any(|g| g.way == way) {
        let near = site.near(spot.at);
        return if near { Ok(None) } else { Err(Refusal::TooFar) };
    }
    let here = |g: &Gate| {
        g.way == way && g.on_level(spot.y) && g.along(spot.at).is_some_and(|s| between(s, ASK))
    };
    (site.gates.iter().position(here)).map_or(Err(Refusal::TooFar), |g| Ok(Some(g)))
}

/// Whether the way from `from` to `to` brought the whole car through `gate`: Some(true) in
/// its direction, Some(false) backwards.
fn through(gate: &Gate, from: [f64; 2], to: Spot, half: f64) -> Option<bool> {
    if !gate.on_level(to.y) {
        return None;
    }
    let (a, b) = (gate.along(from)?, gate.along(to.at)?);
    let clear = half + 0.3;
    if a < clear && b >= clear {
        Some(true)
    } else if a > -clear && b <= -clear {
        Some(false)
    } else {
        None
    }
}
