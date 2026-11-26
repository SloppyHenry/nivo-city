// Katalog des Gebäude-Werkzeugs: Umschalter „nach Kategorie“ / „nach Gebiet“, Suchfeld, Kacheln
// mit lesbaren Namen. Kategorien, Namen und Gebietsnamen kommen aus Godot (BuildingCatalog),
// gemerkt wird nur die Ansicht. Die Kacheln nutzen die ganze Höhe des Gebäude-Panels.
"use strict";

const GebKatalog = (() => {
  const SPEICHER = "geb_ansicht";
  let d = { katalog: {}, kategorien: {}, namen: {}, gebiete: {}, kategorie_liste: [] };
  let opt = null, ansicht = "kategorie", tab = null, suche = "";
  const el = (id) => document.getElementById(id);
  const norm = (s) => String(s).toLowerCase().replace(/ä/g, "ae").replace(/ö/g, "oe").replace(/ü/g, "ue").replace(/ß/g, "ss").replace(/_/g, " ");
  const name = (k) => d.namen[k] || Begriffe.gross(k.split("/")[1].replace(/_/g, " "));
  const kat = (k) => d.kategorien[k] || "Sonstiges";
  const gebiet = (a) => d.gebiete[a] || (a === "WEITERE" ? "Weitere" : Begriffe.ordner(a));
  const alle = () => [...new Set(Object.values(d.katalog).flat())].sort((a, b) => name(a).localeCompare(name(b), "de"));

  const CSS = `
  #geb-katalog .ansicht { display:flex; gap:6px; margin-bottom:6px; }
  #geb-katalog .ansicht button { flex:1; } #geb-katalog .ansicht button.aktiv, #geb-katalog .reiter button.aktiv { color:var(--cyan); border-color:var(--cyan); background:rgba(34,231,255,.1); }
  #geb-katalog input[type=search] { width:100%; box-sizing:border-box; margin-bottom:6px; }
  #geb-katalog .reiter { display:flex; flex-wrap:wrap; gap:4px; margin-bottom:6px; }
  #geb-katalog .reiter button { padding:3px 8px; font-size:11px; }
  #geb-katalog .kacheln { height:300px; display:grid; grid-template-columns:repeat(3,minmax(0,1fr)); gap:6px; overflow-y:auto; align-content:start; }
  #geb-katalog .kachel { background:rgba(7,4,15,.6); border:1px solid var(--curb); border-radius:8px; padding:4px; cursor:pointer; text-align:center; transition:all .12s; }
  #geb-katalog .kachel:hover { border-color:var(--violet); }
  #geb-katalog .kachel.gew { border-color:var(--cyan); box-shadow:0 0 10px rgba(34,231,255,.45); background:rgba(34,231,255,.1); }
  #geb-katalog .kachel img { width:100%; aspect-ratio:1; object-fit:contain; image-rendering:pixelated; display:block; }
  #geb-katalog .kachel span { display:block; font-size:10.5px; line-height:1.2; color:var(--hell); }
  #geb-katalog .zahl { font-size:10.5px; opacity:.7; margin:4px 0 0; }`;

  // Reiter der aktuellen Ansicht: [{ id, text, n }]; „Alle“ steht vorn.
  function reiter() {
    const liste = ansicht === "kategorie"
      ? (d.kategorie_liste.length ? d.kategorie_liste : [...new Set(alle().map(kat))]).map((c) => ({ id: c, text: c, n: alle().filter((k) => kat(k) === c).length }))
      : Object.keys(d.katalog).map((a) => ({ id: a, text: gebiet(a), n: d.katalog[a].length }));
    return [{ id: "*", text: "Alle", n: alle().length }, ...liste.filter((r) => r.n)];
  }

  function modelle() {
    if (suche) {
      const q = norm(suche).trim().split(/\s+/);
      return alle().filter((k) => { const h = norm(`${name(k)} ${k} ${kat(k)} ${Object.keys(d.katalog).filter((a) => d.katalog[a].includes(k)).map(gebiet).join(" ")}`); return q.every((w) => h.includes(w)); });
    }
    if (tab === "*") return alle();
    return ansicht === "kategorie" ? alle().filter((k) => kat(k) === tab) : [...(d.katalog[tab] || [])].sort((a, b) => name(a).localeCompare(name(b), "de"));
  }

  // Kacheln füllen die Seitenleiste bis zum unteren Rand; die zugeklappten Panels erreicht man durch Scrollen.
  function passeHoehe() {
    const k = el("gk-kacheln");
    if (!k || el("geb-panel").hidden || !el("geb-panel").open) return;
    const platz = window.innerHeight - k.getBoundingClientRect().top - 46;
    k.style.height = Math.max(160, Math.round(platz)) + "px";
  }

  function zeichneReiter() {
    const wo = el("gk-reiter");
    wo.innerHTML = "";
    wo.hidden = !!suche;
    for (const r of reiter()) {
      const b = document.createElement("button");
      b.textContent = `${r.text} ${r.n}`;
      b.classList.toggle("aktiv", r.id === tab);
      b.addEventListener("click", () => { tab = r.id; zeichneReiter(); zeichneKacheln(); });
      wo.appendChild(b);
    }
    passeHoehe();
  }

  function zeichneKacheln() {
    const wo = el("gk-kacheln"), liste = modelle();
    wo.innerHTML = "";
    for (const k of liste) {
      const t = document.createElement("div");
      t.className = "kachel" + (opt.gewaehlt().includes(k) ? " gew" : "");
      t.title = `${k} · ${kat(k)}`;
      t.innerHTML = `<img loading="lazy" src="${Gebaeude.bildUrl(k)}" alt=""><span>${name(k)}</span>`;
      t.addEventListener("click", (ev) => opt.waehle(k, ev.ctrlKey || ev.metaKey || ev.shiftKey));
      wo.appendChild(t);
    }
    el("gk-zahl").textContent = suche ? `${liste.length} Treffer für „${suche}“ von ${alle().length} Modellen` : `${liste.length} Modelle`;
  }

  function setzeAnsicht(a) {
    ansicht = a; tab = "*";
    try { localStorage.setItem(SPEICHER, a); } catch (_) { /* egal */ }
    document.querySelectorAll("#geb-katalog .ansicht button").forEach((b) => b.classList.toggle("aktiv", b.dataset.a === a));
    zeichneReiter(); zeichneKacheln();
  }

  // daten: Antwort von /api/gebaeude; o: { gewaehlt(): [key], waehle(key, mehrfach) }
  function baue(daten, o) {
    d = { ...d, ...daten }; opt = o;
    try { ansicht = localStorage.getItem(SPEICHER) === "gebiet" ? "gebiet" : "kategorie"; } catch (_) { /* egal */ }
    el("geb-katalog").innerHTML = `<div class="ansicht"><button data-a="kategorie">Nach Kategorie</button><button data-a="gebiet">Nach Gebiet</button></div>
      <input type="search" id="gk-suche" placeholder="Suchen: Name, Kategorie, Gebiet …" autocomplete="off">
      <div class="reiter" id="gk-reiter"></div><div class="kacheln" id="gk-kacheln"></div><p class="zahl" id="gk-zahl"></p>`;
    el("geb-katalog").querySelectorAll(".ansicht button").forEach((b) => b.addEventListener("click", () => setzeAnsicht(b.dataset.a)));
    el("gk-suche").addEventListener("input", (ev) => { suche = ev.target.value; zeichneReiter(); zeichneKacheln(); });
    setzeAnsicht(ansicht);
  }

  Ops.stil(CSS);
  window.addEventListener("resize", passeHoehe);
  window.addEventListener("load", () => {
    document.getElementById("geb-panel").addEventListener("toggle", passeHoehe);
    const orig = Ux.werkzeugGewechselt;
    Ux.werkzeugGewechselt = (w) => { orig(w); passeHoehe(); };
  });
  return { baue, passeHoehe, zeichne: () => { if (opt) zeichneKacheln(); }, modelle, alle, name, kat };
})();
