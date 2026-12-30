{ Die Arbeitsflaeche: zeigt das Etikett in Druckpunkten und laesst Elemente
  mit der Maus oder den Pfeiltasten verschieben und in der Groesse aendern. }
unit ansicht;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, Controls, Graphics, LCLType, p15protokoll, etikett, zeichnen;

type
  TEtikettAnsicht = class(TCustomControl)
  private
    FEtikett: TEtikett;
    FAuswahl: TElement;
    FBitmap: TBitmap;
    FGanz: TBitmap;       // das ganze Etikett, nur bei Streifen oder Kopie
    FZiehen: (zNichts, zSchieben, zGroesse);
    FBewegt: Boolean;
    FStart: TPoint;       // Mausposition beim Klick, in Druckpunkten
    FAlt: TRect;          // Lage des Elements beim Klick (Links, Oben, Breite, Hoehe)
    FOnVorher, FOnGeaendert, FOnAuswahl: TNotifyEvent;
    procedure SetAuswahl(E: TElement);
    function Feld: TRect;
    procedure GanzesZeichnen;
    function Punkt(X, Y: Integer): TPoint;
    function Auf(const R: TRect): TRect;
    function Griff: TRect;
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Nach jeder Aenderung am Etikett aufrufen. }
    procedure Neu;
    property Etikett: TEtikett read FEtikett write FEtikett;
    property Auswahl: TElement read FAuswahl write SetAuswahl;
    property OnVorher: TNotifyEvent read FOnVorher write FOnVorher;  // vor einer Aenderung
    property OnGeaendert: TNotifyEvent read FOnGeaendert write FOnGeaendert;
    property OnAuswahl: TNotifyEvent read FOnAuswahl write FOnAuswahl;
  end;

implementation

const
  RAND   = 16;
  RASTER = 4;  // 0,5 mm
  STREIFEN_HOEHE = 56;  // so hoch wird der duenne Streifen dargestellt, 7 mm

constructor TEtikettAnsicht.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  TabStop := True;
end;

destructor TEtikettAnsicht.Destroy;
begin
  FBitmap.Free;
  FGanz.Free;
  inherited Destroy;
end;

procedure TEtikettAnsicht.Neu;
var
  P: TP15Bild;
begin
  FreeAndNil(FBitmap);
  FreeAndNil(FGanz);
  P := FeldBild(FEtikett);
  try
    FBitmap := PunkteAlsBitmap(P);
  finally
    P.Free;
  end;
  if (FEtikett.Format.StreifenMm > 0) or FEtikett.Format.Kopie then
  begin
    P := EtikettPunkte(FEtikett);
    try
      FGanz := PunkteAlsBitmap(P);
    finally
      P.Free;
    end;
  end;
  Invalidate;
end;

procedure TEtikettAnsicht.SetAuswahl(E: TElement);
begin
  if FAuswahl = E then
    Exit;
  FAuswahl := E;
  Invalidate;
  if Assigned(FOnAuswahl) then
    FOnAuswahl(Self);
end;

function TEtikettAnsicht.Feld: TRect;
var
  F: Double;
  B, H, Platz: Integer;
begin
  Platz := ClientHeight;
  if FGanz <> nil then
    Platz := Platz * 6 div 10;  // darunter steht das ganze Etikett
  F := Max(0.1, Min((ClientWidth - 2 * RAND) / FEtikett.FeldPunkte,
    (Platz - 2 * RAND) / P15_KOPF_PUNKTE));
  B := Round(FEtikett.FeldPunkte * F);
  H := Round(P15_KOPF_PUNKTE * F);
  Result := Bounds((ClientWidth - B) div 2, (Platz - H) div 2, B, H);
end;

{ Zeigt unter der Arbeitsflaeche das ganze Etikett: Streifen, bearbeitete
  Breite und Kopie. }
procedure TEtikettAnsicht.GanzesZeichnen;
var
  F: Double;
  B, H, L, O, S, M: Integer;

  procedure Beschriften(Links, Rechts: Integer; const Titel: string);
  begin
    if Canvas.TextWidth(Titel) <= Rechts - Links then
      Canvas.TextOut((Links + Rechts - Canvas.TextWidth(Titel)) div 2, O + H + 4, Titel);
  end;

