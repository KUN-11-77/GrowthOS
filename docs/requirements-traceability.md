# 需求追踪矩阵

状态：`✅ 完成` / `◐ 部分完成（有明确边界）` / `○ 未实现（已记录）`。

所有 P0 需求均映射到：页面/组件 → 服务 → 数据表 → 验收测试。测试名与 `Sources/growthos-tests/main.swift` 中的用例一致。

## A. Today

| REQ | 需求 | 实现 | 数据 | 验收 | 状态 |
| --- | --- | --- | --- | --- | --- |
| TOD-01 | 今日聚合；按本地时区计算；各卡片独立 | `Features/Today/TodayView.swift`、`AppStore.refresh()` | 读取 events/time_blocks/tasks/reading_sessions/workouts/sleep_records/journal | 跨午夜、Today 快照、空状态 | ✅ |
| TOD-02 | Focus 3，最多三项，拖动排序，完成保留 | `TaskService.addFocus/removeFocus/reorderFocus`、`FocusDropDelegate` | `focus_items` | 「任务状态机与 Focus 3 上限」 | ✅ |
| TOD-03 | 快速记录进 Inbox，不猜日程；离线立即 | `QuickCaptureSheet`、`InboxService.capture` | `inbox_items` | 「收集 → 显式转换 → 撤销」 | ✅ |
| TOD-04 | 单日 `[00:00, 次日 00:00)`；跨日相交；重复临时展开；Focus 排序 | `DateUtils.dayInterval`、`CalendarService.occurrences` | — | 「跨午夜事件在两天均出现」「跨日/DST」 | ✅ |
| TOD-05 | 30 秒可说出下一事件与三项重点 | Today 头部 + Focus + 时间轴 | — | 手工冒烟（见测试报告） | ✅ |
| TOD-06 | 每日一句：本地语录、换一句、收藏 Inbox（无语音） | `QuoteLibrary`、`TodayView` | `inbox_items` | 手工冒烟 | ✅ |

## B. Library

| REQ | 需求 | 实现 | 数据 | 验收 | 状态 |
| --- | --- | --- | --- | --- | --- |
| LIB-01 | 书架三种视图；元数据/封面/目标/出处；ISBN 去重；状态机；删除可恢复 | `LibraryView`、`BookDetailView`、`LibraryService`、`TrashService` | `books/authors/book_authors/collections/attachments` | 「书籍 ISBN 去重、离线手填、软删恢复」「封面附件去重」「回收站」 | ✅ |
| LIB-07 | 72 本中英书目、真实封面、七条路线 + 十二份人物/领域精选书单，标明策展人与核验状态 | `LibraryView`（书架/书单/来源/阅读记录）、`SeedService` | `collections`(006)、`collection_items`、`books`、`attachments` | 种子与精选书单断言 | ✅ |
| LIB-08 | 书籍封面支持真实图片与本地替换 | `BookCoverView`、`AttachmentStore`、`BookDetailView` | `attachments/books.cover_attachment_id` | 「封面附件」 | ✅ |
| LIB-02 | 阅读记录：起止、页码/百分比、观点/质疑/应用；不超总页数；独立文章用 Note 关联 | `ReadingSessionSheet`、`addSession`、`BookDetail` 关联笔记 | `reading_sessions/reading_cycles/object_links` | 「阅读记录、进度上限与重读周期」 | ✅ |
| LIB-03 | Discovery Inbox 候选独立存储；接受后才进书架；去重 | 表 + `acceptCandidate` + `发现` 页 | `discovery_candidates` | 候选接受（手工 + 服务） | ◐ 无抓取管线 |
| LIB-04 | Person/Source/SourceItem/Claim 出处链；未核验不进推荐卡 | `AddSourceSheet`、来源/人物列表；Claim/Recommendation 表与服务排序 | `people/sources/source_items/claims` | 「推荐缺失证据不发布」 | ◐ Claim 录入 UI 未做 |
| LIB-05 | 播客节目/单集/进度/文字稿权利说明 | `source_items` 字段（kind、duration、rights_basis、listening_*） | — | — | ◐ 仅数据层 |
| LIB-06 | 透明推荐：六维权重；缺失来源证据不发布；展示分项 | `LibraryService.rank` | `recommendations/recommendation_evidence` | 「推荐缺失证据不发布」 | ◐ 无真实来源样本 |

