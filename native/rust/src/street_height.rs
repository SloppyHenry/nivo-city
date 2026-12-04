//! Höhe auf Kreuzungsflächen (Gegenstück zu `StreetCluster.height_at` in
//! `src/world/streets/rules/street_cluster.gd`), für viele Punkte auf einmal.
//!
//! Je Punkt gilt die Höhe des nächsten Punkts auf den Kanten-Polylinien.
//! Rechenweg wie GDScript (Vektoren f32, Skalare f64), daher bitgleich.

use godot::prelude::*;

/// Statische Schnittstelle für GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct StreetHeightNative;

#[godot_api]
impl StreetHeightNative {
    /// Höhe je Punkt aus `queries` über die Polylinien `lines` (Reihenfolge
    /// wie `Cluster.edges`; bei Gleichstand gewinnt das erste Segment).
    #[func]
    fn heights_at(
        lines: Array<PackedVector3Array>,
        queries: PackedVector2Array,
    ) -> PackedFloat64Array {
        let segs: Vec<Segment> = lines
            .iter_shared()
            .flat_map(|l| {
                l.as_slice()
                    .windows(2)
                    .map(|w| Segment::new(w[0], w[1]))
                    .collect::<Vec<_>>()
            })
            .collect();
        queries
            .as_slice()
            .iter()
            .map(|&p| height_at(&segs, p))
            .collect()
    }
}

/// Ein Polylinien-Stück, vorbereitet für die Abstandsrechnung.
struct Segment {
    a: Vector2,
    seg: Vector2,
    len2: f64,
    y0: f64,
    y1: f64,
}

impl Segment {
    fn new(p: Vector3, q: Vector3) -> Self {
        let a = Vector2::new(p.x, p.z);
        let seg = Vector2::new(q.x, q.z) - a;
        let len2 = f64::from(seg.length_squared());
        Self {
            a,
            seg,
            len2,
            y0: f64::from(p.y),
            y1: f64::from(q.y),
        }
    }
}

fn height_at(segs: &[Segment], p: Vector2) -> f64 {
    let mut best = f64::INFINITY;
    let mut y = 0.0;
    for s in segs {
        let t = if s.len2 < 1e-12 {
            0.0
        } else {
            (f64::from((p - s.a).dot(s.seg)) / s.len2).clamp(0.0, 1.0)
        };
        let d = f64::from(p.distance_squared_to(s.a + s.seg * t as f32));
        if d < best {
            best = d;
            y = s.y0 + (s.y1 - s.y0) * t;
        }
    }
    y
}
