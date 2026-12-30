{ Das Etikett als Daten: Format und Elemente, dazu Laden und Speichern.

  Alle Masse der Elemente sind Druckpunkte (8 Punkte = 1 mm). Ein Etikett
  traegt sein Format und seine Bilder selbst mit sich. So laesst es sich
  spaeter unveraendert ins Archiv legen und wieder drucken. }
unit etikett;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Contnrs, Math, fpjson, jsonparser, base64, Graphics, p15protokoll;

const
  MIN_LAENGE_MM = 10;
  MAX_LAENGE_MM = 300;
  MIN_PUNKTE    = 8;   // kleinste Seite eines Elements
  MAX_VERSATZ   = 80;  // 10 mm

  { Gemessen am Probedruck: der Drucker zieht das Band etwa 3 % weiter als
    gedacht. Die linke Breite sass dadurch rund 1 mm zu weit links. }
  KABEL_VERSATZ = 8;

type
  TEtikettFormat = record
    Name: string;
    LaengeMm: Integer;     // das ganze Etikett
    Medium: TP15Medium;
    StreifenMm: Integer;   // links unbedruckt, z. B. bei Kabeletiketten
    Kopie: Boolean;        // rechte Haelfte des Rests = Kopie der linken
    Gedreht: Boolean;      // um 180 Grad gedreht drucken
    { Ausgleich fuer den Drucker, in Punkten nach rechts. Wirkt nur im Druck. }
    Versatz: Integer;
    KopieVersatz: Integer;
  end;

  TElementArt = (eaText, eaSymbol, eaBild);

  TElement = class
  private
    FBild: TPicture;
    FBildDaten: string;
    procedure SetBildDaten(const Wert: string);
    function GetBild: TGraphic;
  public
    Art: TElementArt;
    X, Y, B, H: Integer;
    Text: string;
    Schrift: string;            // leer = Standardschrift
    SchriftPunkte: Integer;     // 0 = so gross wie moeglich
    Fett: Boolean;
    Ausrichtung: TAlignment;
    Symbol: string;             // Schluessel aus der Unit symbole
    Gerastert: Boolean;         // Fotos in Punkte aufloesen
    constructor Create(AArt: TElementArt; AX, AY, AB, AH: Integer);
    destructor Destroy; override;
    function Kopie: TElement;
    function AlsJson: TJSONObject;
    class function AusJson(J: TJSONObject): TElement;
    property BildDaten: string read FBildDaten write SetBildDaten;  // PNG-Datei
    property Bild: TGraphic read GetBild;
  end;

  TEtikett = class
  private
    FElemente: TObjectList;
    function GetAnzahl: Integer;
    function GetElement(I: Integer): TElement;
  public
    Format: TEtikettFormat;
    constructor Create(const AFormat: TEtikettFormat);
    destructor Destroy; override;
    function LaengePunkte: Integer;
    { Laenge der Flaeche, auf der die Elemente liegen: ohne Streifen und Kopie.
      Die Elemente zaehlen ab der linken Kante dieser Flaeche. }
    function FeldPunkte: Integer;
    { Abstand neuer Elemente vom Rand. Kabeletiketten sitzen im Druck weniger genau. }
    function Rand: Integer;
    procedure Hinzufuegen(E: TElement);
    procedure Loeschen(E: TElement);
    procedure NachVorn(E: TElement);
    function Index(E: TElement): Integer;
    { Haelt das Element so, dass es ganz auf dem Etikett liegt. }
    procedure Einpassen(E: TElement);
    procedure FormatSetzen(const AFormat: TEtikettFormat);
    function AlsText: string;
    { Loest bei fehlerhaften Daten eine Ausnahme aus und laesst das Etikett
      dann unveraendert. }
    procedure AusText(const S: string);
    property Anzahl: Integer read GetAnzahl;
    property Elemente[I: Integer]: TElement read GetElement; default;
  end;

function EtikettFormat(const Name: string; LaengeMm: Integer; Medium: TP15Medium;
  StreifenMm: Integer = 0; Kopie: Boolean = False; Gedreht: Boolean = False): TEtikettFormat;
{ Vergleicht alles ausser dem Namen. }
function GleichesFormat(const A, B: TEtikettFormat): Boolean;
function FormatAlsJson(const F: TEtikettFormat): TJSONObject;
function FormatAusJson(J: TJSONObject): TEtikettFormat;

