# GrowthOS 2.0 — 产品设计基线（冻结稿）

状态：**Design Freeze / 待确认 6 项实现决策**
来源：`GrowthOS.docx`（174 页）+ 当前运行版本（schema v7）
适用范围：产品、交互、数据模型、工程实现

---

## 1. 冻结的产品决策

| 问题 | 决策 |
| --- | --- |
| 产品定位 | Personal Growth & Life Operating System |
| 平台 | macOS 优先；Windows 通过独立 Domain / 标准数据格式兼容，不牺牲首版原生体验 |
| 数据 | Local-first；外部平台是可选项，不是运行前提 |
| 一级模块 | 8 个：Today / Calendar / Inbox / Library / Reflection / Health / Growth / Insights |
| 共享能力 | AI、Quick Capture、Search、Relations、Notification、Export、Backup；不占业务入口 |
| 日历 | 自研；外部日历非核心依赖 |
| 对象边界 | Task / Event / Time Block / Activity 严格分离 |
| 时间管理 | Time Blocking；计划与实际可对比，但偏差不视为失败 |
| 阅读 | Library 为中心；推荐必须保留出处 |
| 写作 | Reflection 为中心；笔记是唯一文字事实源 |
| 能力 | 5 项核心能力 + 2 个长期支撑系统 |
| 统计 | Insights 只读聚合；不做预测，不把相关性写成因果 |
| 架构 | Modular Monolith；模块通过服务/接口交换，不跨模块写表 |
| 数据所有权 | 用户完全拥有；可导出、可恢复、可迁移 |

### 非目标

- 不做通用 Todo List、习惯打卡、纯笔记、纯日历。
- 不做科研项目管理（Research OS）、商业/投资研究（WealthOS）。
- 不做 AI 聊天首页；AI 只做上下文内的审阅、追问与整理。
- 不做云端账户体系、实时协作、移动端首发。
- 不以记录数量、连续天数、AI 评分定义成长。

---

## 2. 信息架构与模块边界

### 2.1 四层结构

| 层 | 模块 | 回答的问题 |
| --- | --- | --- |
| 行动 | Today / Calendar / Inbox | 做什么？什么时候做？ |
| 学习 | Library / Reflection | 学什么？理解了什么？ |
| 成长 | Health / Growth | 状态与能力如何？ |
| 反馈 | Insights | 行动产生了什么变化？ |

### 2.2 所有权矩阵

| 模块 | 拥有（唯一写入者） | 读取 | 明确不拥有 |
| --- | --- | --- | --- |
| Today | Focus 选择、Today 布局状态 | Task、Event、TimeBlock、Book、Sleep、Workout、Note | 任务/事件/阅读记录本体 |
| Calendar | Event、Occurrence、Exception、TimeBlock、重复规则 | Task、Goal | Activity、笔记 |
| Inbox | InboxItem、转换日志 | 所有目标类型（只读） | 目标对象本体 |
| Library | Book、Author、Collection、ReadingCycle、ReadingSession、Recommendation、Source、Person、DiscoveryCandidate | Goal、Capability、Note | 笔记正文、日历 |
| Reflection | Note、NoteVersion、JournalEntry、Decision、Principle | Book、Task、Goal、Capability | 阅读进度、任务状态 |
| Health | SleepRecord、Workout、ExerciseSet、WorkoutTemplate | — | 医疗诊断、AI 健康评分 |
| Growth | Capability、Goal、Milestone、EvidenceLink | Note、Decision、ReadingSession、Workout | 证据原文、任务完成状态 |
| Insights | 无（只读） | 所有模块的聚合接口 | 任何业务写入 |

**硬规则**：Library 不直接改 Calendar 表；Today 不复制 Task/Event；Insights 不写业务表；AI 不直接写业务表。

### 2.3 核心工作流

Discover → Capture → Organize → Plan → Execute → Reflect → Evaluate → Improve

每个模块只负责其中一段；跨模块动作通过显式转换（Inbox → Task/Event/Note/Resource）完成，转换可撤销。

---

## 3. 统一对象模型

### 3.1 九类核心对象

