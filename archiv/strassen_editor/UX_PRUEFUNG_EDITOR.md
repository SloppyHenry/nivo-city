# UX-Prüfung: Browser-Editor `tools/strassen_editor`

> **Archiviert (B8, 2026-11-26).** Der Editor liegt in `archiv/strassen_editor/`.

Stand 2026-11-20. Blickwinkel: jemand, der nur ab und zu eine Stadt baut. Geprüft im eingebauten Browser (800×600 und Code: `index.html`, `seite.js`, `werkzeuge.js`, `gebaeude.js`, `bepflanzung.js`). Nichts gespeichert, kein Code geändert.

## Gesamteindruck

Der Editor sieht gut aus (Neon-Stil, klare Symbolleiste, Tastenkürzel auf den Knöpfen), und die Grundfunktionen sind vorhanden. Er spricht aber die Sprache der Entwickler: Rohdaten aus Godot (Klassen-IDs, Regel-IDs, Knoten/Kanten, Operationen) liegen ganz oben, die Dinge, die man zum Bauen braucht, oft weiter unten. Wer nur gelegentlich vorbeischaut, weiß nicht, wo er anfangen soll und wann er „fertig“ ist.

---

## Hoch

**H1. Wichtigste Knöpfe bei kleinem Fenster unsichtbar.** Bei 800 px Breite ist die Kopfleiste nach „Rückgängig“ abgeschnitten; *Speichern*, *Prüfen* und *In Godot starten* fehlen ganz (unter 800 px wird die Kopfleiste zwar scrollbar, die Seitenleiste verschwindet aber vollständig).

**Status H1:** [x] erledigt, Commit `0a05290` (Feinschliff `5002921`).
→ Aktionen in eine eigene, immer sichtbare Gruppe rechts setzen (zur Not nur Symbole), Typ/Klasse-Felder zuerst schrumpfen lassen.

**H2. Kein Einstieg, kein „Was tue ich hier?“.** Beim Start: volle Karte, 69 Operationen, ein Verstoß, alle Panels offen. Es fehlt eine kurze Willkommenszeile oder ein Leerzustand.

**Status H2:** [x] erledigt, Commit `ab8f291`; Esc schließt die Karte (`0db1803`).
→ Kleines Willkommens-Panel (einmalig, wegklickbar):
> „Willkommen! Wähle links ein Werkzeug: **Straße zeichnen** (L), **Gebäude setzen** (G) oder **Bäume pflanzen** (B). Mit **Prüfen** schaut Godot, ob alles baubar ist, mit **▶ Spielen** fährst du gleich los.“

**H3. Seitenleiste zeigt Entwickler-Infos zuerst.** „Operationen (69)“ mit Zeilen wie „1. – GRID 44 m / Warnung: keine Straße getroffen“ und „Godot-Verstöße“ mit „taper (382, 176)“ stehen gleichrangig neben den Bauwerkzeugen. Beim Wechsel auf Bepflanzung bleibt das Gebäude-Panel offen und quetscht das Bepflanzungs-Panel auf wenige Pixel (Screenshot: nur Reiterstreifen sichtbar).

**Status H3:** [x] erledigt, Commit `719145d`.
→ Seitenleiste werkzeugabhängig: aktives Werkzeug-Panel offen und oben, andere zu. „Operationen“ und „Ebenen“ standardmäßig zugeklappt.

**H4. Fachbegriffe ohne Übersetzung.**

**Status H4:** [x] erledigt, Commit `719145d` – Ausnahme: Das Feld „Klasse“ ist nicht aufklappbar, sondern heißt „Breite“ (Klasse = Breite im Datenmodell); Rohwerte stehen im Tooltip.

