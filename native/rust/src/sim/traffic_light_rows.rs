//! What is lit on the AI cars, for the light they throw around them (`car_light`).

use godot::prelude::*;

use super::traffic_node::{STRIDE, TrafficSimNative};
use super::traffic_signals as signals;
use crate::car_light::row::{self, Row};

/// Height of the lamps above the road (m).
const HIGH: f32 = 0.68;

#[godot_api(secondary)]
impl TrafficSimNative {
    /// One row (`CarLightNative.ROW`) per car, for an articulated bus one more for its rear.
    /// `state` from [`Self::state`]; `frame` leads from the traffic node into the world.
    #[func]
    fn light_rows(&self, state: PackedFloat32Array, frame: Transform3D) -> PackedFloat32Array {
        let Some(sim) = self.sim.as_ref() else {
            return PackedFloat32Array::new();
        };
        let mut out = Vec::new();
        let head = self.show.head_color();
        let rows = state.as_slice().as_chunks::<STRIDE>().0.iter();
        for (i, (s, car)) in rows.zip(self.show.lamps()).enumerate() {
            if self.dark(i, car.at.origin) {
                continue;
            }
            let flags = signals::flags(sim, i);
            let front = Row {
                color: head,
                head: 1.0,
                tail: if s[6] > 0.5 { row::BRAKE } else { row::TAIL },
                signs: lit(flags),
                half: car.half,
                front: car.front,
                rear: car.rear,
                high: HIGH,
                ..placed(frame * car.at)
            };
            match car.tail {
                None => front.write(&mut out),
                Some(t) => {
                    Row { tail: 0.0, ..front }.write(&mut out);
                    let back = placed(frame * t);
                    let signs = front.signs & !row::BLUE;
                    let (at, face) = (back.at, back.face);
                    Row {
                        at,
                        face,
                        signs,
                        head: 0.0,
                        ..front
                    }
                    .write(&mut out);
                }
            }
        }
        PackedFloat32Array::from(out)
    }
}

fn placed(t: Transform3D) -> Row {
    let ahead = t.basis.col_c();
    let long = ahead.x.hypot(ahead.z).max(1e-4);
    Row {
        at: [t.origin.x, t.origin.y, t.origin.z],
        face: [ahead.x / long, ahead.z / long],
        ..Row::default()
    }
}

/// The lamps the signal bits `flags` switch on.
pub fn lit(flags: u8) -> u8 {
    let on = |bit: u8, lamp: u8| if flags & bit != 0 { lamp } else { 0 };
    on(signals::HAZARD | signals::LEFT, row::LEFT)
        | on(signals::HAZARD | signals::RIGHT, row::RIGHT)
        | on(signals::SIREN, row::BLUE)
}
