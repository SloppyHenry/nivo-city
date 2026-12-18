//! Generator settings: template and sliders, packed as floats by `LandscapeParams` (GDScript).

/// Number of floats in the packed settings.
pub const COUNT: usize = 13;

/// Landscape templates of the generator dialog (order = index in the packed settings).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Template {
    /// Flat land with a straight canal through the town.
    Canal,
    /// Broad valley between two mountain flanks, the river along its floor.
    RiverValley,
    /// Land falling to the sea on one side, mountains inland.
    Coast,
    /// Rolling hills all around.
    HillTown,
    /// Ring of mountains around the town, one gap lets the water out.
    Basin,
}

/// Template and sliders (all sliders 0..1.5 unless noted).
#[derive(Clone, Copy, Debug)]
pub struct Params {
    pub seed: u32,
    pub template: Template,
    /// Mountain height.
    pub relief: f32,
    /// Small-scale ruggedness 0..1.
    pub roughness: f32,
    pub hills: f32,
    pub valleys: f32,
    /// River count and size; 0 = no rivers.
    pub rivers: f32,
    /// Share of sea 0..1.
    pub sea: f32,
    /// Radius of the flat town core in m.
    pub city: f32,
    /// Terraces in the transition ring 0..1.
    pub terraces: f32,
    /// Strength of the erosion.
    pub erosion: f32,
    /// Center of the town core (world xz).
    pub center: (f32, f32),
    /// Height of the core: the present height of the kept streets and houses, so they stay
    /// where they are; `None` = mean of the new relief over the core.
    pub level: Option<f32>,
}

impl Params {
    /// Reads the packed settings; missing values take the defaults of the hill town.
    pub fn from_slice(v: &[f32]) -> Params {
        let at = |i: usize, d: f32| v.get(i).copied().filter(|x| x.is_finite()).unwrap_or(d);
        let template = match at(1, 3.0).round() as i32 {
            0 => Template::Canal,
            1 => Template::RiverValley,
            2 => Template::Coast,
            4 => Template::Basin,
            _ => Template::HillTown,
        };
        Params {
            seed: at(0, 1.0).max(0.0) as u32,
            template,
            relief: at(2, 0.6).clamp(0.0, 1.5),
            roughness: at(3, 0.5).clamp(0.0, 1.0),
            hills: at(4, 0.6).clamp(0.0, 1.5),
            valleys: at(5, 0.4).clamp(0.0, 1.5),
            rivers: at(6, 0.6).clamp(0.0, 1.5),
            sea: at(7, 0.0).clamp(0.0, 1.0),
            city: at(8, 500.0).clamp(0.0, 3000.0),
            terraces: at(9, 0.0).clamp(0.0, 1.0),
            erosion: at(10, 0.8).clamp(0.0, 1.5),
            center: (at(11, 0.0), at(12, 0.0)),
            level: None,
        }
    }
}
