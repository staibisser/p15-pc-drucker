{ Kabelliste aus ProfiCAD. Eine Zeile ist ein Kabel, getrennt mit Tabulator:

    Name | Typ | Laenge | Klemmen von | (2 Spalten Adern) | Klemmen nach

  Die Klemmen beider Seiten stehen in derselben Reihenfolge, etwa
  "X31:1; 2; X52:1; 2" und "X8:1; 1; X24:1; 1". Der Name vor dem Doppelpunkt gilt
  weiter, bis der naechste kommt. }
unit kabelliste;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils;

type
  TKabelAngabe = (kaLeer, kaName, kaVonNach, kaTyp, kaVon, kaNach, kaLaenge);

  { Eine Verbindung. Fuehrt ein Kabel zu mehreren Geraeten, sind es mehrere. }
  TKabel = record
    Name, Typ, Laenge, Von, Nach: string;
    Offen: string;    // Klemmen ohne Gegenstueck, "X52:1"
    Anzahl: Integer;  // so oft kommt der Name in der Liste vor
  end;
  TKabelArray = array of TKabel;
  TSpalten = array of string;

const
  KABEL_ANGABEN: array[TKabelAngabe] of string =
    ('(leer)', 'Kabelname', 'Von → Nach', 'Typ', 'Von', 'Nach', 'Länge');

{ True, wenn die Spalten wie eine Kabelliste aussehen. }
function IstKabelzeile(const Spalten: TSpalten): Boolean;
{ Haengt die Verbindungen einer Zeile an. }
procedure KabelAnhaengen(var Liste: TKabelArray; const Spalten: TSpalten);
{ Sortiert nach Namen, w2 vor w10, und zaehlt gleiche Namen. }
procedure KabelOrdnen(var Liste: TKabelArray);
function KabelText(const K: TKabel; Angabe: TKabelAngabe): string;
{ Was in der sortierten Liste zu pruefen ist, eine Zeile pro Hinweis: mehrfache
  Namen, Luecken in der Nummerierung, fehlende Enden, Klemmen ohne Gegenstueck. }
function KabelHinweise(const Liste: TKabelArray): string;

implementation

const
  SP_NAME = 0;
  SP_TYP = 1;
  SP_LAENGE = 2;
  SP_VON = 3;
  SP_NACH = 6;

type
  TKlemme = record
    Geraet, Nr: string;
    Belegt: Boolean;
  end;
  TKlemmen = array of TKlemme;

function Spalte(const Spalten: TSpalten; Nr: Integer): string;
begin
  Result := '';
  if Nr <= High(Spalten) then
    Result := Trim(Spalten[Nr]);
end;

function IstKabelzeile(const Spalten: TSpalten): Boolean;
begin
  Result := (Spalte(Spalten, SP_NAME) <> '')
    and ((Pos(':', Spalte(Spalten, SP_VON)) > 0) or (Pos(':', Spalte(Spalten, SP_NACH)) > 0));
end;

function KlemmenLesen(const S: string): TKlemmen;
var
  Teil, Geraet: string;
  P: Integer;
begin
  Result := nil;
  Geraet := '';
  for Teil in S.Split([';']) do
  begin
    // Der letzte Doppelpunkt trennt, der Geraetename darf selbst einen haben.
    P := RPos(':', Teil);
    if P > 0 then
      Geraet := Trim(Copy(Teil, 1, P - 1))
    else if Geraet = '' then
      Geraet := Trim(Teil);
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)].Geraet := Geraet;
    Result[High(Result)].Nr := Trim(Copy(Teil, P + 1, MaxInt));
    Result[High(Result)].Belegt := Result[High(Result)].Nr <> '';
  end;
end;

procedure KabelAnhaengen(var Liste: TKabelArray; const Spalten: TSpalten);
var
  Von, Nach: TKlemmen;
  Erstes, I: Integer;

  procedure Dazu(const V, N: string);
  var
    J: Integer;
    K: TKabel;
  begin
    for J := Erstes to High(Liste) do
      if ((V = '') or (Liste[J].Von = V)) and ((N = '') or (Liste[J].Nach = N)) then
        Exit;
    K.Name := Spalte(Spalten, SP_NAME);
    K.Typ := Spalte(Spalten, SP_TYP);
    K.Laenge := Spalte(Spalten, SP_LAENGE);
    K.Offen := '';
    K.Von := V;
    K.Nach := N;
    K.Anzahl := 1;
    Insert(K, Liste, Length(Liste));
  end;

  // Merkt sich die Klemme bei der Verbindung, zu der das Geraet gehoert.
  procedure Offen(const Seite, Andere: TKlemmen; IstVon: Boolean);
  var
    I, J: Integer;
  begin
    for I := 0 to High(Seite) do
      if Seite[I].Belegt and ((I > High(Andere)) or not Andere[I].Belegt) then
        for J := Erstes to High(Liste) do
          if (Liste[J].Von <> '') and (Liste[J].Nach <> '')
            and (Seite[I].Geraet = IfThen(IstVon, Liste[J].Von, Liste[J].Nach)) then
          begin
            if Liste[J].Offen <> '' then
              Liste[J].Offen := Liste[J].Offen + ', ';
            Liste[J].Offen := Liste[J].Offen + Seite[I].Geraet + ':' + Seite[I].Nr;
            Break;
          end;
  end;

