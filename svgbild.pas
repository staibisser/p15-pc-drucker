{ Zeichnet SVG-Symbole in Graustufen, gerade so viel, wie einfache Zeichen
  brauchen: Pfade, Grundformen, Gruppen, Verschiebungen, Fuellung und Linie.
  Nicht unterstuetzt: Text, Verlaeufe, Masken, Filter, gestrichelte Linien. }
unit svgbild;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Graphics, IntfGraphics, FPImage, GraphType, DOM, XMLRead;

{ Die laengere Seite ist Groesse Punkte lang. Der Aufrufer gibt das Bild frei. }
function SvgAlsBitmap(const Inhalt: string; Groesse: Integer): TBitmap;

implementation

type
  TPunkt = record X, Y: Double; end;
  TPunkte = array of TPunkt;
  TZug = record
    P: TPunkte;
    Zu: Boolean;  // geschlossen
  end;
  TZuege = array of TZug;
  TMatrix = record A, B, C, D, E, F: Double; end;

  TStil = record
    Fuellung, Linie: Integer;       // Helligkeit 0..255, -1 = keine
    Breite: Double;
    FuellDeck, LinienDeck: Double;  // Deckkraft
    GeradeUngerade: Boolean;
    RundesEnde: Boolean;
    Farbe: Integer;                 // currentColor
  end;

  TMaler = class
  private
    FB, FH: Integer;
    FGrau: array of Byte;
    FMaske: array of Boolean;
    FDoc: TXMLDocument;
    FRegeln: TStringList;           // Klasse=Eigenschaften
    FTiefe: Integer;
    procedure Fuellen(const Z: TZuege; GeradeUngerade: Boolean);
    procedure Auftragen(Hell: Integer; Deck: Double);
    procedure Linie(const Z: TZuege; Breite: Double; Rund: Boolean);
    procedure RegelnLesen(N: TDOMNode);
    function Suchen(N: TDOMNode; const Id: string): TDOMElement;
    procedure StilLesen(E: TDOMElement; var S: TStil; out Sichtbar: Boolean);
    procedure Form(const Z: TZuege; const M: TMatrix; const S: TStil);
    procedure Knoten(E: TDOMElement; M: TMatrix; S: TStil);
  public
    constructor Create(ADoc: TXMLDocument; ABreite, AHoehe: Integer);
    destructor Destroy; override;
  end;

  TLeser = record
    S: string;
    I: Integer;
  end;

function Punkt(X, Y: Double): TPunkt; inline;
begin
  Result.X := X;
  Result.Y := Y;
end;

function Mal(const M, N: TMatrix): TMatrix;  // erst N, dann M
begin
  Result.A := M.A * N.A + M.C * N.B;
  Result.B := M.B * N.A + M.D * N.B;
  Result.C := M.A * N.C + M.C * N.D;
  Result.D := M.B * N.C + M.D * N.D;
  Result.E := M.A * N.E + M.C * N.F + M.E;
  Result.F := M.B * N.E + M.D * N.F + M.F;
end;

function Matrix(A, B, C, D, E, F: Double): TMatrix;
begin
  Result.A := A;
  Result.B := B;
  Result.C := C;
  Result.D := D;
  Result.E := E;
  Result.F := F;
end;

{ Zahlen lesen }

