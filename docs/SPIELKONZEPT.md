# Spielkonzept: Ein Leben in Neontal

Stand 2026-11-30. Grundlage für die Neufassung von `AUFTRAG_SPIELER.md` (Masterplan E11). Blender-Bedarf: `docs/pakete/wuensche_spiel_blender.md` (B58–B95). Bau-Modus: `docs/WELTEDITOR_KONZEPT.md`.

## 1. Leitidee

Man kommt mit fast nichts in die Stadt und baut sich ein Leben auf. **Wie** man das tut, entscheidet man selbst: ehrlich arbeiten, krumme Dinger drehen oder beides. Die Stadt reagiert: Bürger sehen hin, die Polizei ermittelt, Gerichte urteilen, Arbeitgeber lesen das Führungszeugnis. Am Ende verändert man die Stadt selbst: Man kauft Grundstücke, lässt abreißen und neu bauen und gründet Firmen.

Drei Säulen:
1. **Verdienen:** Jobs, Aufträge, Geschäfte, Verbrechen.
2. **Ausgeben:** Wohnung, Möbel, Kleidung, Fahrzeuge, Freizeit, Immobilien.
3. **Prägen:** Ruf, Akte, Besitz, Gebäude. Was man tut, bleibt sichtbar.

## 2. Die Schleifen (warum man weitermacht)

Spiele, die „anfixen“, stapeln Ziele auf mehreren Zeitskalen. Ist eines erreicht, ist das nächste schon sichtbar.

| Zeitskala | Schleife | Beispiel |
|---|---|---|
| Sekunden | Handlung → sofortiges Feedback | Pommes über den Tresen, Münzklang, „+12 CR“ fliegt hoch, Trinkgeld blinkt gelb |
| Minuten | Schicht oder Auftrag → Lohn und Bewertung | Müllrunde fertig: 3 Sterne, Bonus für Tempo, Job-Erfahrung steigt |
| Abend | Geld → Kauf → Wohnung oder Figur sieht anders aus | Neue Jacke, Sofa, erstes Moped |
| Woche | Miete fällig, Stufe im Job, neue Lizenz | „Noch 2 Schichten bis Vorarbeiter“, LKW-Führerschein |
| Langfristig | Wohnstufe, Firma, eigenes Gebäude | Vom Notquartier ins Penthouse, das eigene Hochhaus wächst Stockwerk für Stockwerk |

Bausteine, die dafür sorgen:
- **Nächstes Ziel immer sichtbar:** Am Handy steht dauerhaft „Noch 340 CR bis Moped“ oder „Ruf 72/100 bis zum Auftrag im Hafen“.
- **Fortschritt, den man sieht:** Die Wohnung füllt sich, die Garage wächst, die Figur trägt ihre Erfolge. Andere Spieler sehen das auch.
- **Zufall im Kleinen:** Trinkgeld, seltene Funde in Mülltonnen, ein Fremder mit Sonderauftrag, ein Straßenmusik-Abend mit Glückstreffer. Der Grundlohn bleibt aber verlässlich.
- **Meisterschaft:** Jeder Job hat ein kleines Geschicklichkeitsspiel und wird mit Übung schneller und besser bezahlt.
- **Sammeln:** Kleidungssets, Fahrzeuge, Möbelserien, Stadt-Erfolge („jede Pommesbude probiert“, „alle Dächer am Broadway“).
- **Druck, aber fair:** Miete und Bedürfnisse geben einen Grund, arbeiten zu gehen. Scheitern kostet etwas, wirft aber nie ganz zurück.
- **Freischaltungen öffnen die Welt:** neue Bezirke, Kontakte, Gebäude, Fahrzeuge, Jobs.

Grenzen, die wir uns setzen: **kein Echtgeld, keine Lootboxen, keine Strafe fürs Pausieren** (keine verfallenden Tagesserien). Der Sog soll aus dem Spiel kommen, nicht aus Zwang.

## 3. Wer bin ich? Der Lebenslauf-Bildschirm

Statt einer einzigen Punktzahl gibt es mehrere Werte. Am Handy zeigt die App „Ich“ alles zusammen:

