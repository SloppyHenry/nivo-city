//! Who acts in a shop, and the answers when something does not work.

use serde_json::Value;

use crate::leben::Leben;
use crate::leben::geschaeft::Weigerung;
use crate::leben::geschaeft_kasse::Kasse;

/// Why something did not work, for the player.
#[derive(Clone, Debug, PartialEq)]
pub enum Absage {
    Geschlossen(i64, i64),
    ZuWeit,
    Leer,
    HaendeVoll,
    KorbVoll,
    ThekeVoll,
    NichtsDabei,
    KasseBesetzt,
    KabineBesetzt,
    NichtAnDerKasse,
    NochNichtGescannt,
    ErstLeeren,
    GibtEsNicht,
    GehoertDir,
    Hoechstens(i64),
    Kauf(Weigerung),
}

impl Absage {
    pub fn text(&self) -> String {
        match self {
            Absage::Geschlossen(a, b) => Weigerung::Geschlossen(*a, *b).text(),
            Absage::ZuWeit => "Dafür stehst du zu weit weg".into(),
            Absage::Leer => "Ausverkauft, wird gleich aufgefüllt".into(),
            Absage::HaendeVoll => "Deine Hände sind voll".into(),
            Absage::KorbVoll => "Da passt nichts mehr hinein".into(),
            Absage::ThekeVoll => "Auf der Theke ist kein Platz mehr".into(),
            Absage::NichtsDabei => "Du hast noch nichts ausgesucht".into(),
            Absage::KasseBesetzt => "Hier ist gerade jemand dran".into(),
            Absage::KabineBesetzt => "Die Umkleide ist besetzt".into(),
            Absage::NichtAnDerKasse => "Dafür musst du an der Kasse stehen".into(),
            Absage::NochNichtGescannt => "Es ist noch nicht alles gescannt".into(),
            Absage::ErstLeeren => "Leg erst alles zurück".into(),
            Absage::GibtEsNicht => "Das gibt es hier nicht".into(),
            Absage::GehoertDir => "Das gehört dir schon".into(),
            Absage::Hoechstens(1) => "Davon brauchst du nur eins".into(),
            Absage::Hoechstens(n) => format!("Mehr als {n} davon gibt es nicht auf einmal"),
            Absage::Kauf(w) => w.text(),
        }
    }
}

/// Who acts, and all the rules need to know about them.
pub struct Wer<'a> {
    pub id: &'a str,
    /// Position in the model's frame.
    pub x: f64,
    pub z: f64,
    pub leben: &'a Leben,
    pub avatar: &'a Value,
    pub kasse: Kasse,
    /// Server seconds.
    pub zeit: f64,
}

impl Wer<'_> {
    pub fn nah(&self, x: f64, z: f64, weit: f64) -> bool {
        (self.x - x).hypot(self.z - z) <= weit
    }
}
