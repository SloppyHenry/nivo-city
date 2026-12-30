//! The lamps of a room, read from the list at the house (`technik_json`, Blender axes) and the
//! joints of the lamp models. Everything below is in Godot axes of the house.

use std::collections::BTreeMap;

use serde::Deserialize;

use super::space::dot;

pub type Vec3 = [f32; 3];
/// Columns x, y, z.
pub type Basis = [Vec3; 3];

/// The first three are the moving heads, in the order `lamp` lists their brightness.
#[derive(Clone, Copy, Debug, Deserialize, PartialEq, Eq, PartialOrd, Ord)]
pub enum Kind {
    #[serde(rename = "moving_head_beam")]
    Beam,
    #[serde(rename = "moving_head_spot")]
    Spot,
    #[serde(rename = "moving_head_wash")]
    Wash,
    #[serde(rename = "laser")]
    Laser,
    #[serde(rename = "led_bar")]
    LedBar,
    #[serde(rename = "strobo")]
    Strobe,
    #[serde(rename = "blinder")]
    Blinder,
    #[serde(rename = "par")]
    Par,
    #[serde(rename = "co2_duese")]
    Co2,
    #[serde(rename = "nebelmaschine")]
    Fog,
}

impl Kind {
    pub const ALL: [(Kind, &'static str); 10] = [
        (Kind::Beam, "moving_head_beam"),
        (Kind::Spot, "moving_head_spot"),
        (Kind::Wash, "moving_head_wash"),
        (Kind::Laser, "laser"),
        (Kind::LedBar, "led_bar"),
        (Kind::Strobe, "strobo"),
        (Kind::Blinder, "blinder"),
        (Kind::Par, "par"),
        (Kind::Co2, "co2_duese"),
        (Kind::Fog, "nebelmaschine"),
    ];

    pub fn is_head(self) -> bool {
        self <= Kind::Wash
    }

    pub fn max_pan(self) -> f32 {
        if self.is_head() { 4.7 } else { 0.6 }
    }

    pub fn max_tilt(self) -> f32 {
        match self {
            Kind::Beam | Kind::Spot | Kind::Wash => 2.1,
            Kind::Laser => 1.0,
            _ => 1.7,
        }
    }

    /// Throws a visible cone.
    pub fn has_cone(self) -> bool {
        self.is_head() || matches!(self, Kind::Par | Kind::Co2)
    }
}

#[derive(Clone, Debug)]
pub struct Lamp {
    pub kind: Kind,
    pub pos: Vec3,
    pub basis: Basis,
    /// -1 left, 1 right, 0 neither.
    pub side: f32,
    /// Place in its row and lamps of that kind in the row.
    pub index: usize,
    pub count: usize,
    /// How far down the truss can bring it (m).
    pub lift: f32,
    /// Sign of the tilt that leads to the middle of the room.
    pub inward: f32,
}

impl Lamp {
    /// Where it hangs with the trusses lowered by `rig` (0..1).
    pub fn at(&self, rig: f32) -> Vec3 {
        [self.pos[0], self.pos[1] - self.lift * rig, self.pos[2]]
    }

    /// -0.5..0.5 along the row.
    pub fn spread(&self) -> f64 {
        (self.index as f64 + 0.5) / self.count.max(1) as f64 - 0.5
    }
}

/// Heights of the joints of a lamp model, one above the other, and the angle of its beam.
#[derive(Clone, Copy, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Joints {
    /// Yoke above the base, head above the yoke (or base), lens above the head (m).
    pub buegel: f32,
    pub kopf: f32,
    pub linse: f32,
    /// Full angle of the beam (degrees).
    pub strahl_grad: f32,
}

#[derive(Clone, Copy, Debug)]
pub struct Hall {
    pub min: Vec3,
    pub max: Vec3,
}

pub struct Rig {
    pub lamps: Vec<Lamp>,
    pub joints: BTreeMap<Kind, Joints>,
    pub hall: Hall,
    pub seed: u64,
}

#[derive(Deserialize)]
struct RawLamp {
    art: serde_json::Value,
    pos: Vec3,
    #[serde(default)]
    rot: Vec3,
    #[serde(default)]
    gruppe: String,
    #[serde(default)]
    reihe: String,
    #[serde(default)]
    folge: i64,
    #[serde(default)]
    hub_m: f32,
}

#[derive(Deserialize)]
struct RawList {
    lampen: Vec<RawLamp>,
}

/// Blender (x, y, z) to Godot (x, z, -y).
fn godot(v: Vec3) -> Vec3 {
    [v[0], v[2], -v[1]]
}

/// Blender Euler XYZ (degrees) as a Godot basis.
fn basis(rot: Vec3) -> Basis {
    let turn = |v: Vec3| {
        let mut v = v;
        for (axis, deg) in rot.iter().enumerate() {
            let (s, c) = deg.to_radians().sin_cos();
            let (a, b) = ((axis + 1) % 3, (axis + 2) % 3);
            (v[a], v[b]) = (v[a] * c - v[b] * s, v[a] * s + v[b] * c);
        }
        godot(v)
    };
    // The Blender vectors that are x, y and z in Godot.
    [
        turn([1.0, 0.0, 0.0]),
        turn([0.0, 0.0, 1.0]),
        turn([0.0, -1.0, 0.0]),
    ]
}

impl Rig {
    /// Lamps of unknown kinds are left out; None without any lamp.
    pub fn read(list: &str, joints: &str, hall: Hall, seed: u64) -> Option<Rig> {
        let raw: RawList = serde_json::from_str(list).ok()?;
        let named: BTreeMap<String, Joints> = serde_json::from_str(joints).ok()?;
        let joints = Kind::ALL
            .iter()
            .filter_map(|(kind, name)| Some((*kind, *named.get(*name)?)))
            .collect();
        let known: Vec<(Kind, &RawLamp)> = raw
            .lampen
            .iter()
            .filter_map(|l| Some((serde_json::from_value(l.art.clone()).ok()?, l)))
            .collect();
        let mid: Vec<f32> = (0..3).map(|i| (hall.min[i] + hall.max[i]) * 0.5).collect();
        let mut lamps: Vec<Lamp> = Vec::new();
        for (kind, l) in &known {
            let row = known
                .iter()
                .filter(|(k, o)| k == kind && o.reihe == l.reihe);
            let (pos, basis) = (godot(l.pos), basis(l.rot));
            let way = [mid[0] - pos[0], 0.0, mid[2] - pos[2]];
            lamps.push(Lamp {
                kind: *kind,
                pos,
                basis,
                side: match l.gruppe.as_str() {
                    "links" => -1.0,
                    "rechts" => 1.0,
                    _ => 0.0,
                },
                index: row.clone().filter(|(_, o)| o.folge < l.folge).count(),
                count: row.count(),
                lift: l.hub_m.clamp(0.0, 30.0),
                inward: if dot(basis[2], way) < 0.0 { -1.0 } else { 1.0 },
            });
        }
        lamps.sort_by_key(|l| l.kind);
        (!lamps.is_empty()).then_some(Rig {
            lamps,
            joints,
            hall,
            seed,
        })
    }

    pub fn of(&self, kind: Kind) -> impl Iterator<Item = &Lamp> {
        self.lamps.iter().filter(move |l| l.kind == kind)
    }

    pub fn joints_of(&self, kind: Kind) -> Joints {
        self.joints.get(&kind).copied().unwrap_or_default()
    }
}
