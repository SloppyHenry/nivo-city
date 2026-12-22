//! Order of the map check rules, free of Godot types so the map tools outside the game
//! (`native/map_mcp`) run exactly the same check.

use super::input::{Finding, Input, Out};
use super::{areas, index, net, place, shape};

/// Runs every rule.
pub fn check(inp: &Input) -> Vec<Finding> {
    let idx = index::EdgeIndex::build(inp);
    let deg = net::degrees(inp);
    let mut out = Out::default();
    place::start(inp, &idx, &mut out);
    net::islands(inp, &idx, &mut out);
    net::loose_ends(inp, &idx, &deg, &mut out);
    shape::grades(inp, &mut out);
    shape::curves(inp, &mut out);
    place::streets_in_water(inp, &mut out);
    place::houses(inp, &idx, &mut out);
    place::stops(inp, &idx, &mut out);
    place::tunnels(inp, &deg, &mut out);
    areas::starts(inp, &mut out);
    areas::zone_streets(inp, &idx, &mut out);
    areas::zone_overlaps(inp, &mut out);
    out.list
}
