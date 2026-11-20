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

  function dirty(v) {
    ungespeichert = v;
    const b = document.getElementById("speichern");
    b.classList.toggle("ungespeichert", v);
    b.querySelector(".txt").textContent = v ? "Speichern ●" : "Speichern";
    zustand();
  }

  // Seitenleiste folgt dem Werkzeug: sein Panel steht oben und offen, der Rest ist zu.
  function werkzeugGewechselt(w) {
    const aside = document.querySelector("aside");
    const id = (x) => document.getElementById(x);
    const eigenes = w === "gebaeude" ? "geb-panel" : w === "bepflanzung" ? "bepf-panel" : null;
    id("geb-panel").hidden = w !== "gebaeude";
    id("bepf-panel").hidden = w !== "bepflanzung";
    const offen = eigenes ? [eigenes] : ["auswahl-panel", "probleme-panel"];
    aside.querySelectorAll("details").forEach((d) => { d.open = offen.includes(d.id); });
    if (eigenes) aside.prepend(id(eigenes));
    aside.scrollTop = 0;
    if (typeof Hilfe !== "undefined") Hilfe.werkzeug(w);
  }

  return { werkzeugGewechselt, toast, zustand, dirty, istDirty: () => ungespeichert };
})();
