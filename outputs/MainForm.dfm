object FrmSyslogReceiver: TFrmSyslogReceiver
  Left = 0
  Top = 0
  Caption = 'Syslog Receiver'
  ClientHeight = 520
  ClientWidth = 820
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -11
  Font.Name = 'Tahoma'
  Font.Style = []
  OldCreateOrder = False
  Position = poScreenCenter
  OnClose = FormClose
  OnCreate = FormCreate
  PixelsPerInch = 96
  TextHeight = 13
  object TopPanel: TPanel
    Left = 0
    Top = 0
    Width = 820
    Height = 152
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object LblPort: TLabel
      Left = 16
      Top = 18
      Width = 24
      Height = 13
      Caption = 'Port'
    end
    object LblFile: TLabel
      Left = 144
      Top = 18
      Width = 39
      Height = 13
      Caption = 'Log file'
    end
    object LblStatus: TLabel
      Left = 16
      Top = 76
      Width = 72
      Height = 13
      Caption = 'Status: stopped'
    end
    object LblReceived: TLabel
      Left = 176
      Top = 76
      Width = 56
      Height = 13
      Caption = 'Received: 0'
    end
    object LblDropped: TLabel
      Left = 312
      Top = 76
      Width = 52
      Height = 13
      Caption = 'Dropped: 0'
    end
    object LblLastSource: TLabel
      Left = 440
      Top = 76
      Width = 67
      Height = 13
      Caption = 'Last source: -'
    end
    object LblLastLength: TLabel
      Left = 16
      Top = 100
      Width = 58
      Height = 13
      Caption = 'Last len: -'
    end
    object LblLogFilePath: TLabel
      Left = 144
      Top = 100
      Width = 47
      Height = 13
      Caption = 'Log file: -'
    end
    object LblStorageStatus: TLabel
      Left = 16
      Top = 124
      Width = 82
      Height = 13
      Caption = 'Storage: stopped'
    end
    object LblStorageError: TLabel
      Left = 176
      Top = 124
      Width = 36
      Height = 13
      Caption = 'Error: -'
    end
    object ChkAutoRun: TCheckBox
      Left = 648
      Top = 74
      Width = 156
      Height = 17
      Caption = 'Run at Windows startup'
      TabOrder = 4
      OnClick = ChkAutoRunClick
    end
    object EdtPort: TEdit
      Left = 16
      Top = 37
      Width = 96
      Height = 21
      NumbersOnly = True
      TabOrder = 0
      Text = '514'
    end
    object EdtFile: TEdit
      Left = 144
      Top = 37
      Width = 480
      Height = 21
      TabOrder = 1
      Text = 'syslog.log'
    end
    object BtnStart: TButton
      Left = 648
      Top = 35
      Width = 75
      Height = 25
      Caption = 'Start'
      Default = True
      TabOrder = 2
      OnClick = BtnStartClick
    end
    object BtnStop: TButton
      Left = 729
      Top = 35
      Width = 75
      Height = 25
      Caption = 'Stop'
      Enabled = False
      TabOrder = 3
      OnClick = BtnStopClick
    end
  end
  object MemoLog: TMemo
    Left = 0
    Top = 152
    Width = 820
    Height = 368
    Align = alClient
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -12
    Font.Name = 'Consolas'
    Font.Style = []
    Lines.Strings = (
      'Recent syslog messages will appear here.')
    ParentFont = False
    ReadOnly = True
    ScrollBars = ssVertical
    TabOrder = 1
  end
  object TmrUi: TTimer
    Enabled = False
    Interval = 500
    OnTimer = TmrUiTimer
    Left = 728
    Top = 160
  end
end
