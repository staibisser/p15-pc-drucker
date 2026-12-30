{ Schaltet Gleitkomma-Ausnahmen (Division durch 0, Ueberlauf ...) ab.

  Free Pascal schaltet sie in jedem Thread ein. Systembibliotheken wie
  CoreImage auf dem Mac rechnen aber bewusst mit solchen Werten und stuerzen
  dann ab. Weil Kindthreads die Einstellung erben und Free Pascal sie auch in
  fremden Threads setzt, genuegt es nicht, sie nur einmal umzustellen.

  Diese Unit gehoert in der uses-Liste ganz nach vorn, gleich nach cthreads. }
unit p15gleitkomma;

{$mode objfpc}{$H+}

interface

{ Am Anfang des Hauptprogramms aufrufen, wenn alle Units bereit sind. }
procedure GleitkommaAusnahmenAus;

implementation

uses
  Math;

const
  ALLE = [exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision];

var
  Eingerichtet: Boolean = False;
  VorherigerStart: procedure;

{ Free Pascal ruft dies in jedem neuen Thread auf, nachdem es die Ausnahmen
  eingeschaltet hat. }
procedure ThreadStart;
begin
  if Assigned(VorherigerStart) then
    VorherigerStart();
  SetExceptionMask(ALLE);
end;

procedure GleitkommaAusnahmenAus;
var
  M: TUnicodeStringManager;
begin
  SetExceptionMask(ALLE);
  if Eingerichtet then
    Exit;
  Eingerichtet := True;
  GetUnicodeStringManager(M);
  Pointer(VorherigerStart) := Pointer(M.ThreadInitProc);
  M.ThreadInitProc := @ThreadStart;
  SetUnicodeStringManager(M);
end;

initialization
  SetExceptionMask(ALLE);
end.
