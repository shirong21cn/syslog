unit AnalyzerMain;

interface

uses
  System.Classes,
  System.IniFiles,
  System.SysUtils,
  System.DateUtils,
  Vcl.Controls,
  Vcl.ComCtrls,
  Vcl.DBGrids,
  Vcl.ExtCtrls,
  Vcl.Forms,
  Vcl.Graphics,
  Vcl.StdCtrls,
  Data.DB,
  DBAccess,
  Uni,
  MemDS,
  MySQLUniProvider,
  VCLTee.Chart,
  VCLTee.Series;

type
  TFrmLogAnalyzer = class(TForm)
    BtnQuery: TButton;
    BtnReset: TButton;
    ChartApp: TChart;
    ChartSeverity: TChart;
    ChartSource: TChart;
    ChartTrend: TChart;
    CmbFacility: TComboBox;
    CmbSeverity: TComboBox;
    CmbSource: TComboBox;
    Conn: TUniConnection;
    DsLogs: TUniDataSource;
    DtpEnd: TDateTimePicker;
    DtpStart: TDateTimePicker;
    EdtApp: TEdit;
    EdtHost: TEdit;
    EdtKeyword: TEdit;
    GridLogs: TDBGrid;
    LblApp: TLabel;
    LblEnd: TLabel;
    LblFacility: TLabel;
    LblHost: TLabel;
    LblKeyword: TLabel;
    LblSeverity: TLabel;
    LblSource: TLabel;
    LblStart: TLabel;
    LblStatus: TLabel;
    MemoDetail: TMemo;
    PgMain: TPageControl;
    PnlBottomCharts: TPanel;
    PnlFilters: TPanel;
    PnlTopCharts: TPanel;
    QryAux: TUniQuery;
    QryLogs: TUniQuery;
    Splitter1: TSplitter;
    Splitter2: TSplitter;
    TabDashboard: TTabSheet;
    TabDetails: TTabSheet;
    procedure BtnQueryClick(Sender: TObject);
    procedure BtnResetClick(Sender: TObject);
    procedure DsLogsDataChange(Sender: TObject; Field: TField);
    procedure FormCreate(Sender: TObject);
    procedure GridLogsCellClick(Column: TColumn);
  private
    FTableName: string;
    procedure AddAllItem(ACombo: TComboBox);
    procedure ConnectDatabase;
    procedure FillCombo(ACombo: TComboBox; const ASql, AFieldName: string);
    function GetFilterSql: string;
    function SourceExpr: string;
    procedure LoadConfig;
    procedure LoadDetails;
    procedure LoadDimensionLists;
    procedure LoadDetailMemo;
    procedure LoadCharts;
    procedure ResetFilters;
    procedure SetStatus(const AText: string);
    procedure UpdateBarChart(AChart: TChart; const ATitle, ASql, AValueField,
      ALabelField: string; AColor: Integer);
    procedure UpdateTrendChart;
  end;

var
  FrmLogAnalyzer: TFrmLogAnalyzer;

implementation

{$R *.dfm}

procedure TFrmLogAnalyzer.AddAllItem(ACombo: TComboBox);
begin
  ACombo.Items.Clear;
  ACombo.Items.Add('(All)');
  ACombo.ItemIndex := 0;
end;

procedure TFrmLogAnalyzer.BtnQueryClick(Sender: TObject);
begin
  try
    ConnectDatabase;
    LoadDetails;
    LoadCharts;
    LoadDetailMemo;
  except
    on E: Exception do
    begin
      SetStatus('Query failed');
      MemoDetail.Lines.Text := 'Query failed:' + sLineBreak + E.Message;
    end;
  end;
end;

procedure TFrmLogAnalyzer.BtnResetClick(Sender: TObject);
begin
  ResetFilters;
  BtnQueryClick(Sender);
end;

procedure TFrmLogAnalyzer.ConnectDatabase;
begin
  if Conn.Connected then
    Exit;
  Conn.Connect;
end;

procedure TFrmLogAnalyzer.DsLogsDataChange(Sender: TObject; Field: TField);
begin
  LoadDetailMemo;
end;

procedure TFrmLogAnalyzer.FillCombo(ACombo: TComboBox; const ASql,
  AFieldName: string);