procedure Leer(var L: TLeser);
begin
  while (L.I <= Length(L.S)) and (L.S[L.I] in [' ', ',', #9, #10, #13]) do
    Inc(L.I);
end;

function NochZahl(var L: TLeser): Boolean;
begin
  Leer(L);
  Result := (L.I <= Length(L.S)) and (L.S[L.I] in ['0'..'9', '.', '+', '-']);
end;

function Zahl(var L: TLeser): Double;
var
  Von, Code: Integer;
  Komma: Boolean;
begin
  Leer(L);
  Von := L.I;
  Komma := False;
  if (L.I <= Length(L.S)) and (L.S[L.I] in ['+', '-']) then
    Inc(L.I);
  while L.I <= Length(L.S) do
  begin
    if L.S[L.I] = '.' then
    begin
      if Komma then
        Break;
      Komma := True;
    end
    else if L.S[L.I] in ['e', 'E'] then
    begin
      if (L.I < Length(L.S)) and (L.S[L.I + 1] in ['0'..'9', '+', '-']) then
        Inc(L.I)
      else
        Break;
      Komma := True;
    end
    else if not (L.S[L.I] in ['0'..'9']) then
      Break;
    Inc(L.I);
  end;
  Val(Copy(L.S, Von, L.I - Von), Result, Code);
  if Code <> 0 then
    raise Exception.Create('Zahl in der SVG-Datei nicht lesbar.');
end;

function Schalter(var L: TLeser): Boolean;  // 0 oder 1, auch ohne Abstand dahinter
begin
  Leer(L);
  Result := (L.I <= Length(L.S)) and (L.S[L.I] = '1');
  Inc(L.I);
end;

function Leser(const S: string): TLeser;
begin
  Result.S := S;
  Result.I := 1;
end;

function Attribut(E: TDOMElement; const Name: string): string;
begin
  Result := Trim(UTF8Encode(E.GetAttribute(UTF8Decode(Name))));
end;

function Laenge(const S: string; Ersatz: Double): Double;
var
  L: TLeser;
begin
  L := Leser(S);
  if (Pos('%', S) = 0) and NochZahl(L) then
    Result := Zahl(L)
  else
    Result := Ersatz;
end;

function Umformung(const S: string): TMatrix;
var
  L: TLeser;
  Name: string;
  W: array[0..5] of Double;
  N, Von: Integer;
  T: TMatrix;
begin
  Result := Matrix(1, 0, 0, 1, 0, 0);
  L := Leser(S);
  while True do
  begin
    Leer(L);
    Von := L.I;
    while (L.I <= Length(S)) and (S[L.I] in ['a'..'z', 'A'..'Z']) do
      Inc(L.I);
    Name := LowerCase(Copy(S, Von, L.I - Von));
    while (L.I <= Length(S)) and (S[L.I] <> '(') do
      Inc(L.I);
    if (Name = '') or (L.I > Length(S)) then
      Exit;
    Inc(L.I);
    FillChar(W, SizeOf(W), 0);
    N := 0;
    while NochZahl(L) and (N < 6) do
    begin
      W[N] := Zahl(L);
      Inc(N);
    end;
    while (L.I <= Length(S)) and (S[L.I] <> ')') do
      Inc(L.I);
    Inc(L.I);
    T := Matrix(1, 0, 0, 1, 0, 0);
    if Name = 'matrix' then
      T := Matrix(W[0], W[1], W[2], W[3], W[4], W[5])
    else if Name = 'translate' then
      T := Matrix(1, 0, 0, 1, W[0], W[1])
    else if Name = 'scale' then
    begin
      if N < 2 then
        W[1] := W[0];
      T := Matrix(W[0], 0, 0, W[1], 0, 0);
    end
    else if Name = 'rotate' then
    begin
      T := Matrix(Cos(DegToRad(W[0])), Sin(DegToRad(W[0])), -Sin(DegToRad(W[0])),
        Cos(DegToRad(W[0])), 0, 0);
      T := Mal(Matrix(1, 0, 0, 1, W[1], W[2]), Mal(T, Matrix(1, 0, 0, 1, -W[1], -W[2])));
    end
    else if Name = 'skewx' then
      T := Matrix(1, 0, Tan(DegToRad(W[0])), 1, 0, 0)
    else if Name = 'skewy' then
      T := Matrix(1, Tan(DegToRad(W[0])), 0, 1, 0, 0);
    Result := Mal(Result, T);
  end;
end;

{ Formen als Linienzuege }

procedure Beginnen(var Z: TZuege; const P: TPunkt);
begin
  SetLength(Z, Length(Z) + 1);
  SetLength(Z[High(Z)].P, 1);
  Z[High(Z)].P[0] := P;
  Z[High(Z)].Zu := False;
end;

procedure Weiter(var Z: TZuege; const P: TPunkt);
var
  N: Integer;
begin
  if Z = nil then
  begin
    Beginnen(Z, P);
    Exit;
  end;
  N := Length(Z[High(Z)].P);
  SetLength(Z[High(Z)].P, N + 1);
  Z[High(Z)].P[N] := P;
end;

procedure Kurve(var Z: TZuege; const A, B, C, D: TPunkt);
const
  TEILE = 20;
var
  I: Integer;
  T, U: Double;
begin
  for I := 1 to TEILE do
  begin
    T := I / TEILE;
    U := 1 - T;
    Weiter(Z, Punkt(
      U * U * U * A.X + 3 * U * U * T * B.X + 3 * U * T * T * C.X + T * T * T * D.X,
      U * U * U * A.Y + 3 * U * U * T * B.Y + 3 * U * T * T * C.Y + T * T * T * D.Y));
  end;
end;

{ Bogen nach den Umrechnungsregeln der SVG-Norm (Anhang B.2.4). }
procedure Bogen(var Z: TZuege; const A: TPunkt; RX, RY, Dreh: Double; Gross, Uhr: Boolean;
  const B: TPunkt);
var
  X1, Y1, CX1, CY1, CX, CY, W, S, Co, Si, T1, DT, T: Double;
  I, N: Integer;
begin
  RX := Abs(RX);
  RY := Abs(RY);
  if (RX < 1E-9) or (RY < 1E-9) or ((A.X = B.X) and (A.Y = B.Y)) then
  begin
    Weiter(Z, B);
    Exit;
  end;
  Co := Cos(DegToRad(Dreh));
  Si := Sin(DegToRad(Dreh));
  X1 := (Co * (A.X - B.X) + Si * (A.Y - B.Y)) / 2;
  Y1 := (-Si * (A.X - B.X) + Co * (A.Y - B.Y)) / 2;
  W := Sqr(X1 / RX) + Sqr(Y1 / RY);
  if W > 1 then
  begin
    RX := RX * Sqrt(W);
    RY := RY * Sqrt(W);
  end;
  W := Sqr(RX * Y1) + Sqr(RY * X1);
  S := Sqrt(Max(0, (Sqr(RX * RY) - W) / W));
  if Gross = Uhr then
    S := -S;
  CX1 := S * RX * Y1 / RY;
  CY1 := -S * RY * X1 / RX;
  CX := Co * CX1 - Si * CY1 + (A.X + B.X) / 2;
  CY := Si * CX1 + Co * CY1 + (A.Y + B.Y) / 2;
  T1 := ArcTan2((Y1 - CY1) / RY, (X1 - CX1) / RX);
  DT := ArcTan2((-Y1 - CY1) / RY, (-X1 - CX1) / RX) - T1;
  if Uhr and (DT < 0) then
    DT := DT + 2 * Pi
  else if not Uhr and (DT > 0) then
    DT := DT - 2 * Pi;
  N := Max(2, Ceil(Abs(DT) / (Pi / 24)));
  for I := 1 to N - 1 do
  begin
    T := T1 + DT * I / N;
    Weiter(Z, Punkt(CX + RX * Cos(T) * Co - RY * Sin(T) * Si,
      CY + RX * Cos(T) * Si + RY * Sin(T) * Co));
  end;
  Weiter(Z, B);
end;

function Pfad(const S: string): TZuege;
var
  L: TLeser;
  Bef, Vor: Char;
  Rel: Boolean;
  P, Anfang, K, A, B, C: TPunkt;
  RX, RY, W: Double;
  Gross, Uhr: Boolean;

  function Lesen: TPunkt;
  begin
    Result.X := Zahl(L);
    Result.Y := Zahl(L);
    if Rel then
    begin
      Result.X := Result.X + P.X;
      Result.Y := Result.Y + P.Y;
    end;
  end;

begin
  Result := nil;
  L := Leser(S);
  P := Punkt(0, 0);
  Anfang := P;
  K := P;
  Bef := #0;
  Vor := #0;
  while True do
  begin
    Leer(L);
    if L.I > Length(S) then
      Break;
    if S[L.I] in ['a'..'z', 'A'..'Z'] then
    begin
      Bef := S[L.I];
      Inc(L.I);
    end
    else if not NochZahl(L) or (Bef in [#0, 'z', 'Z']) then
      Break;
    Rel := Bef in ['a'..'z'];
    case UpCase(Bef) of
      'M':
        begin
          P := Lesen;
          Anfang := P;
          Beginnen(Result, P);
          // Weitere Zahlenpaare sind Linien
          if Rel then
            Bef := 'l'
          else
            Bef := 'L';
          Vor := 'M';
          Continue;
        end;
      'Z':
        begin
          if Result <> nil then
            Result[High(Result)].Zu := True;
          P := Anfang;
          Vor := 'Z';
          Continue;
        end;
    end;
    if Vor = 'Z' then  // nach dem Schliessen geht es am Anfang weiter
      Beginnen(Result, P);
    case UpCase(Bef) of
      'L':
        begin
          P := Lesen;
          Weiter(Result, P);
        end;
      'H':
        begin
          W := Zahl(L);
          if Rel then
            W := W + P.X;
          P.X := W;
          Weiter(Result, P);
        end;
      'V':
        begin
          W := Zahl(L);
          if Rel then
            W := W + P.Y;
          P.Y := W;
          Weiter(Result, P);
        end;
      'C', 'S':
        begin
          if UpCase(Bef) = 'C' then
            A := Lesen
          else if Vor in ['C', 'S'] then
            A := Punkt(2 * P.X - K.X, 2 * P.Y - K.Y)
          else
            A := P;
          B := Lesen;
          C := Lesen;
          Kurve(Result, P, A, B, C);
          K := B;
          P := C;
        end;
      'Q', 'T':
        begin
          if UpCase(Bef) = 'Q' then
            K := Lesen
          else if Vor in ['Q', 'T'] then
            K := Punkt(2 * P.X - K.X, 2 * P.Y - K.Y)
          else
            K := P;
          C := Lesen;
          Kurve(Result, P, Punkt(P.X + (K.X - P.X) * 2 / 3, P.Y + (K.Y - P.Y) * 2 / 3),
            Punkt(C.X + (K.X - C.X) * 2 / 3, C.Y + (K.Y - C.Y) * 2 / 3), C);
          P := C;
        end;
      'A':
        begin
          RX := Zahl(L);
          RY := Zahl(L);
          W := Zahl(L);
          Gross := Schalter(L);
          Uhr := Schalter(L);
          C := Lesen;
          Bogen(Result, P, RX, RY, W, Gross, Uhr, C);
          P := C;
        end;
    else
      Break;
    end;
    Vor := UpCase(Bef);
  end;
end;

function Ellipse(CX, CY, RX, RY: Double): TZuege;
var
  I: Integer;
begin
  Result := nil;
  if (RX <= 0) or (RY <= 0) then
    Exit;
  Beginnen(Result, Punkt(CX + RX, CY));
  for I := 1 to 71 do
    Weiter(Result, Punkt(CX + RX * Cos(I * Pi / 36), CY + RY * Sin(I * Pi / 36)));
  Result[0].Zu := True;
end;

function Rechteck(X, Y, B, H, RX, RY: Double): TZuege;
begin
  Result := nil;
  if (B <= 0) or (H <= 0) then
    Exit;
  RX := Min(RX, B / 2);
  RY := Min(RY, H / 2);
  Beginnen(Result, Punkt(X + RX, Y));
  Weiter(Result, Punkt(X + B - RX, Y));
  Bogen(Result, Punkt(X + B - RX, Y), RX, RY, 0, False, True, Punkt(X + B, Y + RY));
  Weiter(Result, Punkt(X + B, Y + H - RY));
  Bogen(Result, Punkt(X + B, Y + H - RY), RX, RY, 0, False, True, Punkt(X + B - RX, Y + H));
  Weiter(Result, Punkt(X + RX, Y + H));
  Bogen(Result, Punkt(X + RX, Y + H), RX, RY, 0, False, True, Punkt(X, Y + H - RY));
  Weiter(Result, Punkt(X, Y + RY));
  Bogen(Result, Punkt(X, Y + RY), RX, RY, 0, False, True, Punkt(X + RX, Y));
  Result[0].Zu := True;
end;

function Vieleck(const S: string; Zu: Boolean): TZuege;
var
  L: TLeser;
  X: Double;
begin
  Result := nil;
  L := Leser(S);
  while NochZahl(L) do
  begin
    X := Zahl(L);
    if not NochZahl(L) then
      Break;
    Weiter(Result, Punkt(X, Zahl(L)));
  end;
  if Result <> nil then
    Result[0].Zu := Zu;
end;

{ Farben: liefert die Helligkeit }

function Farbe(S: string; Aktuell, Alt: Integer): Integer;
var
  L: TLeser;
  R, G, B: Double;
  W: LongInt;
begin
  S := LowerCase(Trim(S));
  if S = '' then
    Exit(Alt);
  if (S = 'none') or (S = 'transparent') then
    Exit(-1);
  if S = 'inherit' then
    Exit(Alt);
  if S = 'currentcolor' then
    Exit(Aktuell);
  if S[1] = '#' then
  begin
    if Length(S) in [4, 5] then
      S := '#' + S[2] + S[2] + S[3] + S[3] + S[4] + S[4];
    if not TryStrToInt('$' + Copy(S, 2, 6), W) then
      Exit(0);
    Exit((((W shr 16) and 255) * 30 + ((W shr 8) and 255) * 59 + (W and 255) * 11) div 100);
  end;
  if Pos('rgb', S) = 1 then
  begin
    L := Leser(StringReplace(Copy(S, Pos('(', S) + 1, MaxInt), '%', ' ', [rfReplaceAll]));
    R := Zahl(L);
    G := Zahl(L);
    B := Zahl(L);
    if Pos('%', S) > 0 then
      Exit(EnsureRange(Round((R * 30 + G * 59 + B * 11) * 0.0255), 0, 255));
    Exit(EnsureRange(Round((R * 30 + G * 59 + B * 11) / 100), 0, 255));
  end;
  case S of
    'white', 'snow', 'ivory':  Result := 255;
    'yellow':                  Result := 226;
    'gold':                    Result := 203;
    'orange':                  Result := 174;
    'lightgray', 'lightgrey':  Result := 211;
    'silver':                  Result := 192;
    'gray', 'grey':            Result := 128;
    'red':                     Result := 76;
    'green':                   Result := 76;
    'lime':                    Result := 150;
  else
    Result := 0;               // schwarz, blau, Verlaeufe und Unbekanntes
  end;
end;

{ TMaler }

constructor TMaler.Create(ADoc: TXMLDocument; ABreite, AHoehe: Integer);
var
  I: Integer;
begin
  inherited Create;
  FDoc := ADoc;
  FB := ABreite;
  FH := AHoehe;
  SetLength(FGrau, FB * FH);
  for I := 0 to High(FGrau) do
    FGrau[I] := 255;
  SetLength(FMaske, FB * FH);
  FRegeln := TStringList.Create;
  RegelnLesen(FDoc.DocumentElement);
end;

destructor TMaler.Destroy;
begin
  FRegeln.Free;
  inherited Destroy;
end;

{ Setzt die Maske fuer alle Punkte, deren Mitte in der Form liegt. }
procedure TMaler.Fuellen(const Z: TZuege; GeradeUngerade: Boolean);
var
  I, J, N, X, Y, Zeile, Von, Bis, W: Integer;
  A, B: TPunkt;
  MinY, MaxY, T: Double;
  SX: array of Double;
  SR: array of Integer;
begin
  MinY := FH;
  MaxY := 0;
  N := 0;
  for I := 0 to High(Z) do
  begin
    Inc(N, Length(Z[I].P));
    for J := 0 to High(Z[I].P) do
    begin
      MinY := Min(MinY, Z[I].P[J].Y);
      MaxY := Max(MaxY, Z[I].P[J].Y);
    end;
  end;
  SX := nil;
  SR := nil;
  SetLength(SX, N);
  SetLength(SR, N);
  for Zeile := EnsureRange(Floor(MinY), 0, FH) to EnsureRange(Ceil(MaxY), 0, FH) - 1 do
  begin
    N := 0;
    for I := 0 to High(Z) do
      for J := 0 to High(Z[I].P) do
      begin
        A := Z[I].P[J];
        B := Z[I].P[(J + 1) mod Length(Z[I].P)];
        if (A.Y <= Zeile + 0.5) = (B.Y <= Zeile + 0.5) then
          Continue;
        T := A.X + (Zeile + 0.5 - A.Y) * (B.X - A.X) / (B.Y - A.Y);
        Y := N;
        while (Y > 0) and (SX[Y - 1] > T) do
        begin
          SX[Y] := SX[Y - 1];
          SR[Y] := SR[Y - 1];
          Dec(Y);
        end;
        SX[Y] := T;
        if B.Y > A.Y then
          SR[Y] := 1
        else
          SR[Y] := -1;
        Inc(N);
      end;
    W := 0;
    for I := 0 to N - 2 do
    begin
      Inc(W, SR[I]);
      if (GeradeUngerade and Odd(I)) or (not GeradeUngerade and (W = 0)) then
        Continue;
      Von := Ceil(EnsureRange(SX[I], 0, FB) - 0.5);
      Bis := Ceil(EnsureRange(SX[I + 1], 0, FB) - 0.5) - 1;
      for X := Max(0, Von) to Min(FB - 1, Bis) do
        FMaske[Zeile * FB + X] := True;
    end;
  end;
end;

procedure TMaler.Auftragen(Hell: Integer; Deck: Double);
var
  I: Integer;
begin
  for I := 0 to High(FMaske) do
    if FMaske[I] then
    begin
      FGrau[I] := EnsureRange(Round(FGrau[I] * (1 - Deck) + Hell * Deck), 0, 255);
      FMaske[I] := False;
    end;
end;

procedure TMaler.Linie(const Z: TZuege; Breite: Double; Rund: Boolean);
var
  I, J, N: Integer;
  R, L, NX, NY: Double;
  A, B: TPunkt;
  Q: TZuege;
begin
  R := Max(Breite / 2, 0.5);
  for I := 0 to High(Z) do
  begin
    N := Length(Z[I].P);
    for J := 0 to N - 1 do
    begin
      A := Z[I].P[J];
      // Ecken immer rund, offene Enden nur auf Wunsch
      if Rund or Z[I].Zu or ((J > 0) and (J < N - 1)) then
        Fuellen(Ellipse(A.X, A.Y, R, R), False);
      if (J = N - 1) and not Z[I].Zu then
        Break;
      B := Z[I].P[(J + 1) mod N];
      L := Sqrt(Sqr(B.X - A.X) + Sqr(B.Y - A.Y));
      if L < 1E-9 then
        Continue;
      NX := -(B.Y - A.Y) / L * R;
      NY := (B.X - A.X) / L * R;
      Q := nil;
      Beginnen(Q, Punkt(A.X + NX, A.Y + NY));
      Weiter(Q, Punkt(B.X + NX, B.Y + NY));
      Weiter(Q, Punkt(B.X - NX, B.Y - NY));
      Weiter(Q, Punkt(A.X - NX, A.Y - NY));
      Fuellen(Q, False);
    end;
  end;
end;

{ Klassen aus <style>, etwa .st0 mit fill:none. }
procedure TMaler.RegelnLesen(N: TDOMNode);
var
  K: TDOMNode;
  S, Kopf, Teil: string;
  A, B: Integer;
begin
  K := N.FirstChild;
  while K <> nil do
  begin
    if (K is TDOMElement) and (LowerCase(UTF8Encode(K.NodeName)) = 'style') then
    begin
      S := UTF8Encode(K.TextContent);
      repeat
        A := Pos('{', S);
        B := Pos('}', S);
        if (A = 0) or (B < A) then
          Break;
        Kopf := Copy(S, 1, A - 1);
        for Teil in Kopf.Split([',']) do
          if Pos('.', Teil) > 0 then
            FRegeln.Add(Trim(Copy(Teil, Pos('.', Teil) + 1, MaxInt)) + '='
              + StringReplace(Copy(S, A + 1, B - A - 1), #10, ' ', [rfReplaceAll]));
        Delete(S, 1, B);
      until False;
    end
    else if K is TDOMElement then
      RegelnLesen(K);
    K := K.NextSibling;
  end;
end;

function TMaler.Suchen(N: TDOMNode; const Id: string): TDOMElement;
var
  K: TDOMNode;
begin
  Result := nil;
  if (N is TDOMElement) and (Attribut(TDOMElement(N), 'id') = Id) then
    Exit(TDOMElement(N));
  K := N.FirstChild;
  while (K <> nil) and (Result = nil) do
  begin
    Result := Suchen(K, Id);
    K := K.NextSibling;
  end;
end;

procedure TMaler.StilLesen(E: TDOMElement; var S: TStil; out Sichtbar: Boolean);
const
  NAMEN: array[0..10] of string = ('color', 'fill', 'stroke', 'stroke-width', 'fill-rule',
    'stroke-linecap', 'opacity', 'fill-opacity', 'stroke-opacity', 'display', 'visibility');
var
  Name, Teil, Klasse: string;
  Zeigen: Boolean;
  I: Integer;

  procedure Setzen(const N, W: string);
  begin
    case N of
      'color':          S.Farbe := Max(0, Farbe(W, S.Farbe, S.Farbe));
      'fill':           S.Fuellung := Farbe(W, S.Farbe, S.Fuellung);
      'stroke':         S.Linie := Farbe(W, S.Farbe, S.Linie);
      'stroke-width':   S.Breite := Laenge(W, S.Breite);
      'fill-rule':      S.GeradeUngerade := W = 'evenodd';
      'stroke-linecap': S.RundesEnde := W <> 'butt';
      'opacity':
        begin
          S.FuellDeck := S.FuellDeck * Laenge(W, 1);
          S.LinienDeck := S.LinienDeck * Laenge(W, 1);
        end;
      'fill-opacity':   S.FuellDeck := S.FuellDeck * Laenge(W, 1);
      'stroke-opacity': S.LinienDeck := S.LinienDeck * Laenge(W, 1);
      'display':        Zeigen := Zeigen and (W <> 'none');
      'visibility':     Zeigen := Zeigen and (W <> 'hidden');
    end;
  end;

  procedure Liste(const T: string);
  var
    P: Integer;
    Paar: string;
  begin
    for Paar in T.Split([';']) do
    begin
      P := Pos(':', Paar);
      if P > 0 then
        Setzen(LowerCase(Trim(Copy(Paar, 1, P - 1))),
          Trim(StringReplace(Copy(Paar, P + 1, MaxInt), '!important', '', [])));
    end;
  end;

begin
  Zeigen := True;
  for Name in NAMEN do
  begin
    Teil := Attribut(E, Name);
    if Teil <> '' then
      Setzen(Name, Teil);
  end;
  Klasse := Attribut(E, 'class');
  for Teil in Klasse.Split([' ']) do
    for I := 0 to FRegeln.Count - 1 do
      if (Teil <> '') and (FRegeln.Names[I] = Teil) then
        Liste(FRegeln.ValueFromIndex[I]);
  Liste(Attribut(E, 'style'));
  Sichtbar := Zeigen;
end;

procedure TMaler.Form(const Z: TZuege; const M: TMatrix; const S: TStil);
var
  T: TZuege;
  I, J: Integer;
begin
  T := nil;
  SetLength(T, Length(Z));
  for I := 0 to High(Z) do
  begin
    T[I].Zu := Z[I].Zu;
    SetLength(T[I].P, Length(Z[I].P));
    for J := 0 to High(Z[I].P) do
      T[I].P[J] := Punkt(M.A * Z[I].P[J].X + M.C * Z[I].P[J].Y + M.E,
        M.B * Z[I].P[J].X + M.D * Z[I].P[J].Y + M.F);
  end;
  if S.Fuellung >= 0 then
  begin
    Fuellen(T, S.GeradeUngerade);
    Auftragen(S.Fuellung, EnsureRange(S.FuellDeck, 0, 1));
  end;
  if (S.Linie >= 0) and (S.Breite > 0) then
  begin
    Linie(T, S.Breite * Sqrt(Abs(M.A * M.D - M.B * M.C)), S.RundesEnde);
    Auftragen(S.Linie, EnsureRange(S.LinienDeck, 0, 1));
  end;
end;

procedure TMaler.Knoten(E: TDOMElement; M: TMatrix; S: TStil);
var
  Name, Ziel: string;
  Sichtbar: Boolean;
  K: TDOMNode;
  Z: TDOMElement;
  L: TZuege;
  RX, RY: Double;

  function W(const N: string): Double;
  begin
    Result := Laenge(Attribut(E, N), 0);
  end;

begin
  Name := LowerCase(UTF8Encode(E.NodeName));
  if Pos(':', Name) > 0 then
    if Pos('svg:', Name) = 1 then
      Delete(Name, 1, 4)
    else
      Exit;
  StilLesen(E, S, Sichtbar);
  if not Sichtbar or (FTiefe > 40) then
    Exit;
  M := Mal(M, Umformung(Attribut(E, 'transform')));
  Inc(FTiefe);
  try
    case Name of
      'svg', 'g', 'a', 'symbol', 'switch':
        begin
          K := E.FirstChild;
          while K <> nil do
          begin
            // Vorlagen zeichnet erst <use>
            if (K is TDOMElement) and (LowerCase(UTF8Encode(K.NodeName)) <> 'symbol') then
              Knoten(TDOMElement(K), M, S);
            K := K.NextSibling;
          end;
        end;
      'use':
        begin
          Ziel := Attribut(E, 'href');
          if Ziel = '' then
            Ziel := Attribut(E, 'xlink:href');
          Z := nil;
          if Pos('#', Ziel) = 1 then
            Z := Suchen(FDoc.DocumentElement, Copy(Ziel, 2, MaxInt));
          if Z <> nil then
            Knoten(Z, Mal(M, Matrix(1, 0, 0, 1, W('x'), W('y'))), S);
        end;
      'path':     Form(Pfad(Attribut(E, 'd')), M, S);
      'circle':   Form(Ellipse(W('cx'), W('cy'), W('r'), W('r')), M, S);
      'ellipse':  Form(Ellipse(W('cx'), W('cy'), W('rx'), W('ry')), M, S);
      'polygon':  Form(Vieleck(Attribut(E, 'points'), True), M, S);
      'polyline': Form(Vieleck(Attribut(E, 'points'), False), M, S);
      'line':
        begin
          S.Fuellung := -1;
          L := nil;
          Beginnen(L, Punkt(W('x1'), W('y1')));
          Weiter(L, Punkt(W('x2'), W('y2')));
          Form(L, M, S);
        end;
      'rect':
        begin
          RX := Laenge(Attribut(E, 'rx'), Laenge(Attribut(E, 'ry'), 0));
          RY := Laenge(Attribut(E, 'ry'), RX);
          Form(Rechteck(W('x'), W('y'), W('width'), W('height'), RX, RY), M, S);
        end;
    end;
  finally
    Dec(FTiefe);
  end;
end;

{ Die Kopfzeile verweist oft auf eine Datei im Netz, die hier niemand braucht. }
function OhneKopf(const S: string): string;
var
  A, B, C: Integer;
begin
  Result := S;
  A := Pos('<!DOCTYPE', Result);
  if A = 0 then
    Exit;
  B := Pos('[', Result, A);
  C := Pos('>', Result, A);
  if (B > 0) and (B < C) then
    Result := Copy(Result, 1, A - 1) + '<!DOCTYPE svg ' + Copy(Result, B, MaxInt)
  else if C > 0 then
    Delete(Result, A, C - A + 1);
end;

function SvgAlsBitmap(const Inhalt: string; Groesse: Integer): TBitmap;
var
  Doc: TXMLDocument;
  Strom: TStringStream;
  Maler: TMaler;
  Roh: TLazIntfImage;
  L: TLeser;
  Kasten: string;
  X0, Y0, B, H, F: Double;
  S: TStil;
  X, Y, G: Integer;
  C: TFPColor;
begin
  Doc := nil;
  Maler := nil;
  Roh := nil;
  Result := nil;
  Strom := TStringStream.Create(OhneKopf(Inhalt));
  try
    ReadXMLFile(Doc, Strom);
    if (Doc.DocumentElement = nil)
      or (Pos('svg', LowerCase(UTF8Encode(Doc.DocumentElement.NodeName))) = 0) then
      raise Exception.Create('Das ist keine SVG-Datei.');
    X0 := 0;
    Y0 := 0;
    B := Laenge(Attribut(Doc.DocumentElement, 'width'), 0);
    H := Laenge(Attribut(Doc.DocumentElement, 'height'), 0);
    Kasten := Attribut(Doc.DocumentElement, 'viewBox');
    if Kasten <> '' then
    begin
      L := Leser(Kasten);
      X0 := Zahl(L);
      Y0 := Zahl(L);
      B := Zahl(L);
      H := Zahl(L);
    end;
    if (B <= 0) or (H <= 0) then
      raise Exception.Create('In der SVG-Datei fehlt die Grösse.');
    F := Groesse / Max(B, H);
    Maler := TMaler.Create(Doc, Max(1, Round(B * F)), Max(1, Round(H * F)));
    S.Fuellung := 0;
    S.Linie := -1;
    S.Breite := 1;
    S.FuellDeck := 1;
    S.LinienDeck := 1;
    S.GeradeUngerade := False;
    S.RundesEnde := False;
    S.Farbe := 0;
    Maler.Knoten(Doc.DocumentElement, Matrix(F, 0, 0, F, -X0 * F, -Y0 * F), S);

    Roh := TLazIntfImage.Create(0, 0);
    Roh.DataDescription := GetDescriptionFromDevice(0, Maler.FB, Maler.FH);
    Roh.SetSize(Maler.FB, Maler.FH);
    for Y := 0 to Maler.FH - 1 do
      for X := 0 to Maler.FB - 1 do
      begin
        G := Maler.FGrau[Y * Maler.FB + X] * 257;
        C.Red := G;
        C.Green := G;
        C.Blue := G;
        C.Alpha := alphaOpaque;
        Roh.Colors[X, Y] := C;
      end;
    Result := TBitmap.Create;
    Result.LoadFromIntfImage(Roh);
  finally
    Roh.Free;
    Maler.Free;
    Doc.Free;
    Strom.Free;
  end;
end;

end.
