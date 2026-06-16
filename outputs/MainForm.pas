unit MainForm;

interface

uses
  System.Classes,
  System.IniFiles,
  System.SysUtils,
  System.Generics.Collections,
  System.SyncObjs,
  System.Win.Registry,
  Winapi.Windows,
  Winapi.WinSock,
  Vcl.Controls,
  Vcl.ExtCtrls,
  Vcl.Forms,
  Vcl.StdCtrls,
  DBAccess,
  Uni,
  MySQLUniProvider;

type
  TFrmSyslogReceiver = class;

  TSyslogRecord = record
    RecvTime: TDateTime;
    Source: string;
    DataLength: Integer;
    Pri: Integer;
    Facility: string;
    Severity: string;
    EventTime: string;
    HostName: string;
    AppName: string;
    Msg: string;
    Raw: string;
    HexText: string;
    Line: string;
  end;

  // Thread-safe bounded queue between the UDP receiver and the disk writer.
  // When the queue is full, new messages are dropped and counted instead of
  // letting memory grow without limit.
  TSyslogQueue = class
  private
    FClosed: Boolean;
    FDropped: Int64;
    FEvent: TEvent;
    FLock: TCriticalSection;
    FMaxItems: Integer;
    FQueue: TQueue<TSyslogRecord>;
  public
    constructor Create(AMaxItems: Integer);
    destructor Destroy; override;
    procedure Close;
    function Dropped: Int64;
    function Enqueue(const ARecord: TSyslogRecord): Boolean;
    function IsEmpty: Boolean;
    function PopBatch(AItems: TList<TSyslogRecord>; AMaxItems: Integer;
      ATimeout: Cardinal): Boolean;
  end;

  // Dedicated file writer. The receiver thread only enqueues text; this thread
  // drains messages in batches so database/file I/O does not block UDP receiving.
  TSyslogWriterThread = class(TThread)
  private
    FDbEnabled: Boolean;
    FDbName: string;
    FFileName: string;
    FOwner: TFrmSyslogReceiver;
    FPassword: string;
    FPort: Integer;
    FQueue: TSyslogQueue;
    FServer: string;
    FTableName: string;
    FUserName: string;
    procedure EnsureFallbackStream(var AStream: TFileStream);
    function InitDatabase(AConnection: TUniConnection; out AError: string): Boolean;
    function IsSafeSqlName(const AName: string): Boolean;
    procedure LoadConfig;
    procedure WriteBatchToDatabase(AConnection: TUniConnection; AQuery: TUniQuery;
      AItems: TList<TSyslogRecord>);
    procedure WriteBatch(AStream: TFileStream; AItems: TList<TSyslogRecord>);
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TFrmSyslogReceiver; AQueue: TSyslogQueue;
      const AFileName: string);
  end;

  // UDP receiver implemented directly with WinSock. This avoids old Delphi XE3
  // Indy event-signature compatibility issues and gives direct access to the
  // actual byte count returned by recvfrom.
  TSyslogReceiverThread = class(TThread)
  private
    FOwner: TFrmSyslogReceiver;
    FPort: Word;
    FSocket: TSocket;
    FStartupError: string;
    FStartupEvent: TEvent;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TFrmSyslogReceiver; APort: Word);
    destructor Destroy; override;
    procedure StopReceive;
    function WaitUntilStarted(ATimeout: Cardinal): Boolean;
    property StartupError: string read FStartupError;
  end;

  TFrmSyslogReceiver = class(TForm)
    BtnStart: TButton;
    BtnStop: TButton;
    ChkAutoRun: TCheckBox;
    EdtFile: TEdit;
    EdtPort: TEdit;
    LblDropped: TLabel;
    LblFile: TLabel;
    LblLastLength: TLabel;
    LblLastSource: TLabel;
    LblLogFilePath: TLabel;
    LblPort: TLabel;
    LblReceived: TLabel;
    LblStatus: TLabel;
    LblStorageError: TLabel;
    LblStorageStatus: TLabel;
    MemoLog: TMemo;
    TmrUi: TTimer;
    TopPanel: TPanel;
    procedure BtnStartClick(Sender: TObject);
    procedure BtnStopClick(Sender: TObject);
    procedure ChkAutoRunClick(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormCreate(Sender: TObject);
    procedure TmrUiTimer(Sender: TObject);
  private
    FPreviewLock: TCriticalSection;
    FPreviewQueue: TQueue<string>;
    FQueue: TSyslogQueue;
    FLastLength: Integer;
    FLastSource: string;
    FPreviewCounter: Integer;
    FReceived: Int64;
    FStatsLock: TCriticalSection;
    FStorageError: string;
    FStorageStatus: string;
    FStorageStatusText: string;
    FShownStorageStatusText: string;
    FReceiver: TSyslogReceiverThread;
    FWriter: TSyslogWriterThread;
    procedure AddStatusLine(const AText: string);
    procedure AddPreview(const ALine: string);
    function DecodeSyslog(const AData: array of Byte): string;
    function BytesToHexText(const AData: array of Byte): string;
    function FacilityName(AFacility: Integer): string;
    function ParseSyslogRecord(const ASource, ARawMessage: string;
      ADataLength: Integer; const AHexText: string): TSyslogRecord;
    procedure GetStats(out AReceived: Int64; out ALastLength: Integer;
      out ALastSource, AStorageStatus, AStorageError, AStorageStatusText: string);
    function LogFileName: string;
    function ReadAutoRunEnabled: Boolean;
    function SeverityName(ASeverity: Integer): string;
    procedure SetAutoRunEnabled(AEnabled: Boolean);
    procedure SetRunning(ARunning: Boolean);
    procedure SetStorageStatus(const AStatus, AError: string);
    procedure StartServer;
    procedure StopServer;
    procedure HandlePacket(const AData: array of Byte; ADataLength: Integer;
      const ASource: string);
  end;

var
  FrmSyslogReceiver: TFrmSyslogReceiver;

implementation

{$R *.dfm}

const
  MAX_QUEUE_ITEMS = 200000;
  MAX_PREVIEW_ITEMS = 200;
  // Larger batches reduce file-system overhead during bursts.
  WRITE_BATCH_ITEMS = 2000;
  // Increase the kernel UDP receive buffer to absorb short traffic spikes.
  UDP_RECV_BUFFER_SIZE = 4 * 1024 * 1024;

constructor TSyslogQueue.Create(AMaxItems: Integer);
begin
  inherited Create;
  FMaxItems := AMaxItems;
  FLock := TCriticalSection.Create;
  FEvent := TEvent.Create(nil, True, False, '');
  FQueue := TQueue<TSyslogRecord>.Create;
end;

destructor TSyslogQueue.Destroy;
begin
  FQueue.Free;
  FEvent.Free;
  FLock.Free;
  inherited;
end;

procedure TSyslogQueue.Close;
begin
  FLock.Acquire;
  try
    FClosed := True;
    FEvent.SetEvent;
  finally
    FLock.Release;
  end;
end;

function TSyslogQueue.Dropped: Int64;
begin
  FLock.Acquire;
  try
    Result := FDropped;
  finally
    FLock.Release;
  end;
end;

function TSyslogQueue.Enqueue(const ARecord: TSyslogRecord): Boolean;
begin
  FLock.Acquire;
  try
    Result := (not FClosed) and (FQueue.Count < FMaxItems);
    if Result then
    begin
      FQueue.Enqueue(ARecord);
      FEvent.SetEvent;
    end
    else
      // Drop instead of blocking the UDP thread when the writer cannot keep up.
      Inc(FDropped);
  finally
    FLock.Release;
  end;
end;

function TSyslogQueue.IsEmpty: Boolean;
begin
  FLock.Acquire;
  try
    Result := FQueue.Count = 0;
  finally
    FLock.Release;
  end;
end;

function TSyslogQueue.PopBatch(AItems: TList<TSyslogRecord>; AMaxItems: Integer;
  ATimeout: Cardinal): Boolean;
var
  WaitResult: TWaitResult;
begin
  Result := False;
  WaitResult := FEvent.WaitFor(ATimeout);
  if WaitResult = wrTimeout then
    Exit;

  FLock.Acquire;
  try
    while (FQueue.Count > 0) and (AItems.Count < AMaxItems) do
      AItems.Add(FQueue.Dequeue);

    Result := AItems.Count > 0;

    if FQueue.Count = 0 then
      FEvent.ResetEvent
    else
      FEvent.SetEvent;
  finally
    FLock.Release;
  end;
end;

constructor TSyslogWriterThread.Create(AOwner: TFrmSyslogReceiver;
  AQueue: TSyslogQueue; const AFileName: string);
begin
  inherited Create(False);
  FreeOnTerminate := False;
  FOwner := AOwner;
  FQueue := AQueue;
  FFileName := AFileName;
  LoadConfig;
end;

procedure TSyslogWriterThread.Execute;
var
  Batch: TList<TSyslogRecord>;
  Conn: TUniConnection;
  ErrorText: string;
  Query: TUniQuery;
  Stream: TFileStream;
begin
  Conn := nil;
  Query := nil;
  Stream := nil;
  try
    if FDbEnabled then
    begin
      Conn := TUniConnection.Create(nil);
      Query := TUniQuery.Create(nil);
      Query.Connection := Conn;
      FDbEnabled := InitDatabase(Conn, ErrorText);
      if FDbEnabled then
        FOwner.SetStorageStatus('MySQL connected', '')
      else
      begin
        if Trim(ErrorText) = '' then
          ErrorText := 'MySQL connection failed: unknown reason';
        FOwner.SetStorageStatus('File fallback', ErrorText);
      end;
    end
    else
      FOwner.SetStorageStatus('File fallback',
        'MySQL disabled in ini or database writing not enabled');

    Batch := TList<TSyslogRecord>.Create;
    try
      while (not Terminated) or (not FQueue.IsEmpty) do
      begin
        Batch.Clear;
        // Wait briefly for work, then write many lines with one stream call.
        if FQueue.PopBatch(Batch, WRITE_BATCH_ITEMS, 500) then
        begin
          if FDbEnabled then
          begin
            try
              WriteBatchToDatabase(Conn, Query, Batch);
            except
              on E: Exception do
              begin
                FDbEnabled := False;
                FOwner.SetStorageStatus('File fallback',
                  'MySQL write failed: ' + E.Message);
                EnsureFallbackStream(Stream);
                WriteBatch(Stream, Batch);
              end;
            end;
          end
          else
          begin
            EnsureFallbackStream(Stream);
            WriteBatch(Stream, Batch);
          end;
        end;
      end;
    finally
      Batch.Free;
    end;
  finally
    Query.Free;
    Conn.Free;
    Stream.Free;
  end;
end;

procedure TSyslogWriterThread.EnsureFallbackStream(var AStream: TFileStream);
var
  Dir: string;
begin
  if Assigned(AStream) then
    Exit;

  Dir := ExtractFilePath(FFileName);
  if Dir <> '' then
    ForceDirectories(Dir);

  if FileExists(FFileName) then
    AStream := TFileStream.Create(FFileName, fmOpenReadWrite or fmShareDenyWrite)
  else
    AStream := TFileStream.Create(FFileName, fmCreate or fmShareDenyWrite);
  AStream.Position := AStream.Size;
end;

function TSyslogWriterThread.InitDatabase(AConnection: TUniConnection;
  out AError: string): Boolean;
begin
  Result := False;
  AError := '';
  try
    AConnection.ProviderName := 'MySQL';
    AConnection.Server := FServer;
    AConnection.Port := FPort;
    AConnection.Database := FDbName;
    AConnection.Username := FUserName;
    AConnection.Password := FPassword;
    AConnection.Connect;
    Result := AConnection.Connected;
    if not Result then
      AError := Format('MySQL connection failed: not connected to %s:%d/%s',
        [FServer, FPort, FDbName]);
  except
    on E: Exception do
    begin
      AError := 'MySQL connection failed: ' + E.Message;
      Result := False;
    end;
  end;
end;

procedure TFrmSyslogReceiver.AddStatusLine(const AText: string);
begin
  MemoLog.Lines.Add(FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + ' ' + AText);
end;

function TSyslogWriterThread.IsSafeSqlName(const AName: string): Boolean;
var
  I: Integer;
begin
  Result := AName <> '';
  for I := 1 to Length(AName) do
    if not CharInSet(AName[I], ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
    begin
      Result := False;
      Break;
    end;
end;

procedure TSyslogWriterThread.LoadConfig;
var
  Ini: TIniFile;
  IniName: string;
begin
  IniName := ChangeFileExt(ParamStr(0), '.ini');
  FDbEnabled := False;
  FServer := '127.0.0.1';
  FPort := 3306;
  FDbName := 'syslog';
  FUserName := 'root';
  FPassword := '';
  FTableName := 'syslog_logs';

  if not FileExists(IniName) then
    Exit;

  Ini := TIniFile.Create(IniName);
  try
    FDbEnabled := Ini.ReadBool('mysql', 'enabled', False);
    FServer := Ini.ReadString('mysql', 'server', FServer);
    FPort := Ini.ReadInteger('mysql', 'port', FPort);
    FDbName := Ini.ReadString('mysql', 'database', FDbName);
    FUserName := Ini.ReadString('mysql', 'user', FUserName);
    FPassword := Ini.ReadString('mysql', 'password', FPassword);
    FTableName := Ini.ReadString('mysql', 'table', FTableName);
    if not IsSafeSqlName(FTableName) then
      FTableName := 'syslog_logs';
  finally
    Ini.Free;
  end;
end;

procedure TSyslogWriterThread.WriteBatch(AStream: TFileStream;
  AItems: TList<TSyslogRecord>);
var
  Bytes: TBytes;
  I: Integer;
  Lines: TStringList;
begin
  // UTF-8 keeps ASCII logs compact while preserving decoded Chinese text.
  Lines := TStringList.Create;
  try
    for I := 0 to AItems.Count - 1 do
      Lines.Add(AItems[I].Line);
    Bytes := TEncoding.UTF8.GetBytes(Lines.Text);
    if Length(Bytes) > 0 then
      AStream.WriteBuffer(Bytes[0], Length(Bytes));
  finally
    Lines.Free;
  end;
end;

procedure TSyslogWriterThread.WriteBatchToDatabase(AConnection: TUniConnection;
  AQuery: TUniQuery; AItems: TList<TSyslogRecord>);
var
  I: Integer;
begin
  AQuery.SQL.Text := 'insert into ' + FTableName +
    ' (recv_time, source, data_len, pri, facility, severity, event_time, host_name, app_name, msg, raw_msg, hex_text, line_text) ' +
    ' values (:recv_time, :source, :data_len, :pri, :facility, :severity, :event_time, :host_name, :app_name, :msg, :raw_msg, :hex_text, :line_text)';

  AConnection.StartTransaction;
  try
    for I := 0 to AItems.Count - 1 do
    begin
      AQuery.Params.ParamByName('recv_time').AsDateTime := AItems[I].RecvTime;
      AQuery.Params.ParamByName('source').AsString := AItems[I].Source;
      AQuery.Params.ParamByName('data_len').AsInteger := AItems[I].DataLength;
      AQuery.Params.ParamByName('pri').AsInteger := AItems[I].Pri;
      AQuery.Params.ParamByName('facility').AsString := AItems[I].Facility;
      AQuery.Params.ParamByName('severity').AsString := AItems[I].Severity;
      AQuery.Params.ParamByName('event_time').AsString := AItems[I].EventTime;
      AQuery.Params.ParamByName('host_name').AsString := AItems[I].HostName;
      AQuery.Params.ParamByName('app_name').AsString := AItems[I].AppName;
      AQuery.Params.ParamByName('msg').AsString := AItems[I].Msg;
      AQuery.Params.ParamByName('raw_msg').AsString := AItems[I].Raw;
      AQuery.Params.ParamByName('hex_text').AsString := AItems[I].HexText;
      AQuery.Params.ParamByName('line_text').AsString := AItems[I].Line;
      AQuery.ExecSQL;
    end;
    AConnection.Commit;
  except
    if AConnection.InTransaction then
      AConnection.Rollback;
    raise;
  end;
end;


constructor TSyslogReceiverThread.Create(AOwner: TFrmSyslogReceiver; APort: Word);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FOwner := AOwner;
  FPort := APort;
  FSocket := INVALID_SOCKET;
  FStartupEvent := TEvent.Create(nil, True, False, '');
  Resume;
end;

destructor TSyslogReceiverThread.Destroy;
begin
  FStartupEvent.Free;
  inherited;
end;

procedure TSyslogReceiverThread.Execute;
var
  Addr: TSockAddrIn;
  AddrLen: Integer;
  Buffer: array[0..65535] of Byte;
  Data: TBytes;
  FromAddr: TSockAddrIn;
  Len: Integer;
  RecvBufSize: Integer;
  Source: string;
  Wsa: TWSAData;
begin
  if WSAStartup($0202, Wsa) <> 0 then
  begin
    FStartupError := 'WSAStartup failed: ' + IntToStr(WSAGetLastError);
    FStartupEvent.SetEvent;
    Exit;
  end;
  try
    FSocket := socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if FSocket = INVALID_SOCKET then
    begin
      FStartupError := 'socket failed: ' + IntToStr(WSAGetLastError);
      FStartupEvent.SetEvent;
      Exit;
    end;

    RecvBufSize := UDP_RECV_BUFFER_SIZE;
    // The OS may clamp this value, but requesting a large buffer reduces packet
    // loss when the application is briefly busy.
    setsockopt(FSocket, SOL_SOCKET, SO_RCVBUF, PAnsiChar(@RecvBufSize),
      SizeOf(RecvBufSize));

    FillChar(Addr, SizeOf(Addr), 0);
    Addr.sin_family := AF_INET;
    Addr.sin_addr.S_addr := INADDR_ANY;
    Addr.sin_port := htons(FPort);

    if bind(FSocket, Addr, SizeOf(Addr)) <> 0 then
    begin
      FStartupError := 'bind UDP 0.0.0.0:' + IntToStr(FPort) +
        ' failed: ' + IntToStr(WSAGetLastError);
      FStartupEvent.SetEvent;
      Exit;
    end;

    FStartupError := '';
    FStartupEvent.SetEvent;

    while not Terminated do
    begin
      AddrLen := SizeOf(FromAddr);
      // Blocking recvfrom avoids CPU-spinning and wakes as soon as a packet
      // arrives. StopReceive closes the socket to break this call.
      Len := recvfrom(FSocket, Buffer[0], SizeOf(Buffer), 0, FromAddr, AddrLen);
      if Len > 0 then
      begin
        SetLength(Data, Len);
        Move(Buffer[0], Data[0], Len);
        Source := string(inet_ntoa(FromAddr.sin_addr)) + ':' +
          IntToStr(ntohs(FromAddr.sin_port));
        FOwner.HandlePacket(Data, Len, Source);
      end
      else
      begin
        if (WSAGetLastError = WSAEINTR) or
          (WSAGetLastError = WSAENOTSOCK) or
          (WSAGetLastError = WSAECONNRESET) then
          Break;
        if Terminated then
          Break;
      end;
    end;
  finally
    if FSocket <> INVALID_SOCKET then
    begin
      closesocket(FSocket);
      FSocket := INVALID_SOCKET;
    end;
    WSACleanup;
  end;
end;

procedure TSyslogReceiverThread.StopReceive;
begin
  Terminate;
  if FSocket <> INVALID_SOCKET then
  begin
    // Closing the socket interrupts a blocking recvfrom during shutdown.
    shutdown(FSocket, SD_BOTH);
    closesocket(FSocket);
    FSocket := INVALID_SOCKET;
  end;
end;

function TSyslogReceiverThread.WaitUntilStarted(ATimeout: Cardinal): Boolean;
begin
  Result := FStartupEvent.WaitFor(ATimeout) = wrSignaled;
end;

procedure TFrmSyslogReceiver.FormCreate(Sender: TObject);
begin
  FStatsLock := TCriticalSection.Create;
  FPreviewLock := TCriticalSection.Create;
  FPreviewQueue := TQueue<string>.Create;
  FStorageStatus := 'stopped';
  FStorageError := '';
  FStorageStatusText := '';
  FShownStorageStatusText := '';
  ChkAutoRun.Checked := ReadAutoRunEnabled;
  SetRunning(False);
end;

procedure TFrmSyslogReceiver.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  StopServer;
  FPreviewQueue.Free;
  FPreviewLock.Free;
  FStatsLock.Free;
end;

procedure TFrmSyslogReceiver.BtnStartClick(Sender: TObject);
begin
  StartServer;
end;

procedure TFrmSyslogReceiver.BtnStopClick(Sender: TObject);
begin
  StopServer;
end;

procedure TFrmSyslogReceiver.ChkAutoRunClick(Sender: TObject);
begin
  try
    SetAutoRunEnabled(ChkAutoRun.Checked);
    if ChkAutoRun.Checked then
      AddStatusLine('Auto-run enabled')
    else
      AddStatusLine('Auto-run disabled');
  except
    on E: Exception do
    begin
      ChkAutoRun.Checked := ReadAutoRunEnabled;
      AddStatusLine('Auto-run update failed: ' + E.Message);
      raise;
    end;
  end;
end;

procedure TFrmSyslogReceiver.AddPreview(const ALine: string);
begin
  FPreviewLock.Acquire;
  try
    if FPreviewQueue.Count >= MAX_PREVIEW_ITEMS then
      FPreviewQueue.Dequeue;
    FPreviewQueue.Enqueue(ALine);
  finally
    FPreviewLock.Release;
  end;
end;

function TFrmSyslogReceiver.BytesToHexText(const AData: array of Byte): string;
var
  I: Integer;
  MaxCount: Integer;
begin
  // Hex is diagnostic only. Limit it so an invalid large packet does not create
  // a very large log line.
  Result := '';
  MaxCount := Length(AData);
  if MaxCount > 128 then
    MaxCount := 128;

  for I := 0 to MaxCount - 1 do
  begin
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + IntToHex(AData[I], 2);
  end;

  if Length(AData) > MaxCount then
    Result := Result + ' ...';
end;

function TFrmSyslogReceiver.DecodeSyslog(const AData: array of Byte): string;
var
  I: Integer;
  Raw: AnsiString;
  TextLen: Integer;
begin
  // Some devices append binary bytes after a #0 terminator. Treat only the
  // leading text section as the syslog payload.
  TextLen := Length(AData);
  for I := 0 to High(AData) do
    if AData[I] = 0 then
    begin
      TextLen := I;
      Break;
    end;

  if TextLen > 0 then
  begin
    // The observed device sends ANSI/GBK-style bytes rather than UTF-8. Delphi
    // converts AnsiString through the system ANSI code page.
    SetLength(Raw, TextLen);
    Move(AData[0], Raw[1], TextLen);
    Result := string(Raw);
  end;
  if TextLen = 0 then
    Result := '';

  Result := StringReplace(Result, #13, ' ', [rfReplaceAll]);
  Result := StringReplace(Result, #10, ' ', [rfReplaceAll]);
  Result := StringReplace(Result, #9, ' ', [rfReplaceAll]);
  Result := Trim(Result);

  if (Result = '') and (Length(AData) > 0) then
    Result := '[hex] ' + BytesToHexText(AData);
end;

function TFrmSyslogReceiver.FacilityName(AFacility: Integer): string;
begin
  case AFacility of
    0: Result := 'kern';
    1: Result := 'user';
    2: Result := 'mail';
    3: Result := 'daemon';
    4: Result := 'auth';
    5: Result := 'syslog';
    6: Result := 'lpr';
    7: Result := 'news';
    8: Result := 'uucp';
    9: Result := 'clock';
    10: Result := 'authpriv';
    11: Result := 'ftp';
    12: Result := 'ntp';
    13: Result := 'audit';
    14: Result := 'alert';
    15: Result := 'cron';
    16: Result := 'local0';
    17: Result := 'local1';
    18: Result := 'local2';
    19: Result := 'local3';
    20: Result := 'local4';
    21: Result := 'local5';
    22: Result := 'local6';
    23: Result := 'local7';
  else
    Result := 'facility' + IntToStr(AFacility);
  end;
end;

function EscapeLogValue(const S: string): string;
begin
  Result := StringReplace(S, '\', '\\', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '\"', [rfReplaceAll]);
end;

function NextToken(var S: string): string;
var
  P: Integer;
begin
  S := TrimLeft(S);
  P := Pos(' ', S);
  if P = 0 then
  begin
    Result := S;
    S := '';
  end
  else
  begin
    Result := Copy(S, 1, P - 1);
    Delete(S, 1, P);
  end;
end;

function IsDigitString(const S: string): Boolean;
var
  I: Integer;
begin
  Result := S <> '';
  for I := 1 to Length(S) do
    if not CharInSet(S[I], ['0'..'9']) then
    begin
      Result := False;
      Break;
    end;
end;

function IsDateToken(const S: string): Boolean;
var
  P1: Integer;
  P2: Integer;
begin
  P1 := Pos('/', S);
  if P1 > 0 then
  begin
    P2 := Pos('/', Copy(S, P1 + 1, MaxInt));
    Result := (P2 > 0) and IsDigitString(Copy(S, 1, P1 - 1));
    Exit;
  end;

  P1 := Pos('-', S);
  if P1 > 0 then
  begin
    P2 := Pos('-', Copy(S, P1 + 1, MaxInt));
    Result := (P2 > 0) and IsDigitString(Copy(S, 1, P1 - 1));
    Exit;
  end;

  Result := False;
end;

function IsTimeToken(const S: string): Boolean;
begin
  Result := (Length(S) >= 8) and (S[3] = ':') and (S[6] = ':');
end;

function ExtractQuotedValue(const S, AKey: string): string;
var
  P: Integer;
  P2: Integer;
begin
  Result := '';
  P := Pos(AKey, S);
  if P = 0 then
    Exit;
  P := P + Length(AKey);
  P2 := P;
  while (P2 <= Length(S)) and (S[P2] <> '"') do
    Inc(P2);
  Result := Copy(S, P, P2 - P);
end;

function ExtractTokenValue(const S, AKey: string): string;
var
  P: Integer;
  P2: Integer;
begin
  Result := '';
  P := Pos(AKey, S);
  if P = 0 then
    Exit;
  P := P + Length(AKey);
  P2 := P;
  while (P2 <= Length(S)) and (S[P2] <> ' ') do
    Inc(P2);
  Result := Copy(S, P, P2 - P);
end;

function TFrmSyslogReceiver.ParseSyslogRecord(const ASource,
  ARawMessage: string; ADataLength: Integer; const AHexText: string): TSyslogRecord;
var
  AppName: string;
  Facility: Integer;
  HostName: string;
  MessageText: string;
  PRI: Integer;
  P: Integer;
  Rest: string;
  Severity: Integer;
  Stamp1: string;
  Stamp2: string;
  Stamp3: string;
  Stamp4: string;
  Token: string;
  Version: string;
begin
  // Parse common RFC3164 and simple RFC5424 layouts, but always keep raw text
  // so vendor-specific syslog formats are not lost.
  AppName := '';
  Facility := -1;
  HostName := '';
  MessageText := ARawMessage;
  PRI := -1;
  Rest := Trim(ARawMessage);
  Severity := -1;
  Stamp1 := '';
  Stamp2 := '';
  Stamp3 := '';
  Stamp4 := '';

  if (Length(Rest) > 3) and (Rest[1] = '<') then
  begin
    // PRI encodes facility and severity: PRI = facility * 8 + severity.
    P := Pos('>', Rest);
    if (P > 2) and IsDigitString(Copy(Rest, 2, P - 2)) then
    begin
      PRI := StrToIntDef(Copy(Rest, 2, P - 2), -1);
      if PRI >= 0 then
      begin
        Facility := PRI div 8;
        Severity := PRI mod 8;
      end;
      Delete(Rest, 1, P);
      Rest := TrimLeft(Rest);
    end;
  end;

  if (Pos('time="', Rest) > 0) and (Pos('fw=', Rest) > 0) then
  begin
    // Vendor key/value style: id=... time="..." fw=... pri=... msg="..."
    Stamp1 := ExtractQuotedValue(Rest, 'time="');
    HostName := ExtractTokenValue(Rest, 'fw=');

    if PRI < 0 then
    begin
      PRI := StrToIntDef(ExtractTokenValue(Rest, 'pri='), -1);
      if PRI >= 0 then
      begin
        Facility := PRI div 8;
        Severity := PRI mod 8;
      end;
    end;

    AppName := ExtractTokenValue(Rest, 'type=');
    if AppName <> '' then
      AppName := 'type=' + AppName;

    MessageText := Rest;
  end
  else
  begin
    Token := NextToken(Rest);
    if IsDigitString(Token) then
    begin
      // RFC5424 starts with a numeric version after PRI.
      Version := Token;
      Stamp1 := NextToken(Rest);
      HostName := NextToken(Rest);
      AppName := NextToken(Rest);
      NextToken(Rest); // procid
      NextToken(Rest); // msgid

      if Copy(TrimLeft(Rest), 1, 1) = '[' then
      begin
        P := Pos('] ', Rest);
        if P > 0 then
          Delete(Rest, 1, P + 1);
      end
      else
        NextToken(Rest); // structured-data

      MessageText := TrimLeft(Rest);
      if AppName = '-' then
        AppName := '';
      if HostName = '-' then
        HostName := '';
      if Version <> '1' then
        Stamp1 := Version + ' ' + Stamp1;
    end
    else if IsDateToken(Token) then
    begin
      // Vendor format: "YYYY/MM/DD HH:NN:SS host tag: message"
      Stamp1 := Token;
      Stamp2 := NextToken(Rest);
      if IsTimeToken(Stamp2) then
      begin
        Stamp1 := Stamp1 + ' ' + Stamp2;
        HostName := NextToken(Rest);
        MessageText := TrimLeft(Rest);

        P := Pos(':', MessageText);
        if P > 1 then
        begin
          AppName := Copy(MessageText, 1, P - 1);
          Delete(MessageText, 1, P);
          MessageText := TrimLeft(MessageText);
        end;
      end
      else
      begin
        MessageText := TrimLeft(Stamp2 + ' ' + Rest);
      end;
    end
    else
    begin
      // RFC3164 format: "Mmm dd hh:mm:ss host tag: message".
      Stamp1 := Token;
      Stamp2 := NextToken(Rest);
      Stamp3 := NextToken(Rest);
      Stamp4 := NextToken(Rest);
      if (Length(Stamp4) = 4) and IsDigitString(Stamp4) then
      begin
        HostName := NextToken(Rest);
        if (Stamp1 <> '') and (Stamp2 <> '') and (Stamp3 <> '') then
          Stamp1 := Stamp1 + ' ' + Stamp2 + ' ' + Stamp3 + ' ' + Stamp4;
      end
      else
      begin
        HostName := Stamp4;
        if (Stamp1 <> '') and (Stamp2 <> '') and (Stamp3 <> '') then
          Stamp1 := Stamp1 + ' ' + Stamp2 + ' ' + Stamp3;
      end;
      MessageText := TrimLeft(Rest);

      P := Pos(':', MessageText);
      if P > 1 then
      begin
        AppName := Copy(MessageText, 1, P - 1);
        Delete(MessageText, 1, P);
        MessageText := TrimLeft(MessageText);
      end;
    end;
  end;

  Result.RecvTime := Now;
  Result.Source := ASource;
  Result.DataLength := ADataLength;
  Result.Pri := PRI;
  Result.Facility := FacilityName(Facility);
  Result.Severity := SeverityName(Severity);
  Result.EventTime := Stamp1;
  Result.HostName := HostName;
  Result.AppName := AppName;
  Result.Msg := MessageText;
  Result.Raw := ARawMessage;
  Result.HexText := AHexText;
  Result.Line := Format(
    'recv="%s" source="%s" len=%d pri=%d facility="%s" severity="%s" event_time="%s" host="%s" app="%s" msg="%s" raw="%s" hex="%s"',
    [FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Result.RecvTime),
     EscapeLogValue(Result.Source),
     Result.DataLength,
     Result.Pri,
     EscapeLogValue(Result.Facility),
     EscapeLogValue(Result.Severity),
     EscapeLogValue(Result.EventTime),
     EscapeLogValue(Result.HostName),
     EscapeLogValue(Result.AppName),
     EscapeLogValue(Result.Msg),
     EscapeLogValue(Result.Raw),
     EscapeLogValue(Result.HexText)]);
end;

procedure TFrmSyslogReceiver.GetStats(out AReceived: Int64;
  out ALastLength: Integer; out ALastSource, AStorageStatus,
  AStorageError, AStorageStatusText: string);
begin
  FStatsLock.Acquire;
  try
    AReceived := FReceived;
    ALastLength := FLastLength;
    ALastSource := FLastSource;
    AStorageStatus := FStorageStatus;
    AStorageError := FStorageError;
    AStorageStatusText := FStorageStatusText;
  finally
    FStatsLock.Release;
  end;
end;

function TFrmSyslogReceiver.LogFileName: string;
begin
  Result := Trim(EdtFile.Text);
  if Result = '' then
    Result := 'syslog.log';

  if ExtractFilePath(Result) = '' then
    Result := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + Result;
end;

function TFrmSyslogReceiver.ReadAutoRunEnabled: Boolean;
var
  Reg: TRegistry;
begin
  Result := False;
  Reg := TRegistry.Create;
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKeyReadOnly('\Software\Microsoft\Windows\CurrentVersion\Run') then
      if Reg.ValueExists('SyslogReceiver') then
        Result := SameText(Reg.ReadString('SyslogReceiver'),
          '"' + ParamStr(0) + '"');
  finally
    Reg.Free;
  end;
end;

function TFrmSyslogReceiver.SeverityName(ASeverity: Integer): string;
begin
  case ASeverity of
    0: Result := 'emergency';
    1: Result := 'alert';
    2: Result := 'critical';
    3: Result := 'error';
    4: Result := 'warning';
    5: Result := 'notice';
    6: Result := 'info';
    7: Result := 'debug';
  else
    Result := 'unknown';
  end;
end;

procedure TFrmSyslogReceiver.SetAutoRunEnabled(AEnabled: Boolean);
var
  Reg: TRegistry;
begin
  Reg := TRegistry.Create;
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if not Reg.OpenKey('\Software\Microsoft\Windows\CurrentVersion\Run', True) then
      raise Exception.Create('Cannot open Run registry key.');

    if AEnabled then
      Reg.WriteString('SyslogReceiver', '"' + ParamStr(0) + '"')
    else if Reg.ValueExists('SyslogReceiver') then
      Reg.DeleteValue('SyslogReceiver');
  finally
    Reg.Free;
  end;
end;

procedure TFrmSyslogReceiver.SetRunning(ARunning: Boolean);
begin
  EdtPort.Enabled := not ARunning;
  EdtFile.Enabled := not ARunning;
  BtnStart.Enabled := not ARunning;
  BtnStop.Enabled := ARunning;
  TmrUi.Enabled := ARunning;

  if ARunning then
    LblStatus.Caption := 'Status: running'
  else
    LblStatus.Caption := 'Status: stopped';
end;

procedure TFrmSyslogReceiver.SetStorageStatus(const AStatus, AError: string);
var
  NewText: string;
begin
  FStatsLock.Acquire;
  try
    FStorageStatus := AStatus;
    FStorageError := AError;
    if AError = '' then
      NewText := 'Storage: ' + AStatus
    else
      NewText := 'Storage: ' + AStatus + ' | ' + AError;
    FStorageStatusText := NewText;
  finally
    FStatsLock.Release;
  end;
end;

procedure TFrmSyslogReceiver.StartServer;
var
  CheckStream: TFileStream;
  Dir: string;
  ErrorText: string;
  FileName: string;
  Port: Integer;
begin
  if Assigned(FReceiver) then
    Exit;

  Port := StrToIntDef(Trim(EdtPort.Text), 514);
  if (Port <= 0) or (Port > 65535) then
    raise Exception.Create('Invalid UDP port.');

  FStatsLock.Acquire;
  try
    FReceived := 0;
    FLastLength := -1;
    FLastSource := '';
    FPreviewCounter := 0;
    FStorageStatus := 'starting';
    FStorageError := '';
    FStorageStatusText := 'Storage: starting';
    FShownStorageStatusText := '';
  finally
    FStatsLock.Release;
  end;

  MemoLog.Clear;
  FileName := LogFileName;
  Dir := ExtractFilePath(FileName);
  if Dir <> '' then
    ForceDirectories(Dir);

  if FileExists(FileName) then
    CheckStream := TFileStream.Create(FileName, fmOpenReadWrite or fmShareDenyWrite)
  else
    CheckStream := TFileStream.Create(FileName, fmCreate or fmShareDenyWrite);
  try
    // Open the log once during startup to fail early on invalid paths or
    // permissions, before the receiver starts accepting packets.
    CheckStream.Position := CheckStream.Size;
  finally
    CheckStream.Free;
  end;

  FQueue := TSyslogQueue.Create(MAX_QUEUE_ITEMS);
  FWriter := TSyslogWriterThread.Create(Self, FQueue, FileName);
  LblLogFilePath.Caption := 'Log file: ' + FileName;

  FReceiver := TSyslogReceiverThread.Create(Self, Port);
  // Do not show "running" until the socket is actually bound.
  if (not FReceiver.WaitUntilStarted(3000)) or (FReceiver.StartupError <> '') then
  begin
    ErrorText := FReceiver.StartupError;
    if ErrorText = '' then
      ErrorText := 'UDP receiver start timeout.';
    StopServer;
    raise Exception.Create(ErrorText);
  end;

  SetRunning(True);
  MemoLog.Lines.Add('Listening UDP 0.0.0.0:' + IntToStr(Port));
  MemoLog.Lines.Add('Log file: ' + FileName);
end;

procedure TFrmSyslogReceiver.StopServer;
begin
  TmrUi.Enabled := False;

  if Assigned(FReceiver) then
  begin
    FReceiver.StopReceive;
    FReceiver.WaitFor;
    FreeAndNil(FReceiver);
  end;

  if Assigned(FQueue) then
    FQueue.Close;

  if Assigned(FWriter) then
  begin
    FWriter.Terminate;
    FWriter.WaitFor;
    FreeAndNil(FWriter);
  end;

  FreeAndNil(FQueue);
  SetStorageStatus('stopped', '');
  SetRunning(False);
end;

procedure TFrmSyslogReceiver.TmrUiTimer(Sender: TObject);
var
  Dropped: Int64;
  LastLength: Integer;
  LastSource: string;
  Line: string;
  Received: Int64;
  StorageError: string;
  StorageStatus: string;
  StorageStatusText: string;
begin
  Dropped := 0;
  if Assigned(FQueue) then
    Dropped := FQueue.Dropped;

  GetStats(Received, LastLength, LastSource, StorageStatus, StorageError,
    StorageStatusText);
  LblReceived.Caption := Format('Received: %d', [Received]);
  LblDropped.Caption := Format('Dropped: %d', [Dropped]);
  LblLastLength.Caption := Format('Last len: %d', [LastLength]);
  if LastSource = '' then
    LblLastSource.Caption := 'Last source: -'
  else
    LblLastSource.Caption := 'Last source: ' + LastSource;
  LblStorageStatus.Caption := 'Storage: ' + StorageStatus;
  if StorageError = '' then
    LblStorageError.Caption := 'Error: -'
  else
    LblStorageError.Caption := 'Error: ' + StorageError;
  if (StorageStatusText <> '') and (FShownStorageStatusText <> StorageStatusText) then
  begin
    AddStatusLine(StorageStatusText);
    FShownStorageStatusText := StorageStatusText;
  end;

  FPreviewLock.Acquire;
  try
    // UI preview is intentionally small and sampled. The log file still receives
    // every accepted packet.
    while FPreviewQueue.Count > 0 do
    begin
      Line := FPreviewQueue.Dequeue;
      MemoLog.Lines.Add(Line);
    end;
  finally
    FPreviewLock.Release;
  end;

  while MemoLog.Lines.Count > MAX_PREVIEW_ITEMS do
    MemoLog.Lines.Delete(0);
end;

procedure TFrmSyslogReceiver.HandlePacket(const AData: array of Byte;
  ADataLength: Integer; const ASource: string);
var
  HexText: string;
  Line: string;
  MessageText: string;
  RecordItem: TSyslogRecord;
begin
  // Keep the receiver path short: decode, format, update counters, enqueue.
  // Disk writes and UI updates happen elsewhere.
  MessageText := DecodeSyslog(AData);
  if Copy(MessageText, 1, 6) = '[hex] ' then
    HexText := BytesToHexText(AData)
  else
    HexText := '';
  RecordItem := ParseSyslogRecord(ASource, MessageText, ADataLength, HexText);
  Line := RecordItem.Line;

  FStatsLock.Acquire;
  try
    Inc(FReceived);
    FLastLength := ADataLength;
    FLastSource := ASource;
    Inc(FPreviewCounter);
  finally
    FStatsLock.Release;
  end;

  if Assigned(FQueue) and FQueue.Enqueue(RecordItem) then
  begin
    // Preview all accepted packets in the UI. The memo still keeps a bounded
    // number of visible lines to avoid unbounded growth.
    AddPreview(Line);
  end;
end;

end.
