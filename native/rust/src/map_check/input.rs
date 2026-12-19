//! Flat input of the map check (packed by `MapCheckPack` in GDScript) and the findings.

/// Segment flags (bit field in `Seg::flags`).
pub const DRIVABLE: i32 = 1;
/// Kind `bruecke`: deck over the canal band.
pub const CANAL_BRIDGE: i32 = 2;
/// `bauart` = bridge.
pub const BUILT_BRIDGE: i32 = 4;
/// `bauart` = tunnel.
pub const BUILT_TUNNEL: i32 = 8;
/// Footpath, gravel or forest path (`parkweg`).
pub const PATH: i32 = 16;
/// Rail (`gleis`).
pub const RAIL: i32 = 32;
/// The segment carries a stored `profil` (its heights are final, no automatic bridge).
pub const PROFILE: i32 = 64;

/// One street segment: a slice of the point list plus class, flags and its end nodes.
#[derive(Clone, Copy, Debug, Default)]
pub struct Seg {
    pub start: usize,
    pub count: usize,
    pub cls: usize,
    pub flags: i32,
    pub a: usize,
    pub b: usize,
}

impl Seg {
    pub fn has(&self, flag: i32) -> bool {
        self.flags & flag != 0
    }
}

/// Placed building as an oriented rectangle: centre, rotation (rad) and half sizes.
#[derive(Clone, Copy, Debug, Default)]
pub struct House {
    pub x: f32,
    pub z: f32,
    pub rot: f32,
    pub hx: f32,
    pub hz: f32,
}

impl House {
    /// true if (x, z) lies inside the rectangle (plus `margin`).
    pub fn contains(&self, x: f32, z: f32, margin: f32) -> bool {
        let (dx, dz) = (x - self.x, z - self.z);
        let (s, c) = self.rot.sin_cos();
        let lx = dx * c - dz * s;
        let lz = dx * s + dz * c;
        lx.abs() <= self.hx + margin && lz.abs() <= self.hz + margin
    }
}

/// Elliptic square (centre, radii, angle in rad).
#[derive(Clone, Copy, Debug, Default)]
pub struct Plaza {
    pub x: f32,
    pub z: f32,
    pub rx: f32,
    pub rz: f32,
    pub angle: f32,
}

/// Margin around a square in m (street ends lie on its edge), like `MapPlazaLinks.MARGIN`.
const PLAZA_MARGIN: f32 = 8.0;

impl Plaza {
    pub fn contains(&self, x: f32, z: f32) -> bool {
        let (dx, dz) = (x - self.x, z - self.z);
        let (s, c) = (-self.angle).sin_cos();
        let lx = dx * c - dz * s;
        let lz = dx * s + dz * c;
        let u = lx / (self.rx + PLAZA_MARGIN);
        let v = lz / (self.rz + PLAZA_MARGIN);
        u * u + v * v <= 1.0
    }
}

/// Player start.
#[derive(Clone, Copy, Debug, Default)]
pub struct Start {
    pub x: f32,
    pub z: f32,
    pub rot: f32,
    pub set: bool,
}

/// Everything the check reads.
#[derive(Default)]
pub struct Input {
    /// x, z, y per point; every segment's polyline including both ends.
    pub pts: Vec<[f32; 3]>,
    pub segs: Vec<Seg>,
    pub node_count: usize,
    /// Grade limit and minimum curve radius per street class.
    pub grades: Vec<f32>,
    pub radii: Vec<f32>,
    /// Gates and turning circles: x, z, reach.
    pub anchors: Vec<[f32; 3]>,
    pub plazas: Vec<Plaza>,
    pub houses: Vec<House>,
    pub stops: Vec<[f32; 2]>,
    pub start: Start,
    pub water: super::water::Water,
    /// Tunnel rules only where the game knows tunnels.
    pub tunnels: bool,
    /// Zone polygons, no-go area polygons and every player start (xz).
    pub zones: Vec<super::areas::Poly>,
    pub blocked: Vec<super::areas::Poly>,
    pub starts: Vec<[f32; 2]>,
}

impl Input {
    pub fn line(&self, s: &Seg) -> &[[f32; 3]] {
        let end = (s.start + s.count).min(self.pts.len());
        &self.pts[s.start.min(end)..end]
    }

    pub fn grade_limit(&self, cls: usize) -> f32 {
        self.grades.get(cls).copied().unwrap_or(0.12)
    }

    pub fn min_radius(&self, cls: usize) -> f32 {
        self.radii.get(cls).copied().unwrap_or(0.0)
    }
}

/// Kinds of findings; GDScript (`MapCheckText`) holds severity and German text.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    LooseEnd = 0,
    Island = 1,
    Steep = 2,
    TightCurve = 3,
    HouseNoStreet = 4,
    HouseInWater = 5,
    StreetInWater = 6,
    NoStart = 7,
    StartInWater = 8,
    StartInHouse = 9,
    StopNoStreet = 10,
    TunnelNoExit = 11,
    PortalUnderWater = 12,
    StartBlocked = 13,
    ZoneNoStreet = 14,
    ZonesOverlap = 15,
}

/// One finding: kind, place (xz) and two values (e.g. measured and allowed).
#[derive(Clone, Copy, Debug)]
pub struct Finding {
    pub kind: Kind,
    pub x: f32,
    pub z: f32,
    pub a: f32,
    pub b: f32,
}

/// At most this many findings of one kind (the list stays readable, the check fast).
pub const MAX_PER_KIND: usize = 50;

/// Collects findings, capped per kind.
#[derive(Default)]
pub struct Out {
    pub list: Vec<Finding>,
    counts: [usize; 16],
}

impl Out {
    pub fn add(&mut self, kind: Kind, p: [f32; 2], a: f32, b: f32) {
        let k = kind as usize;
        if self.counts[k] >= MAX_PER_KIND {
            return;
        }
        self.counts[k] += 1;
        self.list.push(Finding {
            kind,
            x: p[0],
            z: p[1],
            a,
            b,
        });
    }
}