| 对象 | 含义 | 当前实现 |
| --- | --- | --- |
| Resource | 书/文章/播客/课程/视频/主题 | `books`（首个 subtype）；后续 `resources` |
| Person / Source | 人物、站点、节目、机构 | `people`、`sources`、`source_items` |
| Goal | 长期方向与阶段目标 | `goals` |
| Capability | 能力档案 | `capabilities` |
| Task | 待完成行动 | `tasks` |
| Event | 确定发生的安排 | `events`、`event_exceptions` |
| Activity | 实际投入 | `activities`、`reading_sessions`、`workouts` |
| Note | 思考与文字 | `notes`、`journal_entries`、`decisions`、`principles` |
| InboxItem | 未整理内容 | `inbox_items` |

Health 专用：`sleep_records`、`workouts`、`exercise_sets`、`workout_templates`。

关系：`object_links`（跨模块）、`evidence_links`（能力证据）、`recommendation_evidence`（推荐出处）、`book_authors`、`collection_items`。

### 3.2 Task / Event / Time Block / Activity

| 对象 | 回答 | 例子 | 不变量 |
| --- | --- | --- | --- |
| Task | 要完成什么 | 写一篇总结 | 完成状态只属于 Task |
| Event | 什么时候确定发生 | 周三 14:00 课程 | 不等同于任务 |
| Time Block | 给任务分配了哪段时间 | 周六 19:00–20:00 阅读 | 不改变 Task 截止日，不标记完成 |
| Activity | 实际发生了什么 | 实际阅读 42 分钟 | 由执行后记录，不由计划推定 |

Routine 不是第五种对象：它是 Event 或 Task 的重复规则。

### 3.3 能力模型（5 + 2）

| 层 | 能力 | 说明 |
| --- | --- | --- |
| 核心 | 复杂问题解决与系统思维 | 建模、拆解、抽象、方案设计 |
| 核心 | 逻辑与因果推理 | 证据、推理、因果识别、批判性思维 |
| 核心 | 表达与沟通 | 写作、演讲、论证、影响力 |
| 核心 | 执行与组织 | 目标拆解、优先级、项目推进、资源配置 |
| 核心 | 商业、金融与世界认知 | 企业、经济、社会、历史、国际视野 |
| 支撑 | 持续学习与知识整合 | 阅读、课程、访谈、实践、输出 |
| 支撑 | 身心健康与精力管理 | 运动、睡眠、恢复、生活质量 |

能力不以单一分数表示；Growth 只保存定义、行为表现、训练方式、证据链接与复查记录。

---

## 4. 四个核心页面的冻结范围

高保真交互规范见 `docs/ux-core-4-pages.md`。

### Today

- 30 秒内回答：今天最重要的事、下一段时间、正在读什么、是否该复盘。
- 结构：Editorial Header（日期/每日一句）、Focus 1–3、动态时间轴、Continue、Snapshot、Quick Capture。
- 每日一句是编辑层，不是业务对象；不参与统计。
- 不做大型仪表盘，不重复创建任务/事件。

### Calendar

- Week 为主视图，Day / Month / Agenda 辅助。
- 点击空白新建、拖动改时间、上下边缘改时长、任务拖入生成 Time Block、Undo。
- 右侧未排期任务区可折叠；小屏自动收起。
- 重复事件支持单次例外与“此后拆分”；冲突只提示，不阻止。
- Inspector 展示计划 vs 实际，但不把偏差当失败。

### Library

- 三个工作区：**My Library**（Books/Articles/Podcasts/Courses/Videos/Topics）、**Discover**、**People & Sources**。
- 书可属于多个 Collection；阅读队列：Inbox / Want to Read / Active / Completed / Archived。
- 推荐必须保留：推荐人、来源、时间、语境、链接；不允许只有一个 AI 分数。
- 阅读记录整合到资源详情；独立“阅读日志”只作为视图，不新增对象。
- 发现候选进入 Discovery Inbox，用户确认后才收藏。

### Reflection