| Wert | Bereich | Wofür |
|---|---|---|
| **Ansehen** | 0–100 | Wie die Bürger dich sehen. Öffnet gute Jobs, Kredite, Wohnungen, später Wahlen |
| **Straßenruf** | 0–100 | Ruf in der Unterwelt. Öffnet zwielichtige Aufträge, Hehler, Crews |
| **Hitze** | 0–5 Neon-Sirenen | Aktuelle Fahndung. Fällt, wenn man untertaucht |
| **Akte** | Liste | Verurteilungen. Führungszeugnis für Arbeitgeber, Bewährung, Verjährung |
| **Bonität** | A–E | Kredite, Mietverträge, Ratenkauf beim Autohaus |
| **Fähigkeiten** | je 0–10 | Fahren, Fitness, Musik, Technik, Kochen, Geschick (Schlösser, Taschen), Reden |
| **Vermögen** | CR | Bargeld (kann geraubt werden) und Konto (sicher, aber nachvollziehbar) |

Daraus ergibt sich ein **Lebensweg-Titel**, der sich laufend ändert, zum Beispiel „Straßenmusikant“, „Ehrbare Fachkraft“, „Kleinganove“, „Graue Eminenz“, „Unternehmerin“ oder „Stadtlegende“. Ansehen und Straßenruf schließen sich nicht aus. Wer beides hoch hat, führt ein Doppelleben, das ist riskant, aber lukrativ.

## 4. Ehrliche Arbeit

Jeder Job ist **Daten** (`JobDef`: Ort, Kleidung, Fahrzeug, Minispiel, Lohn je Stufe, Voraussetzungen), damit neue Jobs ohne neuen Code dazukommen. Jeder Job hat drei Stufen: Aushilfe → Fachkraft → Leitung. Ab Leitung kann man das Geschäft übernehmen.

| Stufe | Job | Kern des Spiels | Voraussetzung |
|---|---|---|---|
| Straße | Betteln | Platz wählen (Laufkundschaft, Konkurrenz), Schild schreiben, Wetter und Uhrzeit zählen | – |
| Straße | Straßenmusik | Rhythmus-Spiel, Instrument kaufen und verbessern, Publikum wächst, Lieder freischalten | – |
| Straße | Pfand sammeln, Flyer verteilen | Route, Mülltonnen absuchen, zufällige Funde | – |
| Einstieg | Pommesbude, Imbiss, Pizzabäcker | Bestell-Spiel am Tresen: Reihenfolge, Tempo, Fritteuse nicht anbrennen lassen | – |
| Einstieg | Straßenkehren | Kehrmaschine oder Besen, Gebiet sauber machen, Sauberkeit der Straße steigt sichtbar | – |
| Einstieg | Kurier mit Fahrrad, Zeitungen | Zeit gegen Route, Abkürzungen über Höfe | Fahrrad |
| Fahrer | Müllabfuhr | Tonnen ranschieben, Wagen fahren, Wertstoffhof | Führerschein |
| Fahrer | Taxi, Bus, Lieferdienst, Abschleppdienst | Fahrgäste mit Wünschen, Fahrplan, Pakete stapeln | Führerschein, Bus-/LKW-Schein |
| Fahrer | Hochbahn | Halte genau treffen, Durchsagen | Lizenz |
| Handwerk | Mechaniker, Lackierer | Fehler finden, Teile tauschen, Lack auftragen | Technik 2 |
| Handwerk | Fensterputzer am Hochhaus | Gondel steuern, Wind, Höhe | Fitness 2 |
| Handwerk | Bauarbeiter, Kranführer | Mitarbeit an echten Baustellen (Abschnitt 8) | Kran-Schein |
| Dienst | Wachmann, Türsteher, Barkeeper, DJ | Ausweise prüfen, Cocktails mischen, Tanzfläche füllen | – |
| Dienst | Sanitäter, Feuerwehr | Einsätze in der Stadt, Wettlauf gegen die Zeit | Ausbildung |
| Dienst | **Polizei** | Streife, Festnahmen, Ermittlungen gegen NPCs und Spieler | saubere Akte, Ausbildung |
| Spezial | Rechenzentrum ausbauen | Racks einbauen, Kabel verlegen (Verbindungs-Rätsel), Kühlung | Technik 4 |
| Spezial | Windkraft warten | Turm hochklettern, Gondel reparieren, bei Sturm Bonus und Risiko | Technik 3, Fitness 4 |
| Spezial | Kraftwerkstechniker | Werte im Leitstand halten, Störungen beheben | Technik 6 |
| Spezial | Hafen: Kran, Stapler | Container stapeln, Schiffe in Zeit entladen | Kran-Schein |
| Spezial | Fotograf, Journalist | Fotomodus: Ereignisse finden, Bilder verkaufen | Kamera |
| Spezial | Anwalt | Verteidigung vor Gericht (Abschnitt 6), auch für andere Spieler | Studium (Abendkurse) |
| Selbstständig | Foodtruck, Laden, Bar, Werkstatt | Einkauf, Preise, Personal (NPCs, später Spieler) | Kapital, Gewerbeschein |
| Selbstständig | Baufirma, Abrissfirma, Immobilien | Aufträge von NPCs und Spielern | Kapital, Ansehen |

