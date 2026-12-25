//! `nivo-map-mcp`: MCP server (JSON-RPC over stdio) that creates, edits, checks and
//! previews Nivo City maps (`karte.json`). It runs without the game. The rules it shares
//! with the game (map check, terrain generator, water) are the game's own Rust modules,
//! compiled in from `native/rust/src` without their Godot wrappers.
//!
//! Usage: `nivo-map-mcp [--maps-dir <dir>] [--game-dir <repo>]` (see `docs/tech/MAP_MCP.md`).

mod brush;
mod budget;
mod catalog;
mod change;
mod check;
mod furniture;
mod height_file;
mod house_spot;
mod levels;
mod live;
mod map;
mod options;
mod pack;
mod place;
mod preview;
mod preview_ground;
mod preview_streets;
mod preview_subway;
mod rpc;
mod sculpt;
mod session;
mod ship;
mod shore;
mod store;
mod street_add;
mod street_curve;
mod street_edit;
mod street_line;
mod street_round;
mod street_snap;
mod street_split;
mod streets;
mod subway;
mod subway_build;
mod subway_lines;
mod subway_words;
mod terrain;
mod terrain_codec;
mod tools;

use plan_geo as geo;

/// Game modules shared verbatim with `native/rust` (no Godot types inside).
#[path = "../../rust/src/plan_geo.rs"]
mod plan_geo;

#[allow(dead_code)]
#[path = "../../rust/src/house_snap"]
mod house_snap {
    pub mod rules;
}

#[path = "../../rust/src/street_cut"]
mod street_cut {
    pub mod cut;
}

#[allow(dead_code, unused_imports, clippy::all)]
#[path = "../../rust/src/water"]
mod water {
    pub mod bed;
    pub mod grid;
    pub mod lake;
    pub mod river;
    pub mod works {
        pub mod dam;
        pub mod falls;
    }
}

#[allow(dead_code, clippy::all)]
#[path = "../../rust/src/map_edge"]
mod map_edge {
    pub mod shape;
}

#[allow(dead_code, clippy::all)]
#[path = "../../rust/src/greenery"]
mod greenery {
    pub mod scatter;
}

#[allow(dead_code, unused_imports, clippy::all)]
#[path = "../../rust/src/street_profile"]
mod street_profile {
    pub mod field;
    pub mod line;
    pub mod network;
    pub mod split;
    pub mod straight;
}

#[allow(dead_code, unused_imports, clippy::all)]
#[path = "../../rust/src/street_kind"]
mod street_kind {
    pub mod classify;
    pub mod cross;
    pub mod sample;
}

#[allow(dead_code, unused_imports, clippy::all)]
#[path = "../../rust/src/terrain_tools"]
mod terrain_tools {
    pub mod erosion;
    pub mod grid;
    pub mod kernels;
}

#[allow(dead_code, unused_imports, clippy::all)]
#[path = "../../rust/src/map_check"]
mod map_check {
    pub mod areas;
    pub mod index;
    pub mod input;
    pub mod net;
    pub mod place;
    pub mod rules;
    pub mod shape;
    pub mod water;
}

#[allow(dead_code, clippy::all)]
#[path = "../../rust/src/alignment"]
mod alignment {
    pub mod design;
    pub mod element;
    pub mod fit;
}

#[allow(dead_code, unused_imports, clippy::all)]
#[path = "../../rust/src/underground"]
mod underground {
    mod room;
    mod shape;
    pub use room::{EARTH, Kind, Room, Rooms};
    pub use shape::Outline;
}

#[allow(dead_code, unused_imports, clippy::all)]
#[path = "../../rust/src/metro"]
mod metro {
    pub mod alter;
    pub mod bend;
    pub mod build;
    pub mod check;
    pub mod curve;
    pub mod doc;
    pub mod edit;
    pub mod hall;
    pub mod lead;
    pub mod line;
    pub mod merge;
    pub mod motion;
    pub mod mouths;
    pub mod net;
    pub mod profile;
    pub mod read;
    pub mod rooms;
    pub mod route;
    pub mod shafts;
    pub mod shift;
    pub mod site;
    pub mod snap;
    pub mod spots;
    pub mod timetable;
    pub mod words;
    pub mod write;
}

#[allow(dead_code, unused_imports, clippy::all)]
#[path = "../../rust/src/landscape"]
mod landscape {
    pub mod canal;
    pub mod course;
    pub mod erode;
    pub mod flow;
    pub mod generate;
    pub mod lakes;
    pub mod noise;
    pub mod params;
    pub mod pipeline;
    pub mod relief;
    pub mod rivers;
    pub mod soil;
    pub mod town;
}

fn main() {
    let cfg = match store::Config::from_args(std::env::args().skip(1)) {
        Ok(c) => c,
        Err(e) => {
            eprintln!("nivo-map-mcp: {e}");
            std::process::exit(2);
        }
    };
    let mut server = session::Session::new(cfg);
    server.live.beat();
    rpc::serve(
        &mut server,
        std::io::stdin().lock(),
        std::io::stdout().lock(),
    );
}
