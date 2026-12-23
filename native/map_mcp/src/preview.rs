//! Top view of a map as PNG: shaded terrain, water, zones, streets by class, houses, plants,
//! stops, player starts and (optionally) check findings. x runs right, z runs down, a faint
//! line every 100 m. Night colours: dark ground, warm streets and houses, no violet.

use crate::check::{self, Finding};
use crate::geo::{self, P};
use crate::map::Map;
use crate::preview_streets;
use crate::streets::num;
use serde_json::Value;

pub type Rgb = [u8; 3];
const GROUND: Rgb = [24, 28, 34];
const WATER: Rgb = [16, 48, 62];
const GRID: Rgb = [40, 44, 50];
const HOUSE: Rgb = [214, 168, 92];
const HOUSE_EDGE: Rgb = [96, 70, 40];
const PLANT: Rgb = [70, 128, 78];
const START: Rgb = [250, 250, 235];
const STOP: Rgb = [90, 170, 240];
const ERROR: Rgb = [255, 120, 40];
const ZONE: Rgb = [200, 190, 120];
const PLAZA: Rgb = [170, 165, 185];
const AREA: Rgb = [220, 90, 200];

pub struct Image {
    pub w: usize,
    pub h: usize,
    px: Vec<Rgb>,
    /// World box (x0, z0, x1, z1) and meters per pixel.
    pub box_: [f32; 4],
    pub mpp: f32,
}

impl Image {
    fn new(box_: [f32; 4], max_px: usize) -> Image {
        let (ww, wd) = ((box_[2] - box_[0]).max(1.0), (box_[3] - box_[1]).max(1.0));
        let mpp = ww.max(wd) / max_px.max(16) as f32;
        let (w, h) = ((ww / mpp).ceil() as usize, (wd / mpp).ceil() as usize);
        Image {
            w,
            h,
            px: vec![GROUND; w * h],
            box_,
            mpp,
        }
    }

    fn to_px(&self, p: P) -> (f32, f32) {
        (
            (p[0] - self.box_[0]) / self.mpp,
            (p[1] - self.box_[1]) / self.mpp,
        )
    }

    fn world(&self, x: usize, y: usize) -> P {
        [
            self.box_[0] + (x as f32 + 0.5) * self.mpp,
            self.box_[1] + (y as f32 + 0.5) * self.mpp,
        ]
    }

    fn set(&mut self, x: i64, y: i64, c: Rgb, a: f32) {
        if x < 0 || y < 0 || x >= self.w as i64 || y >= self.h as i64 {
            return;
        }
        let p = &mut self.px[y as usize * self.w + x as usize];
        for i in 0..3 {
            p[i] = (p[i] as f32 + (c[i] as f32 - p[i] as f32) * a).round() as u8;
        }
    }

    /// Thick line in world units (`width` m, at least one pixel).
    pub fn line(&mut self, a: P, b: P, width: f32, c: Rgb) {
        let r = (width * 0.5 / self.mpp).max(0.5);
        let (pa, pb) = (self.to_px(a), self.to_px(b));
        let x0 = (pa.0.min(pb.0) - r).floor() as i64;
        let x1 = (pa.0.max(pb.0) + r).ceil() as i64;
        let y0 = (pa.1.min(pb.1) - r).floor() as i64;
        let y1 = (pa.1.max(pb.1) + r).ceil() as i64;
        for y in y0.max(0)..=y1.min(self.h as i64 - 1) {
            for x in x0.max(0)..=x1.min(self.w as i64 - 1) {
                let q = [x as f32 + 0.5, y as f32 + 0.5];
                let d = geo::dist(geo::closest(q, [pa.0, pa.1], [pb.0, pb.1]).0, q);
                if d <= r {
                    self.set(x, y, c, 1.0);
                }
            }
        }
    }

