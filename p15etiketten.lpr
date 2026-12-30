program p15etiketten;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  p15gleitkomma,  // muss vor Interfaces stehen
  Interfaces, Forms, hauptfenster, formate, archiv, serie, symbolwahl;

{$R *.res}

begin
  GleitkommaAusnahmenAus;
  RequireDerivedFormResource := True;
  Application.Title := 'P15 Etiketten';
  Application.Scaled := True;
  Application.Initialize;
  Application.CreateForm(TFensterHaupt, FensterHaupt);
  Application.CreateForm(TFensterFormate, FensterFormate);
  Application.CreateForm(TFensterArchiv, FensterArchiv);
  Application.CreateForm(TFensterSerie, FensterSerie);
  Application.CreateForm(TFensterSymbole, FensterSymbole);
  Application.Run;
end.
