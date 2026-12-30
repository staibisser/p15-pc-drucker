{ Wandelt ein Etikett in Druckpunkte um. Vorschau und Druck benutzen dieselben
  Punkte, darum zeigt die Vorschau genau das, was gedruckt wird. }
unit zeichnen;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Math, Graphics, IntfGraphics, FPImage, GraphType,
  p15protokoll, etikett, symbole, svgbild;

{ Der Aufrufer gibt die Ergebnisse frei. }
function FeldBild(E: TEtikett): TP15Bild;       // nur die Flaeche mit den Elementen
function EtikettPunkte(E: TEtikett): TP15Bild;  // das ganze Etikett, wie man es liest
function DruckPunkte(E: TEtikett): TP15Bild;    // mit Versatz, wie es durch den Drucker laeuft
function PunkteAlsBitmap(P: TP15Bild): TBitmap;
{ Vorschau eines Etiketts, das als Text vorliegt. }
function EtikettAlsBitmap(const Text: string): TBitmap;
{ Bild mittig und so gross wie moeglich auf grauem Grund. B darf nil sein. }
procedure VorschauMalen(C: TCanvas; const R: TRect; B: TBitmap);
{ PNG oder SVG als kleines Bild, hoechstens Groesse x Groesse. }
function KleinesBild(const Datei: string; Groesse: Integer): TBitmap;

{ Liest eine Bilddatei (auch SVG) und liefert sie verkleinert, auf weissem Grund, als PNG. }
function BildEinlesen(const Datei: string; out Breite, Hoehe: Integer): string;

implementation

const
  BILD_MAX = 480;  // mehr kann der Drucker nicht wiedergeben

procedure TextZeichnen(C: TCanvas; E: TElement);
var
  Zeilen: TStringList;
  Breite, Zeile, Klein, Gross, Mitte, I, X, Y: Integer;

  function Passt(Punkte: Integer): Boolean;
  var
    J: Integer;
  begin
    C.Font.Height := -Punkte;
    Breite := 0;
    for J := 0 to Zeilen.Count - 1 do
      Breite := Max(Breite, C.TextWidth(Zeilen[J]));
    Zeile := C.TextHeight('Äg');
    Result := (Breite <= E.B) and (Zeile * Zeilen.Count <= E.H);
  end;

begin
  Zeilen := TStringList.Create;
  try
    Zeilen.Text := TrimRight(E.Text);
    if Zeilen.Count = 0 then
      Exit;
    C.Brush.Style := bsClear;
    if E.Schrift = '' then
      C.Font.Name := 'default'
    else
      C.Font.Name := E.Schrift;
    if E.Fett then
      C.Font.Style := [fsBold]
    else
      C.Font.Style := [];
    C.Font.Color := clBlack;
    C.Font.Quality := fqNonAntialiased;
    if E.SchriftPunkte > 0 then
      Passt(E.SchriftPunkte)
    else
    begin
      // Groesste Schrift suchen, die ins Feld passt.
      Klein := 4;
      Gross := P15_KOPF_PUNKTE + 40;
      while Klein < Gross do
      begin
        Mitte := (Klein + Gross + 1) div 2;
        if Passt(Mitte) then
          Klein := Mitte
        else
          Gross := Mitte - 1;
      end;
      Passt(Klein);
    end;
    Y := E.Y + (E.H - Zeile * Zeilen.Count) div 2;
    for I := 0 to Zeilen.Count - 1 do
    begin
      case E.Ausrichtung of
        taRightJustify: X := E.X + E.B - C.TextWidth(Zeilen[I]);
        taCenter:       X := E.X + (E.B - C.TextWidth(Zeilen[I])) div 2;
      else
        X := E.X;
      end;
      C.TextOut(X, Y, Zeilen[I]);
      Inc(Y, Zeile);
    end;
  finally
    Zeilen.Free;
  end;
end;

function Helligkeit(const F: TFPColor): Integer;  // 0..255
begin
  Result := (LongWord(F.Red) * 30 + LongWord(F.Green) * 59 + LongWord(F.Blue) * 11) div 25700;
end;

{ Bild in Schwarz und Weiss: mit Schwelle oder, fuer Fotos, nach Floyd-Steinberg. }
procedure BildZeichnen(C: TCanvas; E: TElement);
var
  Klein: TBitmap;
  Roh: TLazIntfImage;
  Grau: array of Integer;
  Feld: TRect;
  X, Y, B, H, Wert, Rest: Integer;

  procedure Verteilen(AX, AY, Teil: Integer);
  begin
    if (AX >= 0) and (AX < B) and (AY < H) then
      Inc(Grau[AY * B + AX], Rest * Teil div 16);
  end;

