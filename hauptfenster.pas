unit hauptfenster;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, Graphics, StdCtrls, ExtCtrls, Spin, Dialogs,
  ExtDlgs, Menus, IniFiles, LCLType, SimpleDelphiBLE,
  p15protokoll, p15drucker, etikett, symbole, zeichnen, ansicht, formate, archiv,
  serie, symbolwahl;

type
  TFensterHaupt = class(TForm)
    BtnArchiv: TButton;
    BtnBild: TButton;
    BtnDrucken: TButton;
    BtnDuplizieren: TButton;
    BtnFormate: TButton;
    BtnLoeschen: TButton;
    BtnSerie: TButton;
    BtnSuchen: TButton;
    BtnSymbol: TButton;
    BtnText: TButton;
    BtnVorn: TButton;
    ChkFett: TCheckBox;
    ChkRaster: TCheckBox;
    CmbAusrichtung: TComboBox;
    CmbDichte: TComboBox;
    CmbDrucker: TComboBox;
    CmbFormat: TComboBox;
    CmbSchrift: TComboBox;
    CmbSymbol: TComboBox;
    DlgBild: TOpenPictureDialog;
    DlgOeffnen: TOpenDialog;
    DlgSpeichern: TSaveDialog;
    GrpElement: TGroupBox;
    LblAnzahl: TLabel;
    LblAusrichtung: TLabel;
    LblB: TLabel;
    LblDichte: TLabel;
    LblDrucker: TLabel;
    LblFormat: TLabel;
    LblGroesse: TLabel;
    LblH: TLabel;
    LblLeer: TLabel;
    LblSchrift: TLabel;
    LblSymbol: TLabel;
    LblX: TLabel;
    LblY: TLabel;
    MemProtokoll: TMemo;
    MemText: TMemo;
    Menue: TMainMenu;
    MnuArchiv: TMenuItem;
    MnuBearbeiten: TMenuItem;
    MnuDatei: TMenuItem;
    MnuDrucken: TMenuItem;
    MnuDuplizieren: TMenuItem;
    MnuNeu: TMenuItem;
    MnuOeffnen: TMenuItem;
    MnuRueckgaengig: TMenuItem;
    MnuSerie: TMenuItem;
    MnuSpeichern: TMenuItem;
    MnuSpeichernUnter: TMenuItem;
    MnuWiederholen: TMenuItem;
    PnlAnsicht: TPanel;
    PnlBild: TPanel;
    PnlSymbol: TPanel;
    PnlText: TPanel;
    SpnAnzahl: TSpinEdit;
    SpnB: TFloatSpinEdit;
    SpnGroesse: TSpinEdit;
    SpnH: TFloatSpinEdit;
    SpnX: TFloatSpinEdit;
    SpnY: TFloatSpinEdit;
    procedure BtnArchivClick(Sender: TObject);
    procedure BtnBildClick(Sender: TObject);
    procedure BtnDruckenClick(Sender: TObject);
    procedure BtnDuplizierenClick(Sender: TObject);
    procedure BtnFormateClick(Sender: TObject);
    procedure BtnLoeschenClick(Sender: TObject);
    procedure BtnSerieClick(Sender: TObject);
    procedure BtnSuchenClick(Sender: TObject);
    procedure BtnSymbolClick(Sender: TObject);
    procedure BtnTextClick(Sender: TObject);
    procedure BtnVornClick(Sender: TObject);
    procedure CmbFormatChange(Sender: TObject);
    procedure EigenschaftGeaendert(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure MnuNeuClick(Sender: TObject);
    procedure MnuOeffnenClick(Sender: TObject);
    procedure MnuRueckgaengigClick(Sender: TObject);
    procedure MnuSpeichernClick(Sender: TObject);
    procedure MnuSpeichernUnterClick(Sender: TObject);
    procedure MnuWiederholenClick(Sender: TObject);
  private
    FAnsicht: TEtikettAnsicht;
    FEtikett: TEtikett;
    FFormate: TFormate;
    FDatei: string;
    FGeaendert: Boolean;
    FLaden: Boolean;             // Felder werden gefuellt, nicht bedient
    FZurueck, FVor: TStringList; // frueher und spaeter, als Text
    FMerkSchluessel: string;
    FThread: TP15Thread;
    FLaeuft: Boolean;
    FNachSuche: Boolean;         // nach der Suche gleich drucken
    FLetzterDrucker: string;
    FKabelWahl: string;
    FSymbolOrdner, FEtikettOrdner: string;  // neben der App
    FAuftrag: TTexte;            // die Etiketten im laufenden Auftrag
    function Ordner: string;
    procedure Archivieren(Druck: TP15Druck);
    procedure EinstellungenLaden;
    procedure EinstellungenSpeichern;
    procedure Protokoll(const Zeile: string);
    procedure TitelZeigen;
    procedure FormateZeigen;
    procedure EigenschaftenZeigen;
    procedure KnoepfeSetzen;
    procedure Merken(const Schluessel: string);
    procedure Holen(Von, Nach: TStringList);
    procedure Uebernehmen;
    procedure Einfuegen(E: TElement);
    procedure BildEinfuegen(const Datei: string; Y, Hoch: Integer);
    procedure AnsichtVorher(Sender: TObject);
    procedure AnsichtGeaendert(Sender: TObject);
    procedure AnsichtAuswahl(Sender: TObject);
    procedure EtikettGewechselt(const Datei: string);
    function Speichern(const Datei: string): Boolean;
    function DarfVerwerfen: Boolean;
    procedure Starten(AThread: TP15Thread);
    procedure Suchen;
    procedure DruckBeginnen;
    procedure Drucken;
    procedure DruckenSpaeter(Daten: PtrInt);
    procedure ThreadFertig(Sender: TObject; const Fehler: string);
  end;

var
  FensterHaupt: TFensterHaupt;

implementation

{$R *.lfm}

const
  STANDARDSCHRIFT = '(Standard)';
  MAX_SCHRITTE    = 50;
  ARCHIV_ORDNER   = 'Archiv';

function Mm(Punkte: Integer): Double;
begin
  Result := Punkte / P15_PUNKTE_PRO_MM;
end;

{ Fenster und Einstellungen }

procedure TFensterHaupt.FormCreate(Sender: TObject);
const
  {$IFDEF DARWIN}
  BEFEHL = ssMeta;
  {$ELSE}
  BEFEHL = ssCtrl;
  {$ENDIF}
var
  S: TSymbolEintrag;
begin
  FZurueck := TStringList.Create;
  FVor := TStringList.Create;
  MnuNeu.ShortCut := ShortCut(VK_N, [BEFEHL]);
  MnuOeffnen.ShortCut := ShortCut(VK_O, [BEFEHL]);
  MnuSpeichern.ShortCut := ShortCut(VK_S, [BEFEHL]);
  MnuSpeichernUnter.ShortCut := ShortCut(VK_S, [BEFEHL, ssShift]);
  MnuDrucken.ShortCut := ShortCut(VK_P, [BEFEHL]);
  MnuRueckgaengig.ShortCut := ShortCut(VK_Z, [BEFEHL]);
  MnuWiederholen.ShortCut := ShortCut(VK_Z, [BEFEHL, ssShift]);
  MnuDuplizieren.ShortCut := ShortCut(VK_D, [BEFEHL]);

  FLaden := True;
  for S in SYMBOLE_LISTE do
    CmbSymbol.Items.Add(S.Name);
  CmbSchrift.Items.Assign(Screen.Fonts);
  CmbSchrift.Items.Insert(0, STANDARDSCHRIFT);
  FLaden := False;

  DlgBild.Filter := 'Bilder (PNG, JPG, BMP, GIF, SVG)|*.png;*.jpg;*.jpeg;*.bmp;*.gif;*.svg';

  FSymbolOrdner := OrdnerNebenApp(ParamStr(0), 'Symbole');
  FEtikettOrdner := OrdnerNebenApp(ParamStr(0), 'Etiketten');
  try
    OrdnerNebenApp(ParamStr(0), 'Etiketten' + PathDelim + ARCHIV_ORDNER);
    ArchivUmziehen(Ordner + 'archiv', FEtikettOrdner + ARCHIV_ORDNER);
  except
    on E: Exception do
      Protokoll('Das frühere Archiv konnte nicht übernommen werden: ' + E.Message);
  end;

  EinstellungenLaden;
  FEtikett := TEtikett.Create(FFormate[Max(0, CmbFormat.ItemIndex)]);
  FAnsicht := TEtikettAnsicht.Create(Self);
  FAnsicht.Etikett := FEtikett;
  FAnsicht.Parent := PnlAnsicht;
  FAnsicht.Align := alClient;
  FAnsicht.OnVorher := @AnsichtVorher;
  FAnsicht.OnGeaendert := @AnsichtGeaendert;
  FAnsicht.OnAuswahl := @AnsichtAuswahl;
  EtikettGewechselt('');
  if not TSimpleDelphiBLE.IsAvailable then
    Protokoll('Die Bluetooth-Bibliothek fehlt. Drucken ist nicht möglich.');
end;

procedure TFensterHaupt.FormDestroy(Sender: TObject);
begin
  FThread.Free;
  FAnsicht.Etikett := nil;
  FEtikett.Free;
  FZurueck.Free;
  FVor.Free;
end;

procedure TFensterHaupt.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if FLaeuft then
  begin
    // Mitten im Auftrag schliessen wuerde den Drucker haengen lassen.
    Protokoll('Bitte kurz warten, der Vorgang läuft noch.');
    CanClose := False;
    Exit;
  end;
  CanClose := DarfVerwerfen;
  if CanClose then
    EinstellungenSpeichern;
end;

function TFensterHaupt.Ordner: string;
begin
  Result := GetAppConfigDir(False);
  ForceDirectories(Result);
end;

procedure TFensterHaupt.EinstellungenLaden;
var
  Ini: TIniFile;
  Titel: string;
  I: Integer;
begin
  try
    FFormate := FormateLaden(Ordner + 'formate.json');
  except
    on E: Exception do
    begin
      // Die unlesbare Datei beiseitelegen, statt sie spaeter zu ueberschreiben.
      RenameFile(Ordner + 'formate.json', Ordner + 'formate-defekt.json');
      FFormate := FormateLaden(Ordner + 'formate.json');
      Protokoll('Die Formate waren nicht lesbar und wurden zurückgesetzt: ' + E.Message);
    end;
  end;
  Ini := TIniFile.Create(Ordner + 'einstellungen.ini');
  try
    FLetzterDrucker := Ini.ReadString('Drucker', 'Name', '');
    CmbDichte.ItemIndex := EnsureRange(Ini.ReadInteger('Drucker', 'Schwaerze', 1), 0, 2);
    Titel := Ini.ReadString('Etikett', 'Format', '');
    FKabelWahl := Ini.ReadString('Kabelliste', 'Zeilen', '');
  finally
    Ini.Free;
  end;
  for I := 0 to High(FFormate) do
    CmbFormat.Items.Add(FFormate[I].Name);
  CmbFormat.ItemIndex := Max(0, CmbFormat.Items.IndexOf(Titel));
end;

procedure TFensterHaupt.EinstellungenSpeichern;
var
  Ini: TIniFile;
begin
  try
    Ini := TIniFile.Create(Ordner + 'einstellungen.ini');
    try
      Ini.WriteString('Drucker', 'Name', FLetzterDrucker);
      Ini.WriteInteger('Drucker', 'Schwaerze', CmbDichte.ItemIndex);
      Ini.WriteString('Etikett', 'Format', FEtikett.Format.Name);
      Ini.WriteString('Kabelliste', 'Zeilen', FKabelWahl);
    finally
      Ini.Free;
    end;
  except
    // Fehlende Einstellungen sollen das Beenden nicht verhindern.
  end;
end;

procedure TFensterHaupt.Protokoll(const Zeile: string);
begin
  MemProtokoll.Lines.Add(FormatDateTime('hh:nn:ss', Now) + '  ' + Zeile);
end;

procedure TFensterHaupt.TitelZeigen;
var
  S: string;
begin
  if FDatei = '' then
    S := 'Neues Etikett'
  else
    S := ChangeFileExt(ExtractFileName(FDatei), '');
  if FGeaendert then
    S := S + ' *';
  Caption := S + ' - P15 Etiketten';
end;

procedure TFensterHaupt.FormateZeigen;
var
  I, Treffer: Integer;
  F: TEtikettFormat;
begin
  FLaden := True;
  Treffer := -1;
  CmbFormat.Items.Clear;
  for I := 0 to High(FFormate) do
  begin
    F := FFormate[I];
    CmbFormat.Items.Add(F.Name);
    if (Treffer < 0) and GleichesFormat(F, FEtikett.Format) then
      Treffer := I;
  end;
  if Treffer < 0 then  // Format aus einer Datei, das es hier nicht gibt
    Treffer := CmbFormat.Items.Add(FEtikett.Format.Name + ' (aus Datei)');
  CmbFormat.ItemIndex := Treffer;
  FLaden := False;
end;

procedure TFensterHaupt.EigenschaftenZeigen;
var
  E: TElement;
begin
  E := FAnsicht.Auswahl;
  FLaden := True;
  try
    LblLeer.Visible := E = nil;
    PnlText.Visible := (E <> nil) and (E.Art = eaText);
    PnlSymbol.Visible := (E <> nil) and (E.Art = eaSymbol);
    PnlBild.Visible := (E <> nil) and (E.Art = eaBild);
    SpnX.Enabled := E <> nil;
    SpnY.Enabled := E <> nil;
    SpnB.Enabled := E <> nil;
    SpnH.Enabled := E <> nil;
    BtnLoeschen.Enabled := E <> nil;
    BtnDuplizieren.Enabled := E <> nil;
    MnuDuplizieren.Enabled := E <> nil;
    BtnVorn.Enabled := E <> nil;
    if E = nil then
      Exit;
    SpnX.Value := Mm(E.X);
    SpnY.Value := Mm(E.Y);
    SpnB.Value := Mm(E.B);
    SpnH.Value := Mm(E.H);
    case E.Art of
      eaText:
        begin
          if MemText.Text <> E.Text then
            MemText.Text := E.Text;
          CmbSchrift.ItemIndex := Max(0, CmbSchrift.Items.IndexOf(E.Schrift));
          SpnGroesse.Value := E.SchriftPunkte;
          ChkFett.Checked := E.Fett;
          case E.Ausrichtung of
            taLeftJustify:  CmbAusrichtung.ItemIndex := 0;
            taCenter:       CmbAusrichtung.ItemIndex := 1;
            taRightJustify: CmbAusrichtung.ItemIndex := 2;
          end;
        end;
      eaSymbol:
        CmbSymbol.ItemIndex := SymbolIndex(E.Symbol);
      eaBild:
        ChkRaster.Checked := E.Gerastert;
    end;
  finally
    FLaden := False;
  end;
end;

procedure TFensterHaupt.KnoepfeSetzen;
begin
  BtnSuchen.Enabled := not FLaeuft;
  CmbDrucker.Enabled := not FLaeuft;
  // Waehrend des Drucks haelt derselbe Knopf an.
  if FLaeuft and (FThread is TP15Druck) then
    BtnDrucken.Caption := 'Anhalten'
  else
    BtnDrucken.Caption := 'Drucken';
  BtnDrucken.Enabled := not FLaeuft or (FThread is TP15Druck);
  BtnSerie.Enabled := not FLaeuft;
  MnuDrucken.Enabled := not FLaeuft;
  MnuSerie.Enabled := not FLaeuft;
  MnuRueckgaengig.Enabled := FZurueck.Count > 0;
  MnuWiederholen.Enabled := FVor.Count > 0;
end;

{ Rueckgaengig }

{ Vor jeder Aenderung aufrufen. Gleiche Schluessel hintereinander, etwa beim
  Tippen im selben Feld, ergeben zusammen einen Schritt. }
procedure TFensterHaupt.Merken(const Schluessel: string);
begin
  if (Schluessel <> '') and (Schluessel = FMerkSchluessel) then
    Exit;
  FMerkSchluessel := Schluessel;
  FZurueck.Add(FEtikett.AlsText);
  if FZurueck.Count > MAX_SCHRITTE then
    FZurueck.Delete(0);
  FVor.Clear;
end;

procedure TFensterHaupt.Holen(Von, Nach: TStringList);
var
  I: Integer;
begin
  if Von.Count = 0 then
    Exit;
  I := FEtikett.Index(FAnsicht.Auswahl);
  Nach.Add(FEtikett.AlsText);
  FAnsicht.Auswahl := nil;
  FEtikett.AusText(Von[Von.Count - 1]);
  Von.Delete(Von.Count - 1);
  FMerkSchluessel := '';
  if (I >= 0) and (I < FEtikett.Anzahl) then
    FAnsicht.Auswahl := FEtikett[I];
  FormateZeigen;
  EigenschaftenZeigen;
  Uebernehmen;
end;

procedure TFensterHaupt.MnuRueckgaengigClick(Sender: TObject);
begin
  Holen(FZurueck, FVor);
end;

procedure TFensterHaupt.MnuWiederholenClick(Sender: TObject);
begin
  Holen(FVor, FZurueck);
end;

{ Nach jeder Aenderung: neu zeichnen und als geaendert kennzeichnen. }
procedure TFensterHaupt.Uebernehmen;
begin
  FGeaendert := True;
  FAnsicht.Neu;
  TitelZeigen;
  KnoepfeSetzen;
end;

{ Elemente }

procedure TFensterHaupt.Einfuegen(E: TElement);
begin
  Merken('');
  FEtikett.Hinzufuegen(E);
  FAnsicht.Auswahl := E;
  Uebernehmen;
end;

procedure TFensterHaupt.BtnTextClick(Sender: TObject);
var
  E: TElement;
begin
  E := TElement.Create(eaText, FEtikett.Rand, 24, FEtikett.FeldPunkte - 2 * FEtikett.Rand, 48);
  E.Text := 'Text';
  Einfuegen(E);
  MemText.SetFocus;
  MemText.SelectAll;
end;

procedure TFensterHaupt.BtnSymbolClick(Sender: TObject);
var
  E: TElement;
  Wahl: TSymbolWahl;
begin
  if not FensterSymbole.Waehlen(FSymbolOrdner, Wahl) then
    Exit;
  if Wahl.Datei <> '' then
    BildEinfuegen(Wahl.Datei, 16, 64)
  else
  begin
    E := TElement.Create(eaSymbol, FEtikett.Rand, 16, 64, 64);
    E.Symbol := Wahl.Schluessel;
    Einfuegen(E);
  end;
end;

procedure TFensterHaupt.BildEinfuegen(const Datei: string; Y, Hoch: Integer);
var
  E: TElement;
  Daten: string;
  B, H: Integer;
begin
  try
    Daten := BildEinlesen(Datei, B, H);
  except
    on Ex: Exception do
    begin
      MessageDlg('Das Bild konnte nicht geladen werden.' + LineEnding + Ex.Message, mtError, [mbOK], 0);
      Exit;
    end;
  end;
  E := TElement.Create(eaBild, FEtikett.Rand, Y,
    Min(FEtikett.FeldPunkte - 2 * FEtikett.Rand, Round(Hoch * B / H)), Hoch);
  E.BildDaten := Daten;
  Einfuegen(E);
end;

procedure TFensterHaupt.BtnBildClick(Sender: TObject);
begin
  if DlgBild.Execute then
    BildEinfuegen(DlgBild.FileName, 8, 80);
end;

procedure TFensterHaupt.BtnDuplizierenClick(Sender: TObject);
var
  E: TElement;
begin
  if FAnsicht.Auswahl = nil then
    Exit;
  E := FAnsicht.Auswahl.Kopie;
  Inc(E.X, 8);
  Inc(E.Y, 8);
  Einfuegen(E);
end;

procedure TFensterHaupt.BtnLoeschenClick(Sender: TObject);
var
  E: TElement;
begin
  E := FAnsicht.Auswahl;
  if E = nil then
    Exit;
  Merken('');
  FAnsicht.Auswahl := nil;
  FEtikett.Loeschen(E);
  Uebernehmen;
end;

procedure TFensterHaupt.BtnVornClick(Sender: TObject);
begin
  if FAnsicht.Auswahl = nil then
    Exit;
  Merken('');
  FEtikett.NachVorn(FAnsicht.Auswahl);
  Uebernehmen;
end;

procedure TFensterHaupt.EigenschaftGeaendert(Sender: TObject);
const
  SEITE: array[0..2] of TAlignment = (taLeftJustify, taCenter, taRightJustify);
var
  E: TElement;
begin
  if FLaden or (FAnsicht = nil) or (FAnsicht.Auswahl = nil) then
    Exit;
  E := FAnsicht.Auswahl;
  Merken(TComponent(Sender).Name + IntToStr(FEtikett.Index(E)));
  // Nur das bediente Feld uebernehmen, sonst wuerden gerundete Werte die
  // uebrigen Masse verschieben.
  if Sender = SpnX then
    E.X := Round(SpnX.Value * P15_PUNKTE_PRO_MM)
  else if Sender = SpnY then
    E.Y := Round(SpnY.Value * P15_PUNKTE_PRO_MM)
  else if Sender = SpnB then
    E.B := Round(SpnB.Value * P15_PUNKTE_PRO_MM)
  else if Sender = SpnH then
    E.H := Round(SpnH.Value * P15_PUNKTE_PRO_MM)
  else if Sender = MemText then
    E.Text := MemText.Text
  else if Sender = CmbSchrift then
  begin
    if CmbSchrift.ItemIndex > 0 then
      E.Schrift := CmbSchrift.Text
    else
      E.Schrift := '';
  end
  else if Sender = SpnGroesse then
    E.SchriftPunkte := SpnGroesse.Value
  else if Sender = ChkFett then
    E.Fett := ChkFett.Checked
  else if Sender = CmbAusrichtung then
    E.Ausrichtung := SEITE[Max(0, CmbAusrichtung.ItemIndex)]
  else if Sender = CmbSymbol then
    E.Symbol := SYMBOLE_LISTE[Max(0, CmbSymbol.ItemIndex)].Schluessel
  else if Sender = ChkRaster then
    E.Gerastert := ChkRaster.Checked;
  FEtikett.Einpassen(E);
  Uebernehmen;
end;

procedure TFensterHaupt.AnsichtVorher(Sender: TObject);
begin
  Merken('');
end;

procedure TFensterHaupt.AnsichtGeaendert(Sender: TObject);
begin
  FGeaendert := True;
  TitelZeigen;
  KnoepfeSetzen;
  EigenschaftenZeigen;
end;

procedure TFensterHaupt.AnsichtAuswahl(Sender: TObject);
begin
  FMerkSchluessel := '';
  EigenschaftenZeigen;
end;

{ Formate }

procedure TFensterHaupt.CmbFormatChange(Sender: TObject);
begin
  if FLaden or (CmbFormat.ItemIndex < 0) or (CmbFormat.ItemIndex > High(FFormate)) then
    Exit;
  Merken('');
  FEtikett.FormatSetzen(FFormate[CmbFormat.ItemIndex]);
  EigenschaftenZeigen;
  Uebernehmen;
end;

procedure TFensterHaupt.BtnFormateClick(Sender: TObject);
var
  F: TEtikettFormat;
  Eigenes: Boolean;
begin
  Eigenes := CmbFormat.ItemIndex <= High(FFormate);
  if not FensterFormate.Bearbeiten(FFormate, IfThen(Eigenes, CmbFormat.ItemIndex, 0)) then
    Exit;
  try
    FormateSpeichern(Ordner + 'formate.json', FFormate);
  except
    on E: Exception do
      MessageDlg(E.Message, mtError, [mbOK], 0);
  end;
  // Wurde das Format des offenen Etiketts geaendert, gilt das auch fuer dieses.
  if Eigenes then
    for F in FFormate do
      if F.Name = FEtikett.Format.Name then
      begin
        if not GleichesFormat(F, FEtikett.Format) then
        begin
          Merken('');
          FEtikett.FormatSetzen(F);
          EigenschaftenZeigen;
          Uebernehmen;
        end;
        Break;
      end;
  FormateZeigen;
end;

{ Dateien }

procedure TFensterHaupt.EtikettGewechselt(const Datei: string);
begin
  FDatei := Datei;
  FGeaendert := False;
  FZurueck.Clear;
  FVor.Clear;
  FMerkSchluessel := '';
  FAnsicht.Neu;
  FormateZeigen;
  EigenschaftenZeigen;
  TitelZeigen;
  KnoepfeSetzen;
end;

function TFensterHaupt.DarfVerwerfen: Boolean;
begin
  Result := True;
  if FGeaendert then
    case MessageDlg('Das Etikett wurde geändert. Speichern?', mtConfirmation,
      [mbYes, mbNo, mbCancel], 0) of
      mrYes:
        begin
          MnuSpeichernClick(nil);
          Result := not FGeaendert;
        end;
      mrNo: ;
    else
      Result := False;
    end;
end;

procedure TFensterHaupt.MnuNeuClick(Sender: TObject);
var
  F: TEtikettFormat;
begin
  if not DarfVerwerfen then
    Exit;
  F := FEtikett.Format;
  FAnsicht.Auswahl := nil;
  FEtikett.Free;
  FEtikett := TEtikett.Create(F);
  FAnsicht.Etikett := FEtikett;
  EtikettGewechselt('');
end;

procedure TFensterHaupt.MnuOeffnenClick(Sender: TObject);
begin
  if not DarfVerwerfen then
    Exit;
  DlgOeffnen.InitialDir := FEtikettOrdner;
  if not DlgOeffnen.Execute then
    Exit;
  FAnsicht.Auswahl := nil;
  try
    FEtikett.AusText(DateiLesen(DlgOeffnen.FileName));
    EtikettGewechselt(DlgOeffnen.FileName);
  except
    on E: Exception do
      MessageDlg('Das Etikett konnte nicht geöffnet werden.' + LineEnding + E.Message,
        mtError, [mbOK], 0);
  end;
end;

procedure TFensterHaupt.BtnArchivClick(Sender: TObject);
var
  S: string;
  F: TEtikettFormat;
begin
  S := FensterArchiv.Waehlen(FEtikettOrdner + ARCHIV_ORDNER);
  if (S = '') or not DarfVerwerfen then
    Exit;
  FAnsicht.Auswahl := nil;
  try
    FEtikett.AusText(S);
  except
    on E: Exception do
    begin
      MessageDlg('Das Etikett konnte nicht geöffnet werden.' + LineEnding + E.Message,
        mtError, [mbOK], 0);
      Exit;
    end;
  end;
  // Drehung und Versatz gehoeren zum Drucker: die heutigen Werte nehmen.
  for F in FFormate do
    if (F.Name = FEtikett.Format.Name) and (F.LaengeMm = FEtikett.Format.LaengeMm)
      and (F.Medium = FEtikett.Format.Medium) and (F.StreifenMm = FEtikett.Format.StreifenMm)
      and (F.Kopie = FEtikett.Format.Kopie) then
    begin
      FEtikett.Format := F;
      Break;
    end;
  EtikettGewechselt('');
end;

{ Legt ab, was wirklich gedruckt wurde, auch wenn der Auftrag nicht fertig wurde. }
procedure TFensterHaupt.Archivieren(Druck: TP15Druck);
var
  I: Integer;
begin
  try
    for I := 0 to High(FAuftrag) do
      if Druck.Gedruckt(I) > 0 then
        ArchivAblegen(FEtikettOrdner + ARCHIV_ORDNER, FAuftrag[I], Druck.Gedruckt(I), Now);
  except
    on E: Exception do
      Protokoll('Das Etikett wurde gedruckt, aber nicht archiviert: ' + E.Message);
  end;
end;

function TFensterHaupt.Speichern(const Datei: string): Boolean;
begin
  Result := False;
  try
    DateiSchreiben(Datei, FEtikett.AlsText);
    FDatei := Datei;
    FGeaendert := False;
    TitelZeigen;
    Result := True;
  except
    on E: Exception do
      MessageDlg('Das Etikett konnte nicht gespeichert werden.' + LineEnding + E.Message,
        mtError, [mbOK], 0);
  end;
end;

procedure TFensterHaupt.MnuSpeichernClick(Sender: TObject);
begin
  if FDatei = '' then
    MnuSpeichernUnterClick(Sender)
  else
    Speichern(FDatei);
end;

procedure TFensterHaupt.MnuSpeichernUnterClick(Sender: TObject);
begin
  DlgSpeichern.FileName := ExtractFileName(FDatei);
  DlgSpeichern.InitialDir := FEtikettOrdner;
  if FDatei <> '' then
    DlgSpeichern.InitialDir := ExtractFilePath(FDatei);
  if DlgSpeichern.Execute then
    Speichern(DlgSpeichern.FileName);
end;

{ Drucken }

procedure TFensterHaupt.Starten(AThread: TP15Thread);
begin
  FThread.Free;
  FThread := AThread;
  FLaeuft := True;
  KnoepfeSetzen;
  FThread.Start;
end;

procedure TFensterHaupt.Suchen;
begin
  CmbDrucker.Clear;
  Starten(TP15Suche.Create(@Protokoll, @ThreadFertig));
end;

procedure TFensterHaupt.BtnSuchenClick(Sender: TObject);
begin
  FNachSuche := False;
  Suchen;
end;

procedure TFensterHaupt.BtnDruckenClick(Sender: TObject);
begin
  if FLaeuft then
  begin
    if FThread is TP15Druck then
    begin
      TP15Druck(FThread).Anhalten;
      BtnDrucken.Enabled := False;
      Protokoll('Nach dem laufenden Etikett wird angehalten.');
    end;
    Exit;
  end;
  if FEtikett.Anzahl = 0 then
  begin
    Protokoll('Das Etikett ist leer.');
    Exit;
  end;
  FAuftrag := [FEtikett.AlsText];
  DruckBeginnen;
end;

procedure TFensterHaupt.BtnSerieClick(Sender: TObject);
var
  Liste: TTexte;
begin
  FensterSerie.KabelWahl := FKabelWahl;
  Liste := FensterSerie.Waehlen(FEtikett.AlsText, FSymbolOrdner, SpnAnzahl.Value);
  FKabelWahl := FensterSerie.KabelWahl;
  if Liste = nil then
    Exit;
  FAuftrag := Liste;
  DruckBeginnen;
end;

{ Druckt FAuftrag und sucht vorher den Drucker, wenn noch keiner gewaehlt ist. }
procedure TFensterHaupt.DruckBeginnen;
begin
  if CmbDrucker.ItemIndex >= 0 then
    Drucken
  else
  begin
    FNachSuche := True;
    Suchen;
  end;
end;

procedure TFensterHaupt.Drucken;
var
  P: TP15Bild;
  E: TEtikett;
  Daten: TP15Auftraege;
  I: Integer;
begin
  Daten := nil;
  SetLength(Daten, Length(FAuftrag));
  E := TEtikett.Create(FEtikett.Format);
  try
    for I := 0 to High(FAuftrag) do
    begin
      E.AusText(FAuftrag[I]);
      P := DruckPunkte(E);
      try
        Daten[I] := P15Druckauftrag(P, E.Format.Medium, TP15Dichte(CmbDichte.ItemIndex));
      finally
        P.Free;
      end;
    end;
  finally
    E.Free;
  end;
  Starten(TP15Druck.Create(TBlePeripheral(CmbDrucker.Items.Objects[CmbDrucker.ItemIndex]),
    Daten, SpnAnzahl.Value, @Protokoll, @ThreadFertig));
end;

procedure TFensterHaupt.DruckenSpaeter(Daten: PtrInt);
begin
  if not FLaeuft and (CmbDrucker.ItemIndex >= 0) then
    Drucken;
end;

procedure TFensterHaupt.ThreadFertig(Sender: TObject; const Fehler: string);
var
  Suche: TP15Suche;
  I, Wahl: Integer;
begin
  FLaeuft := False;
  if Sender is TP15Druck then
    Archivieren(TP15Druck(Sender));
  if Fehler <> '' then
    Protokoll('FEHLER: ' + Fehler)
  else if Sender is TP15Druck then
    FLetzterDrucker := CmbDrucker.Text
  else if Sender is TP15Suche then
  begin
    Suche := TP15Suche(Sender);
    Wahl := -1;
    for I := 0 to Suche.Anzahl - 1 do
      if P15IstDrucker(Suche.Geraet(I)) then
      begin
        CmbDrucker.Items.AddObject(P15Name(Suche.Geraet(I)), Suche.Geraet(I));
        if (Wahl < 0) or (P15Name(Suche.Geraet(I)) = FLetzterDrucker) then
          Wahl := CmbDrucker.Items.Count - 1;
      end;
    CmbDrucker.ItemIndex := Wahl;
    if Wahl < 0 then
      Protokoll('Kein P15 gefunden. Ist der Drucker an und die Marklife-App auf dem Handy geschlossen?')
    else
    begin
      Protokoll('Drucker gefunden: ' + CmbDrucker.Text);
      if FNachSuche then
      begin
        FNachSuche := False;
        // Der Such-Thread laeuft hier noch zu Ende, darum erst danach drucken.
        KnoepfeSetzen;
        Application.QueueAsyncCall(@DruckenSpaeter, 0);
        Exit;
      end;
    end;
  end;
  FNachSuche := False;
  KnoepfeSetzen;
end;

end.
