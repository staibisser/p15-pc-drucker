{ Druckerprotokoll des Pristar/Marklife P15.

  Der P15 kennt keine Schriften. Jedes Etikett wird als Schwarz-Weiss-Raster
  mit 96 Punkten Breite (12 mm bei 8 Punkten/mm) geschickt.

  Die Befehlsfolge stammt aus den freien Projekten OpenTLP und thermoprint
  (beide MIT-Lizenz). Es wurde nur das Protokoll uebernommen, kein Code. }
unit p15protokoll;

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

const
  P15_KOPF_PUNKTE   = 96;  // Druckkopf quer zum Band
  P15_PUNKTE_PRO_MM = 8;   // 203 dpi
  P15_PAKET         = 90;  // Bytes pro Bluetooth-Paket
  P15_TAKT_MS       = 30;  // Pause zwischen zwei Paketen

  P15_DIENST        = '0000ff00-0000-1000-8000-00805f9b34fb';
  P15_ANTWORT       = '0000ff01-0000-1000-8000-00805f9b34fb';  // Drucker -> PC
  P15_SCHREIBEN     = '0000ff02-0000-1000-8000-00805f9b34fb';  // PC -> Drucker
  P15_FLUSS         = '0000ff03-0000-1000-8000-00805f9b34fb';  // Flusskontrolle

type
  TP15Medium  = (pmLuecke, pmEndlos);
  TP15Dichte  = (pdHell, pdNormal, pdDunkel);
  TP15Antwort = (paUnbekannt, paFertig, paGuthaben, paKeinPapier, paDeckelOffen,
                 paZuHeiss, paAkkuLeer, paDeckelZu);

  { Das Etikett, wie man es liest: Laenge = Bandrichtung, Hoehe = 96 Punkte. }
  TP15Bild = class
  private
    FLaenge: Integer;
    FPunkte: array of Boolean;
    function GetPunkt(X, Y: Integer): Boolean;
    procedure SetPunkt(X, Y: Integer; Schwarz: Boolean);
  public
    constructor Create(ALaenge: Integer);
    property Laenge: Integer read FLaenge;
    property Punkt[X, Y: Integer]: Boolean read GetPunkt write SetPunkt; default;
  end;

{ Baut den vollstaendigen Druckauftrag fuer ein Etikett. }
function P15Druckauftrag(Bild: TP15Bild; Medium: TP15Medium; Dichte: TP15Dichte): TBytes;

{ Deutet eine Meldung des Druckers. Guthaben = Anzahl Pakete, die er annimmt. }
function P15Deuten(const Daten: TBytes; out Guthaben: Integer): TP15Antwort;

function P15Hex(const Daten: TBytes): string;

implementation

constructor TP15Bild.Create(ALaenge: Integer);
begin
  inherited Create;
  // Die Zeilenzahl steht als 16-Bit-Zahl im Auftrag.
  if (ALaenge < 1) or (ALaenge > 65535) then
    raise ERangeError.CreateFmt('Ungültige Etikettenlänge: %d Punkte', [ALaenge]);
  FLaenge := ALaenge;
  SetLength(FPunkte, ALaenge * P15_KOPF_PUNKTE);
end;

function TP15Bild.GetPunkt(X, Y: Integer): Boolean;
begin
  Result := (X >= 0) and (X < FLaenge) and (Y >= 0) and (Y < P15_KOPF_PUNKTE)
    and FPunkte[X * P15_KOPF_PUNKTE + Y];
end;

procedure TP15Bild.SetPunkt(X, Y: Integer; Schwarz: Boolean);
begin
  if (X >= 0) and (X < FLaenge) and (Y >= 0) and (Y < P15_KOPF_PUNKTE) then
    FPunkte[X * P15_KOPF_PUNKTE + Y] := Schwarz;
end;

procedure Anhaengen(var Ziel: TBytes; const Werte: array of Byte);
var
  Alt, I: Integer;
begin
  Alt := Length(Ziel);
  SetLength(Ziel, Alt + Length(Werte));
  for I := 0 to High(Werte) do
    Ziel[Alt + I] := Werte[I];
end;

{ Das Band laeuft laengs durch den Drucker, darum wird das Bild gedreht:
  Druckzeile = X, Punkt auf dem Kopf = 95 - Y. Hoechstes Bit = erster Punkt. }
function Raster(Bild: TP15Bild): TBytes;
const
  ZEILE = P15_KOPF_PUNKTE div 8;
var
  X, Y, K: Integer;
begin
  Result := nil;
  SetLength(Result, Bild.Laenge * ZEILE);
  FillChar(Result[0], Length(Result), 0);
  for X := 0 to Bild.Laenge - 1 do
    for Y := 0 to P15_KOPF_PUNKTE - 1 do
      if Bild[X, Y] then
      begin
        K := P15_KOPF_PUNKTE - 1 - Y;
        Result[X * ZEILE + K div 8] := Result[X * ZEILE + K div 8] or ($80 shr (K mod 8));
      end;
end;

function P15Druckauftrag(Bild: TP15Bild; Medium: TP15Medium; Dichte: TP15Dichte): TBytes;
const
  STUFE: array[TP15Dichte] of Byte = (2, 6, 10);
begin
  Result := nil;
  Anhaengen(Result, [$10, $FF, $10, $00, STUFE[Dichte]]);          // Schwaerze
  Anhaengen(Result, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]); // Aufwecken
  Anhaengen(Result, [$10, $FF, $F1, $02]);                         // Auftrag beginnen
  Anhaengen(Result, [$1D, $76, $30, $00,                           // Raster
    P15_KOPF_PUNKTE div 8, 0, Lo(Word(Bild.Laenge)), Hi(Word(Bild.Laenge))]);
  Anhaengen(Result, Raster(Bild));
  if Medium = pmLuecke then
    Anhaengen(Result, [$1D, $0C])                                  // bis zur Luecke
  else
    Anhaengen(Result, [$1B, $4A, 91]);                             // 91 Punkte Vorschub
  Anhaengen(Result, [$10, $FF, $F1, $45]);                         // Auftrag beenden
end;

function P15Deuten(const Daten: TBytes; out Guthaben: Integer): TP15Antwort;
begin
  Result := paUnbekannt;
  Guthaben := 0;
  if Length(Daten) = 0 then
    Exit;
  case Daten[0] of
    $AA, $4F, $4B:                       // "OK", manchmal auch einzeln
      Result := paFertig;
    $01:
      if Length(Daten) = 2 then
      begin
        Guthaben := Daten[1];
        Result := paGuthaben;
      end;
    $FF:
      if Length(Daten) >= 2 then
        case Daten[1] of
          1: Result := paKeinPapier;
          2: Result := paDeckelOffen;
          3: Result := paZuHeiss;
          4: Result := paAkkuLeer;
          5: Result := paDeckelZu;
        end;
  end;
end;

function P15Hex(const Daten: TBytes): string;
var
  B: Byte;
begin
  Result := '';
  for B in Daten do
    Result := Result + IntToHex(B, 2) + ' ';
  Result := Trim(Result);
end;

end.