| Jetzt | Vorschlag |
|---|---|
| Klasse `GRID (8 m + 2×3 m, R ≥ 8 m)` | „Raster-Straße · 8 m Fahrbahn“ (Details im Tooltip) |
| COLLECTOR / ARTERIAL / ALLEY … | Sammelstraße / Hauptstraße / Gasse (Legende nutzt schon „Sammel“, „Haupt“ – vereinheitlichen) |
| Wegeart / Typ / Klasse (drei Felder) | „Was?“ (Straße/Gleis/Weg) · „Straßenart“ · „Breite“; Klasse nur für Profis aufklappbar |
| Operationen | „Deine Änderungen“ |
| Godot-Verstöße | „Probleme“ |
| `taper (382, 176)` | „Breite wechselt zu abrupt – hier klicken“ (Regel-ID klein dahinter) |
| Kante 12 / Knoten 4 | „Straßenstück“ / „Kreuzung oder Ende“ |
| Kante löschen (D) | „Straßenstück löschen“ |
| „262 Knoten, 403 Kanten“ | „403 Straßenstücke, 262 Kreuzungen“ oder ganz weglassen |
| Overrides herunterladen | „Änderungen als Datei sichern“ |
| netz.json öffnen | „Straßennetz-Datei laden“ |
| Warnung: keine Straße getroffen | „Diese Änderung hat nichts mehr bewirkt – löschen?“ (mit Knopf) |
| Preset (Bepflanzung) | „Vorlage“ |
| Ordnernamen BRUECKENVIERTEL, INDUSTRIE_OST | „Brückenviertel“, „Industrie Ost“ (Umlaute, ohne Unterstrich, nicht versal) |

**H5. Unklarer Arbeitsablauf Speichern / Prüfen / Starten.** Drei gleichwertige Knöpfe, aber nur die Doku erklärt die Reihenfolge; Gebäude und Bepflanzung speichern offenbar eigenständig („Bepflanzung gespeichert“), Straßen nicht. Gelegenheitsnutzer wissen nicht, ob etwas verloren geht.

**Status H5:** [x] erledigt, Commit `0a05290`.
→ Ein Zustand „ungespeicherte Änderungen ●“ am Speichern-Knopf; Warnung beim Schließen des Tabs (`beforeunload`); „▶ Spielen“ speichert und prüft automatisch. Text „Prüfen“ → „Prüfen lassen (~15 s)“.

**H6. Werkzeug „Kreisel (vorgemerkt)“ wirkt kaputt.** Ein Knopf, der nichts Fertiges tut, enttäuscht.

**Status H6:** [x] erledigt, Commit `0a05290` (ausgegraut, „kommt bald“).
→ Ausgrauen mit Tooltip „Kommt bald“, oder ausblenden.

## Mittel

**M1. Zwei Auswahl-Werkzeuge.** „Auswählen & Knoten ziehen“ (V) und „Knoten verschieben“ (M) überschneiden sich; der Unterschied ist nicht erkennbar. → Zusammenlegen oder M als „Kreuzung verschieben“ klar abgrenzen.

**Status M1:** [x] erledigt, Commit `719145d` (Knopf „Knoten verschieben“ entfernt, M-Taste = Auswählen).

**M2. Fehlermeldungen sagen, was nicht geht, aber selten, was zu tun ist.**

**Status M2:** [x] erledigt, Commits `0a05290`, `77eb797`; Rohfehler stehen nur in der Konsole statt in einem „Details“-Bereich (zurückgestellt, geringer Nutzen).

| Jetzt | Vorschlag |
|---|---|
| Kein Export gefunden: serve.py starten oder netz.json über „Öffnen“ laden. | „Keine Stadt geladen. Starte den Editor über *Strassen-Editor.command* oder lade eine Straßennetz-Datei (Ordner-Symbol unten links).“ |
| Kein Server: Datei heruntergeladen. Nach resources/city/… legen. | „Speichern im Projekt ging nicht – deine Änderungen sind als Datei heruntergeladen. Lege sie nach … oder starte den Editor neu.“ |
| Editor-Server ist veraltet – bitte einmal neu starten | „Der Editor wurde aktualisiert. Bitte das Editor-Fenster (Terminal) schließen und neu starten.“ |
| Hier nicht: ragt auf die Straße oder in ein Gebäude | gut; zusätzlich Umriss kurz rot blinken lassen |
| Erst ein Modell wählen / Erst Modell wählen | einheitlich: „Wähle zuerst rechts ein Gebäude aus.“ bzw. „… eine Pflanze aus.“ |
| Zu wenige Punkte | „Zieh die Fläche mit mindestens 3 Klicks auf.“ |
| Rechteck zu klein | „Fläche zu klein – zieh ein größeres Rechteck.“ |
| Nichts in der Nähe | „Hier ist nichts zum Entfernen.“ |
| Prüfung fehlgeschlagen: {Fehler} | Rohfehler in „Details“ verstecken, vorne: „Godot konnte nicht prüfen. Läuft Godot? Nochmal versuchen.“ |

**M3. Statusanzeige ist eine Pille mit Abschneiden.** Lange Meldungen werden mit „…“ gekürzt (max. 320 px), und es gibt keinen Verlauf. → Kurze Toasts nahe dem Mauszeiger für Aktionen, Pille nur für Zustand („Gespeichert“, „3 Probleme“). Titel-Tooltip mit vollem Text.