begin
  AddAllItem(ACombo);
  QryAux.Close;
  QryAux.SQL.Text := ASql;
  QryAux.Open;
  while not QryAux.Eof do
  begin
    ACombo.Items.Add(QryAux.FieldByName(AFieldName).AsString);
    QryAux.Next;
  end;
end;

procedure TFrmLogAnalyzer.FormCreate(Sender: TObject);
begin
  DtpStart.DateTime := StartOfTheDay(Now - 1);
  DtpEnd.DateTime := EndOfTheDay(Now);
  LoadConfig;
  try
    ConnectDatabase;
    LoadDimensionLists;
    ResetFilters;
    LoadDetails;
    LoadCharts;
    LoadDetailMemo;
  except
    on E: Exception do
    begin
      SetStatus('Database connect failed');
      MemoDetail.Lines.Text := 'Database connect failed:' + sLineBreak + E.Message;
    end;
  end;
end;

function TFrmLogAnalyzer.GetFilterSql: string;
begin
  Result := ' where recv_time between :start_time and :end_time ';
  if CmbSource.ItemIndex > 0 then
    Result := Result + ' and ' + SourceExpr + ' = :source ';
  if CmbSeverity.ItemIndex > 0 then
    Result := Result + ' and severity = :severity ';
  if CmbFacility.ItemIndex > 0 then
    Result := Result + ' and facility = :facility ';
  if Trim(EdtHost.Text) <> '' then
    Result := Result + ' and host_name like :host_name ';
  if Trim(EdtApp.Text) <> '' then
    Result := Result + ' and app_name like :app_name ';
  if Trim(EdtKeyword.Text) <> '' then
    Result := Result + ' and (msg like :keyword or raw_msg like :keyword or line_text like :keyword) ';
end;

function TFrmLogAnalyzer.SourceExpr: string;
begin
  Result := 'substring_index(source, '':'', 1)';
end;

procedure TFrmLogAnalyzer.GridLogsCellClick(Column: TColumn);
begin
  LoadDetailMemo;
end;

procedure TFrmLogAnalyzer.LoadCharts;
begin
  UpdateTrendChart;
  UpdateBarChart(ChartSeverity, 'Severity Distribution',
    'select severity as label_name, count(*) as value_count from ' + FTableName +
    GetFilterSql + ' group by severity order by value_count desc',
    'value_count', 'label_name', clRed);
  UpdateBarChart(ChartSource, 'Top Sources',
    'select ' + SourceExpr + ' as label_name, count(*) as value_count from ' + FTableName +
    GetFilterSql + ' group by ' + SourceExpr + ' order by value_count desc limit 10',
    'value_count', 'label_name', clNavy);
  UpdateBarChart(ChartApp, 'Top Apps / Types',
    'select app_name as label_name, count(*) as value_count from ' + FTableName +
    GetFilterSql + ' group by app_name order by value_count desc limit 10',
    'value_count', 'label_name', clGreen);
end;

procedure TFrmLogAnalyzer.LoadConfig;
var
  Ini: TIniFile;
  IniName: string;
begin
  IniName := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) +
    'SyslogReceiver.ini';
  if not FileExists(IniName) then
    IniName := ChangeFileExt(ParamStr(0), '.ini');
  FTableName := 'syslog_logs';

  Conn.ProviderName := 'MySQL';
  Conn.Server := '127.0.0.1';
  Conn.Port := 3306;
  Conn.Database := 'syslog';
  Conn.Username := 'root';
  Conn.Password := '';

  if not FileExists(IniName) then
    Exit;

  Ini := TIniFile.Create(IniName);
  try
    Conn.Server := Ini.ReadString('mysql', 'server', Conn.Server);
    Conn.Port := Ini.ReadInteger('mysql', 'port', Conn.Port);
    Conn.Database := Ini.ReadString('mysql', 'database', Conn.Database);
    Conn.Username := Ini.ReadString('mysql', 'user', Conn.Username);
    Conn.Password := Ini.ReadString('mysql', 'password', Conn.Password);
    FTableName := Ini.ReadString('mysql', 'table', FTableName);
  finally
    Ini.Free;
  end;
end;