{ Ein Ordner neben dem Programm, auf dem Mac neben der .app. Endet mit
  Trennzeichen und wird angelegt, wenn er fehlt. }
function OrdnerNebenApp(const Programm, Unterordner: string): string;
function DateiLesen(const Datei: string): string;
{ Schreibt zuerst eine Nebendatei, damit bei einem Fehler die alte erhalten bleibt. }
procedure DateiSchreiben(const Datei, Inhalt: string);

implementation

const
  KENNUNG = 'p15-etikett';
  STAND   = 2;  // 2 = mit Streifen, Kopie oder Drehung, sonst wird 1 geschrieben
  ARTEN: array[TElementArt] of string = ('text', 'symbol', 'bild');
  SEITEN: array[TAlignment] of string = ('links', 'rechts', 'mitte');
  BAENDER: array[TP15Medium] of string = ('luecke', 'endlos');

function EtikettFormat(const Name: string; LaengeMm: Integer; Medium: TP15Medium;
  StreifenMm: Integer; Kopie: Boolean; Gedreht: Boolean): TEtikettFormat;
begin
  Result.Name := Name;
  Result.LaengeMm := EnsureRange(LaengeMm, MIN_LAENGE_MM, MAX_LAENGE_MM);
  Result.Medium := Medium;
  Result.StreifenMm := EnsureRange(StreifenMm, 0, Result.LaengeMm - MIN_LAENGE_MM);
  Result.Kopie := Kopie;
  Result.Gedreht := Gedreht;
  Result.Versatz := 0;
  Result.KopieVersatz := 0;
end;

function GleichesFormat(const A, B: TEtikettFormat): Boolean;
begin
  Result := (A.LaengeMm = B.LaengeMm) and (A.Medium = B.Medium)
    and (A.StreifenMm = B.StreifenMm) and (A.Kopie = B.Kopie) and (A.Gedreht = B.Gedreht)
    and (A.Versatz = B.Versatz) and (A.KopieVersatz = B.KopieVersatz);
end;

function FormatAlsJson(const F: TEtikettFormat): TJSONObject;
begin
  Result := TJSONObject.Create(['name', F.Name, 'laenge_mm', F.LaengeMm,
    'band', BAENDER[F.Medium], 'streifen_mm', F.StreifenMm, 'kopie', F.Kopie,
    'gedreht', F.Gedreht, 'versatz', F.Versatz, 'kopie_versatz', F.KopieVersatz]);
end;

function FormatAusJson(J: TJSONObject): TEtikettFormat;
var
  M: TP15Medium;
begin
  M := pmLuecke;
  if J.Get('band', '') = BAENDER[pmEndlos] then
    M := pmEndlos;
  Result := EtikettFormat(J.Get('name', 'Ohne Namen'), J.Get('laenge_mm', 30), M,
    J.Get('streifen_mm', 0), J.Get('kopie', False), J.Get('gedreht', False));
  Result.Versatz := EnsureRange(J.Get('versatz', 0), -MAX_VERSATZ, MAX_VERSATZ);
  Result.KopieVersatz := EnsureRange(J.Get('kopie_versatz', 0), -MAX_VERSATZ, MAX_VERSATZ);
  // Das Kabelformat von vor dem ersten Probedruck kannte noch keinen Versatz.
  if (J.Find('versatz') = nil) and (Result.LaengeMm = 109) and (Result.StreifenMm = 35)
    and Result.Kopie then
    Result.Versatz := KABEL_VERSATZ;
end;

function OrdnerNebenApp(const Programm, Unterordner: string): string;
var
  P: Integer;
begin
  Result := ExtractFilePath(ExpandFileName(Programm));
  P := Pos('.app/Contents/MacOS/', Result);
  if P > 0 then
    Result := ExtractFilePath(Copy(Result, 1, P + 3));
  Result := IncludeTrailingPathDelimiter(Result + Unterordner);
  if not DirectoryExists(Result) then
    ForceDirectories(Result);
end;

function DateiLesen(const Datei: string): string;
var
  S: TFileStream;