    fn poly(&mut self, poly: &[P], c: Rgb, a: f32) {
        let pts: Vec<P> = poly
            .iter()
            .map(|p| {
                let q = self.to_px(*p);
                [q.0, q.1]
            })
            .collect();
        let (mut x0, mut y0, mut x1, mut y1) = (f32::MAX, f32::MAX, f32::MIN, f32::MIN);
        for p in &pts {
            (x0, y0, x1, y1) = (x0.min(p[0]), y0.min(p[1]), x1.max(p[0]), y1.max(p[1]));
        }
        for y in (y0.floor().max(0.0) as i64)..=(y1.ceil().min(self.h as f32 - 1.0) as i64) {
            for x in (x0.floor().max(0.0) as i64)..=(x1.ceil().min(self.w as f32 - 1.0) as i64) {
                if geo::inside(&pts, [x as f32 + 0.5, y as f32 + 0.5]) {
                    self.set(x, y, c, a);
                }
            }
        }
    }

    fn dot(&mut self, p: P, radius_px: f32, c: Rgb) {
        let (cx, cy) = self.to_px(p);
        let r = radius_px.max(0.6);
        for y in (cy - r).floor() as i64..=(cy + r).ceil() as i64 {
            for x in (cx - r).floor() as i64..=(cx + r).ceil() as i64 {
                if (x as f32 + 0.5 - cx).hypot(y as f32 + 0.5 - cy) <= r {
                    self.set(x, y, c, 1.0);
                }
            }
        }
    }

    pub fn png(&self) -> Vec<u8> {
        let mut out = Vec::new();
        {
            let mut enc = png::Encoder::new(&mut out, self.w as u32, self.h as u32);
            enc.set_color(png::ColorType::Rgb);
            enc.set_depth(png::BitDepth::Eight);
            let mut wr = enc.write_header().expect("png header");
            let flat: Vec<u8> = self.px.iter().flatten().copied().collect();
            wr.write_image_data(&flat).expect("png data");
        }
        out
    }
}

/// Outline of a square or roundabout.
fn ring(img: &mut Image, p: &Value) {
    let r = num(p, "radius");
    let (rx, ry) = (num(p, "rx").max(r), num(p, "ry").max(r));
    let turn = num(p, "angle_deg").to_radians();
    let at = |i: u8| {
        let (s, c) = (f32::from(i) * std::f32::consts::TAU / 32.0).sin_cos();
        let (x, z) = (c * rx * 0.8, s * ry * 0.8);
        [
            num(p, "x") + x * turn.cos() - z * turn.sin(),
            num(p, "z") + x * turn.sin() + z * turn.cos(),
        ]
    };
    let w = (rx.min(ry) * 0.35).max(2.0 * img.mpp);
    for i in 0..32 {
        img.line(at(i), at(i + 1), w, PLAZA);
    }
}

/// Whole map box: terrain grid, else the bounds.
pub fn default_box(map: &Map) -> [f32; 4] {
    match &map.terrain {
        Some(t) => [
            t.ox,
            t.oz,
            t.ox + t.cols as f32 * t.cell,
            t.oz + t.rows as f32 * t.cell,
        ],
        None => map.bounds(),
    }
}

