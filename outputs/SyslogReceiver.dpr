program SyslogReceiver;

uses
  Vcl.Forms,
  MainForm in 'MainForm.pas' {FrmSyslogReceiver};

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TFrmSyslogReceiver, FrmSyslogReceiver);
  Application.Run;
end.
