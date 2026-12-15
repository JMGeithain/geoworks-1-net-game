# Net für GeoWorks 1 – Version 1.4

*English edition: **NET-Game** (`NETGAME.GEO`), see [readme.txt](readme.txt).*

Denkspiel nach der Idee von **Net** aus
[Simon Tatham's Portable Puzzle Collection](https://www.chiark.greenend.org.uk/~sgtatham/puzzles/js/net.html),
als native 8086-Anwendung für das Ensemble-1.2-Profil des
[PC/GEOS 1 SDK](https://github.com/dnesbitt142/pcgeos-1-sdk-v2)
(GeoWorks 1.28). Es ist eine eigene Umsetzung; Code aus der Puzzle Collection
wurde nicht übernommen.

## Neu in 1.2

- **Spiel ▸ Info über Net**: das Info-Fenster aus der BeispielApp 2.4, wie im
  Rechner 1.1 (echter Dialog, zentrierter Text, JME-Logo, OK-Knopf; Esc oder
  Enter schließen). Es zeigt Name, Version, die Herkunft der Spielidee,
  Copyright, Lizenz und den Build. Das Fenster ist mit 300 × 262 Punkten
  etwas größer als in der BeispielApp, damit „Simon Tatham's Portable Puzzle
  Collection“ in eine Zeile passt. Die alte Info-Seite im Spielfeld entfällt.
- **Englische Ausgabe „NET-Game“** (`NETGAME.GEO`, Token `NETE`, Geode-Name
  `netgame`): Menüs, Knopfleiste, Anzeige rechts, Info-Fenster und Hilfe auf
  Englisch. Beide Ausgaben können nebeneinander installiert sein.

## Neu in 1.4

- **Bildschirmfüllend spielen**: Das Fenster kann maximiert werden, das
  Spielfeld wächst mit und füllt den Bildschirm (bei 800 × 600 wächst das
  7 × 7-Brett von 280 auf 448 Punkte, 13 × 13 auf 442, 5 × 5 auf 450).
  Die Anzeige rechts rückt mit, Leitungsdicke und Kästchen wachsen
  proportional. Wiederherstellen bringt die kleine Ansicht zurück.
  Möglich durch die GenView-Konfiguration von Uki (Expand-Hinweise
  `0x4014`/`0x4015`, Attribute `0x8800`, bevorzugte Größe `0x8000`) und
  Primary-Hinweise wie bei Tetris; die Zeichnung liest die tatsächliche
  Fenstergröße (`GrGetWinBounds`) und berechnet das Layout neu
  (`update_layout` in `app/net.nasm`, Objektwerte in
  `tools/postbuild.pl`). Das Startfenster ist jetzt etwas kleiner als
  in 1.3, dafür lässt es sich maximieren.

![Net maximiert, Spielfeld bildschirmfüllend](preview-max.png)

## Spielregeln

Das Spielfeld zeigt ein Netzwerk aus Leitungen. In der Mitte steht der Server
(blaues Kästchen), an den Leitungsenden stehen Rechner (kleine Kästchen). Alle
Felder wurden zufällig gedreht. Ziel: die Felder so drehen, dass jedes Feld
mit dem Server verbunden ist. Leitungen mit Verbindung zum Server sind
türkis, alle anderen schwarz. Das Netz ist ein Spannbaum: die Lösung hat keine
Schleifen, keine offenen Enden und keine Kreuzungsstücke.

## Neu in 1.3

- Die Hilfe schließt mit Esc (Abbrechen-Knopf mit Esc-Kürzel wie in der
  Zeichensatz Tabelle 1.0).
- Das Fenster startet genau passend zum Spielfeld: Ansicht 524 × 338 Punkte
  und Fenster-Hint `0x4041` (7, 2) wie bei Schnecke, Rechner und Zeichensatz
  Tabelle.
- **Spiel ▸ Verlassen (F3)** bzw. **Game ▸ Exit (F3)**, durch eine Linie
  abgesetzt. Nachgebaut nach dem Verlassen-Knopf, den MOTIF.GEO (GeoWorks
  1.28) ins Datei-Menü setzt: Kürzel `0x0F82` = F3, Nachricht `0x001A`
  (`MSG_META_QUIT`), hier an das Application-Objekt. In GeoWorks 1.28
  geprüft: Menüpunkt und F3 beenden das Spiel.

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

- **Spiel**: Neues Spiel, Lösung zeigen, Alle Sperren aufheben, Info über
  Net, Verlassen F3 (kein eigenes Datei-Menü)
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
SDK=~/pcgeos-1-sdk-v2 sh build.sh
```

Das Ergebnis liegt unter `out/NET.GEO` (deutsch) und `out/en/NETGAME.GEO`
(englisch). Beide entstehen aus derselben Quelle; `app/lang.inc` ist für die
deutsche Ausgabe leer, `build.sh` schreibt für die englische
`%define LANG_EN 1` hinein. Die Hilfetexte stehen in `tools/help_de.txt` und
`tools/help_en.txt`, die Menütexte in `tools/postbuild.pl`. GeoWorks sauber
beenden, die Datei nach `GEOWORKS/WORLD` kopieren, GeoWorks neu starten und
**Net** bzw. **NET-Game** im GeoManager öffnen.

Aufbau wie bei der Zeichensatz Tabelle: `app/net.nasm` enthält Spiel und
Zeichnung (VisContent-Klasse), `tools/postbuild.pl` baut Menüs, Knopfleiste,
Hilfefenster und Icon ein. Das Icon entsteht mit `tools/make_icon.py` als
`icon/icon_net.pcx`.

## Stand

Version 1.4 (Build `20261215-NET5`), in GeoWorks 1.28 unter Basebox
(800 × 600, 16 Farben) geprüft, deutsch und englisch: Startansicht mit
vollständiger Anzeige rechts, Maximieren füllt den Bildschirm und
vergrößert das Spielfeld (5 × 5, 7 × 7 und 13 × 13 geprüft),
Wiederherstellen bringt die kleine Ansicht zurück, Maus (links/rechts)
und Tastatur (Pfeile, Leertaste, A, L) treffen auch maximiert die
richtigen Felder, Lösung zeigen, Hilfe und Info-Fenster funktionieren,
Esc schließt Hilfe und Info, F3 beendet das Spiel. Spiellogik, Layout
und Zeichnung werden zusätzlich in einem 8086-Emulator geprüft
(`tests/`). Johannes hat Version 1.4 auf seinem System getestet und
bestätigt, dass sie funktioniert.

`NET.GEO` (deutsch, 19.366 Byte) und `NETGAME.GEO` (englisch,
19.126 Byte) im Hauptordner sind die fertig gebauten, geprüften Dateien
von Version 1.4.

Annahmen im Code:

- Ein eigenes Datei-Menü gibt es nicht. Mit dem Datei-Menü-Hint `0x4047`
  benennt GeoWorks 1.28 das Menü in „Datei“ um (in GeoWorks geprüft); daher
  trägt das Spiel-Menü nur den normalen Menü-Hint und es gibt keinen Punkt
  „Verlassen“ von GeoWorks; Net baut ihn selbst ins Spiel-Menü.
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

GeoWorks beenden, `NET.GEO` (bzw. `NETGAME.GEO`) nach `GEOWORKS\WORLD`
kopieren, GeoWorks starten und im GeoManager **Net** bzw. **NET-Game**
doppelklicken.

## Lizenz

Apache-Lizenz 2.0, Copyright 2026 Johannes Möller.
