# Verkehr und Bürger:innen im Mehrspieler: der Server rechnet

Stand 2026-12-04. Ziel: Autos und Fußgänger:innen sehen auf allen Clients gleich aus. Der Server rechnet sie, die Clients zeigen sie nur noch an. Der Einzelspieler bleibt, wie er ist.

## 1. Ausgangslage

| Was | Heute | Folge |
|---|---|---|
| Ampeln | `share_light_clock`: Phasen folgen der Serveruhr | schon gleich |
| Autos (`VehicleTraffic`, max. 150) | jeder Client rechnet selbst, Startwurf mit festem Seed 6161 | laufen nach Sekunden auseinander |
| Bürger:innen (`CitizenSpawner`, max. 400) | ebenso, Seed 6162 | ebenso |

Gleich ist heute also nur der **Start**: dieselben IDs, Farben, Profile und Startplätze, aber nur bei gleicher Verkehrsdichte. Danach laufen die Clients aus mehreren Gründen auseinander:

1. Die Schrittweite hängt an der Framezeit (`_process(delta)`).
2. Die Detailstufe hängt an der eigenen Kamera (`ActivityLevel`): Ferne rechnen nur jeden 4. Frame, schlafende Bürger:innen gar nicht. Was im Bild ist, wechselt die Spur nicht (`watched`).
3. Als Hindernis zählt nur das eigene Spielerauto (`VehicleTraffic.obstacle`).
4. Der Spieler tritt später bei, die Simulation startet beim Laden.

Ein reiner gemeinsamer Seed reicht also nicht.

## 2. Alternativen

### A. Server-Schnappschüsse im Umkreis (Zustand senden, Client interpoliert)
Der Server rechnet alles. Jedem Gast schickt er 5-mal je Sekunde die Lage aller Autos und Leute in seiner Nähe, binär gepackt. Ferne Autos schickt er 1-mal je Sekunde, denn sie sind aus der Vogelsicht bis 2 km sichtbar (`VisibilityFade.CAR_END`). Der Client interpoliert zwischen den letzten beiden Ständen.
- Vorteil: Das Ergebnis ist exakt gleich, Fehler heilen von selbst, der Code bleibt einfach, und es funktioniert mit jeder KI-Logik.
- Nachteil: Es braucht dauerhaft Bandbreite, und die Anzeige liegt etwa 0,2 s hinter dem Server.

### B. Deterministischer Lockstep mit Korrekturen
Server und Clients rechnen mit festem Takt (z. B. 20 Hz) und gleichem Seed dieselbe Simulation. Der Server schickt nur Ereignisse (Spielerautos als Hindernis), eine Prüfsumme und ab und zu Korrekturen.
- Vorteil: Fast keine Bandbreite (unter 0,5 kB/s).
- Nachteil: Großer Umbau. Die Detailstufen fallen weg, also rechnet jeder Client alle 550 Figuren voll mit. Die Fließkomma-Ergebnisse von GDScript müssen auf allen Plattformen gleich sein (sin/cos auf ARM und x86, Rust-JunctionGate). Beim Beitritt braucht der Client den vollen Zustand, und jede Abweichung braucht ein Korrektur-Protokoll. Die Fehlersuche ist schwer.

### C. Bahn-Ereignisse (Dead Reckoning auf Spur/Gehweg)
Der Server schickt nur, wenn sich etwas ändert: neue Spur, neues Tempo, Stopp. Der Client fährt die Spur selbst ab.
- Vorteil: Etwa 0,5–1 kB/s.
- Nachteil: Der Client braucht die vollen Spur- und Gehweg-Graphen mit identischer Geometrie. Abstandsregel, Spurwechsel, Gruppen und Hunde müssen als Ereignisse modelliert werden, also viel Protokoll. Fehler bleiben unbemerkt stehen.

### Empfehlung: A
A ist mit Abstand am einfachsten richtig zu bekommen, und die Bandbreite passt (Abschnitt 4). B und C sparen Bytes, kosten aber Wochen und bergen Risiko. Später lässt sich A schrittweise sparsamer machen: Deltas und nur veränderte Figuren senden, ohne dass sich das Prinzip ändert.

## 3. Entwurf (A)

### Server
- **Quelle**: Beim Host ist es die eigene `CityLife`. Der Host rechnet ohnehin, und seine Spieleransicht ist die Wahrheit. Beim dedizierten Server baut Phase 2 eine kopflose `CityLife` aus der Karte (Graph, Plan, ohne Meshes).
- **`TrafficFeed`** (`src/game/server/traffic_feed.gd`) wird von `GameHost._process` nach `ServerHub.tick` aufgerufen:
  - Für alle Gäste, die draußen sind (`ort` leer) und eine Position haben, sendet er alle 0,2 s die Autos im Umkreis von 200 m und die Leute im Umkreis von 180 m. Alle 1,0 s kommen alle Autos dazu.
  - Er meldet die Gästepositionen als zusätzliche Aktivitätszentren an `VehicleTraffic`/`CitizenSpawner`. So laufen die Figuren beim Gast mit voller Stufe weiter und schlafen nicht, nur weil die Host-Kamera weit weg ist.
  - Gäste im Auto zählen als Hindernisse (`extra_obstacles`). Die KI bremst dann auch vor ihnen.

