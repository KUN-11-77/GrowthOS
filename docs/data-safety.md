# GrowthOS 数据安全与备份

目标：本地优先、数据可恢复、升级不丢数据。

## 数据位置

默认：

```
~/Library/Application Support/GrowthOS/
├── growthos.sqlite
├── growthos.sqlite-wal
├── growthos.sqlite-shm
├── attachments/ab/<sha256>
├── backups/
└── exports/
```

- SQLite 使用 WAL；关闭应用时 WAL 会落盘。
- 附件按 SHA-256 内容寻址，数据库只保存引用。
- 可在「设置 → 本地资料库」查看并打开目录。

## 自动备份

1. **每日备份**：启动后延迟 3 秒，如果当天还没有备份，创建一份完整快照。
2. **退出备份**：正常退出时，如果距上次备份超过 2 小时，再创建一份。
3. **迁移前备份**：数据库 schema 升级前，先写 `backups/pre-migration/growthos-vN-时间.sqlite`；备份失败则中止迁移。
4. **手动备份**：设置 → 立即备份。
5. **恢复前快照**：恢复旧备份前，当前资料库会先复制到 `backups/pre-restore`。

默认保留最近 **14** 份完整快照；每份包含数据库、附件与 manifest（SHA-256）。

## 快照内容

- `growthos.sqlite`
- `attachments/`
- `manifest.json`：schema 版本、应用版本、创建时间、文件哈希

「验证最近备份」会校验哈希、数据库完整性与外键；失败会明确报错，不会静默恢复。

## 恢复

设置 → 备份与恢复 → 选择快照 → 恢复。

- 恢复前校验 manifest 与文件哈希。
- 恢复使用原子替换；失败时保留当前资料库。
- 旧快照会保留在 `backups/pre-restore`。

## 导出

设置 → 完整导出：

- JSONL（逐表）
- Markdown（笔记）
- 附件
- manifest
- ICS（日历）

导出目录在 `exports/`，可复制到其他磁盘或云盘。

## 仍然存在的风险

- 本地磁盘损坏、误删 `Application Support/GrowthOS`、系统重装未迁移。
- 备份与主数据库在同一磁盘；磁盘损坏会同时丢失。
- 强制退出/崩溃前的最后几分钟只存在 SQLite WAL，尚未进入快照。
- 当前没有云同步；不要把 SQLite 数据库直接放进 iCloud/Dropbox 同步目录，WAL 文件可能造成不一致。

## 建议

1. 每月「验证最近备份」一次。
2. 每周「完整导出」到另一块磁盘或可信云盘。
3. 使用 Time Machine 覆盖 `~/Library/Application Support/GrowthOS`。
4. 升级前保留一份手动备份。
5. 不要手动删除 `backups/` 或 `pre-migration/`。