Dazu: **Arbeitsamt** (Jobbörse, Kurse, Führerscheine), **Abendschule** (Fähigkeiten), **Arbeitskleidung** als Teil der Figur.

## 5. Krumme Dinger

Aufträge kommen von **Kontakten**: zwielichtige Gestalten in Hinterhöfen, am Hafen, in Spielhallen und Bars, später per Wegwerfhandy. Kontakte gibt es in **jedem** Bezirk mit eigenen Figuren. Wir knüpfen Kriminalität bewusst nicht an ein Viertel oder eine Herkunft.

| Stufe | Tat | Kern des Spiels | Risiko |
|---|---|---|---|
| Klein | Taschendiebstahl | Hinter jemandem gehen, Timing-Spiel, Blicke beachten | Zeugen |
| Klein | Ladendiebstahl, Automaten knacken | Kameras und Personal beobachten | Kameras |
| Klein | Graffiti, Schwarzfahren | Tags an Wänden (bleiben sichtbar!), Kontrolleure | Hitze 1 |
| Mittel | Auto klauen | Schloss knacken (Geschick), Alarm, Hehler oder umlackieren und behalten | Kennzeichen, Hitze 2 |
| Mittel | Einbruch | Ausspähen, wann niemand da ist, Tresor-Spiel, Beute zum Pfandhaus | Spuren, Nachbarn |
| Mittel | Raub | Opfer bedrohen, Flucht | Zeugen, Hitze 3 |
| Mittel | Dokumente fälschen | Werkstatt im Hinterzimmer: Papier, Stempel, Druck (Präzisionsspiel); Kunden wollen Ausweise, Führerscheine, Zeugnisse | Qualität fliegt auf |
| Mittel | Hehlerei, Schmuggel | Ware am Hafen holen, durch Kontrollen bringen | Kontrollen |
| Mittel | Illegale Straßenrennen, Wettbüro | Rennen auf Stadtstraßen, Einsätze | Polizei |
| Mittel | Erpressung | Beweise sammeln (Fotomodus), Brief zustellen, Übergabe | Falle der Polizei |
| Groß | Juwelier, Geldtransporter | Planung: Ausspähen, Ausrüstung, Fluchtweg | Hitze 4 |
| Groß | **Banküberfall**, Kunstraub im Museum | Mehrstufiger Plan mit Crew (NPCs oder Spieler): Rollen Fahrer, Hacker, Tresor, Wache | Hitze 5 |
| Laufend | Geldwäsche | Schwarzgeld über eigenes Geschäft „sauber“ machen | Steuerprüfung |

Festlegung (Vorschlag): **kein Töten.** Konflikte enden mit K.o., Flucht oder Festnahme. Das passt zum Ton, hält das Spiel zugänglich und erspart uns Waffen-Wettrüsten. Wer bedroht, nutzt Attrappen, Brechstange oder Bluff.

Schwarzgeld ist eine eigene Währung, die man erst waschen muss, bevor man damit offen Großes kauft.

## 6. Polizei und Justiz

Ablauf einer Tat, Schritt für Schritt (jeder Schritt ist ein eigener Zustand, testbar):

