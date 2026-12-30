{ Eingebaute Symbole. Sie sind gezeichnet, nicht als Bild hinterlegt, und
  bleiben darum in jeder Groesse scharf.

  Neues Symbol: in SYMBOLE eintragen und in SymbolZeichnen einen Zweig
  ergaenzen. Der Schluessel steht in den Dateien und darf sich nicht aendern. }
unit symbole;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Graphics;

type
  TSymbolEintrag = record
    Schluessel, Name: string;
  end;

const
  SYMBOLE_LISTE: array[0..14] of TSymbolEintrag = (
    (Schluessel: 'blitz';      Name: 'Blitz'),
    (Schluessel: 'warnung';    Name: 'Warnung'),
    (Schluessel: 'spannung';   Name: 'Warnung Spannung'),
    (Schluessel: 'erde';       Name: 'Erde'),
    (Schluessel: 'schutzerde'; Name: 'Schutzleiter'),
    (Schluessel: 'lampe';      Name: 'Lampe'),
    (Schluessel: 'steckdose';  Name: 'Steckdose'),
    (Schluessel: 'sicherung';  Name: 'Sicherung'),
    (Schluessel: 'einaus';     Name: 'Ein/Aus'),
    (Schluessel: 'pfeil_l';    Name: 'Pfeil links'),
    (Schluessel: 'pfeil_r';    Name: 'Pfeil rechts'),
    (Schluessel: 'haken';      Name: 'Haken'),
    (Schluessel: 'kreuz';      Name: 'Kreuz'),
    (Schluessel: 'haus';       Name: 'Haus'),
    (Schluessel: 'stern';      Name: 'Stern'));

function SymbolIndex(const Schluessel: string): Integer;

{ Zeichnet das Symbol quadratisch und mittig in das Feld. }
procedure SymbolZeichnen(C: TCanvas; Feld: TRect; const Schluessel: string);

implementation

function SymbolIndex(const Schluessel: string): Integer;
begin
  for Result := 0 to High(SYMBOLE_LISTE) do
    if SYMBOLE_LISTE[Result].Schluessel = Schluessel then
      Exit;
  Result := -1;
end;

procedure SymbolZeichnen(C: TCanvas; Feld: TRect; const Schluessel: string);
var
  Seite, Links, Oben, I: Integer;
  Stern: array[0..9] of TPoint;

  // Koordinaten in Prozent des Quadrats
  function P(X, Y: Double): TPoint;
  begin
    Result := Point(Links + Round(X * (Seite - 1) / 100), Oben + Round(Y * (Seite - 1) / 100));
  end;

  procedure Stift(Prozent: Integer);
  begin
    C.Pen.Width := Max(1, Round(Seite * Prozent / 100));
  end;

  procedure Linie(X1, Y1, X2, Y2: Double);
  begin
    C.Line(P(X1, Y1), P(X2, Y2));
  end;

  procedure Kreis(X, Y, R: Double);
  var
    A, Z: TPoint;
  begin
    A := P(X - R, Y - R);
    Z := P(X + R, Y + R);
    C.Ellipse(A.X, A.Y, Z.X + 1, Z.Y + 1);
  end;

  procedure Blitz(X, Y, G: Double);  // G = Groesse in Prozent
  begin
    G := G / 100;
    C.Brush.Color := clBlack;
    Stift(1);
    C.Polygon([P(X + 42 * G, Y), P(X, Y + 56 * G), P(X + 28 * G, Y + 56 * G),
      P(X + 16 * G, Y + 100 * G), P(X + 64 * G, Y + 38 * G), P(X + 36 * G, Y + 38 * G)]);
  end;

  procedure Dreieck;
  begin
    C.Brush.Color := clWhite;
    Stift(7);
    C.Polygon([P(50, 7), P(95, 91), P(5, 91)]);
  end;

