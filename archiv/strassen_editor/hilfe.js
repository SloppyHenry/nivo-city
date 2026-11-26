// Einstieg und Hilfe: Willkommenskarte, Hinweiszeile je Werkzeug, Hilfe-Dialog (Taste ?).
"use strict";

const Hilfe = (() => {
  const HINWEIS = {
    auswahl: "<kbd>Klick</kbd> wählt aus · Kreuzung ziehen verschiebt sie (<kbd>Alt</kbd> = ohne Magnet) · <kbd>Entf</kbd> löscht",
    loeschen: "<kbd>Klick</kbd> löscht, was unter der Maus liegt · <kbd>Ziehen</kbd> wählt im Rechteck · <kbd>Entf</kbd> löscht die Auswahl",
    linie: "<kbd>Klick</kbd> = Start · weitere Klicks bauen weiter · <kbd>Doppelklick</kbd> = fertig · <kbd>Shift</kbd> = 45°",
    kurve: "<kbd>Klick</kbd> Start · <kbd>Klick</kbd> Richtung · <kbd>Klick</kbd> Ende · <kbd>Esc</kbd> beendet",
    kreisel: "Kommt bald",
    gebaeude: "Wähle rechts ein Gebäude · <kbd>Klick</kbd> setzt · <kbd>R</kbd> dreht · <kbd>Rechtsklick</kbd> löscht",
    bepflanzung: "Wähle rechts eine Pflanze · <kbd>Klick</kbd> setzt · <kbd>Rechtsklick</kbd> löscht",
  };

  const REGELN = `
    <p><b>Kurve zu eng</b>: Jede Straßenart hat einen kleinsten Radius, z. B. Raster-Straße 8 m,
      Sammelstraße 12 m, Auffahrt 30 m, Autobahn 250 m. Darunter passt die Fahrbahn nicht.</p>
    <p><b>Zu spitzer Winkel</b>: Zwei Straßen treffen sich mit weniger als 20°. Lösung: steiler ankommen lassen.</p>
    <p><b>Kreuzung krumm</b>: Kurz vor der Kreuzung muss die Straße gerade sein.</p>
    <p><b>Breite wechselt zu abrupt</b>: Wechselt die Straßenart, braucht der Übergang Länge.</p>
    <p><b>Stummel</b>: Stichstraßen unter 6 m entfernt der Generator. Lose Enden (orange) unter 60 m ohne Wendehammer ebenso.</p>
    <p><b>Flächenfehler</b>: Fahrbahn oder Gehweg überlappen oder bilden Splitter – meist weil Straßen zu dicht
      nebeneinander oder zu spitz zusammenlaufen.</p>
    <p>Der Editor prüft beim Zeichnen nur grob. <b>Prüfen lassen</b> baut das Netz in Godot wirklich;
      Treffer erscheinen als ⚠ mit rotem Ring und in der Liste „Probleme“ (Klick = hinzoomen).</p>`;

  const KUERZEL = `
    <table class="kuerzel">
      <tr><td><kbd>V</kbd></td><td>Auswählen &amp; Kreuzungen ziehen</td></tr>
      <tr><td><kbd>L</kbd></td><td>Gerade Straße zeichnen</td></tr>
      <tr><td><kbd>C</kbd></td><td>Kurve (Start, Richtung, Ende)</td></tr>
      <tr><td><kbd>X</kbd></td><td>Löschen: Straßen, Gebäude, Pflanzen, Schilder, Spielorte, Viertel</td></tr>
      <tr><td><kbd>G</kbd></td><td>Gebäude setzen (<kbd>R</kbd> dreht)</td></tr>
      <tr><td><kbd>B</kbd></td><td>Bepflanzung</td></tr>
      <tr><td><kbd>N</kbd></td><td>Raster: Rechteck aufziehen, Straßenraster</td></tr>
      <tr><td><kbd>Q</kbd></td><td>Viertel malen (Wohnen, Gewerbe, Industrie, Park) und füllen</td></tr>
      <tr><td><kbd>P</kbd></td><td>Licht &amp; Schilder (Daten, das Spiel liest sie noch nicht)</td></tr>
      <tr><td><kbd>O</kbd></td><td>Spielorte: Start, Parkplatz, Haltestelle</td></tr>
      <tr><td><kbd>3</kbd></td><td>3D-Klötzchen-Vorschau ein/aus</td></tr>
      <tr><td><kbd>H</kbd></td><td>Belegung (Gebäude, Pflanzen, Schilder, Viertel) ein/aus</td></tr>
      <tr><td><kbd>R</kbd></td><td>Drehen: Gebäude, Schild, Spielort (auch <kbd>Alt</kbd>+<kbd>Rad</kbd> bei Gebäuden)</td></tr>
      <tr><td><kbd>Zahl</kbd>+<kbd>Enter</kbd></td><td>Beim Zeichnen: genaue Länge (Gerade) oder Radius (Kurve)</td></tr>
      <tr><td><kbd>Shift</kbd>+Klick/Ziehen</td><td>Auswählen: mehrere Straßenstücke</td></tr>
      <tr><td><kbd>Cmd</kbd>+<kbd>Z</kbd></td><td>Rückgängig · mit <kbd>Shift</kbd> wiederholen</td></tr>
      <tr><td><kbd>Esc</kbd></td><td>Zeichnen abbrechen</td></tr>
      <tr><td><kbd>W</kbd><kbd>A</kbd><kbd>S</kbd><kbd>D</kbd></td><td>Karte schieben (auch Pfeiltasten, <kbd>Shift</kbd> = schneller)</td></tr>
      <tr><td><kbd>Rad</kbd></td><td>Zoomen</td></tr>
      <tr><td><kbd>Leertaste</kbd>+Ziehen</td><td>Karte schieben (auch rechte Maustaste)</td></tr>
      <tr><td><kbd>Shift</kbd></td><td>45°-Raster beim Zeichnen</td></tr>
      <tr><td><kbd>Alt</kbd></td><td>Kreuzung ohne Magnet ziehen</td></tr>
      <tr><td><kbd>?</kbd></td><td>Diese Hilfe</td></tr>
    </table>`;

  const FARBEN = `<p>Pink ⚠ = Problem, Orange = Hinweis, gestrichelt = von dir geändert, noch nicht geprüft.
    Maßgeblich ist „Prüfen lassen“ (Godot).</p>`;

  function oeffnen() {
    const d = document.getElementById("hilfe-dialog");
    if (!d.open) d.showModal();
  }

  const hinweis = (w, html) => { HINWEIS[w] = html; };

  function werkzeug(w) {
    const h = document.getElementById("hinweis");
    if (h) h.innerHTML = HINWEIS[w] || "";
  }

  function willkommenZu() {
    document.getElementById("willkommen").hidden = true;
    try { localStorage.setItem("editor_willkommen", "1"); } catch (_) { /* privat */ }
  }

  function init() {
    document.getElementById("hilfe-inhalt").innerHTML =
      `<h3>Tastenkürzel</h3>${KUERZEL}<h3>Was Rot bedeutet</h3>${REGELN}${FARBEN}`;
    document.getElementById("hilfe-knopf").onclick = oeffnen;
    document.getElementById("hilfe-zu").onclick = () => document.getElementById("hilfe-dialog").close();
    document.getElementById("willkommen-zu").onclick = willkommenZu;
    let gesehen = false;
    try { gesehen = !!localStorage.getItem("editor_willkommen"); } catch (_) { /* privat */ }
    document.getElementById("willkommen").hidden = gesehen;
    window.addEventListener("keydown", (ev) => {
      const feld = ["INPUT", "SELECT", "TEXTAREA"].includes(ev.target.tagName);
      if (ev.key === "Escape" && !document.getElementById("willkommen").hidden) willkommenZu();
      if (ev.key === "?" && !feld) { oeffnen(); ev.preventDefault(); }
    });
    werkzeug(S.werkzeug);
  }

  return { init, werkzeug, oeffnen, hinweis };
})();
