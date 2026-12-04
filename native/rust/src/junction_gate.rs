//! Kreuzende Abbiegewege je Knoten (Gegenstück zu `JunctionGate.build` in
//! `src/world/traffic/lanes/junction_gate.gd`).
//!
//! Ein Hüllrechteck je Weg sortiert die meisten Paare vorab aus; nur die
//! übrigen Segmentpaare prüft Godots `Geometry2D.segment_intersects_segment`.
//! Dadurch bleibt das Ergebnis bitgleich zur GDScript-Fassung.

use godot::classes::Geometry2D;
use godot::prelude::*;

/// Sicherheitsrand (m) für den Hüllrechteck-Vortest.
const PAD: f32 = 1e-3;

/// Statische Schnittstelle für GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct JunctionGateNative;

#[godot_api]
impl JunctionGateNative {
    /// Je Weg `k` die Liste der kreuzenden Wege (Indizes in diese Eingabe).
    /// Verglichen wird nur innerhalb derselben `groups[k]`; Reihenfolge der
    /// Treffer wie die Eingabe. `next0`: erstes Ziel oder -1.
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
}

/// Abbiegeweg in der xz-Ebene samt Hüllrechteck.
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

    /// Schneiden sich die Linienzüge? (Segmentpaare in GDScript-Reihenfolge.)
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
