{ Suchen und Drucken ueber Bluetooth, in einem eigenen Thread, damit das
  Fenster bedienbar bleibt.

  Nur diese Unit kennt die Bluetooth-Bibliothek (SimpleBLE). Soll spaeter eine
  andere verwendet werden, muss nur diese Datei ersetzt werden. }
unit p15drucker;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, syncobjs, p15protokoll, SimpleDelphiBLE;

type
  TP15Meldung = procedure(const Text: string) of object;
  TP15Ende    = procedure(Sender: TObject; const Fehler: string) of object;

  { Gemeinsame Grundlage: Protokoll und Ende im Hauptthread melden. }
  TP15Thread = class(TThread)
  private
    FText: string;
    FFehler: string;
    FOnMeldung: TP15Meldung;
    FOnEnde: TP15Ende;
    procedure MeldungZeigen;
    procedure EndeZeigen;
  protected
    procedure Melden(const Text: string);
    procedure Arbeiten; virtual; abstract;
    procedure Execute; override;
  public
    constructor Create(AOnMeldung: TP15Meldung; AOnEnde: TP15Ende);
  end;

  TP15Suche = class(TP15Thread)
  private
    FGefunden: array of TBlePeripheral;
  protected
    procedure Arbeiten; override;
  public
    function Anzahl: Integer;
    function Geraet(I: Integer): TBlePeripheral;
  end;

  TP15Auftraege = array of TBytes;

  { Druckt alle Auftraege der Reihe nach, jeden so oft wie Exemplare. }
  TP15Druck = class(TP15Thread)
  private
    FGeraet: TBlePeripheral;
    FAuftraege: TP15Auftraege;
    FDaten: TBytes;         // der laufende Auftrag
    FExemplare: Integer;
    FBestaetigt: Integer;   // gedruckte Etiketten insgesamt
    FAnhalten: LongInt;
    FSperre: TCriticalSection;
    FSignal: TEvent;
    FGuthaben: Integer;
    FFertig: Boolean;
    FStoerung: TP15Antwort;
    FEmpfang: string;
    procedure Empfangen(Sender: TBlePeripheral; const Dienst, Merkmal: UnicodeString;
      const Daten: TBytes);
    function Kann(const Merkmal: string; out OhneAntwort: Boolean): Boolean;
    procedure EmpfangMelden;
    procedure StoerungPruefen;
    function PaketFrei: Boolean;
    procedure Senden(OhneAntwort: Boolean);
    procedure FertigAbwarten;
  protected
    procedure Arbeiten; override;
  public
    constructor Create(AGeraet: TBlePeripheral; const AAuftraege: TP15Auftraege; AExemplare: Integer;
      AOnMeldung: TP15Meldung; AOnEnde: TP15Ende);
    destructor Destroy; override;
    { Druckt das laufende Etikett noch fertig und hoert dann auf. }
    procedure Anhalten;
    { So viele Exemplare des Auftrags I hat der Drucker bestaetigt. }
    function Gedruckt(I: Integer): Integer;
  end;

function P15Name(Geraet: TBlePeripheral): string;
function P15IstDrucker(Geraet: TBlePeripheral): Boolean;

implementation

const
  SUCHZEIT_MS       = 6000;
  GUTHABEN_START_MS = 3000;
  GUTHABEN_WART_MS  = 1000;
  FERTIG_WART_MS    = 20000;

function P15Name(Geraet: TBlePeripheral): string;
begin
  Result := UTF8Encode(Geraet.Identifier);
end;

function P15IstDrucker(Geraet: TBlePeripheral): Boolean;
begin
  Result := Pos('P15', UpperCase(P15Name(Geraet))) = 1;
end;

{ TP15Thread }

constructor TP15Thread.Create(AOnMeldung: TP15Meldung; AOnEnde: TP15Ende);
begin
  FOnMeldung := AOnMeldung;
  FOnEnde := AOnEnde;
  inherited Create(True);
end;

procedure TP15Thread.MeldungZeigen;
begin
  if Assigned(FOnMeldung) then
    FOnMeldung(FText);
end;

procedure TP15Thread.EndeZeigen;
begin
  if Assigned(FOnEnde) then
    FOnEnde(Self, FFehler);
end;

procedure TP15Thread.Melden(const Text: string);
begin
  FText := Text;
  Synchronize(@MeldungZeigen);
end;

procedure TP15Thread.Execute;
begin
  try
    Arbeiten;
  except
    on E: EBleLibraryNotFound do
      FFehler := 'Die Bluetooth-Bibliothek wurde nicht gefunden. ' + E.Message;
    on E: Exception do
      FFehler := E.Message;
  end;
  Synchronize(@EndeZeigen);
end;

{ TP15Suche }

function TP15Suche.Anzahl: Integer;
begin
  Result := Length(FGefunden);
end;

function TP15Suche.Geraet(I: Integer): TBlePeripheral;
begin
  Result := FGefunden[I];
end;

