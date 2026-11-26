// Bepflanzung, Teil 2: Seitenleisten-Panel (Werkzeugwahl, Katalog, Generator-Regler).
"use strict";
(() => {
  const { $, deepCopy, dist, r2 } = Bepf;
  Bepf.bauePanel = function bauePanel() {
    const el = $("bepf-inhalt");
    if (!el || el.dataset.built) return;
    el.dataset.built = "1";
    el.innerHTML = `<style>#bepf-inhalt{display:flex;flex-direction:column;gap:8px}.bepf-sub{display:flex;flex-wrap:wrap;gap:4px}.bepf-sub button{padding:4px 8px;font-size:11px}.bepf-sub button.aktiv{border-color:var(--cyan);color:var(--hell);background:rgba(34,231,255,.12)}.bepf-tabs{display:flex;gap:4px;flex-wrap:wrap}.bepf-tabs button{padding:3px 7px;font-size:10px}.bepf-tabs button.aktiv{border-color:var(--pink)}.bepf-grid{display:grid;grid-template-columns:repeat(2,1fr);gap:4px;max-height:200px;overflow:auto}.bepf-item{display:flex;flex-direction:column;align-items:center;gap:2px;padding:4px;border:1px solid var(--curb);border-radius:6px;cursor:pointer;font-size:10px}.bepf-item.sel{border-color:var(--cyan);background:rgba(34,231,255,.1)}.bepf-item img{width:40px;height:40px;object-fit:contain}.bepf-gen{display:flex;flex-direction:column;gap:6px;border-top:1px solid var(--rand);padding-top:8px}.bepf-gen label{display:flex;justify-content:space-between;font-size:10px}.bepf-gen input[type=range]{width:100%}.bepf-gen select,.bepf-gen input[type=number]{width:100%}.bepf-btns{display:flex;flex-wrap:wrap;gap:4px}</style><div class="bepf-sub" id="bepf-sub"></div><div id="bepf-kat"></div><div id="bepf-gen" hidden></div>`;
    const sub = $("bepf-sub");
    for (const [id, lab] of [["set", "Setzen"], ["pinsel", "Pinsel"], ["flaeche", "Fläche"], ["linie", "Linie"], ["rechteck", "Rechteck"], ["loeschen", "Löschen"]]) {
      const b = document.createElement("button");
      b.textContent = lab;
      b.dataset.sub = id;
      b.addEventListener("click", () => {
        Bepf.subtool = id;
        Bepf.aktualisiereSubButtons();
        zeichnen();
      });
      sub.appendChild(b);
    }
    Bepf.aktualisiereSubButtons();
  };
  Bepf.aktualisiereSubButtons = function aktualisiereSubButtons() {
    document.querySelectorAll("#bepf-sub button").forEach((b) => {
      b.classList.toggle("aktiv", b.dataset.sub === Bepf.subtool);
    });
  };
  Bepf.baueKatalog = function baueKatalog() {
    const container = $("bepf-kat");
    if (!container) return;
    container.innerHTML = "";
    if (!Bepf.katalog) {
      container.textContent = "Lade Katalog …";
      return;
    }
    if (!Bepf.tabAktiv) Bepf.tabAktiv = Object.keys(Bepf.katalog.tabs)[0];
    const tabDiv = document.createElement("div");
    tabDiv.className = "bepf-tabs";
    for (const t of Object.keys(Bepf.katalog.tabs)) {
      const b = document.createElement("button");
      b.textContent = t;
      b.dataset.tab = t;
      if (t === Bepf.tabAktiv) b.classList.add("aktiv");
      b.addEventListener("click", () => {
        Bepf.tabAktiv = t;
        Bepf.baueKatalog();
      });
      tabDiv.appendChild(b);
    }
    container.appendChild(tabDiv);
    const grid = document.createElement("div");
    grid.className = "bepf-grid";
    for (const key of Bepf.katalog.tabs[Bepf.tabAktiv] || []) {
      const item = document.createElement("div");
      item.className = "bepf-item";
      if (Bepf.keys.includes(key)) item.classList.add("sel");
      const img = document.createElement("img");
      const parts = key.split("/");
      img.src = "/api/vorschaubild/" + parts[0] + "__" + parts[1] + ".png";
      img.alt = key;
      const lab = document.createElement("div");
      lab.textContent = Bepf.katalog.labels && Bepf.katalog.labels[key] ? Bepf.katalog.labels[key] : key;
      item.appendChild(img);
      item.appendChild(lab);
      item.addEventListener("click", (ev) => {
        if (ev.shiftKey || ev.metaKey || ev.ctrlKey) {
          const idx = Bepf.keys.indexOf(key);
          if (idx >= 0) Bepf.keys.splice(idx, 1);
          else Bepf.keys.push(key);
        } else Bepf.keys = [key];
        Bepf.baueKatalog();
        zeichnen();
      });
      grid.appendChild(item);
    }
    container.appendChild(grid);
  };
  Bepf.baueGenerator = function baueGenerator() {
    const el = $("bepf-gen");
    if (!el) return;
    el.innerHTML = `<div class="bepf-gen"><label>Vorlage</label><select id="bepf-preset"></select><label>Dichte <span id="bepf-dichte-val"></span></label><input type="range" id="bepf-dichte" min="0.1" max="20" step="0.1"><label>Mindestabstand <span id="bepf-mindist-val"></span></label><input type="range" id="bepf-mindist" min="0.5" max="20" step="0.5"><label>Seitenversatz <span id="bepf-side-val"></span></label><input type="range" id="bepf-side" min="0" max="10" step="0.5"><label>Boden</label><select id="bepf-ground"></select><label>Seed</label><input type="number" id="bepf-seed" min="0" max="1000000" step="1"><div class="bepf-btns"><button id="bepf-reroll">Neu würfeln</button><button id="bepf-mix">Auswahl als Mischung</button><button id="bepf-apply">Übernehmen</button><button id="bepf-discard">Verwerfen</button></div><div id="bepf-count">0 Objekte</div></div>`;
    const psel = $("bepf-preset");
    for (const p of ["park", "wald", "wiese", "allee", "hecke"]) {
      const o = document.createElement("option");
      o.value = p;
      o.textContent = Begriffe.gross(p);
      psel.appendChild(o);
    }
    const gsel = $("bepf-ground");
    for (const g of ["wiese", "gras", "kies", "keiner"]) {
      const o = document.createElement("option");
      o.value = g;
      o.textContent = g;
      gsel.appendChild(o);
    }
    psel.addEventListener("change", () => {
      if (!Bepf.draftArea) return;
      Bepf.preset = psel.value;
      Bepf.draftArea.preset = Bepf.preset;
      const pr = Bepf.katalog && Bepf.katalog.presets ? Bepf.katalog.presets[Bepf.preset] : null;
      if (pr) {
        Bepf.draftArea.shape = pr.shape || Bepf.draftArea.shape;
        Bepf.draftArea.density = pr.density;
        Bepf.draftArea.min_dist = pr.min_dist;
        Bepf.draftArea.mix = deepCopy(pr.mix || {});
        Bepf.draftArea.ground = pr.ground;
      }
      Bepf.syncGenInputs();
      Bepf.scheduleDraft();
    });
    $("bepf-dichte").addEventListener("input", (e) => {
      if (!Bepf.draftArea) return;
      Bepf.draftArea.density = parseFloat(e.target.value);
      Bepf.syncGenLabels();
      Bepf.scheduleDraft();
    });
    $("bepf-mindist").addEventListener("input", (e) => {
      if (!Bepf.draftArea) return;
      Bepf.draftArea.min_dist = parseFloat(e.target.value);
      Bepf.syncGenLabels();
      Bepf.scheduleDraft();
    });
    $("bepf-side").addEventListener("input", (e) => {
      if (!Bepf.draftArea) return;
      Bepf.draftArea.side_offset = parseFloat(e.target.value);
      Bepf.syncGenLabels();
      Bepf.scheduleDraft();
    });
    gsel.addEventListener("change", (e) => {
      if (!Bepf.draftArea) return;
      Bepf.draftArea.ground = e.target.value;
      Bepf.scheduleDraft();
    });
    $("bepf-seed").addEventListener("change", (e) => {
      if (!Bepf.draftArea) return;
      Bepf.draftArea.seed = parseInt(e.target.value, 10) || 1;
      Bepf.scheduleDraft();
    });
    $("bepf-reroll").addEventListener("click", () => {
      if (!Bepf.draftArea) return;
      Bepf.draftArea.seed = Math.floor(Math.random() * 1e6) + 1;
      Bepf.syncGenInputs();
      Bepf.scheduleDraft();
    });
    $("bepf-mix").addEventListener("click", () => {
      if (!Bepf.draftArea) return;
      const m = {};
      for (const k of Bepf.keys) m[k] = 1;
      Bepf.draftArea.mix = m;
      Bepf.scheduleDraft();
    });
    $("bepf-apply").addEventListener("click", () => Bepf.applyDraft());
    $("bepf-discard").addEventListener("click", () => Bepf.discardDraft());
  };
  Bepf.syncGenInputs = function syncGenInputs() {
    if (!Bepf.draftArea) return;
    const psel = $("bepf-preset");
    if (psel) psel.value = Bepf.draftArea.preset || "park";
    const d = $("bepf-dichte");
    if (d) d.value = Bepf.draftArea.density;
    const m = $("bepf-mindist");
    if (m) m.value = Bepf.draftArea.min_dist;
    const s = $("bepf-side");
    if (s) s.value = Bepf.draftArea.side_offset || 0;
    const g = $("bepf-ground");
    if (g) g.value = Bepf.draftArea.ground || "gras";
    const se = $("bepf-seed");
    if (se) se.value = Bepf.draftArea.seed;
    const side = $("bepf-side");
    if (side) side.disabled = Bepf.draftArea.shape !== "line";
    Bepf.syncGenLabels();
  };
  Bepf.syncGenLabels = function syncGenLabels() {
    if (!Bepf.draftArea) return;
    const dv = $("bepf-dichte-val");
    if (dv) dv.textContent = Bepf.draftArea.density.toFixed(1);
    const mv = $("bepf-mindist-val");
    if (mv) mv.textContent = Bepf.draftArea.min_dist.toFixed(1);
    const sv = $("bepf-side-val");
    if (sv) sv.textContent = (Bepf.draftArea.side_offset || 0).toFixed(1);
  };
})();
