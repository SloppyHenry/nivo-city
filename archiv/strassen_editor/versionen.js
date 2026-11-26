// Versionen: „Version speichern“ und „Zurückspringen“ für alle Editor-Dateien
// (Straßen, Gebäude, Bepflanzung, Viertel, Licht & Schilder, Spielorte). Ablage: data/versionen/ (nicht im Git).
"use strict";

const Versionen = (() => {
  let dlg = null;
  const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
  const post = (pfad, daten) => fetch(pfad, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(daten) });

  async function lade() {
    const wo = dlg.querySelector("#ver-liste");
    try {
      const l = await (await fetch("/api/versionen", { cache: "no-store" })).json();
      wo.innerHTML = l.map((v) => `<li data-id="${v.id}"><b>${esc(v.name)}</b> <small>${esc(v.zeit)} · ${v.dateien.length} Dateien</small>
        <button class="ver-sprung">Zurückspringen</button></li>`).join("") || "<li class='leise'>Noch keine Version gespeichert.</li>";
      wo.querySelectorAll(".ver-sprung").forEach((b) => b.addEventListener("click", () => springen(b.closest("li").dataset.id)));
    } catch (_) { wo.innerHTML = "<li class='leise'>Versionen nicht erreichbar. Läuft der Editor-Server?</li>"; }
  }

  async function speichern() {
    const name = dlg.querySelector("#ver-name").value.trim() || "Version";
    const body = { name };
    if (Ux.istDirty()) body.overrides = overridesDok(); // noch ungespeicherte Straßen mitnehmen
    try {
      const r = await post("/api/versionen/speichern", body);
      if (!r.ok) throw new Error(await r.text());
      dlg.querySelector("#ver-name").value = "";
      meldung(`Version „${name}“ gespeichert`);
      lade();
    } catch (_) { meldung("Version konnte nicht gespeichert werden. Läuft der Editor-Server noch?", true); }
  }

  async function springen(id) {
    const warn = Ux.istDirty() ? "\n\nDeine ungespeicherten Straßen-Änderungen gehen dabei verloren." : "";
    if (!confirm(`Alle Editor-Dateien auf diese Version zurücksetzen?${warn}\nDer jetzige Stand wird vorher als „vor Zurückspringen“ gesichert.`)) return;
    try {
      const r = await post("/api/versionen/zurueck", { id });
      if (!r.ok) throw new Error(await r.text());
      Ux.dirty(false);
      location.reload();
    } catch (e) { meldung("Zurückspringen ging nicht: " + (e.message || e), true); }
  }

  function init() {
    dlg = document.createElement("dialog");
    dlg.id = "versionen-dialog";
    dlg.innerHTML = `<button id="ver-zu" aria-label="Schließen">✕</button><h2>Versionen</h2>
      <p class="hilfe">Speichert den Stand aller Editor-Dateien (Straßen, Gebäude, Bepflanzung, Viertel, Licht &amp; Schilder, Spielorte)
        unter einem Namen. „Zurückspringen“ stellt ihn wieder her.</p>
      <div class="zeile"><input id="ver-name" placeholder="Name der Version" style="flex:1"><button id="ver-neu" class="primaer">Version speichern</button></div>
      <ul id="ver-liste"></ul>`;
    document.body.appendChild(dlg);
    Ops.stil(`#ver-zu { position:absolute; right:12px; top:12px; padding:2px 8px; } #ver-liste li { display:flex; gap:8px; align-items:center; flex-wrap:wrap; }
      #ver-liste li small { flex:1; } #ver-liste .ver-sprung { padding:2px 8px; font-size:11px; }`);
    dlg.querySelector("#ver-zu").onclick = () => dlg.close();
    dlg.querySelector("#ver-neu").onclick = speichern;
    $("versionen-knopf").onclick = () => { dlg.showModal(); lade(); };
  }
  window.addEventListener("load", init);
  return { lade };
})();