procedure TFrmLogAnalyzer.LoadDetailMemo;
begin
  MemoDetail.Clear;
  if QryLogs.Active and (not QryLogs.IsEmpty) then
  begin
    MemoDetail.Lines.Add('recv_time: ' + QryLogs.FieldByName('recv_time').AsString);
    MemoDetail.Lines.Add('source: ' + QryLogs.FieldByName('source_ip').AsString);
    MemoDetail.Lines.Add('severity: ' + QryLogs.FieldByName('severity').AsString);
    MemoDetail.Lines.Add('facility: ' + QryLogs.FieldByName('facility').AsString);
    MemoDetail.Lines.Add('event_time: ' + QryLogs.FieldByName('event_time').AsString);
    MemoDetail.Lines.Add('host_name: ' + QryLogs.FieldByName('host_name').AsString);
    MemoDetail.Lines.Add('app_name: ' + QryLogs.FieldByName('app_name').AsString);
    MemoDetail.Lines.Add('');
    MemoDetail.Lines.Add('msg:');
    MemoDetail.Lines.Add(QryLogs.FieldByName('msg').AsString);
    MemoDetail.Lines.Add('');
    MemoDetail.Lines.Add('raw_msg:');
    MemoDetail.Lines.Add(QryLogs.FieldByName('raw_msg').AsString);
    MemoDetail.Lines.Add('');
    MemoDetail.Lines.Add('line_text:');
    MemoDetail.Lines.Add(QryLogs.FieldByName('line_text').AsString);
  end;
end;

procedure TFrmLogAnalyzer.LoadDetails;
begin
  QryLogs.Close;
  QryLogs.SQL.Text :=
    'select recv_time, ' + SourceExpr + ' as source_ip, severity, facility, event_time, host_name, app_name, msg, raw_msg, line_text ' +
    'from ' + FTableName + GetFilterSql +
    ' order by recv_time desc limit 2000';

  QryLogs.ParamByName('start_time').AsDateTime := DtpStart.DateTime;
  QryLogs.ParamByName('end_time').AsDateTime := DtpEnd.DateTime;
  if CmbSource.ItemIndex > 0 then
    QryLogs.ParamByName('source').AsString := CmbSource.Text;
  if CmbSeverity.ItemIndex > 0 then
    QryLogs.ParamByName('severity').AsString := CmbSeverity.Text;
  if CmbFacility.ItemIndex > 0 then
    QryLogs.ParamByName('facility').AsString := CmbFacility.Text;
  if Trim(EdtHost.Text) <> '' then
    QryLogs.ParamByName('host_name').AsString := '%' + Trim(EdtHost.Text) + '%';
  if Trim(EdtApp.Text) <> '' then
    QryLogs.ParamByName('app_name').AsString := '%' + Trim(EdtApp.Text) + '%';
  if Trim(EdtKeyword.Text) <> '' then
    QryLogs.ParamByName('keyword').AsString := '%' + Trim(EdtKeyword.Text) + '%';

  QryLogs.Open;
  SetStatus(Format('Loaded %d rows', [QryLogs.RecordCount]));
end;

procedure TFrmLogAnalyzer.LoadDimensionLists;
begin
  FillCombo(CmbSource, 'select distinct ' + SourceExpr + ' as source_ip from ' + FTableName + ' order by source_ip', 'source_ip');
  FillCombo(CmbSeverity, 'select distinct severity from ' + FTableName + ' order by severity', 'severity');
  FillCombo(CmbFacility, 'select distinct facility from ' + FTableName + ' order by facility', 'facility');
end;

procedure TFrmLogAnalyzer.ResetFilters;
begin
  if CmbSource.Items.Count > 0 then
    CmbSource.ItemIndex := 0;
  if CmbSeverity.Items.Count > 0 then
    CmbSeverity.ItemIndex := 0;
  if CmbFacility.Items.Count > 0 then
    CmbFacility.ItemIndex := 0;
  EdtHost.Clear;
  EdtApp.Clear;
  EdtKeyword.Clear;
end;

procedure TFrmLogAnalyzer.SetStatus(const AText: string);
begin
  LblStatus.Caption := AText;
end;

procedure TFrmLogAnalyzer.UpdateBarChart(AChart: TChart; const ATitle, ASql,
  AValueField, ALabelField: string; AColor: Integer);