1. **Wahrnehmung:** Bürger mit Sichtlinie werden Zeugen, Kameras an Läden und Kreuzungen zeichnen auf (sichtbar, man kann sie meiden oder abkleben).
2. **Spuren:** Fingerabdrücke (ohne Handschuhe), Kennzeichen, Kleidung, Gesicht (Maske hilft). Spuren verblassen mit der Zeit.
3. **Meldung → Hitze:** Notruf, Streife kommt. Hitze bestimmt, wie viele Einheiten und wie hartnäckig.
4. **Flucht oder Stellen:** untertauchen (Hinterhöfe, Kleidung wechseln, Auto umlackieren, Versteck), oder sich stellen (mildere Strafe).
5. **Festnahme:** Handschellen, Transporter, Wache, Fingerabdrücke, Zelle, Verhör (Gesprächsspiel: schweigen, gestehen, lügen).
6. **Ermittlung:** Bei schweren Taten ermittelt die Kripo auch später, Hausdurchsuchung möglich, Beute kann beschlagnahmt werden.
7. **Anwalt:** Pflichtverteidiger (gratis, mittelmäßig) oder Kanzlei (teuer, gut). Später Spieler als Anwälte.
8. **Gericht:** Verhandlung als kurze Szene im Saal. Beweise werden aufgezählt, Zeugen sagen aus, man wählt die Strategie. Ergebnis hängt von Beweislage, Anwalt, Vorstrafen und Reden ab.
9. **Urteil:** Freispruch, Geldstrafe, **Sozialstunden** (Straßenkehren, Müll, sinnvoll verbunden), Bewährung (Auflagen, Bewährungshelferin), Haft.
10. **Haft:** Das Gefängnis ist ein eigener spielbarer Ort mit Zellenblock, Hof, Kantine, Werkstatt-Jobs, Kontakten für später und Fitness. Zeit läuft im Zeitraffer, gutes Verhalten verkürzt. Ausbruch als seltener großer Auftrag.
11. **Danach:** Eintrag in der Akte, schlechteres Führungszeugnis, Bewährungsauflagen. Wer lange sauber bleibt, bekommt eine Löschung (Resozialisierung).

Instanzen: Streifenpolizei, Kripo, Verkehrspolizei (Blitzer, Strafzettel, Abschleppen), Kontrolleure im Nahverkehr, Staatsanwaltschaft, Gericht, Gefängnis, Bewährungshilfe. Korruption ist möglich, aber gefährlich: Bestechung kann selbst angezeigt werden.

Auch ehrliche Spieler spüren das System: Strafzettel fürs Falschparken, Blitzer, Bußgeld für Rot über die Ampel.

## 7. Leben in der Stadt

**Bedürfnisse (leicht, kein Game-Over):** Hunger, Energie, Laune. Leere Werte machen langsamer und senken Lohn und Glück beim Spielen, mehr nicht.

| Bereich | Möglichkeiten |
|---|---|
| Essen | Pommesbude, Diner, Nudelbar, Pizzeria, Restaurant (teuer = mehr Laune), Supermarkt und selbst kochen |
| Sport | Joggen (Strecken mit Bestzeit), Fitnessstudio, Boxhalle, Basketball und Skate im Park, Schwimmbad, Radrennen |
| Freizeit | Kino, Club (Tanz-Rhythmusspiel), Spielhalle mit spielbaren Automaten, Bowling, Karaoke, Konzerte, Billard |
| Pflege | Friseur, Tattoo-Studio, Kleidungsläden, Waschsalon |
| Soziales | NPC-Bekanntschaften, Kontakte, Haustier, Freunde einladen, Partys in der Wohnung |
| Dienste | Bank (Konto, Kredit, Schließfach), Pfandhaus, Arzt, Krankenhaus, Bürgeramt, Arbeitsamt |
| Ereignisse | Stadtfest, Straßenrennen, Stromausfall, Streik der Müllabfuhr (Straßen verdrecken sichtbar), Razzien |

**Spielzeit:** Eine Uhr für Schichten, Öffnungszeiten, Miete und Haftdauer (1 Spieltag ≈ 24 min, einstellbar). Die Welt bleibt laut Kunststil immer Nacht. Offene Frage: Dämmerung und Tag als Erweiterung?

## 8. Besitz