begin
  Seite := Min(Feld.Right - Feld.Left, Feld.Bottom - Feld.Top);
  Links := (Feld.Left + Feld.Right - Seite) div 2;
  Oben := (Feld.Top + Feld.Bottom - Seite) div 2;
  C.Pen.Style := psSolid;
  C.Pen.Color := clBlack;
  C.Brush.Style := bsSolid;
  C.Brush.Color := clBlack;
  Stift(7);
  case Schluessel of
    'blitz':
      Blitz(18, 0, 100);
    'warnung':
      begin
        Dreieck;
        Stift(8);
        Linie(50, 38, 50, 62);
        // Als Kreis: eine Linie ohne Laenge zeichnet der Mac nicht.
        Stift(1);
        C.Brush.Color := clBlack;
        Kreis(50, 77, 4);
      end;
    'spannung':
      begin
        Dreieck;
        Blitz(34, 34, 50);
      end;
    'erde':
      begin
        Linie(50, 5, 50, 50);
        Linie(10, 50, 90, 50);
        Linie(25, 70, 75, 70);
        Linie(40, 90, 60, 90);
      end;
    'schutzerde':
      begin
        C.Brush.Color := clWhite;
        Stift(6);
        Kreis(50, 50, 45);
        Linie(50, 18, 50, 50);
        Linie(24, 50, 76, 50);
        Linie(33, 64, 67, 64);
        Linie(42, 78, 58, 78);
      end;
    'lampe':
      begin
        C.Brush.Color := clWhite;
        Kreis(50, 50, 45);
        Linie(19, 19, 81, 81);
        Linie(19, 81, 81, 19);
      end;
    'steckdose':
      begin
        C.Brush.Color := clWhite;
        Kreis(50, 50, 45);
        C.Brush.Color := clBlack;
        Stift(1);
        Kreis(31, 50, 7);
        Kreis(69, 50, 7);
        Stift(7);
        Linie(50, 8, 50, 22);
        Linie(50, 78, 50, 92);
      end;
    'sicherung':
      begin
        C.Brush.Color := clWhite;
        C.Polygon([P(15, 32), P(85, 32), P(85, 68), P(15, 68)]);
        Linie(2, 50, 98, 50);
      end;
    'einaus':
      begin
        C.Brush.Color := clWhite;
        Stift(9);
        Kreis(50, 54, 38);
        // Kreis oben oeffnen und den Strich hineinsetzen
        C.Pen.Color := clWhite;
        Stift(30);
        Linie(50, 14, 50, 26);
        C.Pen.Color := clBlack;
        Stift(9);
        Linie(50, 8, 50, 48);
      end;
    'pfeil_l':
      begin
        Stift(1);
        C.Polygon([P(100, 38), P(45, 38), P(45, 12), P(0, 50), P(45, 88), P(45, 62), P(100, 62)]);
      end;
    'pfeil_r':
      begin
        Stift(1);
        C.Polygon([P(0, 38), P(55, 38), P(55, 12), P(100, 50), P(55, 88), P(55, 62), P(0, 62)]);
      end;
    'haken':
      begin
        Stift(13);
        Linie(10, 55, 38, 82);
        Linie(38, 82, 90, 18);
      end;
    'kreuz':
      begin
        Stift(13);
        Linie(14, 14, 86, 86);
        Linie(14, 86, 86, 14);
      end;
    'haus':
      begin
        Stift(1);
        C.Polygon([P(50, 4), P(100, 50), P(86, 50), P(86, 96), P(14, 96), P(14, 50), P(0, 50)]);
        C.Brush.Color := clWhite;
        C.Polygon([P(40, 60), P(60, 60), P(60, 96), P(40, 96)]);
      end;
    'stern':
      begin
        for I := 0 to 9 do
          Stern[I] := P(50 + IfThen(Odd(I), 20, 50) * Sin(I * Pi / 5),
            53 - IfThen(Odd(I), 20, 50) * Cos(I * Pi / 5));
        Stift(1);
        C.Polygon(Stern);
      end;
  end;
end;

end.