begin
  if E.Bild = nil then
    Exit;
  // Seitenverhaeltnis behalten und mittig ins Feld setzen
  B := E.B;
  H := Max(1, Round(E.B * E.Bild.Height / Max(1, E.Bild.Width)));
  if H > E.H then
  begin
    H := E.H;
    B := EnsureRange(Round(E.H * E.Bild.Width / Max(1, E.Bild.Height)), 1, E.B);
  end;
  Feld := Bounds(E.X + (E.B - B) div 2, E.Y + (E.H - H) div 2, B, H);

  Klein := TBitmap.Create;
  Roh := nil;
  try
    Klein.PixelFormat := pf24bit;
    Klein.SetSize(B, H);
    Klein.Canvas.Brush.Color := clWhite;
    Klein.Canvas.FillRect(0, 0, B, H);
    Klein.Canvas.AntialiasingMode := amOn;
    Klein.Canvas.StretchDraw(Rect(0, 0, B, H), E.Bild);
    Roh := Klein.CreateIntfImage;
    Grau := nil;
    SetLength(Grau, B * H);
    for Y := 0 to H - 1 do
      for X := 0 to B - 1 do
        Grau[Y * B + X] := Helligkeit(Roh.Colors[X, Y]);
    for Y := 0 to H - 1 do
      for X := 0 to B - 1 do
      begin
        Wert := Grau[Y * B + X];
        if Wert < 128 then
          C.Pixels[Feld.Left + X, Feld.Top + Y] := clBlack
        else
          Dec(Wert, 255);
        if E.Gerastert then
        begin
          Rest := Wert;
          Verteilen(X + 1, Y, 7);
          Verteilen(X - 1, Y + 1, 3);
          Verteilen(X, Y + 1, 5);
          Verteilen(X + 1, Y + 1, 1);
        end;
      end;
  finally
    Roh.Free;
    Klein.Free;
  end;
end;

function FeldBild(E: TEtikett): TP15Bild;
var
  Bitmap: TBitmap;
  Roh: TLazIntfImage;
  I, X, Y: Integer;
  El: TElement;
begin
  Bitmap := TBitmap.Create;
  Roh := nil;
  try
    Bitmap.PixelFormat := pf24bit;
    Bitmap.SetSize(E.FeldPunkte, P15_KOPF_PUNKTE);
    Bitmap.Canvas.AntialiasingMode := amOff;
    Bitmap.Canvas.Brush.Color := clWhite;
    Bitmap.Canvas.FillRect(0, 0, Bitmap.Width, Bitmap.Height);
    for I := 0 to E.Anzahl - 1 do
    begin
      El := E[I];
      case El.Art of
        eaText:   TextZeichnen(Bitmap.Canvas, El);
        eaSymbol: SymbolZeichnen(Bitmap.Canvas, Bounds(El.X, El.Y, El.B, El.H), El.Symbol);
        eaBild:   BildZeichnen(Bitmap.Canvas, El);
      end;
    end;
    Roh := Bitmap.CreateIntfImage;
    Result := TP15Bild.Create(Bitmap.Width);
    for X := 0 to Bitmap.Width - 1 do
      for Y := 0 to P15_KOPF_PUNKTE - 1 do
        Result[X, Y] := Helligkeit(Roh.Colors[X, Y]) < 128;
  finally
    Roh.Free;
    Bitmap.Free;
  end;
end;

{ Setzt die bearbeitete Flaeche und ihre Kopie auf das ganze Etikett. Was durch
  den Versatz in die Kopie oder ueber den Rand reicht, faellt weg. }
function Zusammensetzen(E: TEtikett; Versatz, KopieVersatz: Integer): TP15Bild;
var
  Quelle: TP15Bild;
  X, Y, Links, Rechts, Ende: Integer;
begin
  Quelle := FeldBild(E);
  try
    Result := TP15Bild.Create(E.LaengePunkte);
    Links := E.Format.StreifenMm * P15_PUNKTE_PRO_MM + Versatz;
    Rechts := E.Format.StreifenMm * P15_PUNKTE_PRO_MM + Quelle.Laenge + KopieVersatz;
    Ende := Result.Laenge;
    if E.Format.Kopie then
      Ende := Rechts;
    for X := 0 to Quelle.Laenge - 1 do
      for Y := 0 to P15_KOPF_PUNKTE - 1 do
        if Quelle[X, Y] then
        begin
          if Links + X < Ende then
            Result[Links + X, Y] := True;
          if E.Format.Kopie then
            Result[Rechts + X, Y] := True;
        end;
  finally
    Quelle.Free;
  end;
end;

function EtikettPunkte(E: TEtikett): TP15Bild;
begin
  Result := Zusammensetzen(E, 0, 0);
end;

function DruckPunkte(E: TEtikett): TP15Bild;
var
  Quelle: TP15Bild;
  X, Y: Integer;
