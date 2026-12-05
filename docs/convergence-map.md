# GrowthOS 2.0 — 现状与目标收敛图

状态：Design Freeze 配套稿  
目的：说明“保留什么、改什么、暂缓什么”，避免边开发边改架构。

---

## 1. 已一致（不需要重构）

| 决策 | 当前实现 | 结论 |
| --- | --- | --- |
| 8 个一级入口 | `AppRoute` 8 个业务模块 | 保持 |
| Task / Event / TimeBlock / Activity 分离 | 独立表与服务 | 保持 |
| Today 只聚合 | `TodayView` 读取 tasks/events/blocks/books/health/notes | 保持 |
| Inbox 独立 | `inbox_items` + 转换日志 | 保持 |
| 自研日历 | `events`、`event_exceptions`、`time_blocks` | 保持 |
| 重复规则 | RRULE 子集 + 单次例外/拆分 | 保持 |
| 本地优先 | SQLite + 附件 + 备份 + 导出 | 保持 |
| AI 不直接写 | `ai_suggestions` + consent + 预览 | 保持 |
| 推荐出处 | `recommendations`、`recommendation_evidence` | 保持 |
| 笔记版本 | `notes` + `note_versions` | 保持 |
| 软删/恢复 | `deleted_at` + Trash | 保持 |

---

## 2. 需要收敛（Phase 1）

### 2.1 能力层级：7 并列 → 5 + 2

当前：7 个能力平铺。  
目标：核心 5（复杂问题解决、逻辑因果、表达沟通、执行组织、商业金融）+ 支撑 2（持续学习、身心健康）。

**改动**
- schema v7：`capabilities.layer TEXT NOT NULL DEFAULT 'core'`；`阅读学习`、`身心基础` 设为 `support`。
- `GrowthView` 分两段展示；统计仍按 7 个档案。
- 目标/证据/笔记关联不变，不迁移数据。
- 更新种子名称（可选，按 2.0 文档统一措辞）。

**验收**
- 迁移后 7 条能力、证据数量不变。
- 分组正确；停用支撑能力不影响核心能力。
- 测试：v6→v7、fresh seed、evidence count。

### 2.2 Library 信息架构

当前：书架 / 书单 / 阅读记录 / 来源。  
目标：My Library（Books 等）/ Discover / People & Sources；阅读记录并入资源详情。

**Phase 1（低风险）**
- Tab 改名：`我的图书馆` / `书单` / `阅读日志` / `人物与来源`。
- 阅读日志保留为视图，不新增对象；书籍详情增加 Sessions/Notes 区。
- 来源页明确区分“人物 / 来源 / 候选”。

**Phase 2（资源化）**
- 新增 `resources` 超表或 `resource_kind`；books 作为 subtype。
- Articles/Podcasts/Courses/Videos/Topics 详情页。
- Discover 独立工作区；候选确认才入库。

**不做什么**
- 不把阅读记录拆成新对象。
- 不把 Discover 做成 AI 书单生成器。
- 不伪造名人推荐；保留“待核验”。

### 2.3 Insights：复利账本 + 五面板

当前：12 个月复利账本（用户明确认可）。  
目标：Time Allocation / Learning / Health / Growth Timeline / Decision Review。

**策略**
- 复利账本作为默认“Growth”面板保留。
- 增加顶部面板切换：成长 / 时间 / 学习 / 健康 / 决策。
- 每面板只读聚合；显示样本天数、缺失、口径。
- 不覆盖现有账本，不一次性重写。

**验收**
- 每个数字可追溯到查询口径。
- 分母为零显示 “—”，不显示 0%。
- 缺失月份留空，不补零。

### 2.4 Today

当前：每日一句主视觉 + 翻页时钟 + Focus + 动态时间轴 + 右栏 Continue/Body/Reflect。  
目标：行动中枢，30 秒可判断。

**保持**
- 每日一句（用户明确喜欢；编辑层，不进入统计）。
- 翻页时钟、动态时间轴。
- Focus 上限 3。

**补齐**
- Daily Snapshot 的“今日阅读/训练/睡眠/复盘”语义（当前右栏已有，补阅读今日 Session）。
- Quick Capture 全局入口（⌘N）在 Today 可见。
- 空态与错误态审计。

### 2.5 Calendar

当前：Week 从今天滚动 7 天；Task 拖入生成 TimeBlock；重复/例外/拆分/Undo。  
目标：Week 为主，周一或滚动周待定；右侧未排期任务区可折叠。

**决策 D7**：周起始采用“今天开始的滚动 7 天”（已实现，用户明确要求），与文档“周一”冲突。  
建议：保留滚动周，设置中提供“周一开始”选项（Phase 2）。

---

## 3. 技术决策

| 项 | 2.0 文档 | 当前 | 建议 |
| --- | --- | --- | --- |
| 数据库 | SQLite + GRDB | SQLite C API + Repository | **保留 C API**（D1）；GRDB 不是产品基线 |
| 测试 | XCTest + UI | 自建断言 + 手工 UI | 保留自建；补 UI 冒烟脚本 |
| 架构 | MVVM + Modular | SwiftUI + Service/Database 分层 | 保持；不引入新框架 |
| AI | Provider Abstraction | Local + DeepSeek | 保持；补 OpenAI 适配即可 |
| 搜索 | FTS5 | FTS5（books/notes/source_items） | 保持 |

> 产品基线不绑定具体库；D1 确认后写入 ADR。

---

## 4. 迁移顺序（不破坏现有数据）

1. **v7 capability layers**：加列、回填、测试；UI 分组。
2. **Library 文案与详情整合**：不改表；阅读日志视图化。
3. **Insights 面板导航**：抽出 `InsightsPanel`，账本为默认。
4. **Today Snapshot 补齐**：只读聚合，不改对象。
5. **Calendar 周起始选项**：Phase 2。
6. **Resource 统一**：Phase 2，独立迁移与双写校验。
7. **Discover/People & Sources 扩展**：Phase 2。

每一步都必须：迁移测试、备份恢复测试、真实数据冒烟、更新 `requirements-traceability.md`。

---

## 5. 风险

| 风险 | 影响 | 缓解 |
| --- | --- | --- |
| 能力改名导致用户认知断裂 | 中 | 保留 ID；只改显示名；旧名做 alias |
| Library 资源化一次性重写 | 高 | Phase 2；books 先做 subtype；双读校验 |
| Insights 面板堆叠 | 中 | 默认账本；其余按需加载；口径常显 |
| AI 范围扩大 | 高 | 保持 Suggestion/consent；按功能逐项开放 |
| 周起始冲突 | 低 | 设置项；不硬改现有用户习惯 |

---

## 6. 待确认

- **D1** 保留 SQLite C API（建议）
- **D2** Today 每日一句保留（建议）
- **D3** Library 阅读日志保留为视图（建议）
- **D4** Insights 复利账本为默认面板（建议）
- **D5** Resource 统一放 Phase 2（建议）
- **D6** v7 增加 capability.layer（建议）
- **D7** Calendar 周起始：滚动 7 天 vs 周一（建议保留滚动，设置项后加）

确认后，按 `docs/ux-core-4-pages.md` 进入实现；未确认前不新增功能。
