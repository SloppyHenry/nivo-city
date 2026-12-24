use super::super::hall::{
    ERR_CONTROL, ERR_FULL, ERR_HOST, ERR_LINK, ERR_NOTHING, ERR_PRIVATE, MAX_QUEUE,
};
use super::*;

const CINEMA: &str = "freizeit/xxl_kino@100,-50";
const A: &str = "https://youtu.be/aaaaaaaaaaa";
const B: &str = "https://youtu.be/bbbbbbbbbbb";

struct World {
    halls: Halls,
    now: i64,
}

impl World {
    /// Anna is the host, Ben sits next to her.
    fn new() -> Self {
        let mut world = Self {
            halls: Halls::default(),
            now: 1000,
        };
        world.enter("anna", "saal_1_max").unwrap();
        world.enter("ben", "saal_1_max").unwrap();
        world
    }

    fn act(&mut self, id: &str, change: Value) -> Result<(), &'static str> {
        let viewer = Viewer {
            id: id.into(),
            name: id.to_uppercase(),
        };
        self.halls.change(viewer, (110.0, -60.0), &change, self.now)
    }

    fn enter(&mut self, id: &str, hall: &str) -> Result<(), &'static str> {
        self.act(
            id,
            json!({"aktion": "betreten", "gebaeude": CINEMA, "saal": hall}),
        )
    }

    fn share(&mut self, id: &str, link: &str) -> Result<(), &'static str> {
        self.act(id, json!({"aktion": "teilen", "link": link}))
    }

    fn view(&self, id: &str) -> Value {
        self.halls.view(id, self.now)
    }

    fn settle(&mut self) -> bool {
        self.halls.0.values_mut().any(|h| h.settle(self.now))
    }

    fn list(&self) -> Vec<String> {
        let view = self.view("anna");
        let list = view["liste"].as_array().unwrap();
        list.iter()
            .map(|f| f["video"].as_str().unwrap()[..1].to_owned())
            .collect()
    }
}

#[test]
fn everybody_sees_the_same_position() {
    let mut w = World::new();
    w.share("ben", "https://youtu.be/aaaaaaaaaaa?t=30").unwrap();
    w.now += 5000;
    assert_eq!(w.view("anna")["position_ms"], 35_000);
    assert_eq!(w.view("ben")["film"]["von"], "BEN");
    w.act("anna", json!({"aktion": "pause"})).unwrap();
    w.now += 5000;
    assert_eq!(w.view("ben")["position_ms"], 35_000);
    let jump = json!({"aktion": "springen", "position_ms": 70_000.0});
    w.act("ben", jump).unwrap();
    assert_eq!(w.view("ben")["laeuft"], false);
    w.act("ben", json!({"aktion": "spielen"})).unwrap();
    w.now += 1000;
    assert_eq!(w.view("anna")["position_ms"], 71_000);
}

#[test]
fn the_list_goes_on_after_the_end() {
    let mut w = World::new();
    w.share("anna", A).unwrap();
    w.share("ben", B).unwrap();
    let info = json!({"aktion": "gemeldet", "video": "aaaaaaaaaaa", "titel": "A\nfilm",
        "dauer_ms": 60_000});
    w.act("anna", info).unwrap();
    assert_eq!(w.view("ben")["film"]["titel"], "Afilm");
    w.now += 61_000;
    assert_eq!(w.view("ben")["position_ms"], 60_000);
    assert!(!w.settle());
    w.now += 600;
    assert!(w.settle());
    assert_eq!(w.view("ben")["film"]["video"], "bbbbbbbbbbb");
    assert_eq!(w.view("ben")["position_ms"], 0);
    w.act("ben", json!({"aktion": "weiter"})).unwrap();
    assert_eq!(w.view("ben")["film"], json!({}));
    let nothing = w.act("ben", json!({"aktion": "spielen"}));
    assert_eq!(nothing, Err(ERR_NOTHING));
}