## C. Reflection

| REQ | 需求 | 实现 | 数据 | 验收 | 状态 |
| --- | --- | --- | --- | --- | --- |
| REF-01 | Daily/Weekly/Monthly/Quarterly/Annual、Decision、Project Retro、Note 类型 | 模板 `ReflectionTemplate`、`journalEntry`、决策/原则 UI | `notes/journal_entries/decisions/principles` | 「自动保存版本冲突、快照恢复与周复盘唯一」「决策复查只追加…」 | ✅ |
| REF-02 | Markdown 编辑、700ms 防抖、关闭 flush、失败保留、版本快照、@ 关联、AI 审阅不静默改写 | `NotesWorkspace`、`saveDraft`、`snapshot/restoreVersion` | `notes/note_versions` | 冲突/恢复；AI 边界 | ✅ |
| REF-03 | 删除/恢复笔记关系复活 | 软删 + `ObjectLink` 永删关系 | `object_links` | 服务层 | ✅ |
| REF-04 | 随手记录 → DeepSeek 整理为 Markdown；发送范围确认、建议预览、应用前快照 | `OrganizeNoteSheet`、`DeepSeekClient`、`ReadingNotePrompt` | `ai_suggestions` | 「外部 AI 建议仍只以 Suggestion 保存」 | ✅ |
| REF-05 | Obsidian 单向导出，含 frontmatter 与书目 | `ObsidianExporter`、`AppStore.syncNoteToObsidian` | 文件系统 | 「Obsidian 导出」 | ✅ |

## D. Calendar

| REQ | 需求 | 实现 | 数据 | 验收 | 状态 |
| --- | --- | --- | --- | --- | --- |
| CAL-01 | 日/周/月/议程；全天行；未排期任务；拖动/缩放提交事务；⌘Z | `CalendarView`、`TimelineEntryView`、`TaskBlockDropDelegate`、UndoManager | `events/time_blocks/tasks` | 「时间块拖动、版本冲突与撤销」 | ✅ |
| CAL-02 | 重复规则 + 例外；仅此项/此后/全部；通知权限拒绝仍可保存 | `RecurrenceRule`、`editOccurrence`、`ReminderScheduler` | `events/event_exceptions` | 「COUNT/UNTIL/月末」「仅此项/此后」「DST」 | ✅ |
| CAL-03 | 计划 vs 实际；偏差只对有 Activity 的任务计算 | `time_blocks` / `activities` 分离；Insights 不使用计划冒充实际 | `activities` | 「完成任务不自动生成实际耗时」 | ✅ |
| CAL-04 | 跨午夜、DST、重叠、离线、撤销 | 时间轴 + 规则展开 | — | 全部通过 | ✅ |

## E. Health

| REQ | 需求 | 实现 | 数据 | 验收 | 状态 |
| --- | --- | --- | --- | --- | --- |
| HLT-01 | Workout + ExerciseSet；单位显式；计划不自动完成 | `HealthView`、`AddWorkoutSheet`、`HealthService` | `workouts/exercise_sets/workout_templates` | 手工冒烟 | ✅ |
| HLT-02 | 睡眠跨午夜；时长计算/手动修正留原因；7/30 中位数、缺失不当 0 | `AddSleepSheet`、`sleepStats`、`SleepBarChart` | `sleep_records` | 「睡眠跨午夜、中位数与缺失天数」 | ✅ |

## F. Growth

| REQ | 需求 | 实现 | 数据 | 验收 | 状态 |
| --- | --- | --- | --- | --- | --- |
| GRO-01 | 七能力档案；证据链接真实对象并解释；不显示伪精确分数；停用不丢证据 | `GrowthView`、`CapabilityDetailSheet`、`AddEvidenceSheet`、`GrowthService` | `capabilities/evidence_links` | 「能力证据必须解释…停用不丢证据」 | ✅ |
| GRO-02 | Goal 方向/结果/起止/复查；里程碑关联 Task；跨系统只存外部引用 | `CreateGoalSheet`、`goals`、`external_references` | `goals/tasks/external_references` | 手工冒烟 | ✅ |