**Wohnen** (jede Stufe größer, mit Aussicht, und mehr Platz im Möbel-Editor):
Straße/Notunterkunft → WG-Zimmer → Einzimmerwohnung → Apartment im Hochhaus → Loft → Penthouse → Villa (Stadt 2). Miete wöchentlich, Kauf möglich, Kredit über Bonität. Wer die Miete nicht zahlt, wird geräumt (die Möbel kommen ins Lager, nicht weg).

**Möbel-Editor** (eigener späterer Schritt, Prinzip wie der Bau-Modus): Raster in der Wohnung, Möbel aus Katalog, drehen, Farben aus `NeonPalette`, Licht-Stimmung. Möbel bringen kleine Werte (Bett = Energie, Küche = Kochen, Hantelbank = Fitness).

**Kleidung:** Figuren aus Teilen (Kopf/Haare, Oberteil, Jacke, Hose, Schuhe, Accessoires). Läden je Bezirk mit eigener Mode, seltene Teile durch Erfolge und Aufträge. Kleidung hat Wirkung: Arbeitskleidung ist Pflicht für manche Jobs, Maske und Kapuze erschweren Zeugenaussagen, Anzug hilft vor Gericht und bei Bewerbungen.

**Fahrzeuge:** Fahrrad → Moped → Gebrauchtwagen → Neuwagen → Sportwagen. Kaufen beim Autohaus (auch auf Raten) oder klauen. Tanken, Reparatur, Versicherung, Tuning (Lack, Felgen, Neon-Unterboden, Motor), Garage mit Plätzen je Wohnstufe.

## 9. Die Stadt verändern: Abriss und Neubau

Höchstes Ziel: die Stadt selbst umbauen. Ablauf, jede Phase ist sichtbar und dauert Spielzeit:

| Phase | Was man sieht | Dauer (Vorschlag) |
|---|---|---|
| 1. Grundstück kaufen | Makler, Kaufvertrag, Schild „Verkauft“ | sofort |
| 2. Bauantrag beim Bauamt | Gebäudetyp aus Katalog, Kosten, Genehmigung (Ansehen hilft, Bestechung geht) | 1 Spieltag |
| 3. Abrissfirma beauftragen | Angebote mit Preis und Tempo | – |
| 4. Absperrung | Bauzaun, Bauschild, Container, Mieter ziehen aus | ½ Tag |
| 5. Entkernung | Fenster schwarz, Schutt fliegt aus Fenstern in Container | ½ Tag |
| 6. Abriss | Abrissbagger oder **Abrissbirne** am Kran, das Gebäude verschwindet von oben nach unten, Staubwolken, Trümmerkanten | 1 Tag |
| 7. Räumen | Schuttberg, Radlader, Kipper fahren ab, leere Baugrube | ½ Tag |
| 8. Baufirma beauftragen | Angebote, mehr Geld = mehr Arbeiter = schneller | – |
| 9. Fundament | Bagger hebt aus, Betonmischer, Bewehrung | ½ Tag |
| 10. Rohbau | **Stockwerk für Stockwerk**, Turmdrehkran wächst mit, Gerüst und Netz steigen mit, Arbeiter laufen und werkeln auf den Ebenen | 1 Stockwerk je ½ Tag |
| 11. Fassade und Innenausbau | Fassade erscheint, Fenster gehen nach und nach an | 1 Tag |
| 12. Gerüst ab, Eröffnung | Neonschild an, Feuerwerk, Mieter oder eigene Nutzung (Laden, Wohnungen vermieten) | – |

Der Spieler kann als Bauarbeiter oder Kranführer selbst mitarbeiten (Abschnitt 4), das beschleunigt die Baustelle und bringt Lohn.

**Technik (Vorschlag, braucht keine Zwischenmodelle je Gebäude):**
- Abriss und Rohbau mit einem **Schnitt-Shader**: Das fertige Modell wird oberhalb einer Höhe ausgeblendet, die Schnittkante bekommt Bruch- oder Beton-Optik. Die Höhe springt je Stockwerk.
- Gerüst, Netz, Kran, Bauzaun **prozedural aus Bausatz-Modulen** um die Grundfläche des Gebäudes (Blender B78–B80).
- Arbeiter sind Pool-Figuren mit Bauarbeiter-Kleidung und einfachen Animationen auf Wegpunkten je Ebene.
- Der Zustand liegt in der Karte (`karte.json`, Bau-Modus-Format): Grundstück, Gebäude, Phase, Startzeit. Damit gilt er auch im Multiplayer und überlebt Speichern.

