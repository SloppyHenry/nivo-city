// Karte mit W/A/S/D (oder Pfeiltasten) schieben, Shift = schneller. Nicht in Eingabefeldern und
// nicht mit Cmd/Strg/Alt, damit Kürzel wie Cmd+S frei bleiben.
"use strict";

(() => {
  const RICHTUNG = {
    w: [0, -1], a: [-1, 0], s: [0, 1], d: [1, 0],
    arrowup: [0, -1], arrowleft: [-1, 0], arrowdown: [0, 1], arrowright: [1, 0],
  };
  const TEMPO = 700; // Bildpunkte je Sekunde
  const SCHNELL = 2.5;
  const gedrueckt = new Set();
  let schnell = false, zuletzt = 0, laeuft = false;

  function schritt() {
    if (!gedrueckt.size || !karte) { laeuft = false; return; }
    const t = performance.now();
    const dt = Math.min(0.05, Math.max(0, (t - zuletzt) / 1000));
    zuletzt = t;
    let dx = 0, dy = 0;
    for (const k of gedrueckt) { dx += RICHTUNG[k][0]; dy += RICHTUNG[k][1]; }
    const l = Math.hypot(dx, dy);
    if (l > 0) {
      const v = TEMPO * (schnell ? SCHNELL : 1) * dt;
      karte.schieben((-dx / l) * v, (-dy / l) * v);
      zeichnen();
    }
    requestAnimationFrame(schritt);
  }

  window.addEventListener("keydown", (ev) => {
    const k = ev.key.toLowerCase();
    if (ev.metaKey || ev.ctrlKey || ev.altKey) { gedrueckt.clear(); return; }
    if (!RICHTUNG[k] || Ops.imFeld(ev)) return;
    ev.preventDefault();
    ev.stopImmediatePropagation();
    gedrueckt.add(k);
    schnell = ev.shiftKey;
    if (!laeuft) { laeuft = true; zuletzt = performance.now(); requestAnimationFrame(schritt); }
  }, true);
  window.addEventListener("keyup", (ev) => { gedrueckt.delete(ev.key.toLowerCase()); schnell = ev.shiftKey; }, true);
  window.addEventListener("blur", () => gedrueckt.clear());
})();
