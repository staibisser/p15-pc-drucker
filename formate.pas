{ Die eigenen Etikettenformate: Fenster zum Bearbeiten, Laden und Speichern. }
unit formate;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, StdCtrls, Spin, Dialogs, fpjson, jsonparser,
  p15protokoll, etikett;

type
  TFormate = array of TEtikettFormat;

  TFensterFormate = class(TForm)
    BtnAbbrechen: TButton;
    BtnLoeschen: TButton;
    BtnNeu: TButton;
    BtnOk: TButton;
    ChkGedreht: TCheckBox;
    ChkKopie: TCheckBox;
    CmbBand: TComboBox;
    EdtName: TEdit;
    LblBand: TLabel;
    LblHinweis: TLabel;
    LblLaenge: TLabel;
    LblKopieVersatz: TLabel;
    LblName: TLabel;
    LblStreifen: TLabel;
    LblVersatz: TLabel;
    LstFormate: TListBox;
    SpnKopieVersatz: TFloatSpinEdit;
    SpnLaenge: TSpinEdit;
    SpnStreifen: TSpinEdit;
    SpnVersatz: TFloatSpinEdit;
    procedure BtnLoeschenClick(Sender: TObject);
    procedure BtnNeuClick(Sender: TObject);
    procedure FeldGeaendert(Sender: TObject);
    procedure LstFormateClick(Sender: TObject);
  private
    FListe: TFormate;
    FLaden: Boolean;
    procedure Zeigen(I: Integer);
  public
    { Zeigt zuerst das Format Start. True, wenn mit OK bestaetigt wurde. }
    function Bearbeiten(var Liste: TFormate; Start: Integer): Boolean;
  end;

var
  FensterFormate: TFensterFormate;

function FormateLaden(const Datei: string): TFormate;
procedure FormateSpeichern(const Datei: string; const Liste: TFormate);

implementation

{$R *.lfm}

{ Kabeletikett: 35 mm duenner Streifen, dann zwei Breiten zu je 37 mm. Die
  Breiten kommen vermutlich zuerst aus dem Drucker, darum gedreht. }
function Kabeletikett: TEtikettFormat;
begin
  Result := EtikettFormat('Kabel 109 x 12 mm', 109, pmLuecke, 35, True, True);
  Result.Versatz := KABEL_VERSATZ;
end;

function FormateLaden(const Datei: string): TFormate;
var
  D: TJSONData;
  I: Integer;
  Alt: Boolean;
begin
  Result := nil;
  Alt := True;
  if FileExists(Datei) then
  begin
    D := GetJSON(DateiLesen(Datei));
    try
      if D is TJSONArray then
        for I := 0 to D.Count - 1 do
          if D.Items[I] is TJSONObject then
          begin
            SetLength(Result, Length(Result) + 1);
            Result[High(Result)] := FormatAusJson(TJSONObject(D.Items[I]));
            if TJSONObject(D.Items[I]).Find('streifen_mm') <> nil then
              Alt := False;
          end;
    finally
      D.Free;
    end;
  end;
  if Length(Result) = 0 then
  begin
    SetLength(Result, 4);
    Result[0] := EtikettFormat('30 x 12 mm', 30, pmLuecke);
    Result[1] := EtikettFormat('40 x 12 mm', 40, pmLuecke);
    Result[2] := EtikettFormat('Endlosband 50 mm', 50, pmEndlos);
    Result[3] := Kabeletikett;
  end
  else if Alt then  // Liste aus der Zeit vor den Kabeletiketten: einmal ergaenzen
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Kabeletikett;
  end;
end;

procedure FormateSpeichern(const Datei: string; const Liste: TFormate);
var
  A: TJSONArray;
  F: TEtikettFormat;
begin
  A := TJSONArray.Create;
  try
    for F in Liste do
      A.Add(FormatAlsJson(F));
    DateiSchreiben(Datei, A.FormatJSON);
  finally
    A.Free;
  end;
end;

function TFensterFormate.Bearbeiten(var Liste: TFormate; Start: Integer): Boolean;
var
  F: TEtikettFormat;
begin
  FListe := Copy(Liste);
  LstFormate.Clear;
  for F in FListe do
    LstFormate.Items.Add(F.Name);
  Zeigen(Min(Max(Start, 0), High(FListe)));
  Result := ShowModal = mrOk;
  if Result then
    Liste := Copy(FListe);
end;

procedure TFensterFormate.Zeigen(I: Integer);
begin
  FLaden := True;
  LstFormate.ItemIndex := I;
  EdtName.Text := FListe[I].Name;
  SpnLaenge.Value := FListe[I].LaengeMm;
  CmbBand.ItemIndex := Ord(FListe[I].Medium);
  SpnStreifen.Value := FListe[I].StreifenMm;
  ChkKopie.Checked := FListe[I].Kopie;
  ChkGedreht.Checked := FListe[I].Gedreht;
  SpnVersatz.Value := FListe[I].Versatz / P15_PUNKTE_PRO_MM;
  SpnKopieVersatz.Value := FListe[I].KopieVersatz / P15_PUNKTE_PRO_MM;
  SpnKopieVersatz.Enabled := FListe[I].Kopie;
  BtnLoeschen.Enabled := Length(FListe) > 1;
  FLaden := False;
end;

procedure TFensterFormate.LstFormateClick(Sender: TObject);
begin
  if LstFormate.ItemIndex >= 0 then
    Zeigen(LstFormate.ItemIndex);
end;

procedure TFensterFormate.FeldGeaendert(Sender: TObject);
var
  I: Integer;
  Titel: string;
begin
  I := LstFormate.ItemIndex;
  if FLaden or (I < 0) then
    Exit;
  Titel := Trim(EdtName.Text);
  if Titel = '' then
    Titel := Format('%d x 12 mm', [SpnLaenge.Value]);
  FListe[I] := EtikettFormat(Titel, SpnLaenge.Value, TP15Medium(CmbBand.ItemIndex),
    SpnStreifen.Value, ChkKopie.Checked, ChkGedreht.Checked);
  FListe[I].Versatz := Round(SpnVersatz.Value * P15_PUNKTE_PRO_MM);
  FListe[I].KopieVersatz := Round(SpnKopieVersatz.Value * P15_PUNKTE_PRO_MM);
  SpnKopieVersatz.Enabled := ChkKopie.Checked;
  LstFormate.Items[I] := Titel;
  LstFormate.ItemIndex := I;
end;

procedure TFensterFormate.BtnNeuClick(Sender: TObject);
begin
  SetLength(FListe, Length(FListe) + 1);
  FListe[High(FListe)] := EtikettFormat('Neues Format', 30, pmLuecke);
  LstFormate.Items.Add(FListe[High(FListe)].Name);
  Zeigen(High(FListe));
  EdtName.SetFocus;
  EdtName.SelectAll;
end;

procedure TFensterFormate.BtnLoeschenClick(Sender: TObject);
var
  I, J: Integer;
begin
  I := LstFormate.ItemIndex;
  if (I < 0) or (Length(FListe) < 2) then
    Exit;
  for J := I to High(FListe) - 1 do
    FListe[J] := FListe[J + 1];
  SetLength(FListe, Length(FListe) - 1);
  LstFormate.Items.Delete(I);
  if I > High(FListe) then
    I := High(FListe);
  Zeigen(I);
end;

end.