- 五种记录：Daily Journal、Thinking Note、Reading Note、Decision Journal、Retrospective。
- 阅读笔记可从 Library 创建并自动关联资源。
- 自动保存、版本快照、冲突不覆盖、可恢复。
- 决策记录包含：问题、选项、选择、理由、关键假设、预期、复查日、实际结果。
- AI 只审阅/追问/整理；写入前必须确认并保存版本。

---

## 5. 工程与数据可靠性

- SQLite 事务、WAL、只追加迁移、外键、软删、版本号。
- 每日滚动备份、恢复前校验、附件哈希、导出 JSONL/Markdown/ICS。
- 外部 AI：默认关闭；发送前展示范围/供应商/模型；Key 存 Keychain；输出为 Suggestion。
- 隐私：日记、健康、笔记默认本地；日志不泄露正文与凭证。
- 性能基线：1 万 Task / 1 万 Note / 1 万 Activity 下，Today < 150ms，搜索 < 200ms（待压测）。

---

## 6. 路线图与验收

| 阶段 | 内容 | 验收 |
| --- | --- | --- |
| Phase 0 | 本基线、四页高保真、数据字典、ADR | 设计冻结，无未决 P0 |
| Phase 1 | Today / Calendar / Inbox / Reflection 闭环 | 真实日程、拖拽、重复、撤销、自动保存 |
| Phase 2 | Library 资源化、Discover、People & Sources | 封面/元数据/队列/推荐出处/转换 |
| Phase 3 | Health / Growth / Insights 完整分析 | 口径准确、证据可追溯、缺失可见 |
| Phase 4 | AI 阅读/复盘/发现/决策质量 | 建议可追溯、写入前确认、可撤销 |

不以“页面能打开”作为完成标准；验收必须覆盖空态、错误态、离线、恢复与真实数据。

---

## 7. 需要确认的实现决策（建议默认）

| # | 决策 | 建议 | 理由 |
| --- | --- | --- | --- |
| D1 | GRDB vs 现有 SQLite C API | **保留 SQLite C API + Repository 接口** | 当前已稳定、无第三方依赖；GRDB 可作为可选迁移，不影响产品基线 |
| D2 | Today 每日一句 | **保留**，仅作编辑层 | 用户已明确喜欢；不进入统计，不增加对象 |
| D3 | Library 阅读日志 Tab | **保留为视图**，资源详情内合并 | 不新增对象，保留快速回看 |
| D4 | Insights 五面板 vs 复利账本 | **复利账本作为默认面板**，逐步加 Time/Learning/Health/Growth/Decision | 复利是用户核心诉求；不推翻已认可页面 |
| D5 | 统一 Resource 表 | **Phase 2 迁移**，当前 books 作为首个 subtype | 避免一次性重写书库与阅读记录 |
| D6 | 能力层级 | **新增 `layer` 字段（schema v7）**，5 core + 2 support | UI 可分组，证据不迁移 |

> 冻结规则：以上决策确认后，任何变更需新增 ADR；不得在功能开发中悄悄改变对象边界。

---

## 8. 与当前实现的差异摘要

| 项 | 当前 | 2.0 目标 | 处理 |
| --- | --- | --- | --- |
| 一级入口 | 8 | 8 | 已一致 |
| Task/Event/Block/Activity | 已分离 | 已分离 | 已一致 |
| Inbox | 独立 | 独立 | 已一致 |
| AI | Suggestion + consent | 共享服务 | 已一致，补阅读/复盘 |
| 能力 | 7 并列 | 5 + 2 | Phase 1 分组，v7 加 layer |
| Library | 书架/书单/阅读记录/来源 | 三工作区 + 资源类型 | Phase 2 |
| Insights | 复利账本 | 五面板 | 账本为默认，逐步扩展 |
| 技术 | SQLite C / 自建测试 | GRDB / XCTest | 保留现有（D1） |
| Today | 引言主视觉 + Focus + 时间轴 | 行动中枢 | 已接近；补 Continue/Snapshot 语义 |
| 数据对象 | books 专用 | Resource 统一 | Phase 2 |

详细迁移映射见 `docs/convergence-map.md`。
