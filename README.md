# Delphi XE3 Syslog 工具集

这个仓库包含两个基于 Delphi XE3 的桌面工具，分别用于：

- 接收并存储 syslog 日志
- 对日志数据库进行查询、筛选和图表分析

## 项目结构

### 1. SyslogReceiver

位置：
`outputs/`

作用：

- 监听 UDP syslog
- 解析多种厂商日志格式
- 使用后台线程写入，界面尽量保持流畅
- 优先写入 MySQL（UniDAC）
- 数据库不可用时自动回退到文本文件
- 支持开机自动运行

主要入口文件：

- `outputs/SyslogReceiver.dpr`
- `outputs/MainForm.pas`

### 2. LogAnalyzer

位置：
`outputs/LogAnalyzer/`

作用：

- 连接 MySQL 日志库
- 按时间范围、来源、严重级别、facility、主机、应用、关键字筛选
- 提供趋势图、分布图、Top 来源/应用统计
- 提供明细表格与详情联动查看

主要入口文件：

- `outputs/LogAnalyzer/LogAnalyzer.dpr`
- `outputs/LogAnalyzer/AnalyzerMain.pas`

## 数据库

接收端和分析端共用同一张日志表，建表脚本在：

- `outputs/mysql_schema.sql`

日志表中已经拆分出常用字段，便于查询和统计，例如：

- `recv_time`
- `source`
- `severity`
- `facility`
- `event_time`
- `host_name`
- `app_name`
- `msg`
- `raw_msg`
- `line_text`

## 配置说明

### SyslogReceiver

运行目录下使用：

- `outputs/SyslogReceiver.ini`

### LogAnalyzer

分析器会优先读取：

- `SyslogReceiver.ini`

如果找不到，再回退读取：

- `outputs/LogAnalyzer/LogAnalyzer.ini`

## 编译说明

开发环境：

- Delphi XE3
- UniDAC
- TeeChart VCL（分析器用图表）

建议：

1. 优先直接打开 `.dpr` 文件
2. 如果 IDE 提示生成/保存 `.dproj`，允许 Delphi 自己生成
3. 编译前确认 UniDAC 组件路径已配置

## 使用流程

### 接收日志

1. 打开 `SyslogReceiver.dpr`
2. 配置监听端口和日志文件
3. 如需写入 MySQL，配置 `SyslogReceiver.ini`
4. 启动接收

### 分析日志

1. 打开 `LogAnalyzer.dpr`
2. 确认数据库连接配置
3. 选择时间范围和筛选条件
4. 查看图表与详情

## 说明

- 仓库中包含 Delphi XE3 工程文件和源码
- `.exe`、`.dcu`、`.identcache`、`.local`、运行日志等编译产物已经通过 `.gitignore` 排除


编译好的文件在bin目录中
