# Syslog Tools for Delphi XE3

This repository contains two Delphi XE3 desktop tools built around syslog collection and analysis.

## Projects

### SyslogReceiver

Location:
`outputs/`

Features:

- UDP syslog receiver
- Smooth UI with background receive/write threads
- Structured parsing for multiple vendor log formats
- MySQL storage through UniDAC
- Text-file fallback when database connection or writes fail
- Optional Windows auto-run

Entry files:

- `outputs/SyslogReceiver.dpr`
- `outputs/MainForm.pas`

### LogAnalyzer

Location:
`outputs/LogAnalyzer/`

Features:

- MySQL log browsing
- Time-range and keyword filtering
- Grouping by source, severity, facility, host and app
- Trend and distribution charts
- Detail panel linked to the current selected row

Entry files:

- `outputs/LogAnalyzer/LogAnalyzer.dpr`
- `outputs/LogAnalyzer/AnalyzerMain.pas`

## Database

The receiver and analyzer use the same MySQL table definition:

- `outputs/mysql_schema.sql`

The analyzer reuses `SyslogReceiver.ini` first, then falls back to `LogAnalyzer.ini`.

## Notes

- Delphi XE3 project files and source are included.
- Build artifacts such as `.exe`, `.dcu`, `.identcache`, `.local`, and runtime logs are ignored by Git.
