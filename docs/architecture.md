# 架构与数据模型

## 1. 目标与约束

- macOS 优先、单用户、本地优先；离线核心功能完整。
- 模块化单体：一个可执行 App + 一个 Core 库；不引入网络依赖即可构建。
- SQLite 是唯一规范事实源；Markdown 是导出/交换格式，不是第二事实源。
- Today、Insights 只读派生；任何写入都归属某个模块的 ApplicationService。
- 时间与关系必须可恢复：软删、版本号、事务、备份、附件哈希。

## 2. 分层

```
SwiftUI Features
      │ 只调用 ApplicationService / 只读 DTO
      ▼
GrowthOSCore.Services
  TaskService          CalendarService        InboxService
  LibraryService       ReflectionService      HealthService
  GrowthService        InsightsService        SearchService
  BackupService        ExportService          AIService
  SeedService          TrashService           ObjectLinkService
      │
      ▼
DatabasePool（串行、事务、嵌套 savepoint）
      │
      ▼
SQLite + FTS5 + 文件系统附件
```

- `Database` 封装 C API：prepare/bind/step、事务、`sqlite3_backup`、完整性检查。
- `DatabasePool` 用递归锁串行化访问；写操作用 `BEGIN IMMEDIATE`，嵌套写用 SAVEPOINT。
- Feature 不接触 SQL；错误统一为 `DomainError`。
- 附件通过 `AttachmentStore` 写入：临时文件 → fsync → 移到 `attachments/ab/<sha256>` → 数据库引用；失败清理。

## 3. 模块所有权

| 模块 | 拥有写入的对象 |
| --- | --- |
| Calendar | Task / Event / EventException / TimeBlock / Activity / FocusItem |
| Library | Book / Author / ReadingCycle / ReadingSession / Collection / Person / Source / SourceItem / Claim / Recommendation / DiscoveryCandidate |
| Reflection | Note / NoteVersion / JournalEntry / Decision / Principle |
| Health | Workout / ExerciseSet / WorkoutTemplate / SleepRecord |
| Growth | Capability / Goal / EvidenceLink |
| Inbox | InboxItem / ConversionLog |
| Infrastructure | Attachment / Backup / AISuggestion / ConsentLog / ExternalReference |
| Today / Insights | 只读 |

跨模块关联写 `object_links`，由 `ObjectLinkService` 检查两端对象存在；删除只做软删，恢复后关系自动复活。

## 4. 数据字典（迁移 001–005）

所有事实表：`id TEXT PRIMARY KEY`、`created_at`、`updated_at`（UTC 毫秒）、`deleted_at`、`version`。

**001_core**
`tasks, focus_items, events, event_exceptions, time_blocks, activities, notes, note_versions, journal_entries, decisions, principles, object_links, audit_log, attachments, external_references, inbox_items, conversion_log, app_settings, schema_migrations`

**002_library**
`books, authors, book_authors, collections, collection_items, reading_cycles, reading_sessions, people, sources, source_items, claims, recommendations, recommendation_evidence, discovery_candidates`

**003_health_growth**
`workout_templates, workouts, exercise_sets, sleep_records, capabilities, goals, evidence_links`

**004_discovery**
`ai_suggestions, consent_log`

**006_curation**
`collections` 增加 `curator, source_note, description, verification_state, is_curated`；精选书单以 `is_curated=1` 区分于七条基础阅读路线。

**005_fts**
`books_fts, notes_fts, source_items_fts` 与触发器；迁移末尾重建并校验。

关键约束：

- `books.isbn13` 在非空且非软删时唯一（部分唯一索引）。
- `source_items.canonical_url` 唯一。
- `journal_entries(kind, local_date)` 唯一。
- `event_exceptions(event_id, occurrence_start_at)` 唯一。
- `focus_items(local_date, task_id)` 唯一；业务层再限制 3 项。
- 状态枚举用 `CHECK` 固化：Task、Book、Note privacy/status、Inbox、Goal、Sleep。
- 跨类型 `object_links.from_id/to_id` 不能用单外键，由服务层检查 + 完整性扫描兜底。

## 5. 时间与重复