**Status M3:** [x] erledigt, Commit `0a05290` (Toast + Zustands-Pille mit Verlauf im Tooltip).

**M4. Rückgängig ist geteilt.** Straßen, Gebäude („Gebäude: Rückgängig“) und Bepflanzung haben je eigene Rückgängig-Stapel; ein Knopf oben, Wiederholen fehlt. → Ein gemeinsamer Verlauf, *Wiederholen* (Cmd+Shift+Z), Meldung nennt, was zurückgenommen wurde („Gerade 44 m entfernt“). Backspace als Rückgängig ist riskant (in Textfeldern/gewohnt als Löschen) – nur Cmd+Z.

**Status M4:** [x] erledigt, Commit `77eb797` (gemeinsamer Verlauf, Cmd+Shift+Z, kein Backspace).

**M5. Feld „Radius m“ gilt nur für Kurve**, steht aber immer da. → Nur beim Kurven-Werkzeug einblenden; Platzhalter „automatisch“ statt „auto“.

**Status M5:** [x] erledigt, Commit `719145d`.

**M6. Farbsprache doppelt belegt.** Pink = Hauptstraße *und* Verstoß; Gelb = Sammelstraße *und* ungeprüft; Orange = Boulevard *und* Hinweis/loses Ende. → Verstöße mit Symbol (⚠) und Ring, ungeprüfte Stücke gestrichelt statt gelb.

**Status M6:** [x] teilweise, Commit `f6de89d`: ⚠ + Doppelring für Probleme, ungeprüft gestrichelt. Zurückgestellt: die Klassenfarben selbst (Pink/Gelb/Orange) bleiben, sie sind NeonPalette-Vorgabe.

**M7. Hilfe ist eine Textwand am Ende der Seitenleiste.** → Fragezeichen-Knopf oben (Taste `?`) mit Kürzel-Übersicht; pro Werkzeug eine Hinweiszeile unten auf der Karte („Klick = Start · Doppelklick = fertig · Shift = 45°“), wie es das Gebäude-Werkzeug schon für „Auffüllen“ macht.

**Status M7:** [x] erledigt, Commit `ab8f291`.

**M8. Ebenen: 12 Häkchen ohne Erklärung** (Gebiete vs. Bezirke vs. Orte vs. Plätze). → Zuklappen, gruppieren („Untergrund“, „Beschriftung“, „Prüfung“), Tooltips.

**Status M8:** [x] erledigt, Commit `f6de89d`.

## Niedrig

- [x] `f6de89d` **N1 Spaß/Belohnung:** Kleines Aufleuchten beim Andocken („Klick!“-Effekt), Zähler „Deine Stadt: 12 km Straße, 340 Gebäude, 1 200 Bäume“, Erfolgsmeldung bei 0 Problemen („Alles baubar – ab auf die Straße! ▶“).
- [x] `f6de89d` **N2** Werkzeug-Gruppenlabels (8,5 px, ~50 % Deckkraft) und Feldlabels (9 px, 55 %) sind kaum lesbar → mind. 10–11 px, Kontrast prüfen (WCAG AA).
- [x] `f6de89d` **N3** Tooltips nur per Hover, keine `aria-label` an den Symbolknöpfen → für Tastatur/Screenreader ergänzen; sichtbarer Fokusring in der Werkzeugleiste.
- [x] `719145d`/`f6de89d` **N4** Koordinatenanzeige „x 123.4 z 56.7“ und „Knoten 4 / x y z“ im Auswahl-Panel nur für Profis → in „Details“ verschieben.
- [x] `f6de89d` **N5** Legende verschwindet unter 1100 px – gerade dann wäre sie nötig; besser einklappbar.
- [x] `719145d` **N6** Schreibweise vereinheitlichen: „Bepflanzung & Ausstattung“ (Tooltip) vs. „Bepflanzung“ (Panel); „Gerade“ vs. „Gerade Straße“.

## Empfohlene Reihenfolge

1. H1 (Knöpfe sichtbar) und H5 (Speicherzustand) – Datenverlust und Blockade vermeiden.
2. H3 + H4 (werkzeugabhängige Seitenleiste, Begriffe) – größter Verständnisgewinn.
3. H2 + M7 (Einstieg, Kontexthinweise).
4. M2/M4 (Meldungen, Rückgängig), danach Spaß-Elemente N1.
