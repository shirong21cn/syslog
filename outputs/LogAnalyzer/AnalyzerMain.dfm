object FrmLogAnalyzer: TFrmLogAnalyzer
  Left = 0
  Top = 0
  Caption = 'Syslog Log Analyzer'
  ClientHeight = 701
  ClientWidth = 1240
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -11
  Font.Name = 'Tahoma'
  Font.Style = []
  OldCreateOrder = False
  Position = poScreenCenter
  OnCreate = FormCreate
  PixelsPerInch = 96
  TextHeight = 13
  object PnlFilters: TPanel
    Left = 0
    Top = 0
    Width = 1240
    Height = 121
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object LblStart: TLabel
      Left = 16
      Top = 16
      Width = 47
      Height = 13
      Caption = 'Start time'
    end
    object LblEnd: TLabel
      Left = 216
      Top = 16
      Width = 41
      Height = 13
      Caption = 'End time'
    end
    object LblSource: TLabel
      Left = 416
      Top = 16
      Width = 33
      Height = 13
      Caption = 'Source'
    end
    object LblSeverity: TLabel
      Left = 616
      Top = 16
      Width = 40
      Height = 13
      Caption = 'Severity'
    end
    object LblFacility: TLabel
      Left = 816
      Top = 16
      Width = 33
      Height = 13
      Caption = 'Facility'
    end
    object LblHost: TLabel
      Left = 16
      Top = 68
      Width = 22
      Height = 13
      Caption = 'Host'
    end
    object LblApp: TLabel
      Left = 216
      Top = 68
      Width = 19
      Height = 13
      Caption = 'App'
    end
    object LblKeyword: TLabel
      Left = 416
      Top = 68
      Width = 42
      Height = 13
      Caption = 'Keyword'
    end
    object LblStatus: TLabel
      Left = 1128
      Top = 39
      Width = 31
      Height = 13
      Caption = 'Ready'
    end
    object DtpStart: TDateTimePicker
      Left = 16
      Top = 35
      Width = 180
      Height = 21
      Date = 46000.000000000000000000
      Time = 46000.000000000000000000
      TabOrder = 0
    end
    object DtpEnd: TDateTimePicker
      Left = 216
      Top = 35
      Width = 180
      Height = 21
      Date = 46000.999988425930000000
      Time = 46000.999988425930000000
      TabOrder = 1
    end
    object CmbSource: TComboBox
      Left = 416
      Top = 35
      Width = 180
      Height = 21
      Style = csDropDownList
      TabOrder = 2
    end
    object CmbSeverity: TComboBox
      Left = 616
      Top = 35
      Width = 180
      Height = 21
      Style = csDropDownList
      TabOrder = 3
    end
    object CmbFacility: TComboBox
      Left = 816
      Top = 35
      Width = 180
      Height = 21
      Style = csDropDownList
      TabOrder = 4
    end
    object EdtHost: TEdit
      Left = 16
      Top = 87
      Width = 180
      Height = 21
      TabOrder = 5
    end
    object EdtApp: TEdit
      Left = 216
      Top = 87
      Width = 180
      Height = 21
      TabOrder = 6
    end
    object EdtKeyword: TEdit
      Left = 416
      Top = 87
      Width = 380
      Height = 21
      TabOrder = 7
    end
    object BtnQuery: TButton
      Left = 1016
      Top = 33
      Width = 95
      Height = 25
      Caption = 'Query'
      TabOrder = 8
      OnClick = BtnQueryClick
    end
    object BtnReset: TButton
      Left = 1016
      Top = 85
      Width = 95
      Height = 25
      Caption = 'Reset'
      TabOrder = 9
      OnClick = BtnResetClick
    end
  end
  object PgMain: TPageControl
    Left = 0
    Top = 121
    Width = 1240
    Height = 580
    ActivePage = TabDashboard
    Align = alClient
    TabOrder = 1
    ExplicitHeight = 639
    object TabDashboard: TTabSheet
      Caption = 'Dashboard'
      ExplicitLeft = 0
      ExplicitTop = 0
      ExplicitWidth = 0
      ExplicitHeight = 0
      object Splitter1: TSplitter
        Left = 0
        Top = 289
        Width = 1232
        Height = 4
        Cursor = crVSplit
        Align = alTop
      end
      object PnlTopCharts: TPanel
        Left = 0
        Top = 0
        Width = 1232
        Height = 289
        Align = alTop
        BevelOuter = bvNone
        TabOrder = 0
        object ChartTrend: TChart
          Left = 0
          Top = 0
          Width = 616
          Height = 289
          Title.Text.Strings = (
            'Events by Hour')
          Align = alLeft
          TabOrder = 0
          ColorPaletteIndex = 13
        end
        object ChartSeverity: TChart
          Left = 616
          Top = 0
          Width = 616
          Height = 289
          Title.Text.Strings = (
            'Severity Distribution')
          Align = alClient
          TabOrder = 1
          ColorPaletteIndex = 13
        end
      end
      object PnlBottomCharts: TPanel
        Left = 0
        Top = 293
        Width = 1232
        Height = 318
        Align = alClient
        BevelOuter = bvNone
        TabOrder = 1
        object ChartSource: TChart
          Left = 0
          Top = 0
          Width = 616
          Height = 318
          Title.Text.Strings = (
            'Top Sources')
          Align = alLeft
          TabOrder = 0
          ColorPaletteIndex = 13
        end
        object ChartApp: TChart
          Left = 616
          Top = 0
          Width = 616
          Height = 318
          Title.Text.Strings = (
            'Top Apps / Types')
          Align = alClient
          TabOrder = 1
          ColorPaletteIndex = 13
        end
      end
    end
    object TabDetails: TTabSheet
      Caption = 'Details'
      ImageIndex = 1
      ExplicitLeft = 0
      ExplicitTop = 0
      ExplicitWidth = 0
      ExplicitHeight = 0
      object Splitter2: TSplitter
        Left = 0
        Top = 401
        Width = 1232
        Height = 4
        Cursor = crVSplit
        Align = alBottom
      end
      object GridLogs: TDBGrid
        Left = 0
        Top = 0
        Width = 1232
        Height = 401
        Align = alClient
        DataSource = DsLogs
        Options = [dgTitles, dgIndicator, dgColumnResize, dgColLines, dgRowLines, dgTabs, dgRowSelect, dgConfirmDelete, dgCancelOnExit]
        ReadOnly = True
        TabOrder = 0
        TitleFont.Charset = DEFAULT_CHARSET
        TitleFont.Color = clWindowText
        TitleFont.Height = -11
        TitleFont.Name = 'Tahoma'
        TitleFont.Style = []
      end
      object MemoDetail: TMemo
        Left = 0
        Top = 405
        Width = 1232
        Height = 206
        Align = alBottom
        ReadOnly = True
        ScrollBars = ssVertical
        TabOrder = 1
      end
    end
  end
  object Conn: TUniConnection
    Left = 1104
    Top = 168
  end
  object QryLogs: TUniQuery
    Connection = Conn
    Left = 1104
    Top = 216
  end
  object DsLogs: TUniDataSource
    DataSet = QryLogs
    OnDataChange = DsLogsDataChange
    Left = 1104
    Top = 264
  end
  object QryAux: TUniQuery
    Connection = Conn
    Left = 1104
    Top = 312
  end
end
