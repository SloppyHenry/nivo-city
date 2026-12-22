//! Street events, jobs, rain and emergency calls between the crowd and the host
//! ([`CrowdSimNative`]; the server's side is `StreetDesk`).

use godot::prelude::*;

use super::crowd::Crowd;
use super::crowd_node::CrowdSimNative;
use super::wishes::{Outcome, State};
use super::{crowd_dogs, street_events, wishes};

fn outcome(o: &Outcome) -> serde_json::Value {
    serde_json::json!({
        "spieler": o.player,
        "bewohner": if o.person < 0 { String::new() } else { super::bewohner::key(o.person) },
        "art": o.kind,
        "stand": match o.state {
            State::Taken => "angenommen",
            State::Done => "erledigt",
            State::Failed => "vorbei",
        },
        "geld": o.money,
        "beziehung": o.regard,
        "ansehen": o.standing,
        "strassenruf": o.cred,
        "text": o.text,
        "ziel": o.to,
    })
}

/// Loose dogs near `at` for guests: count u8, then per dog person u16, x, z on the 10 cm
/// grid (optional last section of `TrafficCodec`).
fn pack_dogs(c: &Crowd, at: Vector2, radius: f32) -> Vec<u8> {
    use super::node::{near, q_xz};
    let mut out = vec![0u8];
    for (i, w) in c.walkers.iter().enumerate() {
        let Some(d) = w.dog.as_ref().filter(|d| d.act == crowd_dogs::Act::Loose) else {
            continue;
        };
        if out[0] == u8::MAX || !near(at, d.pos[0], d.pos[1], radius) {
            continue;
        }
        out[0] += 1;
        out.extend_from_slice(&(i as u16).to_le_bytes());
        out.extend_from_slice(&q_xz(d.pos[0]).to_le_bytes());
        out.extend_from_slice(&q_xz(d.pos[1]).to_le_bytes());
    }
    out
}

#[godot_api(secondary)]
impl CrowdSimNative {
    /// Players in the street: ids, places (xz), modes (`PlayerModeSwitch.Mode`), `dt` s since
    /// the last call.
    #[func]
    fn set_players(
        &mut self,
        ids: PackedStringArray,
        at: PackedVector2Array,
        modes: PackedByteArray,
        dt: f32,
    ) {
        let Some(c) = self.crowd.as_mut() else {
            return;
        };
        let who = ids
            .as_slice()
            .iter()
            .zip(at.as_slice())
            .zip(modes.as_slice());
        let list = who
            .map(|((id, p), &m)| (id.to_string(), [p.x, p.y], m))
            .collect();
        c.wishes.set_players(list, dt);
    }

    /// Rain now (0..1), and at which rain person `i` opens an umbrella (above 1: has none).
    #[func]
    fn set_rain(&mut self, rain: f32) {
        if let Some(c) = self.crowd.as_mut() {
            c.places.rain = rain.clamp(0.0, 1.0);
        }
    }

    #[func]
    fn set_umbrella(&mut self, i: i64, opens_at: f32) {
        if let Some(w) = self
            .crowd
            .as_mut()
            .and_then(|c| c.walkers.get_mut(i as usize))
        {
            w.mood.opens_at = opens_at;
        }
    }

    /// Player `id` talks to person `i`: what they ask for as part of a street event, "" if
    /// nothing. The job counts as taken ([`Self::take_outcomes`]).
    #[func]
    fn ask_wish(&mut self, id: GString, i: i64) -> GString {
        let Some(c) = self.crowd.as_mut() else {
            return GString::new();
        };
        let text = wishes::ask(c, &id.to_string(), i as usize).unwrap_or_default();
        GString::from(text.as_str())
    }

    /// What came of the jobs since the last call: JSON list of {spieler, bewohner, art, stand
    /// (angenommen, erledigt, vorbei), geld, beziehung, ansehen, strassenruf, text, ziel}.
    #[func]
    fn take_outcomes(&mut self) -> GString {
        let list: Vec<serde_json::Value> = self.crowd.as_mut().map_or(Vec::new(), |c| {
            c.wishes.out.drain(..).map(|o| outcome(&o)).collect()
        });
        GString::from(serde_json::Value::Array(list).to_string().as_str())
    }

    /// Street events for the traffic since the last call, four values each: event number,
    /// x, z, seconds (0 = over).
    #[func]
    fn take_street_events(&mut self) -> PackedFloat32Array {
        let Some(c) = self.crowd.as_mut() else {
            return PackedFloat32Array::new();
        };
        (c.events.outbox.drain(..))
            .flat_map(|(id, _, at, left)| [id as f32, at[0], at[1], left])
            .collect()
    }

    /// The traffic's answer to event `id`: where its car stands, `Vector2.INF` for none.
    #[func]
    fn street_car(&mut self, id: i64, at: Vector2) {
        if let Some(c) = self.crowd.as_mut() {
            let at = at.x.is_finite().then_some([at.x, at.y]);
            street_events::car_found(c, id as u32, at);
        }
    }

    /// Street events now, four values each: kind (0 busker, 1 breakdown, 2 quarrel,
    /// 3 runaway dog, 4 passenger, 5 missed bus), x, z, person.
    #[func]
    fn street_events(&self) -> PackedFloat32Array {
        let list = self.crowd.as_ref().map(|c| c.events.list.as_slice());
        (list.unwrap_or_default().iter())
            .flat_map(|e| {
                let who = e.cast.first().map_or(-1.0, |&i| i as f32);
                [e.kind.code() as f32, e.at[0], e.at[1], who]
            })
            .collect()
    }

    /// Starts an event of `kind` near `who` now (development tools and tests).
    #[func]
    fn start_street_event(&mut self, kind: i64, who: Vector2) -> bool {
        use street_events::Kind::*;
        let kinds = [Busker, Breakdown, Quarrel, LostDog, Passenger, MissedBus];
        let (Some(c), Some(&k)) = (self.crowd.as_mut(), kinds.get(kind as usize)) else {
            return false;
        };
        let mut p = std::mem::take(&mut c.events);
        let ok = street_events::begin(c, &mut p, k, [who.x, who.y], |_, _| true);
        c.events = p;
        ok
    }

    /// Open emergency calls, three values each: unit (1 ambulance, 2 police), x, z.
    #[func]
    fn emergency_calls(&self) -> PackedFloat32Array {
        let list = self.crowd.as_ref().map(|c| c.services.calls.as_slice());
        (list.unwrap_or_default().iter())
            .flat_map(|k| [k.unit as f32, k.at[0], k.at[1]])
            .collect()
    }

    /// Emergency cars on their way (`TrafficSimNative.emergency`).
    #[func]
    fn set_units(&mut self, units: PackedFloat32Array) {
        if let Some(c) = self.crowd.as_mut() {
            let list = (units.as_slice().as_chunks::<4>().0.iter())
                .map(|u| (u[0] as u8, [u[1], u[2]], u[3] > 0.5))
                .collect();
            c.services.set_units(list);
        }
    }

    /// Loose dogs within `radius` of `at` for guests (last section of `TrafficCodec`).
    #[func]
    fn pack_dogs(&self, at: Vector2, radius: f32) -> PackedByteArray {
        let c = self.crowd.as_ref();
        PackedByteArray::from(c.map_or(vec![0], |c| pack_dogs(c, at, radius)))
    }
}
