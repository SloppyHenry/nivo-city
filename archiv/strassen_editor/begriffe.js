// Anzeigenamen: Klassen-IDs, Regel-IDs und Ordnernamen bleiben intern gleich, nur die Anzeige wird übersetzt.
"use strict";

const Begriffe = (() => {
  const KLASSE = {
    MAIN: "Hauptstraße", BOULEVARD: "Boulevard", COLLECTOR: "Sammelstraße", GRID: "Raster-Straße",
    LANE: "Gasse", HIGHWAY: "Autobahn", RAMP: "Auffahrt", RESIDENTIAL: "Wohnstraße",
    FOOTPATH: "Fußweg", GRAVEL: "Kiesweg", FOREST: "Waldweg", STAIRS: "Treppe", TRACK: "Gleis",
  };
  const REGEL = {
    nicht_angebunden: "Nicht am Straßennetz", fast_angebunden: "Ende knapp daneben",
    bauplatz: "Zu wenig Platz für Häuser", taper: "Breite wechselt zu abrupt", curve_radius: "Kurve zu eng", arm_angle: "Zu spitzer Winkel",
    lead_in: "Kreuzung krumm", stub: "Stummel", asphalt_overlap: "Fahrbahn überlappt",
    shard: "Splitter in der Fläche", triangulation: "Fläche nicht baubar",
  };
  const ORT = { BRUECKEN: "Brücken", SUED: "Süd" };

  const klasse = (id) => KLASSE[id] || id;

  // „Raster-Straße · 8 m Fahrbahn“; die technischen Werte stehen im Tooltip.
  function klasseText(k) {
    return `${klasse(k.name)} · ${k.road_width} m Fahrbahn`;
  }
  function klasseTip(k) {
    return `${k.name}: Fahrbahn ${k.road_width} m + 2×${k.sidewalk} m Gehweg, kleinster Kurvenradius ${k.min_curve_radius} m`;
  }

  const regel = (id) => REGEL[id] || id;

  // BRUECKENVIERTEL -> Brückenviertel, INDUSTRIE_OST -> Industrie Ost
  function ordner(name) {
    return String(name).split("_").map((w) => {
      let t = w.charAt(0) + w.slice(1).toLowerCase();
      for (const [roh, schoen] of Object.entries(ORT)) {
        if (w.startsWith(roh)) t = schoen + w.slice(roh.length).toLowerCase();
      }
      return t;
    }).join(" ");
  }

  const gross = (s) => String(s).charAt(0).toUpperCase() + String(s).slice(1);

  return { klasse, klasseText, klasseTip, regel, ordner, gross };
})();
