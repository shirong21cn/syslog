# bin 分支说明

这个分支用于存放可直接分发的编译产物，不作为日常源码开发分支使用。

当前内容：

- `bin/SyslogReceiver/`
  - `SyslogReceiver.exe`
  - `SyslogReceiver.ini`
  - `mysql_schema.sql`
- `bin/LogAnalyzer/`
  - `LogAnalyzer.exe`
  - `LogAnalyzer.ini`

建议：

1. 日常开发和源码修改在 `main` 分支进行。
2. 每次确认编译通过后，再把最新编译结果同步到 `bin` 分支。
3. 不在这个分支中提交运行日志、缓存文件或 Delphi 中间产物。