begin
  Result := '';
  S := TFileStream.Create(Datei, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, S.Size);
    if Result <> '' then
      S.ReadBuffer(Result[1], Length(Result));
  finally
    S.Free;
  end;
end;

procedure DateiSchreiben(const Datei, Inhalt: string);
var
  S: TFileStream;
  Neben: string;
begin
  Neben := Datei + '.neu';
  S := TFileStream.Create(Neben, fmCreate);
  try
    if Inhalt <> '' then
      S.WriteBuffer(Inhalt[1], Length(Inhalt));
  finally
    S.Free;
  end;
  {$IFDEF MSWINDOWS}
  if FileExists(Datei) and not DeleteFile(Datei) then
    raise Exception.Create('Die Datei ist gesperrt: ' + Datei);
  {$ENDIF}
  if not RenameFile(Neben, Datei) then
    raise Exception.Create('Die Datei konnte nicht gespeichert werden: ' + Datei);
end;

{ TElement }

constructor TElement.Create(AArt: TElementArt; AX, AY, AB, AH: Integer);
begin
  inherited Create;
  Art := AArt;
  X := AX;
  Y := AY;
  B := AB;
  H := AH;
end;

destructor TElement.Destroy;
begin
  FBild.Free;
  inherited Destroy;
end;

procedure TElement.SetBildDaten(const Wert: string);
begin
  FBildDaten := Wert;
  FreeAndNil(FBild);
end;

function TElement.GetBild: TGraphic;
var
  S: TStringStream;
begin
  if (FBild = nil) and (FBildDaten <> '') then
  begin
    FBild := TPicture.Create;
    S := TStringStream.Create(FBildDaten);
    try
      FBild.LoadFromStream(S);
    finally
      S.Free;
    end;
  end;
  if FBild = nil then
    Result := nil
  else
    Result := FBild.Graphic;
end;

function TElement.Kopie: TElement;
var
  J: TJSONObject;
begin
  J := AlsJson;
  try
    Result := AusJson(J);
  finally
    J.Free;
  end;
end;

function TElement.AlsJson: TJSONObject;
begin
  Result := TJSONObject.Create(['art', ARTEN[Art], 'x', X, 'y', Y, 'b', B, 'h', H]);
  case Art of
    eaText:
      begin
        Result.Add('text', Text);
        Result.Add('schrift', Schrift);
        Result.Add('schrift_punkte', SchriftPunkte);
        Result.Add('fett', Fett);
        Result.Add('ausrichtung', SEITEN[Ausrichtung]);
      end;
    eaSymbol:
      Result.Add('symbol', Symbol);
    eaBild:
      begin
        Result.Add('gerastert', Gerastert);
        Result.Add('png', EncodeStringBase64(FBildDaten));
      end;
  end;
end;

class function TElement.AusJson(J: TJSONObject): TElement;
var
  A: TElementArt;
  S: TAlignment;
  Name: string;
  Bekannt: Boolean;
begin
  Name := J.Get('art', '');
  Bekannt := False;
  for A in TElementArt do
    if ARTEN[A] = Name then
    begin
      Bekannt := True;
      Break;
    end;
  if not Bekannt then
    raise Exception.Create('Unbekanntes Element: ' + Name);
  Result := TElement.Create(A, J.Get('x', 0), J.Get('y', 0), J.Get('b', 40), J.Get('h', 40));
  try
    Result.Text := J.Get('text', '');
    Result.Schrift := J.Get('schrift', '');
    Result.SchriftPunkte := EnsureRange(J.Get('schrift_punkte', 0), 0, P15_KOPF_PUNKTE);
    Result.Fett := J.Get('fett', False);
    for S in TAlignment do
      if SEITEN[S] = J.Get('ausrichtung', SEITEN[taLeftJustify]) then
        Result.Ausrichtung := S;
    Result.Symbol := J.Get('symbol', '');
    Result.Gerastert := J.Get('gerastert', False);
    if A = eaBild then
    begin
      Result.BildDaten := DecodeStringBase64(J.Get('png', ''));
      if Result.Bild = nil then  // faellt hier auf statt erst beim Zeichnen
        raise Exception.Create('Ein Bild fehlt in der Datei.');
    end;
  except
    Result.Free;
    raise;
  end;
end;

{ TEtikett }

