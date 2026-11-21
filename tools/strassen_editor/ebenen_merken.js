// Ebenen merken: der Zustand aller Ebenen-Häkchen bleibt in localStorage. Taste H schaltet die
// Belegungs-Ebenen (Gebäude, Bepflanzung, Licht & Schilder, Spielorte, Viertel) gemeinsam an/aus.
"use strict";

const EbenenMerken = (() => {
  const KEY = "editor_ebenen";
  const BELEGUNG = ["bestand", "eigene", "gruen", "props", "spots", "viertel"];

  function sichern() {
    try { localStorage.setItem(KEY, JSON.stringify(S.ebenen)); } catch (_) { /* privat */ }
  }
  function anzeigen() {
    document.querySelectorAll("[data-ebene]").forEach((cb) => { cb.checked = !!S.ebenen[cb.dataset.ebene]; });
  }

  function init() {
    try { Object.assign(S.ebenen, JSON.parse(localStorage.getItem(KEY) || "{}")); } catch (_) { /* leer */ }
    anzeigen();
    document.querySelectorAll("[data-ebene]").forEach((cb) => cb.addEventListener("change", sichern));
    window.addEventListener("keydown", (ev) => {
      if (ev.key.toLowerCase() !== "h" || Ops.imFeld(ev) || ev.metaKey || ev.ctrlKey || ev.altKey) return;
      const an = !BELEGUNG.every((k) => S.ebenen[k]);
      for (const k of BELEGUNG) S.ebenen[k] = an;
      anzeigen(); sichern(); zeichnen();
      meldung(an ? "Belegung eingeblendet" : "Belegung ausgeblendet");
      ev.preventDefault();
    }, true);
    zeichnen();
  }
  window.addEventListener("load", init);
  return {};
})();