## 10. Multiplayer

- **Geteilte Stadt auf einem Server.** Sobald Spieler einander bestehlen, verhaften oder anstellen, muss der **Server** über Geld, Besitz und Akte entscheiden. Das ändert die Festlegung „Credits lokal“ aus `AUFTRAG_SPIELER.md` und muss vor dem ersten Geld-Code feststehen. Alles läuft schon im Einzelspieler über eine Stelle, die später der Server ist.
- **Rollen zwischen Spielern:** Polizei gegen Ganoven, Crews für Überfälle, Anwälte vor Gericht, Chefs stellen Spieler ein, Baufirmen bauen für andere, Händler handeln.
- **Schutz:** Wohnung und Besitz sind offline sicher, Neulinge haben eine Schonzeit, Spieler-Raub nur in markierten Gegenden oder per Einstellung.
- **Später:** Stadtrat und Bürgermeisterwahl, Steuern, gemeinsame Großprojekte (Stadion, Hochbahnlinie).

## 11. Systeme, die das Spiel braucht

`GameClock`, `Needs`, `Wallet` (Bar, Konto, Schwarzgeld), `JobDef` + `JobRunner`, `MissionDef` + Kontakte, Minispiel-Rahmen (gemeinsame Schnittstelle für Tresen, Rhythmus, Schloss, Tresor, Fälschen, Kabel), `Reputation` (Ansehen, Straßenruf, Bonität), `CrimeEvent` + Zeugen-Wahrnehmung + Kameras, `Heat` + Polizei-KI, `JusticeCase` (Fall vom Delikt bis zum Urteil), `Record` (Akte), Inventar, Besitz (Wohnung, Fahrzeuge, Grundstücke), Interaktionspunkte an Fassaden, `ConstructionSite` (Phasen, Schnitt-Shader, Bausatz), Speichern in Abschnitten. Alles datengetrieben (JSON), damit Jobs, Taten und Läden ohne Code wachsen.

## 12. Vorgeschlagene Reihenfolge

| Etappe | Inhalt | Spielbar danach |
|---|---|---|
| G1 | Gerüst: Profil, Spielstand, Ablauf Titel → Profil → Welt, `GameClock`, `Wallet` | – |
| G2 | Figur aus Teilen + Charakter-Editor | eigene Figur |
| G3 | Notunterkunft und erste Wohnung, Bedürfnisse, Handy mit „Ich“-App | Leben |
| G4 | Erste Schleife: Straßenmusik, Pommesbude, Straßenkehren; Imbiss essen; Kleidungsladen | **erstes echtes Spiel** |
| G5 | Fahrzeuge kaufen, Führerschein, Kurier und Taxi | Mobilität |
| G6 | Kleinkriminalität, Zeugen, Hitze, Polizei | zweiter Weg |
| G7 | Justiz komplett: Wache, Anwalt, Gericht, Urteil, Sozialstunden, Gefängnis | Folgen |
| G8 | Mehr Jobs und Aufträge (Daten), Kontakte, Auto klauen, Fälschen | Breite |
| G9 | Möbel-Editor, Wohnstufen | Zuhause |
| G10 | Grundstücke, Abriss, Neubau, eigene Firma | Stadt verändern |
| G11 | Großcoups mit Crew | Höhepunkte |
| G12 | Multiplayer (Roadmap 22, Server mit Autorität) | gemeinsam |

## 13. Offene Entscheidungen

1. Kein Töten (Vorschlag ja)?
2. Start mit fast nichts (Vorschlag 50 CR, Notunterkunft) statt 5000 CR aus `AUFTRAG_SPIELER.md`?
3. Immer Nacht bleiben, oder Tageszeiten als Erweiterung?
4. Multiplayer: Server entscheidet über Geld von Anfang an (Vorschlag ja)?
5. Spieler-gegen-Spieler-Verbrechen: überall, nur in Zonen, oder per Einstellung?