procedure TP15Suche.Arbeiten;
var
  Adapter: TBleAdapter;
  G: TBlePeripheral;
  Vorhanden: Boolean;
  Durchgang: Integer;
begin
  Vorhanden := False;
  for Adapter in TBleAdapter.GetAdapters do
  begin
    Vorhanden := True;
    Melden('Suche mit ' + UTF8Encode(Adapter.Identifier) + ' ...');
    Adapter.ScanFor(SUCHZEIT_MS);
    // Zuerst die P15-Drucker, danach alle anderen Geraete mit Namen.
    for Durchgang := 0 to 1 do
      for G in Adapter.ScanGetResults do
        if (P15Name(G) <> '') and (P15IstDrucker(G) = (Durchgang = 0)) then
        begin
          SetLength(FGefunden, Length(FGefunden) + 1);
          FGefunden[High(FGefunden)] := G;
        end;
  end;
  if not Vorhanden then
    raise Exception.Create('Kein Bluetooth gefunden. Ist Bluetooth eingeschaltet und erlaubt?');
end;

{ TP15Druck }

constructor TP15Druck.Create(AGeraet: TBlePeripheral; const AAuftraege: TP15Auftraege; AExemplare: Integer;
  AOnMeldung: TP15Meldung; AOnEnde: TP15Ende);
begin
  FGeraet := AGeraet;
  FAuftraege := AAuftraege;
  FExemplare := AExemplare;
  FSperre := TCriticalSection.Create;
  FSignal := TEvent.Create(nil, False, False, '');
  inherited Create(AOnMeldung, AOnEnde);
end;

destructor TP15Druck.Destroy;
begin
  inherited Destroy;  // wartet auf das Ende des Threads
  FSignal.Free;
  FSperre.Free;
end;

procedure TP15Druck.Anhalten;
begin
  InterlockedExchange(FAnhalten, 1);
end;

function TP15Druck.Gedruckt(I: Integer): Integer;
begin
  Result := EnsureRange(FBestaetigt - I * FExemplare, 0, FExemplare);
end;

{ Laeuft im Ereignis-Thread der Bibliothek. }
procedure TP15Druck.Empfangen(Sender: TBlePeripheral; const Dienst, Merkmal: UnicodeString;
  const Daten: TBytes);
var
  Antwort: TP15Antwort;
  Guthaben: Integer;
begin
  Antwort := P15Deuten(Daten, Guthaben);
  FSperre.Enter;
  try
    case Antwort of
      paGuthaben: Inc(FGuthaben, Guthaben);
      paFertig:   FFertig := True;
      paKeinPapier, paDeckelOffen, paZuHeiss: FStoerung := Antwort;
    end;
    if Antwort <> paGuthaben then
      FEmpfang := FEmpfang + ' [' + P15Hex(Daten) + ']';
  finally
    FSperre.Leave;
  end;
  FSignal.SetEvent;
end;

procedure TP15Druck.EmpfangMelden;
var
  S: string;
begin
  FSperre.Enter;
  S := FEmpfang;
  FEmpfang := '';
  FSperre.Leave;
  if S <> '' then
    Melden('Antwort vom Drucker:' + S);
end;

procedure TP15Druck.StoerungPruefen;
var
  S: TP15Antwort;
begin
  FSperre.Enter;
  S := FStoerung;
  FSperre.Leave;
  case S of
    paKeinPapier:  raise Exception.Create('Der Drucker meldet: kein Band eingelegt.');
    paDeckelOffen: raise Exception.Create('Der Drucker meldet: Deckel offen.');
    paZuHeiss:     raise Exception.Create('Der Drucker meldet: Druckkopf zu heiss.');
  end;
end;

function TP15Druck.Kann(const Merkmal: string; out OhneAntwort: Boolean): Boolean;
var
  D: TBleService;
  M: TBleCharacteristic;
begin
  Result := False;
  OhneAntwort := False;
  for D in FGeraet.Services do
    if SameText(UTF8Encode(D.Uuid), P15_DIENST) then
      for M in D.Characteristics do
        if SameText(UTF8Encode(M.Uuid), Merkmal) then
        begin
          OhneAntwort := M.CanWriteCommand;
          Exit(True);
        end;
end;

{ Wartet, bis der Drucker ein weiteres Paket annimmt. Kommt eine Sekunde lang
  keine Freigabe, wird trotzdem gesendet. So macht es auch die Original-App. }
function TP15Druck.PaketFrei: Boolean;
var
  Beginn: QWord;
begin
  Beginn := GetTickCount64;
  repeat
    FSperre.Enter;
    Result := FGuthaben > 0;
    if Result then
      Dec(FGuthaben);
    FSperre.Leave;
    if Result then
      Exit;
    StoerungPruefen;
    FSignal.WaitFor(50);
  until Terminated or (GetTickCount64 - Beginn >= GUTHABEN_WART_MS);
end;

procedure TP15Druck.Senden(OhneAntwort: Boolean);
var
  Position, OhneFreigabe: Integer;
  Paket: TBytes;
