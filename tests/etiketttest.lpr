{ Prueft Speichern, Laden und Zeichnen ohne Drucker. }
program etiketttest;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  p15gleitkomma, Interfaces, Classes, SysUtils, Forms, Graphics,
  p15protokoll, etikett, symbole, zeichnen, formate, archiv, serie, svgbild,
  symbolwahl, kabelliste;

var
  Fehler: Integer = 0;

procedure Pruefen(const Name: string; Gut: Boolean);
begin
  if Gut then
    WriteLn('ok      ', Name)
  else
  begin
    Inc(Fehler);
    WriteLn('FEHLER  ', Name);
  end;
end;

{ Zaehlt die Punkte im Feld und ausserhalb davon. }
procedure Zaehlen(P: TP15Bild; X, Y, B, H: Integer; out Innen, Aussen: Integer);
var
  I, J: Integer;
begin
  Innen := 0;
  Aussen := 0;
  for I := 0 to P.Laenge - 1 do
    for J := 0 to P15_KOPF_PUNKTE - 1 do
      if P[I, J] then
        if (I >= X) and (I < X + B) and (J >= Y) and (J < Y + H) then
          Inc(Innen)
        else
          Inc(Aussen);
end;

function Schlaegtfehl(E: TEtikett; const S: string): Boolean;
begin
  Result := False;
  try
    E.AusText(S);
  except
    on Exception do
      Result := True;
  end;
end;

var
  E, K: TEtikett;
  El: TElement;
  P: TP15Bild;
  B: TBitmap;
  I, J, Innen, Aussen, Breite, Hoehe: Integer;
  G: TP15Bild;
  L: TFormate;
  A: TArchivEintraege;
  Ablage: string;
  Z: TCsvZeilen;
  Liste: TStringList;
  Sym: TSerienSymbol;
  Kabel: TKabelArray;
  Gleich: Boolean;
  S, Datei: string;
