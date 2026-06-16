program LogAnalyzer;

uses
  Vcl.Forms,
  AnalyzerMain in 'AnalyzerMain.pas' {FrmLogAnalyzer};

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TFrmLogAnalyzer, FrmLogAnalyzer);
  Application.Run;
end.