begin
  Position := 0;
  OhneFreigabe := 0;
  while Position < Length(FDaten) do
  begin
    if not PaketFrei then
      Inc(OhneFreigabe);
    if Terminated then
      raise Exception.Create('Abgebrochen.');
    StoerungPruefen;
    Paket := Copy(FDaten, Position, P15_PAKET);
    if OhneAntwort then
      FGeraet.WriteCommand(P15_DIENST, P15_SCHREIBEN, Paket)
    else
      FGeraet.WriteRequest(P15_DIENST, P15_SCHREIBEN, Paket);
    Inc(Position, Length(Paket));
    Sleep(P15_TAKT_MS);
  end;
  if OhneFreigabe > 0 then
    Melden(Format('%d Pakete ohne Freigabe des Druckers gesendet.', [OhneFreigabe]));
end;

procedure TP15Druck.FertigAbwarten;
var
  Fertig: Boolean;
  Beginn: QWord;
begin
  Beginn := GetTickCount64;
  repeat
    FSignal.WaitFor(100);
    StoerungPruefen;
    FSperre.Enter;
    Fertig := FFertig;
    FSperre.Leave;
  until Fertig or Terminated or not FGeraet.IsConnected
    or (GetTickCount64 - Beginn >= FERTIG_WART_MS);
  if not Fertig then
    raise Exception.Create('Alles gesendet, aber der Drucker hat den Druck nicht bestätigt.');
end;

procedure TP15Druck.Arbeiten;
var
  OhneAntwort, Egal: Boolean;
  Beginn: QWord;
  I, N: Integer;
begin
  Melden('Verbinde mit ' + P15Name(FGeraet) + ' ...');
  FGeraet.Connect;
  try
    if not Kann(P15_SCHREIBEN, OhneAntwort) then
      raise Exception.Create('Dieses Gerät ist kein P15-Drucker.');
    if Kann(P15_ANTWORT, Egal) then
      FGeraet.Notify(P15_DIENST, P15_ANTWORT, @Empfangen);
    if Kann(P15_FLUSS, Egal) then
      FGeraet.Notify(P15_DIENST, P15_FLUSS, @Empfangen);

    // Kurz nach dem Verbinden nennt der Drucker sein erstes Guthaben.
    Beginn := GetTickCount64;
    while (InterlockedExchangeAdd(FGuthaben, 0) = 0) and not Terminated
      and (GetTickCount64 - Beginn < GUTHABEN_START_MS) do
      FSignal.WaitFor(50);
    Melden(Format('Verbunden, Startguthaben %d.', [InterlockedExchangeAdd(FGuthaben, 0)]));

    N := Length(FAuftraege) * FExemplare;
    for I := 1 to N do
    begin
      if InterlockedExchangeAdd(FAnhalten, 0) <> 0 then
      begin
        Melden(Format('Angehalten nach %d von %d Etiketten.', [I - 1, N]));
        Exit;
      end;
      if N > 1 then
        Melden(Format('Etikett %d von %d ...', [I, N]));
      FDaten := FAuftraege[(I - 1) div FExemplare];
      // Fruehere Bestaetigungen gehoeren nicht zu diesem Etikett.
      FSperre.Enter;
      FFertig := False;
      FSperre.Leave;
      Senden(OhneAntwort);
      FertigAbwarten;
      Inc(FBestaetigt);
    end;
    Melden('Gedruckt.');
  finally
    EmpfangMelden;
    try
      if FGeraet.IsConnected then
        FGeraet.Disconnect;
    except
      on E: Exception do
        Melden('Trennen: ' + E.Message);
    end;
  end;
end;

{ Die Bibliothek liegt neben dem Programm oder im Unterordner simpleble/lib. }
procedure BibliothekSuchen;
const
  {$IF DEFINED(DARWIN)}
  DATEI = 'libsimplecble.dylib';
  UNTER = {$IFDEF CPUAARCH64}'macos-arm64'{$ELSE}'macos-x64'{$ENDIF};
  {$ELSEIF DEFINED(MSWINDOWS)}
  DATEI = 'simplecble.dll';
  UNTER = {$IFDEF WIN64}'win64'{$ELSE}'win32'{$ENDIF};
  {$ELSE}
  DATEI = 'libsimplecble.so';
  UNTER = {$IFDEF CPUAARCH64}'linux-arm64'{$ELSE}'linux-x64'{$ENDIF};
  {$ENDIF}
var
  Ordner, Kandidat: string;
begin
  Ordner := ExtractFilePath(ParamStr(0));
  if FileExists(Ordner + DATEI) then
    Kandidat := Ordner + DATEI
  else
    Kandidat := Ordner + 'simpleble' + PathDelim + 'lib' + PathDelim + UNTER + PathDelim + DATEI;
  if FileExists(Kandidat) then
    TSimpleDelphiBLE.LibraryPath := UTF8Decode(Kandidat);
end;

initialization
  BibliothekSuchen;
  // Meldungen des Druckers sollen auch ankommen, wenn das Fenster beschaeftigt ist.
  TSimpleDelphiBLE.EventDelivery := edEventThread;
end.
