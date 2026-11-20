// Seitenleiste: Auswahl, Operationen, Verstöße, Ebenen, Knöpfe.
"use strict";

const Seite = (() => {
  const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));

  function hinZu(x, z) {
    karte.mitte = [x, z];
    karte.skala = Math.max(karte.skala, 4);
    zeichnen();
  }

  function grad(i) {
    return S.netz.graph.edges.filter((e) => e.a === i || e.b === i).length;
  }

  function auswahl() {
    const el = $("auswahl");
    const a = S.auswahl;
    if (!S.netz || !a) { el.innerHTML = "<p class='leise'>Nichts ausgewählt.</p>"; return; }
    if (a.art === "weg") {
      const w = S.netz.plan[a.liste][a.i];
      el.innerHTML = `<p><b>${w.kind === "gleis" ? "Gleis" : "Parkweg"}</b> ${esc(w.name || "")} · ${w.class}<br>` +
        `Länge ${Kurven.laenge(w.points).toFixed(1)} m</p><button id="sel-loeschen">Löschen</button>`;
      $("sel-loeschen").onclick = () => Werkzeuge.loescheKante(a.i, a.liste);
      return;
    }
    if (a.art === "knoten") {
      const n = S.netz.graph.nodes[a.i];
      el.innerHTML = `<p><b>Knoten ${a.i}</b><br>x ${n[0]}  z ${n[1]}  y ${n[2]}<br>` +
        `Grad ${grad(a.i)}${S.netz.graph.cul_nodes.includes(a.i) ? ", Wendehammer" : ""}</p>`;
      return;
    }
    const e = S.netz.graph.edges[a.i];
    const k = S.klassen[e.class];
    el.innerHTML = `<p><b>Kante ${a.i}</b> · ${e.class}<br>` +
      `Länge ${Kurven.laenge(e.points).toFixed(1)} m, ${e.points.length} Punkte<br>` +
      `Fahrbahn ${k.road_width} m, Gehweg 2×${k.sidewalk} m<br>` +
      `Knoten ${e.a} (Grad ${grad(e.a)}) → ${e.b} (Grad ${grad(e.b)})</p>` +
      `<button id="sel-loeschen">Kante löschen</button> ` +
      `<button id="sel-klasse">Klasse → ${esc($("klasse").value)}</button>`;
    $("sel-loeschen").onclick = () => Werkzeuge.loescheKante(a.i);
    $("sel-klasse").onclick = () => klasseAendern(a.i, $("klasse").value);
  }

  // Klasse ändern = Kante löschen und mit gleicher Linie neu anlegen.
  function klasseAendern(i, neu) {
    const e = S.netz.graph.edges[i];
    if (e.class === neu) return;
    S.ops.push({ op: "remove", class: e.class, points: e.points });
    opAnhaengen({ op: "add", class: neu, name: "", points: e.points });
    S.auswahl = null;
    auswahl();
  }

  function beschreibung(op) {
    const art = op.kind && op.kind !== "strasse" ? `${op.kind} ` : "";
    if (op.op === "roundabout") return `○ Kreisel r=${op.radius} m (vorgemerkt)`;
    if (op.op === "add") return `+ ${art}${op.type === "einbahn" ? "Einbahn " : ""}${op.class || ""} ${op.name ? `„${esc(op.name)}“ ` : ""}` +
      `${Kurven.laenge(op.points).toFixed(0)} m`;
    if (op.op === "remove") return `− ${art}${op.class || ""} ${Kurven.laenge(op.points).toFixed(0)} m`;
    if (op.op === "move") return `↦ (${op.from.join(", ")}) → (${op.to.join(", ")})`;
    return esc(op.op);
  }

  function ankerVon(op) {
    if (op.op === "move") return op.from;
    if (op.op === "roundabout") return op.center;
    const p = op.points || [[0, 0]];
    return p[Math.floor(p.length / 2)];
  }

  function operationen() {
    const log = (S.netz && S.netz.override_log) || [];
    const zeilen = S.ops.map((op, i) => {
      const offen = i >= S.angewendet;
      const zeile = log[i] && !offen ? log[i].replace(/^\d+ \w+: /, "") : "";
      const warn = /Warnung|Fehler/.test(zeile);
      const [x, z] = ankerVon(op);
      return `<li class="${offen ? "offen" : ""} ${warn ? "warn" : ""}" data-x="${x}" data-z="${z}">` +
        `${i}. ${beschreibung(op)}${offen ? " <i>(ungeprüft)</i>" : ""}` +
        `${zeile ? `<br><small>${esc(zeile)}</small>` : ""}</li>`;
    });
    $("ops").innerHTML = zeilen.join("") || "<li class='leise'>Keine Handarbeit.</li>";
    $("ops-titel").textContent = `Operationen (${S.ops.length})` +
      (S.veraltet || S.ops.length > S.angewendet ? " – Prüfen nötig" : "");
    klickbar($("ops"));
  }

  function verstoesse() {
    if (!S.netz) return;
    const r = S.netz.report;
    const zeilen = r.violations.map((v) =>
      `<li data-x="${v.x}" data-z="${v.z}"><b>${esc(v.rule)}</b> (${v.x}, ${v.z})<br>` +
      `<small>${esc(v.msg)}</small></li>`);
    $("verstoesse").innerHTML = zeilen.join("") || "<li class='leise'>Keine Verstöße (Godot).</li>";
    $("v-titel").textContent = `Godot-Verstöße (${r.violations.length})`;
    klickbar($("verstoesse"));
    const s = r.stats || {};
    $("kennzahlen").textContent = `${s.knoten || 0} Knoten, ${s.kanten || 0} Kanten`;
  }

  function klickbar(liste) {
    liste.querySelectorAll("li[data-x]").forEach((li) =>
      li.addEventListener("click", () => hinZu(+li.dataset.x, +li.dataset.z)));
  }

  function init() {
    $("speichern").onclick = speichern;
    $("pruefen").onclick = pruefen;
    $("rueckgaengig").onclick = rueckgaengig;
    $("herunterladen").onclick = herunterladen;
    $("einpassen").onclick = () => { karte.einpassen(S.netz ? S.netz.half_extent : 460); zeichnen(); };
    $("datei").onchange = (ev) => { if (ev.target.files[0]) oeffnen(ev.target.files[0]); };
    document.querySelectorAll("[data-ebene]").forEach((cb) => {
      cb.checked = S.ebenen[cb.dataset.ebene];
      cb.onchange = () => { S.ebenen[cb.dataset.ebene] = cb.checked; zeichnen(); };
    });
  }

  return { init, auswahl, operationen, verstoesse };
})();