pub fn render(map: &Map, box_: [f32; 4], max_px: usize, findings: Option<&[Finding]>) -> Image {
    let mut img = Image::new(box_, max_px.clamp(64, 2048));
    ground(map, &mut img);
    grid_lines(&mut img);
    for z in map.list("zonen") {
        let poly = crate::pack::poly(z.get("punkte"));
        img.poly(&poly, ZONE, 0.12);
    }
    for a in map.sub("gruen", "flaechen") {
        let poly = crate::pack::poly(a.get("points"));
        if poly.len() >= 3 {
            img.poly(&poly, PLANT, 0.25);
        }
    }
    preview_streets::draw(map, &mut img);
    for p in map.list("plaetze") {
        ring(&mut img, p);
    }
    for o in map.list("orte") {
        let mut poly = crate::pack::poly(o.get("punkte"));
        if poly.len() >= 3 {
            poly.push(poly[0]);
            let w = 1.5 * img.mpp;
            poly.windows(2).for_each(|e| img.line(e[0], e[1], w, AREA));
        }
    }
    for (_, poly) in check::house_polys(map) {
        img.poly(&poly, HOUSE_EDGE, 1.0);
        let c = geo::lerp(poly[0], poly[2], 0.5);
        let inner: Vec<P> = poly
            .iter()
            .map(|p| geo::lerp(*p, c, (1.2 * img.mpp / geo::dist(*p, c).max(0.1)).min(0.5)))
            .collect();
        img.poly(&inner, HOUSE, 1.0);
    }
    let r = (1.2 / img.mpp).max(0.7);
    for o in map.sub("gruen", "objekte") {
        img.dot([num(o, "x"), num(o, "z")], r, PLANT);
    }
    for o in map.list("orte").iter().filter(|o| o.get("x").is_some()) {
        img.dot([num(o, "x"), num(o, "z")], 2.5, AREA);
    }
    for s in map.list("haltepunkte") {
        img.dot([num(s, "x"), num(s, "z")], 2.5, STOP);
    }
    let ps = map.doc.get("spieler_start").cloned().unwrap_or(Value::Null);
    img.dot([num(&ps, "x"), num(&ps, "z")], 4.0, START);
    for s in map.list("starts") {
        img.dot([num(s, "x"), num(s, "z")], 3.0, START);
    }
    for f in findings.into_iter().flatten() {
        let (d, p) = (4.0 * img.mpp, f.at);
        img.line(
            [p[0] - d, p[1] - d],
            [p[0] + d, p[1] + d],
            1.5 * img.mpp,
            ERROR,
        );
        img.line(
            [p[0] - d, p[1] + d],
            [p[0] + d, p[1] - d],
            1.5 * img.mpp,
            ERROR,
        );
    }
    img
}

fn ground(map: &Map, img: &mut Image) {
    let Some(t) = &map.terrain else {
        return;
    };
    let water = t.water_view(map.canal());
    let (lo, hi) = t
        .heights
        .iter()
        .fold((f32::MAX, f32::MIN), |a, h| (a.0.min(*h), a.1.max(*h)));
    let span = (hi - lo).max(1.0);
    for y in 0..img.h {
        for x in 0..img.w {
            let p = img.world(x, y);
            if water.is_water(p[0], p[1]) {
                img.px[y * img.w + x] = WATER;
                continue;
            }
            let h = t.height_at(p[0], p[1]);
            let e = img.mpp.max(2.0);
            let gx = t.height_at(p[0] + e, p[1]) - t.height_at(p[0] - e, p[1]);
            let gz = t.height_at(p[0], p[1] + e) - t.height_at(p[0], p[1] - e);
            let shade = (1.0 - (gx + gz) / (2.0 * e) * 0.9).clamp(0.4, 1.6);
            let k = 0.6 + 0.8 * ((h - lo) / span);
            let c = GROUND.map(|v| (v as f32 * k * shade).clamp(0.0, 255.0) as u8);
            img.px[y * img.w + x] = c;
        }
    }
}

fn grid_lines(img: &mut Image) {
    let step = if img.mpp > 4.0 { 500.0 } else { 100.0 };
    let mut x = (img.box_[0] / step).ceil() * step;
    while x < img.box_[2] {
        let (px, _) = img.to_px([x, 0.0]);
        for y in 0..img.h {
            img.set(px as i64, y as i64, GRID, 0.6);
        }
        x += step;
    }
    let mut z = (img.box_[1] / step).ceil() * step;
    while z < img.box_[3] {
        let (_, py) = img.to_px([0.0, z]);
        for xx in 0..img.w {
            img.set(xx as i64, py as i64, GRID, 0.6);
        }
        z += step;
    }
}
