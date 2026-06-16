# Delphi XE3 Syslog Receiver

This is a Delphi XE3 VCL syslog receiver sample.

## Build

1. Prefer opening `SyslogReceiver.dpr` in Delphi XE3. If the IDE asks to create/save a project file, allow it so XE3 generates a native `.dproj`.
2. If you open `SyslogReceiver.dproj` and XE3 reports an `xmlrtl170.bpl` access violation, close Delphi, delete only the local `.dproj`, then open `SyslogReceiver.dpr` instead.
3. Build and run.
4. Keep the default UDP port `514` or change it before starting.
5. Choose a log file path. Relative paths are written beside the executable.
6. To write to MySQL, copy `SyslogReceiver.ini` beside the EXE and set `[mysql] enabled=1`.

## MySQL

The writer thread reads `SyslogReceiver.ini` from the EXE directory.
Database access uses UniDAC with the MySQL provider.

```ini
[mysql]
enabled=1
server=127.0.0.1
port=3306
database=syslog
user=root
password=your_password
table=syslog_logs
```

Create the table with `mysql_schema.sql`. If MySQL cannot connect, or a write fails, the program automatically writes to the text file path shown in the UI.

The database stores parsed columns such as `source`, `pri`, `facility`, `severity`, `event_time`, `host_name`, `app_name`, `msg`, `raw_msg`, and `line_text` for easier querying. Text-file fallback still writes the full formatted line.

## Design

- UDP packets are received by a dedicated WinSock thread.
- Received lines are pushed into a bounded memory queue.
- A dedicated writer thread drains the queue in batches and writes to MySQL or appends UTF-8 text to disk.
- The UI refreshes only every 500 ms and displays a limited recent-message preview.
- Each log line records receive time, source IP/port, PRI, facility, severity, syslog event time, host, app/tag, parsed message and the original raw syslog payload.

Example output:

```text
recv="2026-06-02 10:30:12.123" source="192.168.1.10:514" pri=13 facility="user" severity="notice" event_time="Feb  5 17:32:18" host="router1" app="dhcpd" msg="DHCPACK on 192.168.1.50 to 00:11:22:33:44:55" raw="<13>Feb  5 17:32:18 router1 dhcpd: DHCPACK on 192.168.1.50 to 00:11:22:33:44:55"
```

If the receiver cannot keep up, new packets are dropped after the queue reaches `MAX_QUEUE_ITEMS`; the dropped count is shown in the UI.


CREATE TABLE IF NOT EXISTS syslog_logs (
  id BIGINT NOT NULL AUTO_INCREMENT,
  log_time DATETIME NOT NULL,
  message TEXT NOT NULL,
  PRIMARY KEY (id),
  KEY idx_log_time (log_time)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
