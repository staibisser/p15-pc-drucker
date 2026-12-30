{ Prueft, dass Gleitkomma-Ausnahmen in allen Threads aus sind.
  Aufruf im Projektordner: fpc -Fu. -FE/tmp tests/gleitkommatest.lpr
  Mit -dOHNE sieht man den Zustand ohne die Korrektur. }
program gleitkommatest;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  {$IFNDEF OHNE}p15gleitkomma,{$ENDIF}
  Classes, SysUtils, Math;

var
  Null: Double = 0;
  Fehler: Integer = 0;

procedure Rechnen(const Wo: string);
var
  X: Double;
begin
  try
    X := 1 / Null;
    if IsInfinite(X) and ([exZeroDivide, exOverflow, exInvalidOp] <= GetExceptionMask) then
      WriteLn('ok      ', Wo)
    else
    begin
      Inc(Fehler);
      WriteLn('FEHLER  ', Wo, ': Ausnahmen sind eingeschaltet');
    end;
  except
    on E: Exception do
    begin
      Inc(Fehler);
      WriteLn('FEHLER  ', Wo, ': ', E.ClassName);
    end;
  end;
end;

type
  TProbe = class(TThread)
    procedure Execute; override;
  end;

procedure TProbe.Execute;
begin
  Rechnen('Pascal-Thread');
end;

{$IFDEF UNIX}
function pthread_create(T, Attr, Start, Arg: Pointer): LongInt; cdecl; external 'c';
function pthread_join(T: PtrUInt; Ergebnis: Pointer): LongInt; cdecl; external 'c';

function Fremd({%H-}P: Pointer): Pointer; cdecl;
begin
  Rechnen('Fremder Thread');
  Result := nil;
end;

var
  T: PtrUInt;
{$ENDIF}
begin
  {$IFNDEF OHNE}GleitkommaAusnahmenAus;{$ENDIF}
  Rechnen('Hauptthread');
  with TProbe.Create(False) do
  begin
    WaitFor;
    Free;
  end;
  {$IFDEF UNIX}
  if pthread_create(@T, nil, @Fremd, nil) = 0 then
    pthread_join(T, nil);
  {$ENDIF}
  if Fehler > 0 then
    Halt(1);
end.