begin
  Erstes := Length(Liste);
  Von := KlemmenLesen(Spalte(Spalten, SP_VON));
  Nach := KlemmenLesen(Spalte(Spalten, SP_NACH));
  for I := 0 to High(Von) do
    if (I <= High(Nach)) and Von[I].Belegt and Nach[I].Belegt then
      Dazu(Von[I].Geraet, Nach[I].Geraet);
  // Geraete, denen auf der anderen Seite nichts gegenuebersteht.
  for I := 0 to High(Von) do
    if Von[I].Belegt then
      Dazu(Von[I].Geraet, '');
  for I := 0 to High(Nach) do
    if Nach[I].Belegt then
      Dazu('', Nach[I].Geraet);
  Offen(Von, Nach, True);
  Offen(Nach, Von, False);
end;

procedure KabelOrdnen(var Liste: TKabelArray);
var
  I, J: Integer;
  K: TKabel;
begin
  // Einfuegen statt Quicksort: Gleiche Namen behalten ihre Reihenfolge.
  for I := 1 to High(Liste) do
  begin
    K := Liste[I];
    J := I - 1;
    while (J >= 0) and (NaturalCompareText(Liste[J].Name, K.Name) > 0) do
    begin
      Liste[J + 1] := Liste[J];
      Dec(J);
    end;
    Liste[J + 1] := K;
  end;
  for I := 0 to High(Liste) do
  begin
    Liste[I].Anzahl := 0;
    for J := 0 to High(Liste) do
      if SameText(Liste[I].Name, Liste[J].Name) then
        Inc(Liste[I].Anzahl);
  end;
end;

function KabelText(const K: TKabel; Angabe: TKabelAngabe): string;
begin
  case Angabe of
    kaName:    Result := K.Name;
    kaVonNach: Result := Trim(K.Von + ' → ' + K.Nach);
    kaTyp:     Result := K.Typ;
    kaVon:     Result := K.Von;
    kaNach:    Result := K.Nach;
    kaLaenge:  Result := K.Laenge;
  else
    Result := '';
  end;
end;

procedure Anfuegen(var S: string; const Teil, Trenner: string);
begin
  if S <> '' then
    S := S + Trenner;
  S := S + Teil;
end;

// Zerlegt "w10" in "w" und "10". Ohne Zahl am Ende bleibt Ziffern leer.
procedure NameZerlegen(const Name: string; out Stamm, Ziffern: string);
var
  I: Integer;
begin
  I := Length(Name);
  while (I > 0) and (Name[I] in ['0'..'9']) do
    Dec(I);
  Stamm := Copy(Name, 1, I);
  Ziffern := Copy(Name, I + 1, MaxInt);
end;

{ Fehlende Nummern, je Namensstamm. Beginnt die Liste mit einer kleinen Nummer,
  wird ab 1 gezaehlt, sonst ab der ersten vorhandenen. }
function Luecken(const Liste: TKabelArray): string;
const
  HOECHSTENS = 10;
var
  I, J, Letzte, Nr, Anzahl: Integer;
  Stamm, Ziffern, S, Z: string;
  Schon: Boolean;
begin
  Result := '';
  Anzahl := 0;
  for I := 0 to High(Liste) do
  begin
    NameZerlegen(Liste[I].Name, Stamm, Ziffern);
    if not TryStrToInt(Ziffern, Nr) then
      Continue;
    // Die Liste ist sortiert, der letzte Treffer ist die Nummer davor.
    Schon := False;
    for J := I - 1 downto 0 do
    begin
      NameZerlegen(Liste[J].Name, S, Z);
      Schon := SameText(S, Stamm) and TryStrToInt(Z, Letzte);
      if Schon then
        Break;
    end;
    if not Schon then
      Letzte := 0;
    if not Schon and (Nr > 10) then
      Continue;
    for J := Letzte + 1 to Nr - 1 do
    begin
      Inc(Anzahl);
      if Anzahl <= HOECHSTENS then
        Anfuegen(Result, Stamm + Format('%.*d', [Length(Ziffern) * Ord(Ziffern[1] = '0'), J]), ', ')
      else
        Exit(Result + ' ...');
    end;
  end;
end;

function KabelHinweise(const Liste: TKabelArray): string;
var
  I: Integer;
  Mehrfach, OhneEnde, Offen, S: string;
begin
  Mehrfach := '';
  OhneEnde := '';
  Offen := '';
  for I := 0 to High(Liste) do
  begin
    if (Liste[I].Anzahl > 1) and ((I = 0) or not SameText(Liste[I].Name, Liste[I - 1].Name)) then
      Anfuegen(Mehrfach, Liste[I].Name, ', ');
    if (Liste[I].Von = '') or (Liste[I].Nach = '') then
      Anfuegen(OhneEnde, Liste[I].Name, ', ');
    if Liste[I].Offen <> '' then
      Anfuegen(Offen, Liste[I].Name + ' (' + Liste[I].Offen + ')', ', ');
  end;
  Result := '';
  if Mehrfach <> '' then
    Anfuegen(Result, 'Mehrere Verbindungen, Nummer doppelt? ' + Mehrfach, LineEnding);
  S := Luecken(Liste);
  if S <> '' then
    Anfuegen(Result, 'Fehlt in der Nummerierung: ' + S, LineEnding);
  if OhneEnde <> '' then
    Anfuegen(Result, 'Nur an einem Ende angeschlossen: ' + OhneEnde, LineEnding);
  if Offen <> '' then
    Anfuegen(Result, 'Klemme ohne Gegenstück: ' + Offen, LineEnding);
end;

end.