constructor TEtikett.Create(const AFormat: TEtikettFormat);
begin
  inherited Create;
  Format := AFormat;
  FElemente := TObjectList.Create(True);
end;

destructor TEtikett.Destroy;
begin
  FElemente.Free;
  inherited Destroy;
end;

function TEtikett.GetAnzahl: Integer;
begin
  Result := FElemente.Count;
end;

function TEtikett.GetElement(I: Integer): TElement;
begin
  Result := TElement(FElemente[I]);
end;

function TEtikett.LaengePunkte: Integer;
begin
  Result := Format.LaengeMm * P15_PUNKTE_PRO_MM;
end;

function TEtikett.FeldPunkte: Integer;
begin
  Result := (Format.LaengeMm - Format.StreifenMm) * P15_PUNKTE_PRO_MM;
  if Format.Kopie then
    Result := Result div 2;
end;

function TEtikett.Rand: Integer;
begin
  Result := 8;
  if Format.Kopie and (FeldPunkte >= 160) then
    Result := 24;
end;

procedure TEtikett.Hinzufuegen(E: TElement);
begin
  Einpassen(E);
  FElemente.Add(E);
end;

procedure TEtikett.Loeschen(E: TElement);
begin
  FElemente.Remove(E);
end;

procedure TEtikett.NachVorn(E: TElement);
begin
  FElemente.Move(FElemente.IndexOf(E), FElemente.Count - 1);
end;

function TEtikett.Index(E: TElement): Integer;
begin
  Result := FElemente.IndexOf(E);
end;

procedure TEtikett.Einpassen(E: TElement);
begin
  E.B := EnsureRange(E.B, MIN_PUNKTE, FeldPunkte);
  E.H := EnsureRange(E.H, MIN_PUNKTE, P15_KOPF_PUNKTE);
  E.X := EnsureRange(E.X, 0, FeldPunkte - E.B);
  E.Y := EnsureRange(E.Y, 0, P15_KOPF_PUNKTE - E.H);
end;

procedure TEtikett.FormatSetzen(const AFormat: TEtikettFormat);
var
  I: Integer;
begin
  Format := AFormat;
  for I := 0 to Anzahl - 1 do
    Einpassen(Elemente[I]);
end;

function TEtikett.AlsText: string;
var
  J: TJSONObject;
  L: TJSONArray;
  I, Nr: Integer;
begin
  // Aeltere Programmversionen wuerden diese Angaben uebergehen und falsch drucken.
  Nr := 1;
  if (Format.StreifenMm > 0) or Format.Kopie or Format.Gedreht then
    Nr := STAND;
  L := TJSONArray.Create;
  for I := 0 to Anzahl - 1 do
    L.Add(Elemente[I].AlsJson);
  J := TJSONObject.Create(['typ', KENNUNG, 'stand', Nr,
    'format', FormatAlsJson(Format), 'elemente', L]);
  try
    Result := J.FormatJSON;
  finally
    J.Free;
  end;
end;

procedure TEtikett.AusText(const S: string);
var
  D, F, L: TJSONData;
  Neu: TEtikett;
  Liste: TObjectList;
  I: Integer;
begin
  Neu := nil;
  D := GetJSON(S);
  try
    if not (D is TJSONObject) or (TJSONObject(D).Get('typ', '') <> KENNUNG) then
      raise Exception.Create('Das ist keine Etikettendatei.');
    if TJSONObject(D).Get('stand', 0) > STAND then
      raise Exception.Create('Die Datei stammt aus einer neueren Programmversion.');
    F := TJSONObject(D).Find('format');
    L := TJSONObject(D).Find('elemente');
    if not (F is TJSONObject) or not (L is TJSONArray) then
      raise Exception.Create('Die Etikettendatei ist unvollständig.');
    Neu := TEtikett.Create(FormatAusJson(TJSONObject(F)));
    for I := 0 to L.Count - 1 do
      if L.Items[I] is TJSONObject then
        Neu.Hinzufuegen(TElement.AusJson(TJSONObject(L.Items[I])));
    // Erst jetzt ist alles gelesen: Inhalte tauschen.
    Format := Neu.Format;
    Liste := FElemente;
    FElemente := Neu.FElemente;
    Neu.FElemente := Liste;
  finally
    Neu.Free;
    D.Free;
  end;
end;

end.
