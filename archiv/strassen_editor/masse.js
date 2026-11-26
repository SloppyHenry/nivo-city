// Maße beim Zeichnen: Zahl tippen + Enter = exakte Länge (Gerade) bzw. exakter Radius (Kurve).
// Die Anzeige von Länge/Winkel/Radius am Cursor liefern die Werkzeuge selbst (werkzeuge.js, kurve.js).
"use strict";

const Masse = (() => {
  let puffer = ""; // getippte Zahl
  let roh = null; // Mausposition ohne Projektion

  const aktiv = () => (S.werkzeug === "linie" && S.zeichnung.length > 0) || S.werkzeug === "kurve";
  const wert = () => parseFloat(puffer.replace(",", "."));

  // Mauspunkt auf den Strahl vom letzten Stützpunkt mit der getippten Länge legen.
  function projiziere() {
    if (S.werkzeug !== "linie" || !puffer || !roh || !S.zeichnung.length) return;
    const a = S.zeichnung[S.zeichnung.length - 1];
    const d = Kurven.sub(roh, a);
    const l = Math.hypot(d[0], d[1]) || 1;
    const n = wert();
    if (n > 0) S.maus = [a[0] + (d[0] / l) * n, a[1] + (d[1] / l) * n];
  }

  function bestaetigen() {
    const n = wert();
    if (!(n > 0)) { puffer = ""; return; }
    if (S.werkzeug === "kurve") {
      $("radius").value = n;
      meldung(`Radius ${n} m fest. Feld „Radius“ leeren = wieder automatisch.`);
    } else {
      const a = S.zeichnung[S.zeichnung.length - 1];
      const q = S.maus;
      Werkzeuge.neueStrasse([a, q]);
      meldung(`Gerade angelegt (${n} m)`);
      S.zeichnung = [q]; S.enden = [{ p: q, art: "frei", richtungen: [] }];
    }
    puffer = "";
  }

  function taste(ev) {
    if (Ops.imFeld(ev) || ev.metaKey || ev.ctrlKey || ev.altKey || !aktiv()) return;
    const k = ev.key;
    const nimm = /^[0-9]$/.test(k) || ((k === "." || k === ",") && puffer && !/[.,]/.test(puffer))
      || (puffer && (k === "Backspace" || k === "Enter" || k === "Escape"));
    if (!nimm) return;
    ev.stopImmediatePropagation(); ev.preventDefault();
    if (k === "Enter") bestaetigen();
    else if (k === "Escape") puffer = "";
    else if (k === "Backspace") puffer = puffer.slice(0, -1);
    else puffer += k;
    projiziere();
    zeichnen();
  }

  function vorschau() {
    if (!puffer || !S.maus || !aktiv()) return;
    const einheit = S.werkzeug === "kurve" ? "Radius" : "Länge";
    karte.text([S.maus[0], S.maus[1] + 14 / karte.skala], `${einheit}: ${puffer}▏ m  (Enter = übernehmen)`, FARBE.NEON_YELLOW);
  }

  function init() {
    window.addEventListener("keydown", taste, true);
    window.addEventListener("mousemove", (ev) => {
      if (!aktiv()) { puffer = ""; return; }
      roh = Ops.wPunkt(ev);
      projiziere();
    });
    const orig = Werkzeuge.vorschau;
    Werkzeuge.vorschau = () => { orig(); vorschau(); };
    Hilfe.hinweis("linie", "<kbd>Klick</kbd> = Start · weitere Klicks bauen weiter · <kbd>Doppelklick</kbd> = fertig · <kbd>Shift</kbd> = 45° · <kbd>Zahl</kbd>+<kbd>Enter</kbd> = genaue Länge in m");
    Hilfe.hinweis("kurve", "<kbd>Klick</kbd> Start · <kbd>Klick</kbd> Richtung · <kbd>Klick</kbd> Ende · <kbd>Zahl</kbd>+<kbd>Enter</kbd> = genauer Radius · <kbd>Esc</kbd> beendet");
  }
  window.addEventListener("load", init);
  return {};
})();
