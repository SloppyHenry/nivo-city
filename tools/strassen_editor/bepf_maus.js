// Bepflanzung, Teil 5: Maus und Tastatur, Start; stellt `Bepflanzung` bereit.
"use strict";
(() => {
  const { $, deepCopy, dist, r2 } = Bepf;
  Bepf.registriereMaus = function registriereMaus() {
    const c = karte.canvas;
    c.addEventListener("mousedown", Bepf.canvasMousedown, true);
    c.addEventListener("dblclick", Bepf.canvasDblclick, true);
    c.addEventListener("contextmenu", Bepf.canvasContext, true);
    window.addEventListener("mousemove", Bepf.windowMove);
    window.addEventListener("mouseup", Bepf.windowUp);
  };
  Bepf.canvasMousedown = function canvasMousedown(ev) {
    if (!Bepf.modus) return;
    if (ev.button === 1) return;
    const p = Bepf.weltPunkt(ev);
    Bepf.maus = p;
    if (ev.button === 2) {
      Bepf.loeschenAt(p);
      ev.stopImmediatePropagation();
      ev.preventDefault();
      return;
    }
    if (ev.button !== 0) return;
    if (Bepf.leertaste) return;
    ev.stopImmediatePropagation();
    ev.preventDefault();
    if (Bepf.subtool === "set") {
      Bepf.platzieren();
    } else if (Bepf.subtool === "pinsel") {
      if (!Bepf.keys.length) {
        meldung("Wähle zuerst rechts eine Pflanze aus.", true);
        return;
      }
      Bepf.brushing = true;
      Bepf.brushLast = null;
      Bepf.brushBatch = [];
      Bepf.brushPreview = [];
      Bepf.brushAt();
    } else if (Bepf.subtool === "flaeche") {
      if (!Bepf.drawing) Bepf.startDrawing("polygon");
      Bepf.addDrawPoint();
    } else if (Bepf.subtool === "linie") {
      if (!Bepf.drawing) Bepf.startDrawing("line");
      Bepf.addDrawPoint();
    } else if (Bepf.subtool === "rechteck") {
      Bepf.rectFrom = [p[0], p[1]];
    } else if (Bepf.subtool === "loeschen") {
      Bepf.loeschenAt(p);
    }
    zeichnen();
  };
  Bepf.canvasDblclick = function canvasDblclick(ev) {
    if (!Bepf.modus) return;
    if (Bepf.drawing) {
      Bepf.closeShape();
      ev.stopImmediatePropagation();
      ev.preventDefault();
    }
  };
  Bepf.canvasContext = function canvasContext(ev) {
    if (Bepf.modus) ev.preventDefault();
  };
  Bepf.windowMove = function windowMove(ev) {
    if (!karte) return;
    const r = karte.canvas.getBoundingClientRect();
    const p = karte.zuWelt(ev.clientX - r.left, ev.clientY - r.top);
    Bepf.maus = p;
    if (typeof S !== "undefined") S.maus = p;
    if (Bepf.modus) {
      if (Bepf.brushing) Bepf.brushAt();
      zeichnen();
    }
  };
  Bepf.windowUp = function windowUp(ev) {
    if (!Bepf.modus) return;
    if (Bepf.brushing) Bepf.finishBrush();
    if (Bepf.rectFrom) {
      const corners = [Bepf.rectFrom, [Bepf.maus[0], Bepf.rectFrom[1]], [Bepf.maus[0], Bepf.maus[1]], [Bepf.rectFrom[0], Bepf.maus[1]]];
      Bepf.rectFrom = null;
      if (Bepf.areaM2(corners) < 4) {
        Bepf.cancelDrawing();
        meldung("Fläche zu klein – zieh ein größeres Rechteck.", true);
        return;
      }
      Bepf.drawShape = "polygon";
      Bepf.drawPoints = corners;
      Bepf.closeShape();
    }
  };
  Bepf.init = async function init() {
    Bepf.bauePanel();
    await Bepf.ladeDaten();
    Bepf.tabAktiv = Bepf.katalog && Bepf.katalog.tabs ? Object.keys(Bepf.katalog.tabs)[0] : null;
    Bepf.baueKatalog();
    const gen = $("bepf-gen");
    if (gen) {
      if (!gen.dataset.built) {
        Bepf.baueGenerator();
        gen.dataset.built = "1";
      }
      gen.hidden = true;
    }
    Bepf.registriereMaus();
    Bepf.ladeGrundrisse();
    await Bepf.regeneriereGespeichert();
  };
  try {
    if (typeof Werkzeuge !== "undefined" && Werkzeuge.vorschau) {
      const alt = Werkzeuge.vorschau;
      Werkzeuge.vorschau = function() {
        alt.apply(this, arguments);
        Bepf.zeichneBepflanzung();
      };
    }
  } catch (e) {
  }
  window.addEventListener("keydown", (ev) => {
    const tag = ev.target && ev.target.tagName;
    const inField = tag === "INPUT" || tag === "SELECT" || tag === "TEXTAREA";
    if (!inField && (ev.key === "b" || ev.key === "B") && !ev.metaKey && !ev.ctrlKey && !ev.altKey) {
      if (typeof Werkzeuge !== "undefined" && Werkzeuge.setzeWerkzeug) Werkzeuge.setzeWerkzeug("bepflanzung");
      ev.preventDefault();
    }
  }, true);
  window.addEventListener("keydown", (ev) => {
    const tag = ev.target && ev.target.tagName;
    const inField = tag === "INPUT" || tag === "SELECT" || tag === "TEXTAREA";
    if (!Bepf.modus) return;
    if (inField) return;
    if (ev.key === "Enter") {
      if (Bepf.drawing) {
        Bepf.closeShape();
        ev.preventDefault();
      }
    } else if (ev.key === "Escape") {
      if (Bepf.drawing) {
        Bepf.cancelDrawing();
        ev.preventDefault();
      }
    }
  }, true);
  window.addEventListener("keydown", (ev) => {
    if (ev.key === " ") Bepf.leertaste = true;
  }, true);
  window.addEventListener("keyup", (ev) => {
    if (ev.key === " ") Bepf.leertaste = false;
  }, true);
  window.addEventListener("load", () => {
    Bepf.init();
  });
})();

const Bepflanzung = {
  init: Bepf.init, zeichne: Bepf.zeichneBepflanzung, entwurfAbbrechen: Bepf.entwurfAbbrechen,
  anzahl: () => Bepf.objects.length + Bepf.genCache.reduce((a, g) => a + (Array.isArray(g) ? g.length : 0), 0),
};