begin
  F := Max(0.05, Min((ClientWidth - 2 * RAND) / FGanz.Width,
    (ClientHeight * 4 div 10 - 3 * RAND) / P15_KOPF_PUNKTE));
  B := Round(FGanz.Width * F);
  H := Round(P15_KOPF_PUNKTE * F);
  L := (ClientWidth - B) div 2;
  O := ClientHeight * 6 div 10 + (ClientHeight * 4 div 10 - H) div 2;
  S := Round(FEtikett.Format.StreifenMm * P15_PUNKTE_PRO_MM * F);
  Canvas.StretchDraw(Bounds(L, O, B, H), FGanz);
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;
  Canvas.Pen.Color := clGray;
  Canvas.Font.Color := TColor($00505050);
  if S > 0 then
  begin
    // Neben dem duennen Streifen ist nur Traegerband.
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := TColor($00D8D8D8);
    Canvas.FillRect(L, O, L + S, O + H);
    Canvas.Brush.Color := TColor($00F0F0F0);
    M := Round(STREIFEN_HOEHE * F);
    Canvas.Rectangle(L, O + (H - M) div 2, L + S + 1, O + (H - M) div 2 + M);
  end;
  Canvas.Brush.Style := bsClear;
  Canvas.Rectangle(L + S, O, L + B + 1, O + H + 1);
  if S > 0 then
    Beschriften(L, L + S, 'unbedruckt');
  if FEtikett.Format.Kopie then
  begin
    M := L + S + (B - S) div 2;
    Canvas.Line(M, O, M, O + H);
    Beschriften(L + S, M, 'bearbeiten');
    Beschriften(M, L + B, 'Kopie');
  end;
end;

function TEtikettAnsicht.Punkt(X, Y: Integer): TPoint;
var
  R: TRect;
begin
  R := Feld;
  Result.X := Floor((X - R.Left) * FEtikett.FeldPunkte / Max(1, R.Right - R.Left));
  Result.Y := Floor((Y - R.Top) * P15_KOPF_PUNKTE / Max(1, R.Bottom - R.Top));
end;

function TEtikettAnsicht.Auf(const R: TRect): TRect;
var
  G: TRect;
  F: Double;
begin
  G := Feld;
  F := (G.Right - G.Left) / FEtikett.FeldPunkte;
  Result := Rect(G.Left + Round(R.Left * F), G.Top + Round(R.Top * F),
    G.Left + Round(R.Right * F), G.Top + Round(R.Bottom * F));
end;

function TEtikettAnsicht.Griff: TRect;
var
  R: TRect;
begin
  R := Auf(Bounds(FAuswahl.X, FAuswahl.Y, FAuswahl.B, FAuswahl.H));
  Result := Bounds(R.Right - 6, R.Bottom - 6, 12, 12);
end;

procedure TEtikettAnsicht.Paint;
var
  R: TRect;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := TColor($00D8D8D8);
  Canvas.FillRect(ClientRect);
  if FBitmap = nil then
    Exit;
  if FGanz <> nil then
    GanzesZeichnen;
  R := Feld;
  Canvas.StretchDraw(R, FBitmap);
  Canvas.Brush.Style := bsClear;
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;
  Canvas.Pen.Color := clGray;
  Canvas.Rectangle(R.Left - 1, R.Top - 1, R.Right + 1, R.Bottom + 1);
  if FAuswahl <> nil then
  begin
    R := Auf(Bounds(FAuswahl.X, FAuswahl.Y, FAuswahl.B, FAuswahl.H));
    Canvas.Pen.Color := TColor($00D07000);
    if not Focused then
      Canvas.Pen.Style := psDash;
    Canvas.Rectangle(R);
    Canvas.Pen.Style := psSolid;
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := TColor($00D07000);
    Canvas.FillRect(Griff);
  end;
end;