begin
  Quelle := Zusammensetzen(E, E.Format.Versatz, E.Format.KopieVersatz);
  if not E.Format.Gedreht then
    Exit(Quelle);
  try
    Result := TP15Bild.Create(Quelle.Laenge);
    for X := 0 to Quelle.Laenge - 1 do
      for Y := 0 to P15_KOPF_PUNKTE - 1 do
        Result[X, Y] := Quelle[Quelle.Laenge - 1 - X, P15_KOPF_PUNKTE - 1 - Y];
  finally
    Quelle.Free;
  end;
end;

function PunkteAlsBitmap(P: TP15Bild): TBitmap;
var
  Roh: TLazIntfImage;
  X, Y: Integer;
begin
  Roh := TLazIntfImage.Create(0, 0);
  Result := TBitmap.Create;
  try
    Roh.DataDescription := GetDescriptionFromDevice(0, P.Laenge, P15_KOPF_PUNKTE);
    Roh.SetSize(P.Laenge, P15_KOPF_PUNKTE);
    for Y := 0 to P15_KOPF_PUNKTE - 1 do
      for X := 0 to P.Laenge - 1 do
        if P[X, Y] then
          Roh.Colors[X, Y] := colBlack
        else
          Roh.Colors[X, Y] := colWhite;
    Result.LoadFromIntfImage(Roh);
  finally
    Roh.Free;
  end;
end;

function EtikettAlsBitmap(const Text: string): TBitmap;
var
  E: TEtikett;
  P: TP15Bild;
begin
  E := TEtikett.Create(EtikettFormat('', 30, pmLuecke));
  try
    E.AusText(Text);
    P := EtikettPunkte(E);
    try
      Result := PunkteAlsBitmap(P);
    finally
      P.Free;
    end;
  finally
    E.Free;
  end;
end;

procedure VorschauMalen(C: TCanvas; const R: TRect; B: TBitmap);
var
  F: Double;
  W, H: Integer;
begin
  C.Brush.Style := bsSolid;
  C.Brush.Color := TColor($00D8D8D8);
  C.FillRect(R);
  if B = nil then
    Exit;
  F := Min((R.Right - R.Left - 16) / B.Width, (R.Bottom - R.Top - 16) / B.Height);
  W := Max(1, Round(B.Width * F));
  H := Max(1, Round(B.Height * F));
  C.StretchDraw(Bounds((R.Left + R.Right - W) div 2, (R.Top + R.Bottom - H) div 2, W, H), B);
end;

procedure Laden(P: TPicture; const Datei: string; Groesse: Integer);
var
  B: TBitmap;
begin
  if LowerCase(ExtractFileExt(Datei)) = '.svg' then
  begin
    B := SvgAlsBitmap(DateiLesen(Datei), Groesse);
    try
      P.Assign(B);
    finally
      B.Free;
    end;
  end
  else
    P.LoadFromFile(Datei);
  if (P.Width < 1) or (P.Height < 1) then
    raise Exception.Create('Die Bilddatei ist leer.');
end;

function KleinesBild(const Datei: string; Groesse: Integer): TBitmap;
var
  P: TPicture;
  F: Double;
begin
  P := TPicture.Create;
  try
    Laden(P, Datei, Groesse);
    F := Min(1, Groesse / Max(P.Width, P.Height));
    Result := TBitmap.Create;
    Result.PixelFormat := pf24bit;
    Result.SetSize(Max(1, Round(P.Width * F)), Max(1, Round(P.Height * F)));
    Result.Canvas.Brush.Color := clWhite;
    Result.Canvas.FillRect(0, 0, Result.Width, Result.Height);
    Result.Canvas.StretchDraw(Rect(0, 0, Result.Width, Result.Height), P.Graphic);
  finally
    P.Free;
  end;
end;

function BildEinlesen(const Datei: string; out Breite, Hoehe: Integer): string;
var
  P: TPicture;
  B: TBitmap;
  G: TPortableNetworkGraphic;
  S: TStringStream;
  Faktor: Double;
begin
  P := TPicture.Create;
  B := TBitmap.Create;
  G := TPortableNetworkGraphic.Create;
  S := TStringStream.Create('');
  try
    Laden(P, Datei, BILD_MAX);
    Faktor := Min(1, BILD_MAX / Max(P.Width, P.Height));
    Breite := Max(1, Round(P.Width * Faktor));
    Hoehe := Max(1, Round(P.Height * Faktor));
    B.PixelFormat := pf24bit;
    B.SetSize(Breite, Hoehe);
    B.Canvas.Brush.Color := clWhite;
    B.Canvas.FillRect(0, 0, Breite, Hoehe);
    B.Canvas.StretchDraw(Rect(0, 0, Breite, Hoehe), P.Graphic);
    G.Assign(B);
    G.SaveToStream(S);
    Result := S.DataString;
  finally
    S.Free;
    G.Free;
    B.Free;
    P.Free;
  end;
end;

end.
