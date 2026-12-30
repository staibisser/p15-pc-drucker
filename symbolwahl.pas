{ Fenster zum Aussuchen eines Symbols: die eingebauten und alle PNG- und
  SVG-Dateien aus dem Ordner "Symbole" samt Unterordnern. }
unit symbolwahl;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Math, LazUTF8, LazFileUtils, FileUtil, LCLIntf, LCLType, Forms, Controls,
  Graphics, StdCtrls, Grids, Dialogs, symbole, zeichnen;

type
  TSymbolWahl = record
    Schluessel: string;   // eingebautes Symbol
    Datei: string;        // oder eine Datei
  end;

  TFensterSymbole = class(TForm)
    BtnAktualisieren: TButton;
    BtnEinfuegen: TButton;
    BtnSchliessen: TButton;
    BtnZeigen: TButton;
    EdtSuche: TEdit;
    GrdSymbole: TDrawGrid;
    LblOrdner: TLabel;
    LblSuche: TLabel;
    procedure BtnAktualisierenClick(Sender: TObject);
    procedure BtnZeigenClick(Sender: TObject);
    procedure EdtSucheChange(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormResize(Sender: TObject);
    procedure GrdSymboleDblClick(Sender: TObject);
    procedure GrdSymboleDrawCell(Sender: TObject; ACol, ARow: Integer; ARect: TRect;
      AState: TGridDrawState);
    procedure GrdSymboleSelectCell(Sender: TObject; ACol, ARow: Integer; var CanSelect: Boolean);
  private
    FOrdner: string;
    FDateien: TStringList;        // vollstaendige Pfade, Objects = kleines Bild
    FSichtbar: array of Integer;  // < 0: eingebautes Symbol -1, -2 ...; sonst Datei
    procedure DateienSuchen;
    procedure BilderFreigeben;
    procedure Auflisten;
    procedure Anordnen;
    function Titel(I: Integer): string;
    function Bild(I: Integer): TBitmap;
    function Stelle(ACol, ARow: Integer): Integer;
  public
    function Waehlen(const Ordner: string; out Wahl: TSymbolWahl): Boolean;
  end;

var
  FensterSymbole: TFensterSymbole;

{ Alle PNG- und SVG-Dateien aus dem Ordner und seinen Unterordnern. }
function SymbolDateien(const Ordner: string): TStringList;
{ Sucht ein Symbol nach seinem Namen, wie er im Symbolfenster steht. Gross und
  klein, Umlaute, Leerzeichen und Endung spielen keine Rolle. Eigene Dateien
  gehen vor, der Unterordner darf davorstehen. }
function SymbolFinden(const Name, Ordner: string; Dateien: TStrings; out Wahl: TSymbolWahl): Boolean;

implementation

{$R *.lfm}

const
  SEITE  = 56;
  MAX_DATEIEN = 20000;

function SymbolDateien(const Ordner: string): TStringList;
begin
  if DirectoryExists(Ordner) then
    Result := FindAllFiles(Ordner, '*.svg;*.png', True)
  else
    Result := TStringList.Create;
  Result.Sort;
  while Result.Count > MAX_DATEIEN do
    Result.Delete(Result.Count - 1);
end;

function Vergleichsname(const S: string): string;
const
  // Der Mac legt Umlaute in Dateinamen auch zerlegt ab: a und Punkte getrennt.
  PUNKTE = #$CC#$88;
  TAUSCH: array[0..10, 0..1] of string = (('a' + PUNKTE, 'ae'), ('o' + PUNKTE, 'oe'),
    ('u' + PUNKTE, 'ue'), ('ä', 'ae'), ('ö', 'oe'), ('ü', 'ue'), ('ß', 'ss'),
    (' ', '-'), ('_', '-'), ('\', '/'), ('--', '-'));
var
  I: Integer;
begin
  Result := UTF8LowerCase(Trim(S));
  if (ExtractFileExt(Result) = '.svg') or (ExtractFileExt(Result) = '.png') then
    Result := ChangeFileExt(Result, '');
  for I := 0 to High(TAUSCH) do
    Result := StringReplace(Result, TAUSCH[I, 0], TAUSCH[I, 1], [rfReplaceAll]);
end;

function SymbolFinden(const Name, Ordner: string; Dateien: TStrings; out Wahl: TSymbolWahl): Boolean;
var
  I: Integer;
  N: string;
begin
  Wahl.Schluessel := '';
  Wahl.Datei := '';
  N := Vergleichsname(Name);
  Result := N <> '';
  if not Result then
    Exit;
  for I := 0 to Dateien.Count - 1 do
    if (Vergleichsname(ExtractFileName(Dateien[I])) = N)
      or (Vergleichsname(CreateRelativePath(Dateien[I], Ordner)) = N) then
    begin
      Wahl.Datei := Dateien[I];
      Exit;
    end;
  for I := 0 to High(SYMBOLE_LISTE) do
    if Vergleichsname(SYMBOLE_LISTE[I].Name) = N then
    begin
      Wahl.Schluessel := SYMBOLE_LISTE[I].Schluessel;
      Exit;
    end;
  Result := False;
end;

function TFensterSymbole.Waehlen(const Ordner: string; out Wahl: TSymbolWahl): Boolean;
var
  I: Integer;
begin
  Wahl.Schluessel := '';
  Wahl.Datei := '';
  FOrdner := Ordner;
  DateienSuchen;
  Auflisten;
  ActiveControl := EdtSuche;
  Result := ShowModal = mrOk;
  I := Stelle(GrdSymbole.Col, GrdSymbole.Row);
  Result := Result and (I >= 0);
  if not Result then
    Exit;
  I := FSichtbar[I];
  if I < 0 then
    Wahl.Schluessel := SYMBOLE_LISTE[-I - 1].Schluessel
  else
    Wahl.Datei := FDateien[I];
end;

procedure TFensterSymbole.BilderFreigeben;
var
  I: Integer;
begin
  if FDateien <> nil then
    for I := 0 to FDateien.Count - 1 do
      FDateien.Objects[I].Free;
  FreeAndNil(FDateien);
end;

procedure TFensterSymbole.DateienSuchen;
var
  Neu: TStringList;
begin
  Screen.Cursor := crHourGlass;
  try
    Neu := SymbolDateien(FOrdner);
    BilderFreigeben;
    FDateien := Neu;
  finally
    Screen.Cursor := crDefault;
  end;
end;

function TFensterSymbole.Titel(I: Integer): string;
begin
  if I < 0 then
    Result := SYMBOLE_LISTE[-I - 1].Name
  else
    Result := ExtractFileNameOnly(FDateien[I]);
end;

procedure TFensterSymbole.Auflisten;
var
  I: Integer;
  Suche: string;

  procedure Pruefen(Nr: Integer; const Text: string);
  begin
    if (Suche <> '') and (Pos(Suche, UTF8LowerCase(Text)) = 0) then
      Exit;
    SetLength(FSichtbar, Length(FSichtbar) + 1);
    FSichtbar[High(FSichtbar)] := Nr;
  end;

begin
  Suche := UTF8LowerCase(Trim(EdtSuche.Text));
  FSichtbar := nil;
  for I := 0 to High(SYMBOLE_LISTE) do
    Pruefen(-I - 1, SYMBOLE_LISTE[I].Name);
  for I := 0 to FDateien.Count - 1 do
    // Auch der Unterordner zaehlt bei der Suche
    Pruefen(I, CreateRelativePath(FDateien[I], FOrdner));
  if FDateien.Count = 0 then
    LblOrdner.Caption := 'Eigene Symbole: PNG- oder SVG-Dateien in den Ordner "Symbole" legen.'
  else
    LblOrdner.Caption := Format('%d eigene Symbole im Ordner "Symbole"', [FDateien.Count]);
  LblOrdner.Hint := FOrdner;
  Anordnen;
  if Length(FSichtbar) > 0 then
  begin
    GrdSymbole.Col := 0;
    GrdSymbole.Row := 0;
  end;
  BtnEinfuegen.Enabled := Length(FSichtbar) > 0;
end;

procedure TFensterSymbole.Anordnen;
begin
  GrdSymbole.ColCount := Max(1, (GrdSymbole.Width - 28) div GrdSymbole.DefaultColWidth);
  GrdSymbole.RowCount := Max(1, (Length(FSichtbar) + GrdSymbole.ColCount - 1) div GrdSymbole.ColCount);
  GrdSymbole.Invalidate;
end;

function TFensterSymbole.Stelle(ACol, ARow: Integer): Integer;
begin
  Result := ARow * GrdSymbole.ColCount + ACol;
  if (ACol < 0) or (ARow < 0) or (Result > High(FSichtbar)) then
    Result := -1;
end;

{ Die kleinen Bilder entstehen erst, wenn sie sichtbar werden. }
function TFensterSymbole.Bild(I: Integer): TBitmap;
begin
  if FDateien.Objects[I] = nil then
    try
      FDateien.Objects[I] := KleinesBild(FDateien[I], SEITE);
    except
      FDateien.Objects[I] := TBitmap.Create;  // leer: nicht lesbar
    end;
  Result := TBitmap(FDateien.Objects[I]);
end;

procedure TFensterSymbole.GrdSymboleDrawCell(Sender: TObject; ACol, ARow: Integer; ARect: TRect;
  AState: TGridDrawState);
var
  I, X: Integer;
  C: TCanvas;
  B: TBitmap;
  S: string;
begin
  C := GrdSymbole.Canvas;
  I := Stelle(ACol, ARow);
  C.Brush.Style := bsSolid;
  C.Brush.Color := clWhite;
  if (I >= 0) and (gdSelected in AState) then
    C.Brush.Color := TColor($00F5DFC8);
  C.FillRect(ARect);
  if I < 0 then
    Exit;
  I := FSichtbar[I];
  X := ARect.Left + (ARect.Right - ARect.Left - SEITE) div 2;
  if I < 0 then
    SymbolZeichnen(C, Bounds(X, ARect.Top + 8, SEITE, SEITE), SYMBOLE_LISTE[-I - 1].Schluessel)
  else
  begin
    B := Bild(I);
    if B.Width > 0 then
      C.Draw(X + (SEITE - B.Width) div 2, ARect.Top + 8 + (SEITE - B.Height) div 2, B)
    else
    begin
      C.Pen.Color := clSilver;
      C.Line(X, ARect.Top + 8, X + SEITE, ARect.Top + 8 + SEITE);
      C.Line(X, ARect.Top + 8 + SEITE, X + SEITE, ARect.Top + 8);
    end;
  end;
  C.Brush.Style := bsClear;
  C.Font.Color := clBlack;
  S := Titel(I);
  if C.TextWidth(S) > ARect.Right - ARect.Left - 8 then
  begin
    while (S <> '') and (C.TextWidth(S + '...') > ARect.Right - ARect.Left - 8) do
      UTF8Delete(S, UTF8Length(S), 1);
    S := S + '...';
  end;
  C.TextOut(ARect.Left + (ARect.Right - ARect.Left - C.TextWidth(S)) div 2, ARect.Top + SEITE + 14, S);
end;

procedure TFensterSymbole.GrdSymboleSelectCell(Sender: TObject; ACol, ARow: Integer;
  var CanSelect: Boolean);
begin
  CanSelect := Stelle(ACol, ARow) >= 0;
  if CanSelect then
    LblOrdner.Caption := 'Name für CSV-Serien: ' + Titel(FSichtbar[Stelle(ACol, ARow)]);
end;

procedure TFensterSymbole.GrdSymboleDblClick(Sender: TObject);
begin
  if Stelle(GrdSymbole.Col, GrdSymbole.Row) >= 0 then
    ModalResult := mrOk;
end;

procedure TFensterSymbole.EdtSucheChange(Sender: TObject);
begin
  if FDateien <> nil then
    Auflisten;
end;

procedure TFensterSymbole.FormResize(Sender: TObject);
begin
  if FDateien <> nil then
    Anordnen;
end;

procedure TFensterSymbole.BtnAktualisierenClick(Sender: TObject);
begin
  DateienSuchen;
  Auflisten;
end;

procedure TFensterSymbole.BtnZeigenClick(Sender: TObject);
begin
  if not ForceDirectories(FOrdner) or not OpenDocument(FOrdner) then
    MessageDlg('Der Ordner konnte nicht geöffnet werden:' + LineEnding + FOrdner, mtError, [mbOK], 0);
end;

procedure TFensterSymbole.FormDestroy(Sender: TObject);
begin
  BilderFreigeben;
end;

end.
