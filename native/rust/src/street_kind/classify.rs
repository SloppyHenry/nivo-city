//! Construction kind per stretch of a street (counterpart of `StreetKind` in GDScript):
//! on the ground, on an embankment or in a cut, bridge, tunnel. It follows from the
//! profile against terrain and water; a forced kind (built as bridge or tunnel) wins
//! wherever the street leaves the ground.

/// Kinds, as in `StreetKind`.
pub const GROUND: u8 = 0;
pub const EMBANK: u8 = 1;
pub const BRIDGE: u8 = 2;
pub const TUNNEL: u8 = 3;

/// More than this above the ground (m): bridge.
pub const BRIDGE_ABOVE: f32 = 3.0;
/// More than this below the ground (m): tunnel.
pub const TUNNEL_BELOW: f32 = 6.0;
/// Deviation from which a forced bridge or tunnel takes over (m).
pub const FORCED_TOL: f32 = 0.5;
/// Deviation from which a street lies on an embankment or in a cut (m).
pub const EMBANK_TOL: f32 = 0.3;
/// Bridges and tunnels shorter than this (m) stay embankments/cuts; gaps shorter than
/// this between two bridges (tunnels) are bridged (tunneled) through.
pub const MIN_SPAN: f32 = 8.0;
/// Sample spacing along the line in m.
pub const SAMPLE: f32 = 2.0;

/// One place along the line.
#[derive(Clone, Copy, Debug)]
pub struct Sample {
    /// Station from the start in m.
    pub s: f32,
    pub road: f32,
    /// Natural terrain.
    pub ground: f32,
    /// Water level, if the place lies over water.
    pub water: Option<f32>,
}

/// Kind of one sample.
pub fn kind_of(p: &Sample, forced: u8) -> u8 {
    let d = p.road - p.ground;
    if let Some(w) = p.water
        && p.road >= w
    {
        return BRIDGE;
    }
    if forced == BRIDGE && d > FORCED_TOL {
        return BRIDGE;
    }
    if forced == TUNNEL && d < -FORCED_TOL {
        return TUNNEL;
    }
    if d > BRIDGE_ABOVE {
        BRIDGE
    } else if d < -TUNNEL_BELOW {
        TUNNEL
    } else if d.abs() > EMBANK_TOL {
        EMBANK
    } else {
        GROUND
    }
}

/// Stretches (start, end, kind) covering the whole line, in station order.
pub fn classify(samples: &[Sample], forced: u8) -> Vec<(f32, f32, u8)> {
    if samples.is_empty() {
        return Vec::new();
    }
    let kinds: Vec<u8> = samples.iter().map(|p| kind_of(p, forced)).collect();
    let wet: Vec<bool> = samples.iter().map(|p| p.water.is_some()).collect();
    let mut runs = runs_of(samples, &kinds, &wet);
    bridge_gaps(&mut runs);
    merge(&mut runs);
    drop_short(&mut runs);
    merge(&mut runs);
    runs.iter().map(|r| (r.a, r.b, r.kind)).collect()
}

#[derive(Clone, Copy, Debug)]
struct Run {
    a: f32,
    b: f32,
    kind: u8,
    wet: bool,
}

/// Runs of equal kind; borders halfway between two samples.
fn runs_of(samples: &[Sample], kinds: &[u8], wet: &[bool]) -> Vec<Run> {
    let last = samples[samples.len() - 1].s;
    let mut out: Vec<Run> = Vec::new();
    for i in 0..samples.len() {
        let a = if i == 0 {
            0.0
        } else {
            0.5 * (samples[i - 1].s + samples[i].s)
        };
        let b = if i + 1 == samples.len() {
            last
        } else {
            0.5 * (samples[i].s + samples[i + 1].s)
        };
        match out.last_mut() {
            Some(r) if r.kind == kinds[i] => {
                r.b = b;
                r.wet |= wet[i];
            }
            _ => out.push(Run {
                a,
                b,
                kind: kinds[i],
                wet: wet[i],
            }),
        }
    }
    out
}

/// Short ground/embankment gaps between two bridges (tunnels) become bridge (tunnel).
fn bridge_gaps(runs: &mut [Run]) {
    for i in 1..runs.len().saturating_sub(1) {
        let (p, n) = (runs[i - 1].kind, runs[i + 1].kind);
        let deep = p == n && (p == BRIDGE || p == TUNNEL);
        if deep && runs[i].kind <= EMBANK && runs[i].b - runs[i].a < MIN_SPAN {
            runs[i].kind = p;
        }
    }
}

/// Bridges and tunnels shorter than [`MIN_SPAN`] (not over water) become embankments.
fn drop_short(runs: &mut [Run]) {
    for r in runs.iter_mut() {
        if (r.kind == BRIDGE || r.kind == TUNNEL) && !r.wet && r.b - r.a < MIN_SPAN {
            r.kind = EMBANK;
        }
    }
}

fn merge(runs: &mut Vec<Run>) {
    let mut out: Vec<Run> = Vec::with_capacity(runs.len());
    for r in runs.iter() {
        match out.last_mut() {
            Some(l) if l.kind == r.kind => {
                l.b = r.b;
                l.wet |= r.wet;
            }
            _ => out.push(*r),
        }
    }
    *runs = out;
}