#[test]
fn the_list_can_be_arranged() {
    let mut w = World::new();
    for c in ["x", "a", "b", "c"] {
        w.share("anna", &c.repeat(11)).unwrap();
    }
    let number = |w: &World, i: usize| w.view("anna")["liste"][i]["nummer"].clone();
    let last = number(&w, 2);
    let up = json!({"aktion": "liste_verschieben", "nummer": last, "nach": 0});
    w.act("ben", up).unwrap();
    assert_eq!(w.list(), ["c", "a", "b"]);
    let gone = json!({"aktion": "liste_entfernen", "nummer": number(&w, 1)});
    w.act("ben", gone.clone()).unwrap();
    assert_eq!(w.act("ben", gone), Err(ERR_INVALID));
    assert_eq!(w.list(), ["c", "b"]);
    let now = json!({"aktion": "teilen", "link": A, "jetzt": true});
    w.act("ben", now).unwrap();
    assert_eq!(w.view("anna")["film"]["video"], "aaaaaaaaaaa");
    for _ in 2..MAX_QUEUE {
        w.share("anna", B).unwrap();
    }
    assert_eq!(w.share("anna", B), Err(ERR_FULL));
    w.act("ben", json!({"aktion": "liste_leeren"})).unwrap();
    assert!(w.list().is_empty());
}

#[test]
fn the_host_decides_who_controls_and_who_comes_in() {
    let mut w = World::new();
    let only_host = json!({"aktion": "rechte", "alle": false});
    assert_eq!(w.act("ben", only_host.clone()), Err(ERR_HOST));
    w.act("anna", only_host).unwrap();
    assert_eq!(w.share("ben", A), Err(ERR_CONTROL));
    assert_eq!(w.view("ben")["darf_steuern"], false);
    w.act("anna", json!({"aktion": "privat", "an": true}))
        .unwrap();
    assert_eq!(w.enter("cem", "saal_1_max"), Err(ERR_PRIVATE));
    let admit = json!({"aktion": "einlassen", "spieler": "cem"});
    w.act("anna", admit).unwrap();
    w.enter("cem", "saal_1_max").unwrap();
    w.halls.leave("anna");
    assert_eq!(w.view("ben")["gastgeber"], "ben");
    w.share("ben", A).unwrap();
}

#[test]
fn only_the_host_reports_broken_films() {
    let mut w = World::new();
    w.share("anna", A).unwrap();
    let broken = json!({"aktion": "fehler", "video": "aaaaaaaaaaa", "code": 150});
    w.act("ben", broken.clone()).unwrap();
    assert_eq!(w.view("ben")["film"]["video"], "aaaaaaaaaaa");
    w.act("anna", broken).unwrap();
    assert_eq!(w.view("ben")["film"], json!({}));
}

#[test]
fn halls_are_separate_and_end_when_empty() {
    let mut w = World::new();
    w.share("anna", A).unwrap();
    w.enter("ben", "saal_2_normal").unwrap();
    assert_eq!(w.view("ben")["film"], json!({}));
    assert_eq!(w.view("anna")["leute"].as_array().unwrap().len(), 1);
    w.halls.leave("anna");
    w.halls.leave("ben");
    assert!(w.halls.0.is_empty());
    assert_eq!(w.view("ben"), json!({}));
    assert_eq!(w.share("ben", A), Err(ERR_OUTSIDE));
}

#[test]
fn nonsense_is_refused() {
    let mut w = World::new();
    assert_eq!(w.share("anna", "https://example.com/x"), Err(ERR_LINK));
    assert_eq!(w.act("anna", json!({"aktion": "tanzen"})), Err(ERR_INVALID));
    assert_eq!(w.act("anna", Value::Null), Err(ERR_INVALID));
    assert_eq!(w.enter("anna", "Saal 1"), Err(ERR_INVALID));
    let far = json!({"aktion": "betreten", "gebaeude": "a/b@900,0", "saal": "s"});
    assert_eq!(w.act("anna", far), Err(ERR_AWAY));
    let broken = json!({"aktion": "betreten", "gebaeude": "a/b", "saal": "s"});
    assert_eq!(w.act("anna", broken), Err(ERR_INVALID));
}
