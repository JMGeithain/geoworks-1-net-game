# Net für GeoWorks 1

Denkspiel nach der Idee von **Net** aus
[Simon Tatham's Portable Puzzle Collection](https://www.chiark.greenend.org.uk/~sgtatham/puzzles/js/net.html),
als native 8086-Anwendung für das Ensemble-1.2-Profil des
[PC/GEOS 1 SDK](https://github.com/dnesbitt142/pcgeos-1-sdk-v2)
(GeoWorks 1.28). Es ist eine eigene Umsetzung; Code aus der Puzzle Collection
wurde nicht übernommen.

## Spielregeln

Das Spielfeld zeigt ein Netzwerk aus Leitungen. In der Mitte steht der Server
(blaues Kästchen), an den Leitungsenden stehen Rechner (kleine Kästchen). Alle
Felder wurden zufällig gedreht. Ziel: die Felder so drehen, dass jedes Feld
mit dem Server verbunden ist. Leitungen mit Verbindung zum Server sind
türkis, alle anderen schwarz. Das Netz ist ein Spannbaum: die Lösung hat keine
Schleifen, keine offenen Enden und keine Kreuzungsstücke.

## Bedienung

| Eingabe | Wirkung |
|---|---|
| linke Maustaste | Feld gegen den Uhrzeigersinn drehen |
| rechte Maustaste | Feld im Uhrzeigersinn drehen |
| Pfeiltasten | roten Auswahlrahmen zeigen bzw. bewegen |
| Leertaste oder **D** | Feld im Uhrzeigersinn drehen |
| **A** | Feld gegen den Uhrzeigersinn drehen |
| **L** | Feld sperren/freigeben (gesperrt = grau, nicht drehbar) |
| **N** | neues Spiel |

Native GeoWorks-Menüs:

- **Spiel**: Neues Spiel, Lösung zeigen, Alle Sperren aufheben, Info
- **Größe**: 5 × 5, 7 × 7 (Start), 9 × 9, 11 × 11, 13 × 13
- **Hilfe ▸ Hilfe zu Net**: echtes Hilfefenster wie in GeoZeit und der
  Zeichensatz Tabelle (Text in `tools/help_de.txt`)

Darunter liegt eine Knopfleiste mit **Neues Spiel** und **Lösung zeigen**.
Rechts neben dem Spielfeld stehen Größe, Züge und die Zahl der verbundenen
Felder; bei Erfolg erscheint „Gelöst!“.

## Bauen

Voraussetzung ist eine eingerichtete `pcgeos-1-sdk-v2`-Umgebung. Unter Linux
oder WSL:

```sh
SDK=~/pcgeos-1-sdk-v2 ./build.sh
```

Das Ergebnis liegt unter `out/NET.GEO`. GeoWorks sauber beenden, die Datei
nach `GEOWORKS/WORLD` kopieren, GeoWorks neu starten und **Net** im
GeoManager öffnen.

Aufbau wie bei der Zeichensatz Tabelle: `app/net.nasm` enthält Spiel und
Zeichnung (VisContent-Klasse), `tools/postbuild.pl` baut Menüs, Knopfleiste,
Hilfefenster und Icon ein. Das Icon entsteht mit `tools/make_icon.py` als
`icon/icon_net.pcx`.

## Stand

Version 1.1 (Build `20261130-NET2`): linke Maustaste dreht gegen, rechte
Maustaste im Uhrzeigersinn. In GeoWorks 1.28 geprüft: Start mit eigenem Icon,
Spielfeld, Menüs *Spiel*, *Größe*, *Hilfe*, Knopfleiste, Lösen von Hand
(9 × 9), „Lösung zeigen“ und die rechte Maustaste. Spiellogik und
Zeichenaufrufe werden zusätzlich in einem 8086-Emulator geprüft (`tests/`).

`NET.GEO` im Hauptordner ist die fertig gebaute Version 1.1.

Annahmen im Code:

- Der Zufallsstartwert wird direkt aus dem BIOS-Zähler `0040:006C` gelesen
  (GeoWorks 1 läuft im Real Mode).
- Der Spielstand liegt wie bei Schnecke in beschreibbaren Variablen im
  Code-Segment.
- Die rechte Maustaste: Das SDK belegt nur `MSG_META_START_SELECT` (195).
  Net fängt zusätzlich 197, 199 und 201 ab (nach GEOS-Schema Move/Copy,
  Features, Other) und dreht dabei im Uhrzeigersinn. Mit `DEBUG_MOUSE 1` in
  `app/net.nasm` zeigt das Spiel die Nummer der zuletzt empfangenen
  Maus-Nachricht an.

## Installation ohne Bauen

GeoWorks beenden, `NET.GEO` nach `GEOWORKS\WORLD` kopieren, GeoWorks starten
und im GeoManager **Net** doppelklicken.

## Lizenz

Apache-Lizenz 2.0, Copyright 2026 Johannes Möller.
