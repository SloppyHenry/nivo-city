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
    const geaendert = a.op !== undefined ? S.ops[a.op] : null;
    const cls = geaendert ? geaendert.class : e.class;
    const k = S.klassen[cls];
    const t = typVon(cls, geaendert ? geaendert.type : null);
    const spuren = t && t.lanes_per_dir ? `, ${t.lanes_per_dir} Spur${t.lanes_per_dir > 1 ? "en" : ""} je Richtung` : "";
    el.innerHTML = `<p><b>Kante ${a.i}</b> · ${t ? esc(t.label) : ""} · ${cls}${geaendert ? " <i>(geändert, ungeprüft)</i>" : ""}<br>` +
      `${t && t.oneway ? "Einbahn (Zeichenrichtung)" : "beide Richtungen"}${spuren}<br>` +
      `Länge ${Kurven.laenge(e.points).toFixed(1)} m, ${e.points.length} Punkte<br>` +
      `Fahrbahn ${k.road_width} m, Gehweg 2×${k.sidewalk} m<br>` +
      `Knoten ${e.a} (Grad ${grad(e.a)}) → ${e.b} (Grad ${grad(e.b)})</p>` +
      `<button id="sel-loeschen">Kante löschen</button>`;
    $("sel-loeschen").onclick = () => Werkzeuge.loescheKante(a.i);
  }

  // Straßentyp zu einer Klasse (oder der gespeicherte Typ, z. B. Einbahn).
  function typVon(cls, typId) {
    const typen = S.netz.street_types || [];
    return typen.find((t) => t.id === typId) || typen.find((t) => t.classes && t.classes.includes(cls));
  }

  let synchron = false;

  // Auswahl -> Leiste oben: Wegeart, Typ und Klasse der angeklickten Straße zeigen.
  function zeigeTyp() {
    const a = S.auswahl;
    if (!a || a.art === "knoten") return;
    if (a.art === "kante" && a.op === undefined) {
      // Schon (ungeprüft) geändert? Dann die passende add-Operation weiterbenutzen.
      const key = JSON.stringify(S.netz.graph.edges[a.i].points);
      for (let j = S.ops.length - 1; j >= S.angewendet; j--) {
        if (S.ops[j].op === "add" && JSON.stringify(S.ops[j].points) === key) { a.op = j; break; }
      }
    }
    synchron = true;
    if (a.art === "weg") {
      const w = S.netz.plan[a.liste][a.i];
      $("art").value = w.kind;
      fuelleKlassen();
      if (w.kind !== "gleis") $("klasse").value = w.class;
    } else {
      const e = S.netz.graph.edges[a.i];
      const op = a.op !== undefined ? S.ops[a.op] : null;
      const cls = op ? op.class : e.class;
      $("art").value = "strasse";
      const t = typVon(cls, op ? op.type : null);
      if (t) $("typ").value = t.id;
      fuelleKlassen();
      $("klasse").value = cls;
    }
    synchron = false;
  }

  // Leiste oben -> Auswahl: Typ/Klasse einer gewählten Straße ändern (löschen + neu anlegen).
  // Eine zweite Änderung derselben Straße passt die schon angelegte Operation an.
  function typGeaendert() {
    const a = S.auswahl;
    if (synchron || !a || a.art !== "kante" || $("art").value !== "strasse") return;
    const e = S.netz.graph.edges[a.i];
    const cls = $("klasse").value, typ = $("typ").value;
    const neu = { op: "add", kind: "strasse", class: cls, type: typ, name: "", points: e.points };
    if (typ === "einbahn") neu.oneway = "forward";
    if (a.op !== undefined) S.ops[a.op] = neu;
    else if (cls !== e.class || typ === "einbahn") {
      S.ops.push({ op: "remove", kind: "strasse", class: e.class, points: e.points });
      S.ops.push(neu);
      a.op = S.ops.length - 1;
    } else return;
    Ux.dirty(true);
    operationen();
    auswahl();
    meldung(`Kante ${a.i}: ${typVon(cls, typ).label} · ${cls} (ungeprüft)`);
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

  // Legende aus der Klassenliste: dieselben Namen wie im Feld „Klasse“, dazu der Typ.
  function legende() {
    const el = document.querySelector(".legende");
    const zeig = () => {
      if (!S.netz) { setTimeout(zeig, 300); return; }
      const typen = S.netz.street_types || [];
      el.innerHTML = S.netz.classes.filter((k) => k.in_graph).map((k) => {
        const t = typen.find((x) => x.classes && x.classes.includes(k.name) && x.id !== "einbahn");
        return `<span title="${t ? esc(t.label) : ""}"><i style="background:${KLASSEN_FARBE[k.name]}"></i>` +
          `${k.name}${t ? ` <small>${esc(t.label.replace("Stadtstraße ", ""))}</small>` : ""}</span>`;
      }).join("");
    };
    zeig();
  }

  function init() {
    $("speichern").onclick = speichern;
    $("pruefen").onclick = pruefen;
    $("spielen").onclick = spielen;
    $("rueckgaengig").onclick = rueckgaengig;
    $("herunterladen").onclick = herunterladen;
    $("einpassen").onclick = () => { karte.einpassen(Welt.ausdehnung()); zeichnen(); };
    $("stadt").onclick = () => { karte.einpassen(S.netz ? S.netz.half_extent : 460); zeichnen(); };
    legende();
    $("datei").onchange = (ev) => { if (ev.target.files[0]) oeffnen(ev.target.files[0]); };
    document.querySelectorAll("[data-ebene]").forEach((cb) => {
      cb.checked = S.ebenen[cb.dataset.ebene];
      cb.onchange = () => { S.ebenen[cb.dataset.ebene] = cb.checked; zeichnen(); };
    });
  }

  return { init, auswahl, operationen, verstoesse, zeigeTyp, typGeaendert };
})();
