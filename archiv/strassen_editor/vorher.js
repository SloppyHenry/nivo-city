// Vorher/Nachher-Umschalter: zeigt den generierten Plan (ohne deine Änderungen) zum Vergleich.
// In der Vorher-Ansicht ist die Karte nur zum Ansehen; Godot baut den Plan einmal (~15 s) und der Server merkt ihn sich.
"use strict";

const Vorher = (() => {
  let an = false, orig = null, gesichert = null, laedt = false, pille = null;

  async function laden() {
    if (orig) return orig;
    laedt = true;
    meldung("Lade den generierten Plan … (~15 s beim ersten Mal)");
    try {
      const r = await fetch("/api/netz/original", { cache: "no-store" });
      if (!r.ok) throw new Error(await r.text());
      orig = await r.json();
    } catch (e) { meldung("Der generierte Plan ließ sich nicht laden. Läuft Godot?", true); }
    laedt = false;
    return orig;
  }

  function betreten() {
    gesichert = { graph: S.netz.graph, report: S.netz.report, angewendet: S.angewendet, auswahl: S.auswahl };
    S.netz.graph = orig.graph;
    S.netz.report = orig.report;
    S.angewendet = S.ops.length; // keine ungeprüften Vorschauen in der Vorher-Ansicht
    S.auswahl = null;
  }

  function verlassen() {
    if (!gesichert) return;
    S.netz.graph = gesichert.graph;
    S.netz.report = gesichert.report;
    S.angewendet = gesichert.angewendet;
    S.auswahl = gesichert.auswahl;
    gesichert = null;
  }

  async function umschalten(neu = !an) {
    if (neu === an || laedt) return;
    if (neu) {
      if (!(await laden())) return;
      betreten();
    } else verlassen();
    an = neu;
    document.getElementById("vorher-knopf").classList.toggle("aktiv", an);
    pille.hidden = !an;
    seitenleiste();
    zeichnen();
  }

  function init() {
    pille = document.createElement("div");
    pille.className = "schwebe"; pille.id = "vorher-pille"; pille.hidden = true;
    pille.textContent = "Vorher: generierter Plan ohne deine Änderungen (nur ansehen) – zurück mit dem Knopf links";
    Ops.stil("#vorher-pille { left:50%; bottom:14px; transform:translateX(-50%); border-color:var(--yellow); color:var(--yellow); z-index:3; } #vorher-pille[hidden] { display:none; }");
    document.querySelector("main").appendChild(pille);
    document.getElementById("vorher-knopf").onclick = () => umschalten();
    // Karte nur zum Ansehen: Linksklick-Werkzeuge ruhen (Schieben mit Leertaste/rechter Maustaste bleibt).
    karte.canvas.addEventListener("mousedown", (ev) => { if (an && ev.button === 0) { ev.stopImmediatePropagation(); ev.preventDefault(); } }, true);
    window.addEventListener("keydown", (ev) => { if (an && !Ops.imFeld(ev) && !ev.metaKey && !ev.ctrlKey && ev.key !== " ") { ev.stopImmediatePropagation(); ev.preventDefault(); } }, true);
    // Lädt oder prüft der Editor das Netz neu, erst zurück zum bearbeiteten Stand.
    const alt = window.setzeNetz;
    window.setzeNetz = (doc) => { verlassen(); an = false; document.getElementById("vorher-knopf").classList.remove("aktiv"); pille.hidden = true; alt(doc); };
  }
  window.addEventListener("load", init);
  return { umschalten, istAn: () => an };
})();
