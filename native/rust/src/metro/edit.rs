//! Building session: the saved net, what the pointer would change right now (`shown`) and
//! the steps back. Every frame starts again from the saved net, so nothing adds up.

use super::lead::Guide;
use super::line::Obstacle;
use super::net::{Net, Side, Track};
use super::snap::{Hit, Kind, Shape, Target, Way};

/// Most steps back.
const STEPS: usize = 200;

/// Street axis with half its width.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Street {
    pub a: [f64; 2],
    pub b: [f64; 2],
    pub half: f64,
}

pub struct Draft {
    pub track: Track,
    /// Station the track starts from while its side still follows the pointer.
    pub from: Option<u32>,
    /// Net without the track that is being continued.
    pub net: Net,
}

pub struct Edit {
    pub net: Net,
    pub shown: Net,
    pub undo: Vec<Net>,
    pub redo: Vec<Net>,
    pub draft: Option<Draft>,
    pub drag: Option<super::shift::Drag>,
    pub streets: Vec<Street>,
    pub obstacles: Vec<Obstacle>,
    pub way: Way,
    pub hit: Hit,
    pub guide: Guide,
    /// No station fits onto the track under the pointer.
    pub blocked: bool,
    /// Target of the last depth step, so repeated steps count as one.
    pub deep: Option<super::shift::What>,
}

impl Default for Edit {
    fn default() -> Self {
        Self {
            net: Net::default(),
            shown: Net::default(),
            undo: Vec::new(),
            redo: Vec::new(),
            draft: None,
            drag: None,
            streets: Vec::new(),
            obstacles: Vec::new(),
            way: Way::Magnet,
            hit: Hit {
                pos: [0.0; 2],
                target: None,
                grip: None,
            },
            guide: Guide::default(),
            blocked: false,
            deep: None,
        }
    }
}

impl Edit {
    /// Drops what the pointer shows.
    pub fn rest(&mut self) {
        self.shown = self.net.clone();
        self.guide = Guide::default();
        self.blocked = false;
        self.hit.target = None;
        self.hit.grip = None;
    }

    pub fn commit(&mut self, net: Net) {
        self.deep = None;
        if net != self.net {
            self.undo.push(std::mem::replace(&mut self.net, net));
            if self.undo.len() > STEPS {
                self.undo.remove(0);
            }
            self.redo.clear();
        }
        self.draft = None;
        self.drag = None;
        self.rest();
    }

    pub fn step_back(&mut self, forward: bool) -> bool {
        let (from, to) = if forward {
            (&mut self.redo, &mut self.undo)
        } else {
            (&mut self.undo, &mut self.redo)
        };
        let Some(net) = from.pop() else {
            return false;
        };
        to.push(std::mem::replace(&mut self.net, net));
        self.draft = None;
        self.drag = None;
        self.deep = None;
        self.rest();
        true
    }

    /// Free station sides and open track ends, without the own start.
    pub fn ends(&self, own: Option<Side>) -> Vec<Target> {
        let net = self.draft.as_ref().map_or(&self.net, |d| &d.net);
        let mut out = Vec::new();
        for s in &net.stations {
            for fwd in [false, true] {
                let side = (s.id, fwd);
                if own.is_none_or(|o| o.0 != s.id) && !net.taken(side) {
                    let n = s.end(fwd);
                    out.push(spot(Kind::StationEnd, s.id * 2 + u32::from(fwd), n.pos()));
                }
            }
        }
        for t in &net.tracks {
            if let (None, Some(p)) = (t.a, t.points.first()) {
                out.push(spot(Kind::TrackEnd, t.id * 2, p.node.pos()));
            }
            if let (None, Some(p)) = (t.b, t.points.last()) {
                out.push(spot(Kind::TrackEnd, t.id * 2 + 1, p.node.pos()));
            }
        }
        out
    }

    pub fn street_lines(&self) -> Vec<Target> {
        let one = |(i, s): (usize, &Street)| Target {
            kind: Kind::Street,
            id: i as u32,
            shape: Shape::Line(s.a, s.b),
        };
        self.streets.iter().enumerate().map(one).collect()
    }
}

fn spot(kind: Kind, id: u32, p: [f64; 2]) -> Target {
    Target {
        kind,
        id,
        shape: Shape::Spot(p),
    }
}
