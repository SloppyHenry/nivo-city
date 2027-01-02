//! Crossing turn paths per node (counterpart to `JunctionGate.build` in
//! `src/world/traffic/lanes/junction_gate.gd`).
//!
//! A bounding rectangle per path sorts out most pairs up front; only the
//! remaining segment pairs are checked with Godot's `Geometry2D.segment_intersects_segment`.
//! This keeps the result bit-identical to the GDScript version.

use godot::classes::Geometry2D;
use godot::prelude::*;

/// Safety margin (m) for the bounding-box pre-test.
const PAD: f32 = 1e-3;

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct JunctionGateNative;

#[godot_api]
impl JunctionGateNative {
    /// For each path `k`, the list of crossing paths (indices into this input).
    /// Only paths within the same `groups[k]` are compared; hits keep the input
    /// order. `next0`: first target or -1.
    #[func]
    fn conflicts(
        points: Array<PackedVector3Array>,
        src: PackedInt32Array,
        next0: PackedInt32Array,
        groups: PackedInt32Array,
    ) -> Array<PackedInt32Array> {
        let ways: Vec<Way> = points.iter_shared().map(|p| Way::new(&p)).collect();
        let (src, next0, groups) = (src.as_slice(), next0.as_slice(), groups.as_slice());
        let mut geo = Geometry2D::singleton();
        let mut out = Array::new();
        for a in 0..ways.len() {
            let hits: PackedInt32Array = (0..ways.len())
                .filter(|&b| a != b && groups[a] == groups[b] && src[a] != src[b])
                .filter(|&b| {
                    (next0[a] >= 0 && next0[a] == next0[b]) || ways[a].crosses(&ways[b], &mut geo)
                })
                .map(|b| b as i32)
                .collect();
            out.push(&hits);
        }
        out
    }

    /// Oncoming turns at lights that must not be driven together, for the GDScript traffic;
    /// the Rust traffic adds the same itself (`sim::turns`). The net as for `LaneSimNative`.
    #[func]
    fn oncoming(
        points: Array<PackedVector3Array>,
        kinds: PackedInt32Array,
        speeds: PackedFloat64Array,
        next: Array<PackedInt32Array>,
        attrs: PackedInt32Array,
    ) -> VarDictionary {
        let net = crate::sim::node::net_from(points, kinds, speeds, next, attrs);
        let mut out = VarDictionary::new();
        for (link, hits) in crate::sim::turns::oncoming(&net) {
            out.set(link, &PackedInt32Array::from(&hits[..]));
        }
        out
    }
}

/// Turning path in the xz plane plus its bounding box.
struct Way {
    pts: Vec<Vector2>,
    lo: Vector2,
    hi: Vector2,
}

impl Way {
    fn new(points: &PackedVector3Array) -> Self {
        let pts: Vec<Vector2> = points
            .as_slice()
            .iter()
            .map(|v| Vector2::new(v.x, v.z))
            .collect();
        let first = pts.first().copied().unwrap_or(Vector2::ZERO);
        let (lo, hi) = pts.iter().fold((first, first), |(lo, hi), p| {
            (lo.coord_min(*p), hi.coord_max(*p))
        });
        Self { pts, lo, hi }
    }

    fn boxes_touch(&self, o: &Way) -> bool {
        self.lo.x <= o.hi.x + PAD
            && o.lo.x <= self.hi.x + PAD
            && self.lo.y <= o.hi.y + PAD
            && o.lo.y <= self.hi.y + PAD
    }

    /// Do the polylines intersect? (Segment pairs in GDScript order.)
    fn crosses(&self, o: &Way, geo: &mut Gd<Geometry2D>) -> bool {
        if self.pts.len() < 2 || o.pts.len() < 2 || !self.boxes_touch(o) {
            return false;
        }
        self.pts.windows(2).any(|a| {
            o.pts.windows(2).any(|b| {
                !geo.segment_intersects_segment(a[0], a[1], b[0], b[1])
                    .is_nil()
            })
        })
    }
}