var
  Series: TBarSeries;
begin
  AChart.Title.Text.Clear;
  AChart.Title.Text.Add(ATitle);
  AChart.RemoveAllSeries;
  Series := TBarSeries.Create(AChart);
  Series.ParentChart := AChart;
  Series.Color := AColor;
  Series.Marks.Visible := True;

  QryAux.Close;
  QryAux.SQL.Text := ASql;
  QryAux.ParamByName('start_time').AsDateTime := DtpStart.DateTime;
  QryAux.ParamByName('end_time').AsDateTime := DtpEnd.DateTime;
  if CmbSource.ItemIndex > 0 then
    QryAux.ParamByName('source').AsString := CmbSource.Text;
  if CmbSeverity.ItemIndex > 0 then
    QryAux.ParamByName('severity').AsString := CmbSeverity.Text;
  if CmbFacility.ItemIndex > 0 then
    QryAux.ParamByName('facility').AsString := CmbFacility.Text;
  if Trim(EdtHost.Text) <> '' then
    QryAux.ParamByName('host_name').AsString := '%' + Trim(EdtHost.Text) + '%';
  if Trim(EdtApp.Text) <> '' then
    QryAux.ParamByName('app_name').AsString := '%' + Trim(EdtApp.Text) + '%';
  if Trim(EdtKeyword.Text) <> '' then
    QryAux.ParamByName('keyword').AsString := '%' + Trim(EdtKeyword.Text) + '%';
  QryAux.Open;

  while not QryAux.Eof do
  begin
    Series.Add(QryAux.FieldByName(AValueField).AsFloat,
      QryAux.FieldByName(ALabelField).AsString);
    QryAux.Next;
  end;
end;

procedure TFrmLogAnalyzer.UpdateTrendChart;
var
  Series: TLineSeries;
begin
  ChartTrend.Title.Text.Clear;
  ChartTrend.Title.Text.Add('Events by Hour');
  ChartTrend.RemoveAllSeries;
  ChartTrend.LeftAxis.Automatic := True;
  ChartTrend.LeftAxis.AutomaticMinimum := True;
  ChartTrend.LeftAxis.AutomaticMaximum := True;
  ChartTrend.BottomAxis.Automatic := True;
  ChartTrend.BottomAxis.AutomaticMinimum := True;
  ChartTrend.BottomAxis.AutomaticMaximum := True;
  Series := TLineSeries.Create(ChartTrend);
  Series.ParentChart := ChartTrend;
  Series.Pointer.Visible := True;
  Series.Marks.Visible := True;

  QryAux.Close;
  QryAux.SQL.Text :=
    'select date_format(recv_time, ''%Y-%m-%d %H:00'') as hour_key, count(*) as value_count ' +
    'from ' + FTableName + GetFilterSql +
    ' group by hour_key order by hour_key';
  QryAux.ParamByName('start_time').AsDateTime := DtpStart.DateTime;
  QryAux.ParamByName('end_time').AsDateTime := DtpEnd.DateTime;
  if CmbSource.ItemIndex > 0 then
    QryAux.ParamByName('source').AsString := CmbSource.Text;
  if CmbSeverity.ItemIndex > 0 then
    QryAux.ParamByName('severity').AsString := CmbSeverity.Text;
  if CmbFacility.ItemIndex > 0 then
    QryAux.ParamByName('facility').AsString := CmbFacility.Text;
  if Trim(EdtHost.Text) <> '' then
    QryAux.ParamByName('host_name').AsString := '%' + Trim(EdtHost.Text) + '%';
  if Trim(EdtApp.Text) <> '' then
    QryAux.ParamByName('app_name').AsString := '%' + Trim(EdtApp.Text) + '%';
  if Trim(EdtKeyword.Text) <> '' then
    QryAux.ParamByName('keyword').AsString := '%' + Trim(EdtKeyword.Text) + '%';
  QryAux.Open;

  while not QryAux.Eof do
  begin
    Series.Add(QryAux.FieldByName('value_count').AsFloat,
      QryAux.FieldByName('hour_key').AsString);
    QryAux.Next;
  end;
  ChartTrend.Refresh;
end;

end.
