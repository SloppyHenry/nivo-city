// Bedienhilfen: Zustands-Pille, Toasts nahe der Maus, Speicherzustand, Tab-Schutz.
"use strict";

const Ux = (() => {
  let ungespeichert = false;
  let toastEl = null, toastTimer = 0;
  const maus = { x: 400, y: 300 };
  const verlauf = [];

  window.addEventListener("mousemove", (ev) => { maus.x = ev.clientX; maus.y = ev.clientY; });
  window.addEventListener("beforeunload", (ev) => {
    if (ungespeichert) { ev.preventDefault(); ev.returnValue = ""; }
  });

  // Kurze Meldung neben dem Mauszeiger; der volle Text bleibt im Tooltip der Pille.
  function toast(text, fehler = false) {
    verlauf.push(text);
    if (verlauf.length > 8) verlauf.shift();
    if (!toastEl) {
      toastEl = document.createElement("div");
      toastEl.id = "toast";
      toastEl.setAttribute("role", "status");
      document.body.appendChild(toastEl);
    }
    toastEl.textContent = text;
    toastEl.className = "an" + (fehler ? " fehler" : "");
    const w = Math.min(340, window.innerWidth - 20);
    toastEl.style.maxWidth = w + "px";
    toastEl.style.left = Math.max(8, Math.min(maus.x + 16, window.innerWidth - w - 12)) + "px";
    toastEl.style.top = Math.max(60, Math.min(maus.y + 18, window.innerHeight - 70)) + "px";
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { toastEl.className = ""; }, fehler ? 7000 : 3200);
    zustand();
  }

  // Pille: nur Zustand (Gespeichert / Probleme), keine Einzelmeldungen.
  function zustand() {
    const el = document.getElementById("status");
    if (!el) return;
    let text = "Lade …", warn = false;
    if (S.netz) {
      const n = S.netz.report.violations.length;
      const offen = S.veraltet || S.ops.length > S.angewendet;
      if (ungespeichert) { text = "Ungespeichert ●"; warn = true; }
      else if (n > 0) { text = `${n} ${n === 1 ? "Problem" : "Probleme"}`; warn = true; }
      else if (offen) text = "Noch nicht geprüft";
      else text = "Gespeichert ✓";
    }
    el.textContent = text;
    el.className = warn ? "fehler" : "";
    el.title = verlauf.length ? verlauf.slice().reverse().join("\n") : text;
  }

  // Stand der Straßen beim letzten Laden/Speichern: Rückgängig bis dorthin = wieder gespeichert.
  let basis = null;
  function dirty(v, erzwingen = false) {
    if (!v) basis = S.ops ? JSON.stringify(S.ops) : null;
    else if (!erzwingen && basis !== null && JSON.stringify(S.ops) === basis) v = false;
    ungespeichert = v;
    const b = document.getElementById("speichern");
    b.classList.toggle("ungespeichert", v);
    b.querySelector(".txt").textContent = v ? "Speichern ●" : "Speichern";
    zustand();
  }

  // Seitenleiste folgt dem Werkzeug: sein Panel steht oben und offen, der Rest ist zu.
  // Weitere Module melden ihr Panel mit Ux.panelFuer(werkzeug, panelId) an.
  const PANELS = { gebaeude: "geb-panel", bepflanzung: "bepf-panel" };
  const panelFuer = (w, id) => { PANELS[w] = id; };

  function werkzeugGewechselt(w) {
    const aside = document.querySelector("aside");
    const id = (x) => document.getElementById(x);
    const eigenes = PANELS[w] || null;
    for (const p of Object.values(PANELS)) if (id(p)) id(p).hidden = p !== eigenes;
    const offen = eigenes ? [eigenes] : ["auswahl-panel", "probleme-panel"];
    aside.querySelectorAll("details").forEach((d) => { d.open = offen.includes(d.id); });
    if (eigenes) aside.prepend(id(eigenes));
    aside.scrollTop = 0;
    if (typeof Hilfe !== "undefined") Hilfe.werkzeug(w);
  }

  // Kurzes Aufleuchten beim Andocken.
  let funken = [];
  function funke(p) {
    funken.push({ p: p.slice(), t0: performance.now() });
    zeichnen();
  }
  function zeichneFunken() {
    const jetzt = performance.now();
    funken = funken.filter((f) => jetzt - f.t0 < 450);
    for (const f of funken) {
      const t = (jetzt - f.t0) / 450;
      karte.kreis(f.p, 0, FARBE.NEON_CYAN, false, 6 + 26 * t);
    }
    if (funken.length) requestAnimationFrame(zeichnen);
  }

  // „Deine Stadt“: Straßenlänge, Gebäude, Pflanzen.
  function stadtzaehler() {
    if (!S.netz || typeof Gebaeude === "undefined") return;
    let m = S.netz.graph.edges.reduce((a, e) => a + Kurven.laenge(e.points), 0);
    for (const op of S.ops.slice(S.angewendet)) {
      if (op.op === "add") m += Kurven.laenge(op.points);
      else if (op.op === "remove") m -= Kurven.laenge(op.points);
    }
    const zahl = (n) => Math.round(n).toLocaleString("de-DE");
    document.getElementById("kennzahlen").textContent =
      `Deine Stadt: ${(m / 1000).toLocaleString("de-DE", { maximumFractionDigits: 1 })} km Straße, ` +
      `${zahl(Gebaeude.anzahl())} Gebäude, ${zahl(Bepflanzung.anzahl())} Pflanzen`;
  }

  function init() {
    const orig = Werkzeuge.vorschau;
    Werkzeuge.vorschau = () => { orig(); zeichneFunken(); };
    document.querySelectorAll("[data-tip]").forEach((b) => b.setAttribute("aria-label", b.dataset.tip));
    document.getElementById("koord-an").onchange = (ev) => {
      document.getElementById("koord").style.display = ev.target.checked ? "block" : "none";
    };
    setInterval(stadtzaehler, 1500);
  }

  return { init, funke, werkzeugGewechselt, panelFuer, toast, zustand, dirty, istDirty: () => ungespeichert };
})();
