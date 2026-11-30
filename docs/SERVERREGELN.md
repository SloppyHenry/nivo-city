# Serverregeln und Servereinstellungen (Konzept)

Stand 2026-11-30. **Nichts davon ist gebaut.** Gehört zum Multiplayer (Etappe G12), einzelne Regeln erst mit ihrem System (G4–G11).

## 1. Entschieden

- Am Server definiert man Name, Höchstzahl Spieler und diverse weitere Regeln.
- Je Server einstellbar sind auch **Startgeld**, **Verbrechen zwischen Spielern**, **Töten** und **immer Nacht** (Abschnitt 4).

Die übrige Liste unten ist **Vorschlag**.

## 2. Grundsätze

- Eingestellt wird in der Web-Oberfläche (`SERVER_VERWALTUNG.md`), Rechte nach Rolle.
- Der **Spielserver** speichert und erzwingt die Regeln. Das Spiel bekommt sie beim Verbinden und zeigt sie nur an.
- Jede Regel hat Standardwert, Grenzen und die Angabe „sofort“ oder „nach Neustart“. Ungültige Werte werden abgelehnt; Änderungen stehen im Protokoll.
- Alle Regeln an einer Stelle (eine Beschreibung als Daten), aus der Prüfung und Oberfläche entstehen.

## 3. Vorschlag

| Gruppe | Regeln (Standard) |
|---|---|
| Server | Name, Beschreibung, Begrüßung, Höchstzahl Spieler (16), reservierte Plätze für Verwalter (1), in der Serverliste zeigen (aus), Wartungsmodus |
| Zugang | Registrierung (`einladung`), Figuren je Konto (3), nur eingetragene Konten, Trennen bei Untätigkeit |
| Wirtschaft | Startgeld (200 CR), Faktor für Löhne und Preise (1,0), Obergrenze für Übergaben zwischen Spielern |
| Zeit | Spielstunden je echter Minute (1), immer Nacht (an), Uhr hält an, wenn niemand online ist (an) |
| Spieler gegeneinander | Verbrechen zwischen Spielern (an), Töten (aus), Schutzzeit für neue Figuren, geschützte Zonen |
| Polizei und Justiz | Stärke der Polizei, Faktor für Strafen und Haftdauer |
| Welt | Karte, Verkehrs- und Bürgerdichte, Bauen und Abriss durch Spieler |
| Zusammenleben | Chat an/aus, Wortfilter, Regeltext, den man beim ersten Betreten bestätigt |

## 4. Spielentscheidungen als Standard

Die Entscheidungen aus `SPIELKONZEPT.md` Abschnitt 13 sind die **Standardwerte**; jeder Server darf sie ändern (entschieden 2026-11-30).

| Regel | Standard | Bei Abweichung noch zu bauen bzw. festzulegen |
|---|---|---|
| Startgeld | 200 CR | nichts Grundsätzliches (`Wallet.START_CASH` wird Regelwert) |
| Verbrechen zwischen Spielern | an, überall | Zonen und Schutzzeit |
| Töten | aus (K.o. kostet Bargeld) | **Folgen des Todes**: Wiedereinstieg, Verlust, Strafmaß, Schutz vor wiederholtem Töten |
| Immer Nacht | an | **Tageslicht**: Das Spiel hat heute nur Nacht; nötig sind Tagesverlauf, Licht, Himmel und geprüfte Modelle bei Tag |

Eine Regel erscheint in der Oberfläche erst, wenn beide Stellungen gebaut sind.
