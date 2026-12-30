# P15 Etiketten

Kleines Programm für Mac und PC, das Etiketten auf dem Bluetooth-Etikettendrucker **Pristar P15** (auch als Marklife P15 bekannt) druckt. Geschrieben in Free Pascal mit Lazarus.

Für den P15 gibt es vom Hersteller eine Handy-App. Dieses Programm ist für alle, die ihre Etiketten lieber am Computer schneller und zügier verwalten.

![Beispieletiketten mit Symbolen, links 30 mm, rechts Kabeletiketten](docs/etiketten.png)

## Was es kann

- Etiketten mit Text, Symbolen und Bildern gestalten, die Vorschau zeigt genau die gedruckten Punkte
- Eigene Etikettenformate anlegen, für 12 mm breites Band
- Kabeletiketten 109 × 12 mm: Die zweite Hälfte ist automatisch eine Kopie, so ist das Kabel von zwei Seiten lesbar
- Serien aus einer CSV-Datei drucken, eine Zeile pro Etikett, auf Wunsch mit Symbol
- Kabellisten aus ProfiCAD einlesen: ein Etikett pro Verbindung mit Kabelname, Von → Nach und Typ, dazu Hinweise auf doppelte Nummern und Lücken
- Gedruckte Etiketten landen im Archiv und lassen sich wieder öffnen
- Eigene Symbole als SVG oder PNG in den Ordner `Symbole` legen
- Startpaket mit 92 Symbolen und 22 Etiketten für Elektroinstallation und Photovoltaik

## Stand

| System | Stand |
| --- | --- |
| macOS 15 oder neuer, Apple Silicon | mit echtem Drucker getestet |
| macOS 15 oder neuer, Intel | vorgesehen, nicht getestet |
| Windows 64 Bit | lässt sich kompilieren, noch nie gestartet |

## Kompilieren

Nötig ist [Lazarus](https://www.lazarus-ide.org) mit Free Pascal. Verwendet wurden Lazarus 4.8 und Free Pascal 3.2.4. Weitere Pakete braucht es nicht.

**Mac**

1. `p15etiketten.lpi` in Lazarus öffnen, Build-Modus «Mac».
2. Cmd+F9 drücken. Danach liegt `p15etiketten.app` im selben Ordner.
3. Die App im Finder doppelklicken und Bluetooth erlauben.

Nicht mit dem Debugger (F9) starten: macOS kann das Programm sonst beim Suchen des Druckers beenden.

**Windows**

1. `p15etiketten.lpi` in Lazarus öffnen, Build-Modus «Windows» wählen.
2. Kompilieren und `p15etiketten.exe` starten. Der Ordner `simpleble` muss daneben liegen.

**Tests:** `tests/etiketttest.lpr` prüft Layout, CSV, Archiv und Symbole ohne Drucker.

## Benutzen

Die ganze Anleitung steht in [ANLEITUNG.txt](ANLEITUNG.txt). Das Wichtigste:

- Vor dem Drucken die Marklife-App auf dem Handy schliessen, der Drucker nimmt nur eine Verbindung an.
- Die Ordner `Symbole` und `Etiketten` liegen immer direkt neben der App.

Eine Serie mit Symbolen sieht als CSV so aus. Die erste Spalte ist der Dateiname des Symbols ohne Endung:

```
Symbol;Zeile1;Zeile2;
PV-Modul;String 1 +;Dach Süd;
Steckdose-CH;F2 Steckdosen;Küche;
```

## Hinweise

- **Symbole:** Die Symbole und Warnetiketten sind keine geprüften Normzeichen und ersetzen keine vorgeschriebenen Warnschilder.
- **Kein offizielles Programm:** Dieses Projekt stammt nicht von Pristar oder Marklife. Die Namen gehören ihren Inhabern und stehen hier nur, um den passenden Drucker zu nennen.
- **Ohne Gewähr:** Benutzung auf eigene Verantwortung.

## Lizenz

**Eigener Code:** [MIT-Lizenz](LICENSE), Copyright 2026 Stabisser.

**Bluetooth-Bibliothek SimpleBLE** (Ordner `simpleble`): nicht MIT, sondern [Noncommercial Source License 1.0](simpleble/LICENSE.md). Zusammen mit ihr darf das Programm **nur nichtkommerziell** gratis genutzt werden, zum Beispiel privat oder in der Ausbildung. Wer es in einem Betrieb einsetzt, braucht eine kommerzielle Lizenz von [SimpleBLE](https://www.simpleble.org) und muss sich selbst darum kümmern.

Alle fremden Teile mit Version und Lizenz stehen in [FREMDE-TEILE.md](FREMDE-TEILE.md).

## Autor

Stabisser, programmiert mit Hilfe von Claude AI

## Dank

An [OpenTLP](https://github.com/opentlp/opentlp) und [thermoprint](https://github.com/tomLadder/thermoprint), ohne deren Arbeit am Druckprotokoll es dieses Programm nicht gäbe, und an [Tabler Icons](https://tabler.io/icons) für viele der Symbole.
