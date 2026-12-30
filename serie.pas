// Serien: aus jeder Zeile einer CSV-Datei wird ein Etikett.
//
// Das offene Etikett ist die Vorlage. Enthaelt ein Text darin Platzhalter wie
// {1} oder {2}, kommen dort die Spalten hinein. Ohne Platzhalter ersetzen die
// Spalten den ersten Text, jede Spalte als eigene Textzeile.
//
// Steht in der ersten Spalte ein Symbolname, wird jedes Etikett neu angeordnet:
// Symbol links, Text rechts. Von der Vorlage bleiben dann Format und Schrift.
//
// Eine Kabelliste aus ProfiCAD wird erkannt. Dann waehlt man, was in den drei
// Textzeilen steht. Hat die Vorlage {1}, {2} oder {3}, kommen sie dorthin.
unit serie;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, LazUTF8, LConvEncoding, Forms, Controls, Graphics, StdCtrls, ExtCtrls,
  CheckLst, Dialogs, p15protokoll, etikett, zeichnen, symbolwahl, kabelliste;

type
  TCsvZeile  = array of string;
  TCsvZeilen = array of TCsvZeile;
  TTexte     = array of string;

  { Ein Symbol aus der ersten Spalte, fertig eingelesen. }
  TSerienSymbol = record
    Name: string;
    Schluessel: string;   // eingebautes Symbol
    Bild: string;         // oder ein Bild als PNG
    Gefunden: Boolean;
  end;

  TFensterSerie = class(TForm)
    BtnAlle: TButton;
    BtnDatei: TButton;
    BtnDrucken: TButton;
    BtnKeine: TButton;
    BtnSchliessen: TButton;
    ChkSymbol: TCheckBox;
    CmbKabel1, CmbKabel2, CmbKabel3: TComboBox;
    DlgCsv: TOpenDialog;
    LblAnzahl: TLabel;
    LblDatei: TLabel;
    LblHinweise: TLabel;
    LblKabel: TLabel;
    LstZeilen: TCheckListBox;
    PbxVorschau: TPaintBox;
    procedure BtnAlleClick(Sender: TObject);
    procedure BtnDateiClick(Sender: TObject);
    procedure ChkSymbolChange(Sender: TObject);
    procedure CmbKabelChange(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure LstZeilenClickCheck(Sender: TObject);
    procedure LstZeilenSelectionChange(Sender: TObject; User: Boolean);
    procedure PbxVorschauPaint(Sender: TObject);
  private
    FVorlage, FSymbolOrdner: string;
    FStueck: Integer;
    FZeilen: TCsvZeilen;
    FBitmap: TBitmap;
    FSymbole: array of TSerienSymbol;  // jedes nur einmal
    FSymbolNr: array of Integer;       // je Zeile, -1 = ohne Symbol
    FKabel: TKabelArray;               // Kabelliste, gleich lang wie FZeilen
    function MitSymbol: Boolean;
    function GetKabelWahl: string;
    procedure SetKabelWahl(const S: string);
    procedure KabelZeilen;
    procedure KabelZeigen;
    procedure SymboleLesen;
    procedure ListeZeigen;
    function Fehlt(I: Integer): Boolean;
    function Etikett(I: Integer): string;
    procedure ZaehlerZeigen;
    procedure VorschauZeigen;
  public
    { Vorlage ist ein Etikett als Text, Stueck die Anzahl je Etikett. Liefert
      die Etiketten zum Drucken oder nil bei Abbruch. }
    function Waehlen(const Vorlage, SymbolOrdner: string; Stueck: Integer): TTexte;
    { Was in den Zeilen der Kabeletiketten steht, zum Merken: "1,2,3". }
    property KabelWahl: string read GetKabelWahl write SetKabelWahl;
  end;

var
  FensterSerie: TFensterSerie;

{ Wandelt die Datei nach UTF-8, auch wenn Excel sie unter Windows schrieb. }
function CsvNachUtf8(const Roh: string): string;
{ Trennzeichen ist das Semikolon oder, wenn keines vorkommt, der Tabulator.
  Leere Zeilen und leere Spalten am Ende fallen weg. }
function CsvLesen(const Text: string): TCsvZeilen;
{ Setzt eine Zeile in die Vorlage ein und liefert das Etikett als Text. }
function SerieEinsetzen(const Vorlage: string; const Zeile: TCsvZeile): string;
{ Sucht das Symbol und liest es ein. }
function SerienSymbolLesen(const Name, Ordner: string; Dateien: TStrings): TSerienSymbol;
{ Ordnet Symbol und Texte (ab der zweiten Spalte) auf dem Format der Vorlage an.
  Auf Kabeletiketten sind alle Zeilen fett. }
function SerieMitSymbol(const Vorlage: string; const Symbol: TSerienSymbol;
  const Zeile: TCsvZeile; Kabel: Boolean = False): string;
{ Verbindungen einer Kabelliste aus ProfiCAD oder nil, wenn es keine ist. }
function KabelLesen(const Zeilen: TCsvZeilen): TKabelArray;
// Bis zu drei Texte untereinander, der erste gross, oder in {1}, {2}, {3} der Vorlage.
function KabelEtikett(const Vorlage: string; const Texte: TCsvZeile): string;

implementation

{$R *.lfm}

function CsvNachUtf8(const Roh: string): string;
begin
  Result := Roh;
  if Copy(Result, 1, 3) = #$EF#$BB#$BF then
    Delete(Result, 1, 3)
  else if (Copy(Result, 1, 2) = #$FF#$FE) or (Copy(Result, 1, 2) = #$FE#$FF) then
    Result := ConvertEncoding(Result, GuessEncoding(Result), EncodingUTF8)
  else if FindInvalidUTF8Codepoint(PChar(Result), Length(Result)) >= 0 then
    Result := CP1252ToUTF8(Result);
end;

function CsvLesen(const Text: string): TCsvZeilen;
var
  Trenner: Char;
  I: Integer;
  Feld: string;
  InAnfuehrung: Boolean;
  Zeile: TCsvZeile;

  procedure FeldFertig;
  begin
    SetLength(Zeile, Length(Zeile) + 1);
    Zeile[High(Zeile)] := Trim(Feld);
    Feld := '';
  end;

  procedure ZeileFertig;
  begin
    FeldFertig;
    while (Length(Zeile) > 0) and (Zeile[High(Zeile)] = '') do
      SetLength(Zeile, Length(Zeile) - 1);
    if Length(Zeile) > 0 then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Zeile;
    end;
    Zeile := nil;
  end;

  // ProfiCAD trennt mit Tabulator und hat Strichpunkte in den Feldern.
  function NurTabulator: Boolean;
  var
    S: string;
  begin
    Result := False;
    for S in Text.Split([#10, #13]) do
      if Trim(S) <> '' then
      begin
        if Pos(#9, S) = 0 then
          Exit(False);
        Result := True;
      end;
  end;

begin
  Result := nil;
  Zeile := nil;
  Feld := '';
  InAnfuehrung := False;
  Trenner := ';';
  if NurTabulator then
    Trenner := #9;
  I := 1;
  while I <= Length(Text) do
  begin
    if InAnfuehrung then
    begin
      if Text[I] <> '"' then
      begin
        if Text[I] <> #13 then
          Feld := Feld + Text[I];
      end
      else if (I < Length(Text)) and (Text[I + 1] = '"') then
      begin
        Feld := Feld + '"';
        Inc(I);
      end
      else
        InAnfuehrung := False;
    end
    else if (Text[I] = '"') and (Trim(Feld) = '') then
    begin
      InAnfuehrung := True;
      Feld := '';
    end
    else if Text[I] = Trenner then
      FeldFertig
    else if Text[I] in [#10, #13] then
    begin
      if (Text[I] = #13) and (I < Length(Text)) and (Text[I + 1] = #10) then
        Inc(I);
      ZeileFertig;
    end
    else
      Feld := Feld + Text[I];
    Inc(I);
  end;
  ZeileFertig;
end;

// Ersetzt {1}, {2} ... durch die Spalten. Fehlt eine Spalte, bleibt es dort leer.
function Ersetzen(const S: string; const Zeile: TCsvZeile; out Gefunden: Boolean): string;
var
  I, Ende, Nr: Integer;
begin
  Result := '';
  Gefunden := False;
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] = '{' then
    begin
      Ende := Pos('}', S, I);
      if (Ende > 0) and TryStrToInt(Copy(S, I + 1, Ende - I - 1), Nr) and (Nr in [1..99]) then
      begin
        Gefunden := True;
        if Nr <= Length(Zeile) then
          Result := Result + Zeile[Nr - 1];
        I := Ende + 1;
        Continue;
      end;
    end;
    Result := Result + S[I];
    Inc(I);
  end;
end;

function SerieEinsetzen(const Vorlage: string; const Zeile: TCsvZeile): string;
var
  E: TEtikett;
  El, Erster: TElement;
  I: Integer;
  S: string;
  Hier, Irgendwo: Boolean;
begin
  E := TEtikett.Create(EtikettFormat('', 30, pmLuecke));
  try
    E.AusText(Vorlage);
    Erster := nil;
    Irgendwo := False;
    for I := 0 to E.Anzahl - 1 do
    begin
      El := E[I];
      if El.Art <> eaText then
        Continue;
      if Erster = nil then
        Erster := El;
      S := Ersetzen(El.Text, Zeile, Hier);
      if Hier then
      begin
        El.Text := S;
        Irgendwo := True;
      end;
    end;
    if not Irgendwo then
    begin
      if Erster = nil then
      begin
        Erster := TElement.Create(eaText, E.Rand, 8, E.FeldPunkte - 2 * E.Rand, P15_KOPF_PUNKTE - 16);
        E.Hinzufuegen(Erster);
      end;
      Erster.Text := string.Join(LineEnding, Zeile);
    end;
    Result := E.AlsText;
  finally
    E.Free;
  end;
end;

function SerienSymbolLesen(const Name, Ordner: string; Dateien: TStrings): TSerienSymbol;
var
  Wahl: TSymbolWahl;
  B, H: Integer;
begin
  Result.Name := Name;
  Result.Schluessel := '';
  Result.Bild := '';
  Result.Gefunden := SymbolFinden(Name, Ordner, Dateien, Wahl);
  if not Result.Gefunden then
    Exit;
  Result.Schluessel := Wahl.Schluessel;
  if Wahl.Datei <> '' then
    try
      Result.Bild := BildEinlesen(Wahl.Datei, B, H);
    except
      Result.Gefunden := False;  // nicht lesbar
    end;
end;

function SerieMitSymbol(const Vorlage: string; const Symbol: TSerienSymbol;
  const Zeile: TCsvZeile; Kabel: Boolean): string;
const
  HOCH = P15_KOPF_PUNKTE - 16;
var
  V, E: TEtikett;
  Muster, El: TElement;
  Texte: TCsvZeile;
  I, Links, Breit, Seite: Integer;

  procedure Text(const S: string; Y, H: Integer; Fett: Boolean);
  begin
    El := TElement.Create(eaText, Links, Y, Breit, H);
    El.Text := S;
    El.Fett := Fett or Kabel;
    if Muster <> nil then
      El.Schrift := Muster.Schrift;
    E.Hinzufuegen(El);
  end;

begin
  E := nil;
  Texte := Copy(Zeile, 1, Length(Zeile));
  V := TEtikett.Create(EtikettFormat('', 30, pmLuecke));
  try
    V.AusText(Vorlage);
    Muster := nil;
    for I := V.Anzahl - 1 downto 0 do
      if V[I].Art = eaText then
        Muster := V[I];
    E := TEtikett.Create(V.Format);
    Links := E.Rand;
    Breit := E.FeldPunkte - 2 * Links;
    if Symbol.Gefunden then
    begin
      Seite := EnsureRange(Breit div 3, 40, 72);
      if Texte = nil then  // nur ein Symbol: gross und in der Mitte
      begin
        Seite := Min(HOCH, Breit);
        Links := (E.FeldPunkte - Seite) div 2;
      end;
      if Symbol.Bild <> '' then
      begin
        El := TElement.Create(eaBild, Links, (P15_KOPF_PUNKTE - Seite) div 2, Seite, Seite);
        El.BildDaten := Symbol.Bild;
      end
      else
      begin
        El := TElement.Create(eaSymbol, Links, (P15_KOPF_PUNKTE - Seite) div 2, Seite, Seite);
        El.Symbol := Symbol.Schluessel;
      end;
      E.Hinzufuegen(El);
      Links := Links + Seite + 8;
      Breit := Breit - Seite - 8;
    end;
    if Length(Texte) = 1 then
      Text(Texte[0], 8, HOCH, True)
    else if (Length(Texte) = 2) and (Texte[0] <> '') then
    begin
      Text(Texte[0], 8, 44, True);
      Text(Texte[1], 54, 34, False);
    end
    else if (Length(Texte) = 3) and Kabel then
    begin
      Text(Texte[0], 4, 34, True);
      Text(Texte[1], 38, 27, True);
      Text(Texte[2], 65, 28, True);
    end
    else if (Length(Texte) = 3) and (Texte[0] <> '') then
    begin
      Text(Texte[0], 6, 38, True);
      Text(Texte[1], 44, 28, True);
      Text(Texte[2], 72, 20, False);
    end
    else if Length(Texte) > 0 then
      Text(Trim(string.Join(LineEnding, Texte)), 8, HOCH, False);
    Result := E.AlsText;
  finally
    E.Free;
    V.Free;
  end;
end;

function KabelLesen(const Zeilen: TCsvZeilen): TKabelArray;
var
  Z: TCsvZeile;
  N: Integer;
begin
  Result := nil;
  N := 0;
  for Z in Zeilen do
    if IstKabelzeile(Z) then
    begin
      Inc(N);
      KabelAnhaengen(Result, Z);
    end;
  // Eine Titelzeile oder einzelne unvollstaendige Zeilen stoeren nicht.
  if N * 2 <= Length(Zeilen) then
    Exit(nil);
  KabelOrdnen(Result);
end;

function KabelEtikett(const Vorlage: string; const Texte: TCsvZeile): string;
var
  V: TEtikett;
  I: Integer;
  S: string;
  Hier: Boolean;
  Zeile: TCsvZeile;
begin
  V := TEtikett.Create(EtikettFormat('', 30, pmLuecke));
  try
    V.AusText(Vorlage);
    for I := 0 to V.Anzahl - 1 do
      if V[I].Art = eaText then
      begin
        Ersetzen(V[I].Text, Texte, Hier);
        if Hier then
          Exit(SerieEinsetzen(Vorlage, Texte));
      end;
  finally
    V.Free;
  end;
  Zeile := [''];  // Spalte fuer das Symbol
  for S in Texte do
    if S <> '' then
      Insert(S, Zeile, Length(Zeile));
  Result := SerieMitSymbol(Vorlage, Default(TSerienSymbol), Zeile, True);
end;

{ TFensterSerie }

procedure TFensterSerie.FormCreate(Sender: TObject);
var
  A: TKabelAngabe;
begin
  for A in TKabelAngabe do
  begin
    CmbKabel1.Items.Add(KABEL_ANGABEN[A]);
    CmbKabel2.Items.Add(KABEL_ANGABEN[A]);
    CmbKabel3.Items.Add(KABEL_ANGABEN[A]);
  end;
  KabelWahl := '';
  KabelZeigen;
end;

function TFensterSerie.GetKabelWahl: string;
begin
  Result := Format('%d,%d,%d', [CmbKabel1.ItemIndex, CmbKabel2.ItemIndex, CmbKabel3.ItemIndex]);
end;

procedure TFensterSerie.SetKabelWahl(const S: string);
var
  Teile: TStringArray;

  function Nr(I: Integer; Vorgabe: TKabelAngabe): Integer;
  begin
    Result := -1;
    if I <= High(Teile) then
      Result := StrToIntDef(Teile[I], -1);
    if not (Result in [0..Ord(High(TKabelAngabe))]) then
      Result := Ord(Vorgabe);
  end;

begin
  Teile := S.Split([',']);
  CmbKabel1.ItemIndex := Nr(0, kaName);
  CmbKabel2.ItemIndex := Nr(1, kaVonNach);
  CmbKabel3.ItemIndex := Nr(2, kaTyp);
end;

function TFensterSerie.MitSymbol: Boolean;
begin
  Result := ChkSymbol.Checked and (FKabel = nil);
end;

{ Fuellt FZeilen mit den gewaehlten Angaben. }
procedure TFensterSerie.KabelZeilen;
var
  I: Integer;
begin
  if FKabel = nil then
    Exit;
  SetLength(FZeilen, Length(FKabel));
  for I := 0 to High(FKabel) do
    FZeilen[I] := [KabelText(FKabel[I], TKabelAngabe(CmbKabel1.ItemIndex)),
      KabelText(FKabel[I], TKabelAngabe(CmbKabel2.ItemIndex)),
      KabelText(FKabel[I], TKabelAngabe(CmbKabel3.ItemIndex))];
end;

procedure TFensterSerie.KabelZeigen;
var
  E: TEtikett;
  Unten: Integer;
begin
  ChkSymbol.Visible := FKabel = nil;
  LblKabel.Visible := FKabel <> nil;
  CmbKabel1.Visible := FKabel <> nil;
  CmbKabel2.Visible := FKabel <> nil;
  CmbKabel3.Visible := FKabel <> nil;
  LblHinweise.Caption := KabelHinweise(FKabel);
  LblHinweise.Hint := LblHinweise.Caption;
  LblHinweise.Visible := LblHinweise.Caption <> '';
  Unten := LblAnzahl.Top - 10;
  if LblHinweise.Visible then
    Unten := LblHinweise.Top - 6;
  LstZeilen.Height := Unten - LstZeilen.Top;
  if DlgCsv.FileName = '' then
    Exit;
  LblDatei.Caption := ExtractFileName(DlgCsv.FileName);
  if FKabel = nil then
    Exit;
  E := TEtikett.Create(EtikettFormat('', 30, pmLuecke));
  try
    E.AusText(FVorlage);
    LblDatei.Caption := LblDatei.Caption + ', Kabelliste, Format ' + E.Format.Name;
  finally
    E.Free;
  end;
end;

procedure TFensterSerie.CmbKabelChange(Sender: TObject);
begin
  if FKabel = nil then
    Exit;
  KabelZeilen;
  VorschauZeigen;  // die Haken in der Liste bleiben
end;

function TFensterSerie.Waehlen(const Vorlage, SymbolOrdner: string; Stueck: Integer): TTexte;
var
  I: Integer;
begin
  FVorlage := Vorlage;
  FSymbolOrdner := SymbolOrdner;
  FStueck := Stueck;
  KabelZeilen;
  KabelZeigen;
  SymboleLesen;
  ListeZeigen;
  Result := nil;
  if ShowModal <> mrOk then
    Exit;
  for I := 0 to High(FZeilen) do
    if LstZeilen.Checked[I] then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Etikett(I);
    end;
end;

{ Liest die Symbole der ersten Spalte, auch wenn sie seit dem letzten Mal
  dazugekommen sind. }
procedure TFensterSerie.SymboleLesen;
var
  Dateien: TStringList;
  I, J: Integer;
  Gesucht: string;
begin
  FSymbole := nil;
  SetLength(FSymbolNr, Length(FZeilen));
  for I := 0 to High(FSymbolNr) do
    FSymbolNr[I] := -1;
  if not MitSymbol or (FZeilen = nil) then
    Exit;
  Screen.Cursor := crHourGlass;
  Dateien := SymbolDateien(FSymbolOrdner);
  try
    for I := 0 to High(FZeilen) do
    begin
      Gesucht := FZeilen[I][0];
      if Gesucht = '' then
        Continue;
      J := High(FSymbole);
      while (J >= 0) and (FSymbole[J].Name <> Gesucht) do
        Dec(J);
      if J < 0 then
      begin
        J := Length(FSymbole);
        SetLength(FSymbole, J + 1);
        FSymbole[J] := SerienSymbolLesen(Gesucht, FSymbolOrdner, Dateien);
      end;
      FSymbolNr[I] := J;
    end;
  finally
    Dateien.Free;
    Screen.Cursor := crDefault;
  end;
end;

function TFensterSerie.Fehlt(I: Integer): Boolean;
begin
  Result := (FSymbolNr[I] >= 0) and not FSymbole[FSymbolNr[I]].Gefunden;
end;

function TFensterSerie.Etikett(I: Integer): string;
var
  Ohne: TSerienSymbol;
begin
  if FKabel <> nil then
    Exit(KabelEtikett(FVorlage, FZeilen[I]));
  if not ChkSymbol.Checked then
    Exit(SerieEinsetzen(FVorlage, FZeilen[I]));
  if FSymbolNr[I] >= 0 then
    Exit(SerieMitSymbol(FVorlage, FSymbole[FSymbolNr[I]], FZeilen[I]));
  Ohne := Default(TSerienSymbol);
  Result := SerieMitSymbol(FVorlage, Ohne, FZeilen[I]);
end;

procedure TFensterSerie.ListeZeigen;
var
  I, Wahl: Integer;
  S: string;
begin
  Wahl := Max(0, LstZeilen.ItemIndex);
  LstZeilen.Items.BeginUpdate;
  try
    LstZeilen.Items.Clear;
    for I := 0 to High(FZeilen) do
    begin
      S := StringReplace(string.Join('  |  ', FZeilen[I]), #10, ' ', [rfReplaceAll]);
      if FKabel <> nil then
      begin
        S := FKabel[I].Name + '  |  ' + KabelText(FKabel[I], kaVonNach) + '  |  ' + FKabel[I].Typ;
        if FKabel[I].Anzahl > 1 then
          S := S + '  |  MEHRFACH';
      end;
      if Fehlt(I) then
        S := 'SYMBOL FEHLT:  ' + S;
      LstZeilen.Items.Add(S);
    end;
  finally
    LstZeilen.Items.EndUpdate;
  end;
  LstZeilen.CheckAll(cbChecked);
  if LstZeilen.Count > 0 then
    LstZeilen.ItemIndex := Min(Wahl, LstZeilen.Count - 1);
  ZaehlerZeigen;
  VorschauZeigen;
end;

procedure TFensterSerie.ChkSymbolChange(Sender: TObject);
begin
  SymboleLesen;
  ListeZeigen;
end;

procedure TFensterSerie.BtnDateiClick(Sender: TObject);
begin
  if not DlgCsv.Execute then
    Exit;
  try
    FZeilen := CsvLesen(CsvNachUtf8(DateiLesen(DlgCsv.FileName)));
  except
    on E: Exception do
    begin
      MessageDlg('Die CSV-Datei konnte nicht gelesen werden.' + LineEnding + E.Message,
        mtError, [mbOK], 0);
      Exit;
    end;
  end;
  LstZeilen.ItemIndex := -1;
  FKabel := KabelLesen(FZeilen);
  KabelZeilen;
  KabelZeigen;
  // Eine Titelzeile, die mit "Symbol" beginnt, schaltet die Symbole ein.
  if (FKabel = nil) and (FZeilen <> nil) and (LowerCase(FZeilen[0][0]) = 'symbol') then
  begin
    Delete(FZeilen, 0, 1);
    ChkSymbol.OnChange := nil;
    ChkSymbol.Checked := True;
    ChkSymbol.OnChange := @ChkSymbolChange;
  end;
  SymboleLesen;
  ListeZeigen;
end;

procedure TFensterSerie.BtnAlleClick(Sender: TObject);
begin
  if Sender = BtnAlle then
    LstZeilen.CheckAll(cbChecked)
  else
    LstZeilen.CheckAll(cbUnchecked);
  ZaehlerZeigen;
end;

procedure TFensterSerie.ZaehlerZeigen;
var
  I, N: Integer;
  S: string;
begin
  N := 0;
  for I := 0 to LstZeilen.Count - 1 do
  begin
    if Fehlt(I) then
      LstZeilen.Checked[I] := False;
    if LstZeilen.Checked[I] then
      Inc(N);
  end;
  S := '';
  for I := 0 to High(FSymbole) do
    if not FSymbole[I].Gefunden then
    begin
      if S <> '' then
        S := S + ', ';
      S := S + FSymbole[I].Name;
    end;
  LblAnzahl.Font.Color := clDefault;
  if FKabel <> nil then
  begin
    LblAnzahl.Caption := Format('%d von %d Etiketten gewählt', [N, LstZeilen.Count]);
    if FStueck > 1 then
      LblAnzahl.Caption := LblAnzahl.Caption + Format(', je %d Stück', [FStueck]);
  end
  else if S <> '' then
  begin
    LblAnzahl.Font.Color := clRed;
    LblAnzahl.Caption := Format('%d von %d gewählt. Kein Symbol mit diesem Namen: %s',
      [N, LstZeilen.Count, S]);
  end
  else if (LstZeilen.Count = 0) and ChkSymbol.Checked then
    LblAnzahl.Caption := 'Jede Zeile der Datei ergibt ein Etikett, zum Beispiel: PV-Modul;Zeile1;Zeile2;'
  else if LstZeilen.Count = 0 then
    LblAnzahl.Caption := 'Jede Zeile der Datei ergibt ein Etikett, zum Beispiel: Zeile1;Zeile2;'
  else if FStueck > 1 then
    LblAnzahl.Caption := Format('%d von %d Etiketten gewählt, je %d Stück',
      [N, LstZeilen.Count, FStueck])
  else
    LblAnzahl.Caption := Format('%d von %d Etiketten gewählt', [N, LstZeilen.Count]);
  BtnDrucken.Enabled := N > 0;
  BtnAlle.Enabled := LstZeilen.Count > 0;
  BtnKeine.Enabled := LstZeilen.Count > 0;
end;

procedure TFensterSerie.VorschauZeigen;
begin
  FreeAndNil(FBitmap);
  if (LstZeilen.ItemIndex >= 0) and (LstZeilen.ItemIndex <= High(FZeilen)) then
    FBitmap := EtikettAlsBitmap(Etikett(LstZeilen.ItemIndex));
  PbxVorschau.Invalidate;
end;

procedure TFensterSerie.LstZeilenClickCheck(Sender: TObject);
begin
  ZaehlerZeigen;
end;

procedure TFensterSerie.LstZeilenSelectionChange(Sender: TObject; User: Boolean);
begin
  if User then
    VorschauZeigen;
end;

procedure TFensterSerie.PbxVorschauPaint(Sender: TObject);
begin
  VorschauMalen(PbxVorschau.Canvas, PbxVorschau.ClientRect, FBitmap);
end;

procedure TFensterSerie.FormDestroy(Sender: TObject);
begin
  FBitmap.Free;
end;

end.
