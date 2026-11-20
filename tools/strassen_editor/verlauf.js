// Gemeinsamer Verlauf für Straßen, Gebäude und Bepflanzung: ein Rückgängig, ein Wiederholen.
"use strict";

const Verlauf = (() => {
  const module = {};
  const undoL = [], redoL = [];

  const registriere = (name, m) => { module[name] = m; };

  // Eine Aktion im Modul `name` wurde ausgeführt (n = Anzahl Einzelschritte im Modul).
  function merke(name, text, n = 1) {
    undoL.push({ name, text, n });
    if (undoL.length > 100) undoL.shift();
    redoL.length = 0;
    for (const m of Object.values(module)) m.leeren();
  }

  function zurueck() {
    const e = undoL.pop();
    if (!e) { meldung("Nichts zum Zurücknehmen."); return; }
    module[e.name].zurueck(e.n);
    redoL.push(e);
    meldung(`Zurückgenommen: ${e.text}`);
  }

  function wiederholen() {
    const e = redoL.pop();
    if (!e) { meldung("Nichts zum Wiederholen."); return; }
    module[e.name].wiederholen(e.n);
    undoL.push(e);
    meldung(`Wiederholt: ${e.text}`);
  }

  // Kurzer Satz zu einer Straßen-Operation.
  function opText(op) {
    const name = Begriffe.klasse(op.class || (op.kind === "gleis" ? "TRACK" : ""));
    const m = op.points ? ` ${Kurven.laenge(op.points).toFixed(0)} m` : "";
    if (op.op === "add") return `${name}${m} angelegt`;
    if (op.op === "remove") return `${name}${m} entfernt`;
    if (op.op === "move") return "Kreuzung verschoben";
    return "Kreisel gesetzt";
  }

  // Straßen-Operationen: Wiederholen legt die Operation zurück.
  let redoOps = [];
  registriere("strassen", {
    leeren() { redoOps = []; },
    zurueck(n) {
      for (let i = 0; i < n && S.ops.length; i++) redoOps.push(S.ops.pop());
      if (S.auswahl && S.auswahl.op >= S.ops.length) delete S.auswahl.op;
      if (S.ops.length < S.angewendet) { S.angewendet = S.ops.length; S.veraltet = true; }
      Ux.dirty(true);
      seitenleiste();
      zeichnen();
    },
    wiederholen(n) {
      for (let i = 0; i < n && redoOps.length; i++) S.ops.push(redoOps.pop());
      Ux.dirty(true);
      seitenleiste();
      zeichnen();
    },
  });

  return { registriere, merke, zurueck, wiederholen, opText };
})();