### Nachricht `verkehr`
```
{"typ":"verkehr","spieler_id":"…","daten":"<base64>"}
```
`daten` ist mit `TrafficCodec` binär gepackt (Little Endian):

| Teil | Bytes |
|---|---|
| Version | 1 |
| Anzahl Autos | 2 |
| je Auto: id u16, x i16, z i16, y i16 (je 2 cm), Blick u8 | 9 |
| Anzahl Leute | 2 |
| je Person: id u16, x i16, z i16, Blick u8, Flags u8 (geht, quert) | 8 |

Die Positionen haben 2 cm Raster und reichen bis ±655 m. Das deckt die Neontal-Karte (±452 m) ab. Größere Karten bräuchten ein gröberes Raster oder einen Versatz.

### Client (Gast)
- `GameClient` meldet `traffic_received(daten)`.
- `TrafficMirror` (`src/world/life/traffic_mirror.gd`) schaltet sich **erst beim ersten `verkehr`** ein. Ein Server ohne Verkehrsquelle (dedizierter Server vor Phase 2) lässt die lokale Simulation also wie bisher laufen.
- Wenn er aktiv ist, stellt er `VehicleTraffic`/`CitizenSpawner` auf `mirrored`: Spawnen läuft weiter, gerechnet wird nicht mehr. Er ordnet die Figuren über die ID zu (gleicher Seed, also gleiche IDs, Farben und Profile) und interpoliert je Figur vom gezeigten zum neuen Stand über die Zeit seit dem letzten Stand (0,1–1,5 s). Figuren ohne Meldung blendet er aus: Leute nach 1 s, Autos nach 3 s.
- Die Laufanimation, das Anheben am Bordstein und der Hund laufen lokal über `Citizen.mirror()`.

### Einzelspieler
Er bleibt unverändert: Ohne `listen` gibt es keinen `TrafficFeed`, ohne `verkehr` keinen Spiegel.

### Rust
Für Phase 1 wird Rust nicht gebraucht. Packen kostet bei 16 Gästen etwa 16 × 60 Figuren × 5/s, also unter 5000 Einträge je Sekunde, das schafft GDScript leicht. Rust lohnt sich erst, wenn ein Lasttest es zeigt: für die Simulation auf dem dedizierten Server (Abstandssuche O(n²) bei 150 Autos) oder für Deltas.

## 4. Bandbreite (Abschätzung)

Dichte in Neontal: 150 Autos und 400 Leute auf etwa 0,8 km² Stadtfläche. Daraus folgt:

| Anteil | Figuren | Bytes | Takt | B/s |
|---|---|---|---|---|
| Autos nah (≤200 m, ≈ 0,13 km²) | ≈ 25 | 225 | 5/s | 1125 |
| alle Autos (Ferntakt) | 150 | 1350 | 1/s | 1350 |
| Leute nah (≤180 m) | ≈ 60 | 480 | 5/s | 2400 |
| Kopf, Base64 (+33 %), JSON-Hülle | | | | ≈ 1700 |
| **je Gast** | | | | **≈ 6,5 kB/s** |

Bei 16 Gästen ergibt das etwa 105 kB/s, also **≈ 0,85 Mbit/s** zusätzlich im Upload des Hosts. Zusammen mit `mitspieler` (RELAY.md §6) landet das bei rund 3–4 Mbit/s. Das ist für langsames DSL zu viel. Deshalb folgen Sparstufen, in dieser Reihenfolge:
1. Nur Figuren senden, die sich seit dem letzten Stand bewegt haben (an der Ampel steht etwa die Hälfte): ≈ −30 %.
2. Binäre Leitung statt Base64 in JSON: −25 %.
3. Leute nur ≤120 m (die Figuren sind ab etwa 100 m nur noch Pixel): ≈ −50 % beim größten Posten.

Mit 1+3 sind es etwa 3,5 kB/s je Gast. Die Zahlen sind geschätzt. `ServerHub.bytes_total()` misst den echten Wert im Lasttest. Ein Unit-Test prüft die Paketgröße.

## 5. Phasen

1. **Host-Server autoritativ** (dieser Schritt): Codec, Feed, Spiegel, Aktivitätszentren und Hindernisse der Gäste.
2. **Dedizierter Server** (gebaut): `ServerCity` baut Straßen und `CityLife` ohne Gebäude im kopflosen Server. Die Ampeln folgen der Serveruhr, `TrafficFeed` hängt wie beim Host am `GameHost`. Ohne Kamera rechnen alle Figuren mit voller Stufe (60 Hz Serverschleife). Fern aller Gäste rechnen Autos nur grob, und Leute schlafen (`headless`). Die Abstandssuche der Autos läuft in Rust (`CarGapsNative`, mit GDScript-Rückfall). Gemessen ohne Gäste: ≈ 89 % eines Kerns, danach ≈ 48 %, bei ≈ 290 MB RAM. Der nächste Hebel wäre ein 20-Hz-Takt.
3. **Sparstufen** aus §4 und Lasttest mit 16 Bots.
4. **Dichte**: Der Server gibt seine Auto- und Leutezahl im `willkommen` mit. Gäste spawnen genauso viele, unabhängig von der eigenen Grafikeinstellung. Bis dahin fehlen beim Gast Figuren, wenn seine Dichte kleiner ist als die des Hosts.
