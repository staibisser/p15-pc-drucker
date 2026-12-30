{ Das Archiv der gedruckten Etiketten: Ablage auf der Platte und Fenster.

  Jedes Etikett ist eine eigene Datei, benannt nach seinem Inhalt. Wird
  dasselbe Etikett nochmals gedruckt, zaehlt der vorhandene Eintrag weiter. }
unit archiv;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, DateUtils, md5, LazUTF8, Forms, Controls, Graphics, StdCtrls,
  ExtCtrls, Dialogs, LCLType, fpjson, jsonparser, p15protokoll, etikett, zeichnen;

type
  TArchivEintrag = record
    Datei: string;
    Gedruckt: TDateTime;
    Anzahl: Integer;     // insgesamt gedruckte Stuecke
    Titel: string;       // die Texte des Etiketts
    FormatName: string;
  end;
  TArchivEintraege = array of TArchivEintrag;

  TFensterArchiv = class(TForm)
    BtnLoeschen: TButton;
    BtnOeffnen: TButton;
    BtnSchliessen: TButton;
    EdtSuche: TEdit;
    LblAngaben: TLabel;
    LblSuche: TLabel;
    LstEintraege: TListBox;
    PbxVorschau: TPaintBox;
    procedure BtnLoeschenClick(Sender: TObject);
    procedure EdtSucheChange(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure LstEintraegeDblClick(Sender: TObject);
    procedure LstEintraegeSelectionChange(Sender: TObject; User: Boolean);
    procedure PbxVorschauPaint(Sender: TObject);
  private
    FAlle: TArchivEintraege;
    FSichtbar: array of Integer;  // Zeile der Liste -> Stelle in FAlle
    FBitmap: TBitmap;
    FText: string;                // das gewaehlte Etikett
    procedure Auflisten;
    procedure Zeigen;
  public
    { Liefert das gewaehlte Etikett als Text oder '' bei Abbruch. }
    function Waehlen(const Ordner: string): string;
  end;

var
  FensterArchiv: TFensterArchiv;

{ EtikettText kommt aus TEtikett.AlsText. }
procedure ArchivAblegen(const Ordner, EtikettText: string; Anzahl: Integer; Zeit: TDateTime);
{ Neueste zuerst. Unlesbare Dateien werden uebergangen. }
function ArchivLesen(const Ordner: string): TArchivEintraege;
function ArchivEtikett(const Datei: string): string;
{ Zieht Eintraege aus einem frueheren Archivordner um. }
procedure ArchivUmziehen(const Alt, Neu: string);

implementation

{$R *.lfm}

const
  KENNUNG = 'p15-archiv';
  ENDUNG  = '.json';

function Objekt(const Datei: string): TJSONObject;
var
  D: TJSONData;
begin
  D := GetJSON(DateiLesen(Datei));
  if not (D is TJSONObject) or (TJSONObject(D).Get('typ', '') <> KENNUNG)
    or not (TJSONObject(D).Find('etikett') is TJSONObject) then
  begin
    D.Free;
    raise Exception.Create('Das ist kein Eintrag des Archivs.');
  end;
  Result := TJSONObject(D);
end;

procedure ArchivAblegen(const Ordner, EtikettText: string; Anzahl: Integer; Zeit: TDateTime);
var
  J: TJSONObject;
  Datei: string;
begin
  if not ForceDirectories(Ordner) then
    raise Exception.Create('Der Archivordner konnte nicht angelegt werden: ' + Ordner);
  Datei := IncludeTrailingPathDelimiter(Ordner) + MD5Print(MD5String(EtikettText)) + ENDUNG;
  if FileExists(Datei) then
    try
      J := Objekt(Datei);
      try
        Inc(Anzahl, J.Get('anzahl', 0));
      finally
        J.Free;
      end;
    except
      // Ein beschaedigter Eintrag wird durch den neuen ersetzt.
    end;
  J := TJSONObject.Create(['typ', KENNUNG, 'gedruckt', DateToISO8601(Zeit, False),
    'anzahl', Anzahl, 'etikett', GetJSON(EtikettText)]);
  try
    DateiSchreiben(Datei, J.FormatJSON);
  finally
    J.Free;
  end;
end;

{ Alle Texte des Etiketts in einer Zeile. }
function TitelAus(J: TJSONObject): string;
var
  L: TJSONData;
  I: Integer;
  T: string;
begin
  Result := '';
  L := J.Find('elemente');
  if L is TJSONArray then
    for I := 0 to L.Count - 1 do
      if L.Items[I] is TJSONObject then
      begin
        T := TJSONObject(L.Items[I]).Get('text', '');
        T := StringReplace(StringReplace(T, #13, '', [rfReplaceAll]), #10, ' ', [rfReplaceAll]);
        T := Trim(T);
        if T <> '' then
        begin
          if Result <> '' then
            Result := Result + ' | ';
          Result := Result + T;
        end;
      end;
  if Result = '' then
    Result := '(ohne Text)';
end;

function ArchivLesen(const Ordner: string): TArchivEintraege;
var
  R: TSearchRec;
  J, E: TJSONObject;
  F: TJSONData;
  Pfad: string;
  Neu: TArchivEintrag;
  I, N: Integer;
begin
  Result := nil;
  N := 0;
  Pfad := IncludeTrailingPathDelimiter(Ordner);
  if FindFirst(Pfad + '*' + ENDUNG, faAnyFile, R) = 0 then
  try
    repeat
      try
        J := Objekt(Pfad + R.Name);
        try
          E := TJSONObject(J.Find('etikett'));
          Neu.Datei := Pfad + R.Name;
          Neu.Gedruckt := ISO8601ToDateDef(J.Get('gedruckt', ''), 0, False);
          Neu.Anzahl := J.Get('anzahl', 1);
          Neu.Titel := TitelAus(E);
          Neu.FormatName := '';
          F := E.Find('format');
          if F is TJSONObject then
            Neu.FormatName := TJSONObject(F).Get('name', '');
        finally
          J.Free;
        end;
      except
        Continue;
      end;
      // Nach Zeit einsortieren
      SetLength(Result, N + 1);
      I := N;
      while (I > 0) and (Result[I - 1].Gedruckt < Neu.Gedruckt) do
      begin
        Result[I] := Result[I - 1];
        Dec(I);
      end;
      Result[I] := Neu;
      Inc(N);
    until FindNext(R) <> 0;
  finally
    FindClose(R);
  end;
end;

function ArchivEtikett(const Datei: string): string;
var
  J: TJSONObject;
begin
  J := Objekt(Datei);
  try
    Result := J.Find('etikett').FormatJSON;
  finally
    J.Free;
  end;
end;

procedure ArchivUmziehen(const Alt, Neu: string);
var
  E: TArchivEintrag;
  Ziel: string;
begin
  if not DirectoryExists(Alt) then
    Exit;
  for E in ArchivLesen(Alt) do
  begin
    Ziel := IncludeTrailingPathDelimiter(Neu) + ExtractFileName(E.Datei);
    if FileExists(Ziel) then
      Continue;
    DateiSchreiben(Ziel, DateiLesen(E.Datei));
    DeleteFile(E.Datei);
  end;
  RemoveDir(Alt);  // gelingt nur, wenn er leer ist
end;

{ TFensterArchiv }

function TFensterArchiv.Waehlen(const Ordner: string): string;
begin
  FAlle := ArchivLesen(Ordner);
  EdtSuche.Text := '';
  Auflisten;
  ActiveControl := EdtSuche;
  Result := '';
  if ShowModal = mrOk then
    Result := FText;
end;

procedure TFensterArchiv.Auflisten;
var
  I: Integer;
  Suche: string;
begin
  Suche := UTF8LowerCase(Trim(EdtSuche.Text));
  FSichtbar := nil;
  LstEintraege.Items.BeginUpdate;
  try
    LstEintraege.Items.Clear;
    for I := 0 to High(FAlle) do
      if (Suche = '') or (Pos(Suche, UTF8LowerCase(FAlle[I].Titel + ' ' + FAlle[I].FormatName)) > 0) then
      begin
        SetLength(FSichtbar, Length(FSichtbar) + 1);
        FSichtbar[High(FSichtbar)] := I;
        LstEintraege.Items.Add(FormatDateTime('dd.mm.yyyy hh:nn', FAlle[I].Gedruckt)
          + '   ' + FAlle[I].Titel);
      end;
  finally
    LstEintraege.Items.EndUpdate;
  end;
  if Length(FSichtbar) > 0 then
    LstEintraege.ItemIndex := 0;
  Zeigen;
end;

procedure TFensterArchiv.Zeigen;
var
  A: TArchivEintrag;
begin
  FreeAndNil(FBitmap);
  FText := '';
  if Length(FAlle) = 0 then
    LblAngaben.Caption := 'Noch nichts gedruckt.'
  else
    LblAngaben.Caption := 'Nichts gefunden.';
  if LstEintraege.ItemIndex >= 0 then
  begin
    A := FAlle[FSichtbar[LstEintraege.ItemIndex]];
    LblAngaben.Caption := Format('%s, bisher %d Stück gedruckt', [A.FormatName, A.Anzahl]);
    try
      FText := ArchivEtikett(A.Datei);
      FBitmap := EtikettAlsBitmap(FText);
    except
      on Ex: Exception do
      begin
        FText := '';
        LblAngaben.Caption := 'Nicht lesbar: ' + Ex.Message;
      end;
    end;
  end;
  BtnOeffnen.Enabled := FText <> '';
  BtnLoeschen.Enabled := LstEintraege.ItemIndex >= 0;
  PbxVorschau.Invalidate;
end;

procedure TFensterArchiv.PbxVorschauPaint(Sender: TObject);
begin
  VorschauMalen(PbxVorschau.Canvas, PbxVorschau.ClientRect, FBitmap);
end;

procedure TFensterArchiv.EdtSucheChange(Sender: TObject);
begin
  Auflisten;
end;

procedure TFensterArchiv.LstEintraegeSelectionChange(Sender: TObject; User: Boolean);
begin
  if User then
    Zeigen;
end;

procedure TFensterArchiv.LstEintraegeDblClick(Sender: TObject);
begin
  if FText <> '' then
    ModalResult := mrOk;
end;

procedure TFensterArchiv.BtnLoeschenClick(Sender: TObject);
var
  I, J: Integer;
begin
  if LstEintraege.ItemIndex < 0 then
    Exit;
  I := FSichtbar[LstEintraege.ItemIndex];
  if MessageDlg('Diesen Eintrag aus dem Archiv löschen?' + LineEnding + FAlle[I].Titel,
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  if not DeleteFile(FAlle[I].Datei) then
  begin
    MessageDlg('Der Eintrag konnte nicht gelöscht werden.', mtError, [mbOK], 0);
    Exit;
  end;
  for J := I to High(FAlle) - 1 do
    FAlle[J] := FAlle[J + 1];
  SetLength(FAlle, Length(FAlle) - 1);
  Auflisten;
end;

procedure TFensterArchiv.FormDestroy(Sender: TObject);
begin
  FBitmap.Free;
end;

end.