begin
  GleitkommaAusnahmenAus;
  Application.Initialize;
  E := TEtikett.Create(EtikettFormat('30 x 12 mm', 30, pmLuecke));
  Pruefen('30 mm sind 240 Punkte', E.LaengePunkte = 240);

  El := TElement.Create(eaText, 80, 10, 150, 70);
  El.Text := 'Küche "Süd"' + LineEnding + 'F12';
  El.Fett := True;
  El.Ausrichtung := taCenter;
  E.Hinzufuegen(El);
  P := EtikettPunkte(E);
  Zaehlen(P, 80, 10, 150, 70, Innen, Aussen);
  Pruefen(Format('Text liegt im Feld (%d/%d)', [Innen, Aussen]), (Innen > 300) and (Aussen = 0));
  P.Free;
  E.Loeschen(El);

  for I := 0 to High(SYMBOLE_LISTE) do
  begin
    El := TElement.Create(eaSymbol, 40, 8, 80, 80);
    El.Symbol := SYMBOLE_LISTE[I].Schluessel;
    E.Hinzufuegen(El);
    P := EtikettPunkte(E);
    Zaehlen(P, 38, 6, 84, 84, Innen, Aussen);
    Pruefen(Format('Symbol %s (%d/%d)', [SYMBOLE_LISTE[I].Name, Innen, Aussen]),
      (Innen > 300) and (Aussen = 0));
    P.Free;
    E.Loeschen(El);
  end;

  // Bild: links schwarz, rechts mittelgrau
  B := TBitmap.Create;
  B.SetSize(1000, 500);
  B.Canvas.Brush.Color := clBlack;
  B.Canvas.FillRect(0, 0, 500, 500);
  B.Canvas.Brush.Color := TColor($00909090);
  B.Canvas.FillRect(500, 0, 1000, 500);
  Datei := GetTempDir + 'etiketttest.bmp';
  B.SaveToFile(Datei);
  B.Free;
  El := TElement.Create(eaBild, 0, 0, 160, 96);
  El.BildDaten := BildEinlesen(Datei, Breite, Hoehe);
  DeleteFile(Datei);
  Pruefen('Bild verkleinert', (Breite = 480) and (Hoehe = 240));
  E.Hinzufuegen(El);
  P := EtikettPunkte(E);
  Zaehlen(P, 0, 8, 80, 80, Innen, Aussen);
  Pruefen(Format('Bild mit Schwelle (%d/%d)', [Innen, Aussen]), (Innen > 6200) and (Aussen < 200));
  P.Free;
  El.Gerastert := True;
  P := EtikettPunkte(E);
  Zaehlen(P, 80, 8, 80, 80, Innen, Aussen);
  Pruefen(Format('Foto gerastert (%d)', [Innen]), (Innen > 2300) and (Innen < 3300));
  P.Free;

  El := TElement.Create(eaText, 5, 6, 70, 30);
  El.Text := 'Zeile 1' + #10 + 'ÄÖÜ €';
  El.Schrift := 'Arial';
  El.SchriftPunkte := 20;
  El.Ausrichtung := taRightJustify;
  E.Hinzufuegen(El);
  S := E.AlsText;
  K := TEtikett.Create(EtikettFormat('x', 99, pmEndlos));
  K.AusText(S);
  Pruefen('Speichern und Laden ergibt dasselbe', K.AlsText = S);
  Pruefen('Umlaute bleiben', K[1].Text = 'Zeile 1' + #10 + 'ÄÖÜ €');
  Pruefen('Fremde Datei abgelehnt', Schlaegtfehl(K, '{"a":1}'));
  Pruefen('Kaputte Datei abgelehnt', Schlaegtfehl(K, Copy(S, 1, Length(S) div 2)));
  Pruefen('Leere Datei abgelehnt', Schlaegtfehl(K, ''));
  Pruefen('Neuere Datei abgelehnt', Schlaegtfehl(K, StringReplace(S, '"stand" : 1', '"stand" : 3', [])));
  Pruefen('Etikett danach unveraendert', K.AlsText = S);

  K.FormatSetzen(EtikettFormat('kurz', 10, pmLuecke));
  Pruefen('Elemente passen ins kuerzere Format',
    (K[0].X + K[0].B <= 80) and (K[1].X + K[1].B <= 80));
  K.Free;
  E.Free;

  // Kabeletikett: 35 mm Streifen, zweimal 37 mm
  E := TEtikett.Create(EtikettFormat('Kabel', 109, pmLuecke, 35, True, False));
  Pruefen('Kabel: Masse', (E.LaengePunkte = 872) and (E.FeldPunkte = 296));
  El := TElement.Create(eaText, 200, 10, 300, 70);
  El.Text := 'W12 Küche';
  El.SchriftPunkte := 90;  // absichtlich zu gross
  E.Hinzufuegen(El);
  Pruefen('Kabel: Element bleibt auf der linken Breite', El.X + El.B <= 296);
  P := EtikettPunkte(E);
  Zaehlen(P, 0, 0, 280, 96, Innen, Aussen);
  Pruefen(Format('Kabel: Streifen leer (%d/%d)', [Innen, Aussen]), (Innen = 0) and (Aussen > 600));
  Gleich := True;
  for I := 0 to 295 do
    for J := 0 to 95 do
      Gleich := Gleich and (P[280 + I, J] = P[576 + I, J]);
  Pruefen('Kabel: rechte Breite ist genaue Kopie', Gleich);
  S := E.AlsText;
  Pruefen('Kabel: als Stand 2 gespeichert', Pos('"stand" : 2', S) > 0);
  E.FormatSetzen(EtikettFormat('Kabel', 109, pmLuecke, 35, True, True));
  G := DruckPunkte(E);
  Gleich := True;
  for I := 0 to 871 do
    for J := 0 to 95 do
      Gleich := Gleich and (P[I, J] = G[871 - I, 95 - J]);
  Pruefen('Kabel: gedreht gedruckt', Gleich);
  Zaehlen(G, 592, 0, 280, 96, Innen, Aussen);
  Pruefen('Kabel: gedreht liegt der Streifen am Schluss', Innen = 0);
  Pruefen('Kabel: Auftrag vollstaendig', Length(P15Druckauftrag(G, pmLuecke, pdNormal)) = 24 + 8 + 872 * 12 + 2 + 4);
  P.Free;
  G.Free;
  E.Loeschen(El);
  El := TElement.Create(eaSymbol, 24, 8, 80, 80);
  El.Symbol := SYMBOLE_LISTE[0].Schluessel;
  E.Hinzufuegen(El);
  E.Format.Gedreht := False;
  E.Format.Versatz := 8;
  P := EtikettPunkte(E);
  G := DruckPunkte(E);
  Gleich := True;
  for I := 0 to 287 do
    for J := 0 to 95 do
      Gleich := Gleich and (P[280 + I, J] = G[288 + I, J]) and (P[576 + I, J] = G[576 + I, J]);
  Pruefen('Kabel: Versatz schiebt nur die linke Breite', Gleich);
  P.Free;
  G.Free;
  S := StringReplace(E.AlsText, '"versatz"', '"frueher"', []);
  E.AusText(S);
  Pruefen('Kabel: alte Datei bekommt den gemessenen Versatz', E.Format.Versatz = KABEL_VERSATZ);
  E.Format.Gedreht := True;
  E.Format.KopieVersatz := -3;
  S := E.AlsText;
  K := TEtikett.Create(EtikettFormat('x', 30, pmLuecke));
  K.AusText(S);
  Pruefen('Kabel: Speichern und Laden', (K.AlsText = S) and GleichesFormat(K.Format, E.Format));
  K.Free;
  E.Free;

  // Formatliste von frueher bekommt das Kabelformat genau einmal
  Datei := GetTempDir + 'etiketttest-formate.json';
  DateiSchreiben(Datei, '[{"name":"Meins","laenge_mm":25,"band":"luecke"}]');
  L := FormateLaden(Datei);
  Pruefen('Alte Formatliste ergaenzt', (Length(L) = 2) and (L[0].Name = 'Meins') and L[1].Kopie);
  SetLength(L, 1);
  FormateSpeichern(Datei, L);
  Pruefen('Geloeschtes Kabelformat bleibt weg', Length(FormateLaden(Datei)) = 1);
  DeleteFile(Datei);

  // Archiv
  Ablage := GetTempDir + 'etiketttest-archiv-' + IntToStr(Random(1000000)) + PathDelim;
  Pruefen('Archiv: leer', Length(ArchivLesen(Ablage)) = 0);
  E := TEtikett.Create(EtikettFormat('30 x 12 mm', 30, pmLuecke));
  El := TElement.Create(eaText, 8, 8, 200, 60);
  El.Text := 'Küche' + LineEnding + 'F12';
  E.Hinzufuegen(El);
  S := E.AlsText;
  ArchivAblegen(Ablage, S, 2, EncodeDate(2026, 12, 1) + EncodeTime(8, 30, 0, 0));
  El.Text := 'Keller';
  ArchivAblegen(Ablage, E.AlsText, 1, EncodeDate(2026, 12, 2));
  A := ArchivLesen(Ablage);
  Pruefen('Archiv: neuestes zuerst', (Length(A) = 2) and (A[0].Titel = 'Keller')
    and (A[1].Titel = 'Küche F12') and (A[1].FormatName = '30 x 12 mm'));
  Pruefen('Archiv: Zeit bleibt', FormatDateTime('dd.mm.yyyy hh:nn', A[1].Gedruckt) = '01.12.2026 08:30');
  ArchivAblegen(Ablage, S, 3, EncodeDate(2026, 12, 3));
  A := ArchivLesen(Ablage);
  Pruefen('Archiv: Nachdruck zaehlt weiter', (Length(A) = 2) and (A[0].Titel = 'Küche F12')
    and (A[0].Anzahl = 5));
  E.AusText(ArchivEtikett(A[0].Datei));
  Pruefen('Archiv: Etikett kommt unveraendert zurueck', E.AlsText = S);
  DateiSchreiben(Ablage + 'kaputt.json', '{"typ":');
  Pruefen('Archiv: kaputte Datei stoert nicht', Length(ArchivLesen(Ablage)) = 2);
  DeleteFile(Ablage + 'kaputt.json');
  Datei := OrdnerNebenApp(Ablage + 'Test.app/Contents/MacOS/test', 'Etiketten');
  Pruefen('Ordner liegt neben der App', Datei = Ablage + 'Etiketten' + PathDelim);
  Pruefen('Ordner wird angelegt', DirectoryExists(Datei));
  ArchivUmziehen(Ablage, Datei);
  A := ArchivLesen(Datei);
  Pruefen('Archiv: Umzug in den neuen Ordner', (Length(A) = 2) and (Length(ArchivLesen(Ablage)) = 0)
    and (A[0].Anzahl = 5));
  for I := 0 to High(A) do
    DeleteFile(A[I].Datei);
  RemoveDir(Datei);
  RemoveDir(Ablage);
  E.Free;

  // Serie aus CSV
  Z := CsvLesen(CsvNachUtf8(#$EF#$BB#$BF'W1;Küche;' + #13#10 + #13#10 + 'W2;' + #10
    + '"a;""b""";"c"' + #10 + ';;'));
  Pruefen('CSV: Zeilen und Spalten', (Length(Z) = 3) and (Length(Z[0]) = 2) and (Z[0][1] = 'Küche')
    and (Length(Z[1]) = 1) and (Z[2][0] = 'a;"b"') and (Z[2][1] = 'c'));
  Pruefen('CSV: Windows-Zeichensatz', CsvNachUtf8('K'#$FC'che;') = 'Küche;');
  Pruefen('CSV: letzte Zeile ohne Umbruch', Length(CsvLesen('a;b' + #10 + 'c;d')) = 2);
  Pruefen('CSV: leere Datei', Length(CsvLesen('')) = 0);
  E := TEtikett.Create(EtikettFormat('Kabel', 109, pmLuecke, 35, True, True));
  S := E.AlsText;
  E.AusText(SerieEinsetzen(S, Z[0]));
  Pruefen('Serie: leere Vorlage bekommt zweizeiligen Text', (E.Anzahl = 1)
    and (E[0].Text = 'W1' + LineEnding + 'Küche') and E.Format.Kopie and (E[0].X = 24));
  E[0].Fett := True;
  E.AusText(SerieEinsetzen(E.AlsText, Z[1]));
  Pruefen('Serie: Schrift der Vorlage bleibt', (E.Anzahl = 1) and (E[0].Text = 'W2') and E[0].Fett);
  E[0].Text := 'Nr {1} / {2} {x}';
  E.AusText(SerieEinsetzen(E.AlsText, Z[0]));
  Pruefen('Serie: Platzhalter', E[0].Text = 'Nr W1 / Küche {x}');
  E.Free;

  // SVG: Rahmen aus Linie, gefuellter Kreis in der Mitte, gelb bleibt hell
  Datei := GetTempDir + 'etiketttest.svg';
  DateiSchreiben(Datei, '<!DOCTYPE svg PUBLIC "x" "http://localhost/x.dtd">'
    + '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
    + '<path d="M1 1h22v22H1z" fill="#fc0" stroke="currentColor" stroke-width="2"/>'
    + '<g transform="translate(12 12)"><circle r="4"/></g></svg>');
  El := TElement.Create(eaBild, 0, 0, 96, 96);
  El.BildDaten := BildEinlesen(Datei, Breite, Hoehe);
  DeleteFile(Datei);
  E := TEtikett.Create(EtikettFormat('30 x 12 mm', 30, pmLuecke));
  E.Hinzufuegen(El);
  P := EtikettPunkte(E);
  Pruefen('SVG: Groesse', (Breite = 480) and (Hoehe = 480));
  Pruefen('SVG: Linie, Flaeche, Kreis', P[3, 48] and P[48, 92] and P[48, 48] and P[36, 48]
    and not P[20, 48] and not P[28, 28]);
  P.Free;
  E.Free;

  // Der Punkt im Warnzeichen fehlte auf dem Mac bei 64 Punkten Groesse.
  El := TElement.Create(eaSymbol, 0, 16, 64, 64);
  El.Symbol := 'warnung';
  E := TEtikett.Create(EtikettFormat('30 x 12 mm', 30, pmLuecke));
  E.Hinzufuegen(El);
  P := EtikettPunkte(E);
  Pruefen('Warnzeichen: Strich und Punkt', P[32, 48] and P[32, 65] and not P[32, 59] and not P[26, 65]);
  P.Free;
  E.Free;

  // Serie mit Symbolname in der ersten Spalte
  Ablage := GetTempDir + 'etiketttest-symbole' + PathDelim;
  ForceDirectories(Ablage + 'PV');
  DateiSchreiben(Ablage + 'PV' + PathDelim + 'Ueberspannung.svg',
    '<svg viewBox="0 0 24 24"><path d="M2 2H22V22H2Z"/></svg>');
  DateiSchreiben(Ablage + 'kaputt.svg', 'kein Bild');
  Liste := SymbolDateien(Ablage);
  Sym := SerienSymbolLesen('überspannung', Ablage, Liste);
  Pruefen('Symbolname: Umlaut und Kleinschreibung', Sym.Gefunden and (Sym.Bild <> ''));
  Pruefen('Symbolname: zerlegter Umlaut',
    SerienSymbolLesen('U'#$CC#$88'berspannung.svg', Ablage, Liste).Gefunden);
  Pruefen('Symbolname: mit Unterordner', SerienSymbolLesen('PV/Ueberspannung', Ablage, Liste).Gefunden);
  Pruefen('Symbolname: eingebaut', SerienSymbolLesen('Blitz', Ablage, Liste).Schluessel = 'blitz');
  Pruefen('Symbolname: unbekannt', not SerienSymbolLesen('Gibtsnicht', Ablage, Liste).Gefunden);
  Pruefen('Symbolname: Datei nicht lesbar', not SerienSymbolLesen('kaputt', Ablage, Liste).Gefunden);
  Liste.Free;
  DeleteFile(Ablage + 'PV' + PathDelim + 'Ueberspannung.svg');
  DeleteFile(Ablage + 'kaputt.svg');
  RemoveDir(Ablage + 'PV');
  RemoveDir(Ablage);
  Z := CsvLesen('X;String 1;Dach;' + #10 + 'X;Allein;' + #10 + ';Nur Text;' + #10 + 'X;');
  E := TEtikett.Create(EtikettFormat('Kabel', 109, pmLuecke, 35, True, True));
  S := E.AlsText;
  E.AusText(SerieMitSymbol(S, Sym, Z[0]));
  P := EtikettPunkte(E);
  Pruefen('Symbolserie: Bild links, zwei Texte rechts', (E.Anzahl = 3) and (E[0].Art = eaBild)
    and (E[0].X = 24) and (E[1].X >= E[0].X + E[0].B) and (E[1].Text = 'String 1') and (E[2].Text = 'Dach')
    and (E[2].X + E[2].B = E.FeldPunkte - 24));
  Pruefen('Symbolserie: Kabel hat die Kopie', P[280 + 60, 48] and P[280 + 296 + 60, 48]);
  P.Free;
  E.AusText(SerieMitSymbol(S, Sym, Z[1]));
  Pruefen('Symbolserie: ein Text', (E.Anzahl = 2) and (E[1].H = 80));
  E.AusText(SerieMitSymbol(S, Sym, Z[3]));
  Pruefen('Symbolserie: nur Symbol', (E.Anzahl = 1) and (E[0].B = 80));
  Sym := Default(TSerienSymbol);
  E.AusText(SerieMitSymbol(S, Sym, Z[2]));
  Pruefen('Symbolserie: ohne Symbol volle Breite', (E.Anzahl = 1) and (E[0].Text = 'Nur Text')
    and (E[0].X = 24) and (E[0].B = E.FeldPunkte - 48));

  // Kabelliste aus ProfiCAD
  Z := CsvLesen('w10'#9'3x1.5mm² '#9'0.00'#9'X9:1; 2; 3'#9'; ; '#9'; ; '#9'X47:1; 1; 1'#13#10
    + 'w17'#9'5x2.5mm²'#9'0.00'#9'X31:1; 2; 3; X52:1; 2; 3; N; PE'#9'; ; ; ; ; ; ; '#9'; ; ;  ; ; ; ; '#9
    + 'X8:1; 1; 1; ; X24:1; 1; 1; 1'#13#10
    + 'w2'#9'TT-5x6mm2'#9'0.00'#9'F1:1; 3; X1:1; 2'#9'L1; L2; ; '#9'; ; ; '#9'X1:1; 1; F1:2; 2'#13#10
    + 'w21'#9'5x2.5mm²'#9'0.00'#9'X18:1; 2; '#9'; ; '#9'; ; '#9'X52:2; 2; '#13#10
    + 'w3'#9'4x1'#9'12.5'#9'=A1+B2:X7:1; 2'#9'; '#9'; '#9'; '#13#10);
  Kabel := KabelLesen(Z);
  Pruefen('Kabelliste: 7 Verbindungen, natuerlich sortiert', (Length(Kabel) = 7) and (Kabel[0].Name = 'w2')
    and (Kabel[1].Name = 'w2') and (Kabel[2].Name = 'w3') and (Kabel[3].Name = 'w10') and (Kabel[6].Name = 'w21'));
  Pruefen('Kabelliste: zwei Verbindungen in einem Kabel', (Kabel[4].Von = 'X31') and (Kabel[4].Nach = 'X8')
    and (Kabel[5].Von = 'X52') and (Kabel[5].Nach = 'X24') and (Kabel[4].Anzahl = 2) and (Kabel[5].Anzahl = 2));
  Pruefen('Kabelliste: hin und zurueck', (KabelText(Kabel[0], kaVonNach) = 'F1 → X1')
    and (KabelText(Kabel[1], kaVonNach) = 'X1 → F1'));
  Pruefen('Kabelliste: Typ ohne Leerzeichen am Ende', (Kabel[3].Typ = '3x1.5mm²') and (Kabel[3].Anzahl = 1));
  Pruefen('Kabelliste: offenes Ende, Doppelpunkt im Geraet', (Kabel[2].Von = '=A1+B2:X7') and (Kabel[2].Nach = '')
    and (Kabel[2].Laenge = '12.5'));
  Pruefen('Kabelliste: Hinweise', KabelHinweise(Kabel) = 'Mehrere Verbindungen, Nummer doppelt? w2, w17'
    + LineEnding + 'Fehlt in der Nummerierung: w1, w4, w5, w6, w7, w8, w9, w11, w12, w13 ...'
    + LineEnding + 'Nur an einem Ende angeschlossen: w3'
    + LineEnding + 'Klemme ohne Gegenstück: w17 (X52:1)');
  Kabel := KabelLesen(CsvLesen('W101'#9'a'#9'1'#9'X1:1'#9#9#9'X2:1'#10'W103'#9'a'#9'1'#9'X1:1'#9#9#9'X2:1'));
  Pruefen('Kabelliste: hohe Nummern zaehlen ab der ersten', KabelHinweise(Kabel) = 'Fehlt in der Nummerierung: W102');
  E.AusText(KabelEtikett(S, ['w10', 'X9 → X47', '3x1.5mm²']));
  Pruefen('Kabeletikett: drei Zeilen', (E.Anzahl = 3) and (E[0].Text = 'w10') and (E[2].Text = '3x1.5mm²')
    and (E[2].Y + E[2].H <= 96) and (E[1].Y >= E[0].Y + E[0].H) and (E[2].Y >= E[1].Y + E[1].H));
  Pruefen('Kabeletikett: alles fett', E[0].Fett and E[1].Fett and E[2].Fett);
  E.AusText(KabelEtikett(S, ['w10', '', '3x1.5mm²']));
  Pruefen('Kabeletikett: leere Zeile faellt weg', (E.Anzahl = 2) and (E[1].Text = '3x1.5mm²') and E[1].Fett);
  E.AusText(S);
  E.Hinzufuegen(TElement.Create(eaText, 24, 8, 100, 40));
  E[0].Text := 'Kabel {1}';
  E.AusText(KabelEtikett(E.AlsText, ['w10', 'X9 → X47', '']));
  Pruefen('Kabeletikett: eigene Vorlage', (E.Anzahl = 1) and (E[0].Text = 'Kabel w10'));
  Pruefen('Normale CSV ist keine Kabelliste', (KabelLesen(CsvLesen('PV-Modul;String 1;Dach;')) = nil)
    and (KabelLesen(nil) = nil));
  Z := CsvLesen('a'#9'b;c' + #10 + 'd;e');
  Pruefen('CSV mit einzelnem Tabulator bleibt bei Strichpunkt', (Length(Z) = 2) and (Z[1][1] = 'e'));
  E.Free;
  if Fehler > 0 then
    Halt(1);
end.