- 瞬间时间：UTC 毫秒；用户可见日期：IANA zone 或 `local_date`。
- 一天为 `[当地 00:00, 次日 00:00)`；跨日事件按相交出现在两天。
- 全天事件存 `start_local_date/end_local_date` 半开区间，同时保留 UTC 边界用于排序。
- RRULE 子集：`FREQ=DAILY|WEEKLY|MONTHLY|YEARLY`、`INTERVAL`、`COUNT`、`UNTIL`、`BYDAY`（含 `1MO/-1FR`）、`BYMONTHDAY`。
- 展开时以开始时刻的墙钟时/分/秒重建每个 occurrence，跨 DST 不漂移；可见区间最多一年。
- 单次修改写 `event_exceptions`；「此后」拆分规则并写 `predecessor_id`；删除单次只写取消例外。
- 计划与实际分离：`TimeBlock` 只表示计划；只有用户显式开始/结束或补录才生成 `Activity`。

## 6. 搜索

- FTS5 `unicode61 remove_diacritics 2`，`bm25()` 排序。
- 中文分词质量有限，因此 FTS 无结果或空查询时回退 `LIKE '%词%'` 子串匹配。
- 结果返回类型、标题、上下文片段与更新时间；排序按更新时间而非「相关性分数」对外展示。
- 触发器维护书籍/笔记/来源条目的 FTS；作者变更后由 LibraryService 重建该书的 FTS 行。

## 7. 备份与恢复

`BackupService.createSnapshot`：

1. 在目标目录创建 `growthos.sqlite`（`sqlite3_backup` 一致性快照）。
2. 复制 `attachments/`，保持相对路径。
3. 写 `manifest.json`：schemaVersion、createdAt、每个文件的 SHA-256/字节数。
4. 按保留数清理旧快照（默认 7）。

`verify`：解码 manifest → 校验每个文件哈希 → 打开临时库 `PRAGMA integrity_check` → `pragma_foreign_key_check` → schema 不得高于当前应用。

`restore`：验证 → 当前库复制到 `backups/pre-restore-<ts>` → 关闭连接 → 原子替换 DB 与附件 → 重开 → 再次校验 schema/完整性 → 失败回滚。

导出：`data/<table>.jsonl`、`notes/*.md`、`attachments/`、`events.ics`、`manifest.json`。

## 8. 错误与恢复

| 领域错误 | 场景 | UI 行为 |
| --- | --- | --- |
| Validation | 标题为空、ISBN 错误、结束早于开始 | 就地提示，不写库 |
| Conflict | 笔记版本过期、时间块版本过期、ISBN 重复 | 不静默覆盖；给出合并/刷新/另存 |
| NotFound | 软删对象、悬空目标 | 提示可恢复 |
| Storage | 磁盘/DB/完整性 | 保留内存草稿，提供重试 |
| Permission | 通知权限、AI 授权 | 功能可继续，状态可见 |
| Network | 未来外部抓取/AI | 本地功能不受影响 |

## 9. 并发与性能

- 单写队列、本地同步查询；数据规模为个人量级，UI 直接读取缓存后的 DTO。
- 列表查询均有上限；日历展开上限一年；重复规则迭代上限 20000 次。
- 备份/恢复会关闭并重开连接；恢复后 `AppStore.refresh()` 重新拉取全部缓存。
- 索引：任务状态+到期、事件区间、时间块开始、阅读 Session、对象链接两端、证据时间线等。

## 10. 种子与品牌

- 首次启动种子：七项能力、七条阅读路线、72 本中英候选书、12 份人物/领域精选书单、人物/来源研究队列、四个训练模板。
- 种子书不伪造「某人推荐」；出处写「蓝图种子书单（未核验个人推荐，仅作候选）」。
- 72 本书覆盖中英文；7 条基础路线 + 12 份人物/领域精选书单。精选书单记录策展人、来源说明与 `unverified` 状态，UI 显示「待逐条核验」。
- 真实封面来自 Open Library 公开封面接口，按 ISBN 缓存为附件；用户可在书籍详情替换为本地图片。封面只用于个人书架展示。
- 封面资源存 `Resources/Covers/<isbn>.jpg`，首次启动写入附件并关联；用户可在书籍详情替换为任意本地图片。
- 品牌母版存 `Resources/Brand/`，与 WealthOS 同系列（箭形）；当前配色为墨蓝，通过色相/双色调映射从母版生成，不重新绘制图形。
- AI：`AIService` 保存 Suggestion；DeepSeek 通过 `DeepSeekClient` 调用，Keychain 存 Key，请求前展示范围。
- Obsidian：`ObsidianExporter` 单向写 Markdown，不读回。