procedure TEtikettAnsicht.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
  P: TPoint;
  E, Treffer: TElement;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if CanFocus then
    SetFocus;
  if Button <> mbLeft then
    Exit;
  P := Punkt(X, Y);
  if (FAuswahl <> nil) and PtInRect(Griff, Point(X, Y)) then
    FZiehen := zGroesse
  else
  begin
    Treffer := nil;
    for I := FEtikett.Anzahl - 1 downto 0 do  // das oberste zuerst
    begin
      E := FEtikett[I];
      if PtInRect(Bounds(E.X, E.Y, E.B, E.H), P) then
      begin
        Treffer := E;
        Break;
      end;
    end;
    Auswahl := Treffer;
    if Treffer = nil then
      Exit;
    FZiehen := zSchieben;
  end;
  FBewegt := False;
  FStart := P;
  FAlt := Rect(FAuswahl.X, FAuswahl.Y, FAuswahl.B, FAuswahl.H);
end;

procedure TEtikettAnsicht.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  P: TPoint;
  DX, DY: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  if FZiehen = zNichts then
  begin
    if (FAuswahl <> nil) and PtInRect(Griff, Point(X, Y)) then
      Cursor := crSizeNWSE
    else
      Cursor := crDefault;
    Exit;
  end;
  P := Punkt(X, Y);
  DX := P.X - FStart.X;
  DY := P.Y - FStart.Y;
  if not FBewegt then
  begin
    if (Abs(DX) < 2) and (Abs(DY) < 2) then
      Exit;
    FBewegt := True;
    if Assigned(FOnVorher) then
      FOnVorher(Self);
  end;
  if FZiehen = zSchieben then
  begin
    FAuswahl.X := Round((FAlt.Left + DX) / RASTER) * RASTER;
    FAuswahl.Y := Round((FAlt.Top + DY) / RASTER) * RASTER;
  end
  else
  begin
    // FAlt.Right und FAlt.Bottom sind hier Breite und Hoehe. Beim Vergroessern
    // bleibt die linke obere Ecke stehen.
    FAuswahl.B := Min(Round((FAlt.Right + DX) / RASTER) * RASTER,
      FEtikett.FeldPunkte - FAuswahl.X);
    FAuswahl.H := Min(Round((FAlt.Bottom + DY) / RASTER) * RASTER,
      P15_KOPF_PUNKTE - FAuswahl.Y);
  end;
  FEtikett.Einpassen(FAuswahl);
  Neu;
  if Assigned(FOnGeaendert) then
    FOnGeaendert(Self);
end;

procedure TEtikettAnsicht.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  FZiehen := zNichts;
end;

procedure TEtikettAnsicht.KeyDown(var Key: Word; Shift: TShiftState);
var
  DX, DY: Integer;
begin
  inherited KeyDown(Key, Shift);
  if (FAuswahl = nil) or (Shift * [ssCtrl, ssAlt, ssMeta] <> []) then
    Exit;
  DX := 0;
  DY := 0;
  case Key of
    VK_LEFT:  DX := -1;
    VK_RIGHT: DX := 1;
    VK_UP:    DY := -1;
    VK_DOWN:  DY := 1;
    VK_DELETE, VK_BACK: ;
  else
    Exit;
  end;
  if Assigned(FOnVorher) then
    FOnVorher(Self);
  if (Key = VK_DELETE) or (Key = VK_BACK) then
  begin
    FEtikett.Loeschen(FAuswahl);
    Auswahl := nil;
  end
  else
  begin
    if ssShift in Shift then
    begin
      DX := DX * P15_PUNKTE_PRO_MM;
      DY := DY * P15_PUNKTE_PRO_MM;
    end;
    Inc(FAuswahl.X, DX);
    Inc(FAuswahl.Y, DY);
    FEtikett.Einpassen(FAuswahl);
  end;
  Key := 0;
  Neu;
  if Assigned(FOnGeaendert) then
    FOnGeaendert(Self);
end;

procedure TEtikettAnsicht.DoEnter;
begin
  inherited DoEnter;
  Invalidate;
end;

procedure TEtikettAnsicht.DoExit;
begin
  inherited DoExit;
  Invalidate;
end;

end.
