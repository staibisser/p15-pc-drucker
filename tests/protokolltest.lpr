{ Prueft die Druckdaten ohne Drucker.
  Aufruf im Projektordner: fpc -Fu. -FE/tmp tests/protokolltest.lpr }
program protokolltest;

{$mode objfpc}{$H+}

uses
  SysUtils, p15protokoll;

var
  Fehler: Integer = 0;

procedure Pruefen(const Name, Ist, Soll: string);
begin
  if Ist = Soll then
    WriteLn('ok      ', Name)
  else
  begin
    Inc(Fehler);
    WriteLn('FEHLER  ', Name, LineEnding, '  ist:  ', Ist, LineEnding, '  soll: ', Soll);
  end;
end;

var
  Bild: TP15Bild;
  D: TBytes;
  N: Integer;
begin
  Bild := TP15Bild.Create(300);
  Bild[0, 95] := True;    // unten links  -> erste Zeile, erstes Bit
  Bild[0, 0] := True;     // oben links   -> erste Zeile, letztes Bit
  Bild[299, 87] := True;  // rechts       -> letzte Zeile, zweites Byte, erstes Bit
  Bild[300, 0] := True;   // ausserhalb: wird ignoriert

  D := P15Druckauftrag(Bild, pmLuecke, pdNormal);
  Pruefen('Laenge', IntToStr(Length(D)), IntToStr(5 + 15 + 4 + 8 + 300 * 12 + 2 + 4));
  Pruefen('Schwaerze', P15Hex(Copy(D, 0, 5)), '10 FF 10 00 06');
  Pruefen('Aufwecken', P15Hex(Copy(D, 5, 15)), '00 00 00 00 00 00 00 00 00 00 00 00 00 00 00');
  Pruefen('Beginn', P15Hex(Copy(D, 20, 4)), '10 FF F1 02');
  Pruefen('Rasterkopf', P15Hex(Copy(D, 24, 8)), '1D 76 30 00 0C 00 2C 01');  // 300 = $012C
  Pruefen('Erste Zeile', P15Hex(Copy(D, 32, 12)), '80 00 00 00 00 00 00 00 00 00 00 01');
  Pruefen('Zweite Zeile leer', P15Hex(Copy(D, 44, 12)), '00 00 00 00 00 00 00 00 00 00 00 00');
  Pruefen('Letzte Zeile', P15Hex(Copy(D, 32 + 299 * 12, 12)), '00 80 00 00 00 00 00 00 00 00 00 00');
  Pruefen('Ende mit Luecke', P15Hex(Copy(D, Length(D) - 6, 6)), '1D 0C 10 FF F1 45');

  D := P15Druckauftrag(Bild, pmEndlos, pdDunkel);
  Pruefen('Dunkel', P15Hex(Copy(D, 0, 5)), '10 FF 10 00 0A');
  Pruefen('Ende endlos', P15Hex(Copy(D, Length(D) - 7, 7)), '1B 4A 5B 10 FF F1 45');
  Bild.Free;

  Pruefen('Guthaben', IntToStr(Ord(P15Deuten(TBytes.Create(1, 4), N))) + '/' + IntToStr(N),
    IntToStr(Ord(paGuthaben)) + '/4');
  Pruefen('OK', IntToStr(Ord(P15Deuten(TBytes.Create($4F, $4B), N))), IntToStr(Ord(paFertig)));
  Pruefen('Kein Papier', IntToStr(Ord(P15Deuten(TBytes.Create($FF, 1), N))), IntToStr(Ord(paKeinPapier)));
  Pruefen('Leer', IntToStr(Ord(P15Deuten(nil, N))), IntToStr(Ord(paUnbekannt)));
  if Fehler > 0 then
    Halt(1);
end.
