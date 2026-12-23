//! What people say when a player takes a job from the street ([`super::wishes`]). German,
//! shown as it is in the game and on the phone.

use super::bewohner;
use super::crowd::Crowd;
use super::crowd_places::Kind as Place;
use super::street_events::{Event, Kind};

/// Key of a kind of job for the game.
pub fn name(kind: Kind) -> &'static str {
    match kind {
        Kind::Busker => "musiker",
        Kind::Breakdown => "panne",
        Kind::Quarrel => "streit",
        Kind::LostDog => "hund",
        Kind::Passenger => "fahrgast",
        Kind::MissedBus => "bus_verpasst",
    }
}

/// Where a place is, as in "Bitte …".
fn to_place(c: &Crowd, i: usize, place: usize) -> &'static str {
    if let Some(r) = c.walkers[i].resident.as_ref() {
        if r.home == place as i32 {
            return "nach Hause";
        }
        if r.work == place as i32 {
            return "zur Arbeit";
        }
    }
    match c.places.list.get(place).map(|p| p.kind) {
        Some(Place::Shop | Place::Stall) => "zum Einkaufen",
        Some(Place::Food | Place::Snack | Place::Table) => "zum Essen",
        Some(Place::Bar | Place::PubDoor) => "in die Kneipe",
        Some(Place::Club) => "in den Club",
        Some(Place::Home) => "zu Freunden",
        Some(Place::Building) => "zu einem Termin",
        Some(Place::Stop) => "zur Haltestelle",
        _ => "ein Stück durch die Stadt",
    }
}

/// What person `i` of event `e` asks for.
pub fn ask(c: &Crowd, e: &Event, i: usize) -> String {
    let to = e.goal.map_or("", |k| to_place(c, i, k));
    match e.kind {
        Kind::Busker => "Bleib doch kurz stehen und hör zu, dann trauen sich auch andere!".into(),
        Kind::Breakdown => "Mein Auto springt nicht an. Hilfst du mir beim Anschieben?".into(),
        Kind::Quarrel => "Der ist mir einfach reingefahren! Sag du doch mal was dazu!".into(),
        Kind::LostDog => {
            "Mein Hund ist weggelaufen! Geh nah an ihn heran, dann folgt er dir.".into()
        }
        Kind::Passenger => format!("Ich muss {to}. Halt mit dem Auto neben mir, ich zahle."),
        Kind::MissedBus => {
            format!("Der Bus ist weg und ich muss schnell {to}. Nimmst du mich mit?")
        }
    }
}

/// What passenger `i` says on getting in.
pub fn ride(c: &Crowd, i: usize, place: usize, limit: f32) -> String {
    let first = bewohner::name(c.walkers[i].id);
    let to = to_place(c, i, place);
    if limit.is_finite() {
        format!("{first}: Bitte {to}, ich habe nur {limit:.0} Sekunden!")
    } else {
        format!("{first}: Bitte {to}.")
    }
}

pub fn done(kind: Kind) -> String {
    match kind {
        Kind::Busker => "Danke fürs Zuhören, hier ist dein Anteil!",
        Kind::Breakdown => "Er läuft wieder! Vielen Dank, das ist für dich.",
        Kind::Quarrel => "Na gut, du hast recht. Schwamm drüber.",
        _ => "Da bist du ja wieder! Tausend Dank fürs Zurückbringen!",
    }
    .into()
}

pub fn arrived(late: bool) -> String {
    if late {
        "Jetzt bin ich doch zu spät. Mehr als die Hälfte gibt es nicht.".into()
    } else {
        "Danke fürs Mitnehmen!".into()
    }
}

/// The job is over without the player's help.
pub fn over(kind: Kind) -> String {
    match kind {
        Kind::Busker => "Der Musiker hat eingepackt.",
        Kind::Breakdown => "Das Auto läuft wieder.",
        Kind::Quarrel => "Die beiden haben sich beruhigt.",
        Kind::LostDog => "Der Hund ist von allein zurückgekommen.",
        _ => "Dein Fahrgast ist ausgestiegen.",
    }
    .into()
}
