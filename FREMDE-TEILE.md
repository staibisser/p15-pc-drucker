# Fremde Teile

Der eigene Code steht unter der [MIT-Lizenz](LICENSE). Für die folgenden fremden Teile gelten deren eigene Lizenzen.

## SimpleBLE und SimpleDelphiBLE (Bluetooth)

- **Ordner:** `simpleble/`, unverändert übernommen
- **Quelle:** https://github.com/simpleble/SimpleDelphiBLE, Version `v1.5.2-dev.1` (Commit `58d8810`)
- **Enthalten:** die Pascal-Anbindung (`source/`) und die fertigen Bibliotheken für macOS (arm64, x64) und Windows (64 und 32 Bit) in `lib/`
- **Copyright:** 2021–2026 The California Open Source Company LLC
- **Lizenz:** Noncommercial Source License 1.0 (NCSL-1.0), vollständiger Text in [simpleble/LICENSE.md](simpleble/LICENSE.md)

Die Nutzung ist gratis für private und gemeinnützige Hobbyprojekte, Ausbildung, offene Forschung und zum Ausprobieren. Für alles andere, auch den internen Einsatz in einer Firma, braucht es eine kommerzielle Lizenz von https://www.simpleble.org. Bei jeder Weitergabe muss der Lizenztext dabei sein. `mac_app.sh` legt ihn darum auch in die fertige App.

In den fertigen Bibliotheken stecken laut Quellcode von SimpleBLE die Hilfsbibliotheken fmt (MIT) und nanopb (zlib).

## Tabler Icons (Symbole)

- **Ordner:** 52 der 92 SVG-Dateien in `Symbole/`, dazu Bilder davon in den Etiketten unter `Etiketten/Elektro-Startpaket/`
- **Quelle:** https://github.com/tabler/tabler-icons, Version 3.64.0, für dieses Projekt vereinfacht
- **Copyright:** 2020–2026 Paweł Kuna
- **Lizenz:** MIT, vollständiger Text in [Symbole/QUELLEN.txt](Symbole/QUELLEN.txt)

Die übrigen 40 SVG-Dateien und die eingebauten Symbole in `symbole.pas` sind für dieses Projekt gezeichnet. Selbst gezeichnet sind: Drehstrom, Erde, FI-Schutzschalter, L1, L2, L3, Leitungsschutzschalter, N, PE, Steckdose-CH, Verteiler, Antenne, Heizkoerper, Netzwerkdose, Storen, AC, Batterie, Batteriespeicher, DC, Gleichspannung, Laderegler, Lasttrennschalter, Minus, PV-Haus, PV, Plus, Strommast, Trennschalter, Ueberspannungsschutz, Wechselrichter, Wechselspannung, Zaehler-Bezug-Einspeisung, Zaehler-kWh, Warnung-AC, Warnung-Batterie, Warnung-DC, Warnung-PV, Warnung-Spannung, Warnung-allgemein, Warnung-heisse-Oberflaeche.

## Druckprotokoll des P15 (kein Code übernommen)

Die Befehlsfolge in `p15protokoll.pas` beruht auf dem Wissen aus zwei freien Projekten. Übernommen wurde nur das Protokoll, der Code ist neu geschrieben.

- OpenTLP: https://github.com/opentlp/opentlp (MIT)
- thermoprint: https://github.com/tomLadder/thermoprint (MIT laut README, eine Lizenzdatei fehlt dort)

## Lazarus und Free Pascal

Nicht enthalten, nur zum Kompilieren nötig. Fertige Programme enthalten Teile der Laufzeitbibliothek und der LCL. Diese stehen unter der LGPL mit einer Ausnahme, die das Einbinden in eigene Programme erlaubt.
