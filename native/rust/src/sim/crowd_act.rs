//! What a person shows of their reaction ([`super::crowd_react`]): one code for the display
//! and the guests (`TrafficCodec`, `CitizenReact`).

use super::crowd::Crowd;
use super::crowd_dodge::SCARED;
use super::crowd_hit::Phase;
use super::crowd_react::Act;

/// Reaction code of person `i` (companions show their own) and the yaw they look toward.
pub fn of(c: &Crowd, i: usize) -> (u8, f32) {
    let h = &c.walkers[i].hit;
    match h.phase {
        Phase::Alert(t) if t.is_finite() => return (SCARED, c.walkers[i].yaw),
        Phase::Dodge(_) => return (h.style, h.yaw),
        Phase::Water => return (h.wet.code(), h.yaw),
        _ => {}
    }
    if super::crowd_night::shows(c, i) {
        return (Act::Drunk as u8, c.walkers[i].yaw);
    }
    if super::crowd_night::smokes(c, i) {
        return (Act::Smoke as u8, c.walkers[i].yaw);
    }
    let r = &c.walkers[i].react;
    let code = r.act as u8;
    let yaw = if r.act == Act::None {
        c.walkers[i].yaw
    } else {
        libm::atan2f(r.face[0], r.face[1])
    };
    (code, yaw)
}

/// Reaction code (low five bits) and head turn relative to the body in eighths of a turn
/// (top three bits) of person `i` for guests.
pub fn byte(c: &Crowd, i: usize) -> u8 {
    let (code, yaw) = of(c, i);
    if code == 0 {
        return 0;
    }
    let w = &c.walkers[i];
    let rel = yaw - if w.hit.holds() { w.hit.yaw } else { w.yaw };
    let eighth = std::f32::consts::TAU / 8.0;
    let sector = ((rel / eighth).round() as i32).rem_euclid(8) as u8;
    (code & 31) | (sector << 5)
}
