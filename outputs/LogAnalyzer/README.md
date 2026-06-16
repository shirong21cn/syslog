# Log Analyzer

Delphi XE3 + UniDAC MySQL log analysis tool for `syslog_logs`.

## Features

- Time-range query
- Filters by source, facility, severity, host and app
- Top-N grouped statistics
- Trend chart by hour
- Detail grid with full message fields

## Build

1. Open `LogAnalyzer.dpr` in Delphi XE3.
2. Make sure UniDAC and TeeChart VCL are available.
3. The analyzer first tries `SyslogReceiver.ini` in the EXE directory, then falls back to `LogAnalyzer.ini`.
4. Build and run.