## G. Insights

| REQ | 需求 | 实现 | 数据 | 验收 | 状态 |
| --- | --- | --- | --- | --- | --- |
| INS-01 | 本地聚合；时间分配/完成率/阅读/写作/健康；分母与样本；不把相关当因果 | `InsightsService.snapshot`、`InsightsView` | 只读聚合 | 「指标口径：零分母…重叠去重」 | ◐ 图表仅时间分配条形 |
| INS-02 | 报告结论需用户编辑确认后写入 Reflection | 「把事实卡带入周复盘」只跳到草稿 | `journal_entries` | 手工 | ✅ |
| INS-03 | 复利账本：近 12 个月累计阅读、月度账本、连续性；缺失不补零 | `InsightsService.accumulation`、`InsightsView` | 只读聚合 | 手工 + 服务 | ✅ |

## H. Inbox / AI

| REQ | 需求 | 实现 | 数据 | 验收 | 状态 |
| --- | --- | --- | --- | --- | --- |
| INB-01 | Capture 文本/URL/书/任务；显式转换；保留原记录与 target_id；批量可撤销 | `InboxView`、`InboxService` | `inbox_items/conversion_log` | 「收集 → 显式转换 → 撤销」 | ✅ |
| AI-01 | Provider 抽象；发送范围/费用/供应商展示；Suggestion 生命周期；Accept 才写业务 | `AIService`、`ai_suggestions`、`consent_log`、AI 面板 | — | 「AI 默认关闭…不写业务记录」 | ✅ |
| AI-02 | DeepSeek 笔记整理/能力分析；Keychain；逐次确认 | `DeepSeekClient`、`OrganizeNoteSheet`、`GrowthAnalysisSheet` | `ai_suggestions` | 「外部 AI 建议…」+ 手工连接测试 | ✅ |

## I. 基础设施与质量门禁

| 需求 | 实现 | 验收 | 状态 |
| --- | --- | --- | --- |
| 迁移 001–013，只追加，外键启用 | `Migrations.swift`、`Migrator` | 「数据库迁移到 v13、外键与完整性」 | ✅ |
| UUIDv7 同毫秒唯一/有序 | `UUIDv7` | 「UUIDv7…」 | ✅ |
| 软删 + 恢复 | `TrashService`、各服务 restore | 「回收站」 | ✅ |
| 附件 SHA-256 去重 | `AttachmentStore` | 「封面附件按哈希去重」 | ✅ |
| FTS5 + 中文回退 | `SearchService`、迁移 005 | 「本地全文搜索」 | ✅ |
| 备份/验证/恢复/篡改检测 | `BackupService` | 「备份快照验证、篡改检测与恢复」 | ✅ |
| JSONL + Markdown + 附件 + manifest + ICS | `ExportService` | 「完整导出」 | ✅ |
| 每日滚动备份 | `AppStore.runDailyBackupIfNeeded` | 手工冒烟 | ✅ |
| 本地通知 + 权限拒绝可保存 | `ReminderScheduler` | 手工冒烟 | ✅ |
| 模块切换重置详情；Library 回到书架 | `AppStore.clearSelection`、`.id(route)` | 手工 | ✅ |
| 性能基线（1 万 Task / 1 万 Note…） | — | 未做合成资料库压测 | ○ |
| UI 自动化、VoiceOver 全量检查 | — | 手工覆盖 | ◐ |

## 明确不声称完成

- 外部 AI 模型调用、费用估算、Provider 切换。
- RSS/播客抓取、访谈抽取、自动发现下的真实推荐网络。
- 书籍 CSV / Markdown 批量导入。
- 云同步、移动端、内置播客播放器、插件系统。
- 医疗建议、投资建议、自动能力打分。
