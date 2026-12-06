# GrowthOS

<img src="docs/assets/lockup.png" width="560" alt="GrowthOS · Personal Growth Operating System">

**Understand the world. Understand yourself. Build what matters.**

macOS 优先、单用户、本地优先的个人成长与决策系统。核心闭环：

`Capture → Plan → Act → Reflect → Evidence → Adjust`

不是打卡软件，也不是又一个 Todo List。GrowthOS 关心的是：一条输入能否变成行动、独立输出，以及可复查的经验。

<p>
  <img src="docs/assets/screenshots/today.png" width="49%" alt="Today">
  <img src="docs/assets/screenshots/library.png" width="49%" alt="Library">
</p>
<p>
  <img src="docs/assets/screenshots/lists.png" width="100%" alt="Curated reading lists">
</p>

## 目录

- [已实现的能力](#已实现的能力)
- [设计原则](#设计原则)
- [技术架构](#技术架构)
- [快速开始](#快速开始)
- [数据、备份与隐私](#数据备份与隐私)
- [快捷键](#快捷键)
- [项目结构](#项目结构)
- [测试与验收](#测试与验收)
- [已知边界与后续](#已知边界与后续)
- [文档](#文档)

## 已实现的能力

八个一级模块，全部离线可用：

| 模块 | 已实现 |
| --- | --- |
| **Today** | 每日一句主视觉（换一句/收藏到 Inbox）、翻页时钟、Focus 3、动态时间轴与当前时间线、日程冲突提示、正在读、身体状态、今日复盘入口、已完成折叠 |
| **Calendar** | 日/周/月/议程视图、周视图从今天开始的滚动七天、点击空白建事件、拖动事件改时间、底部拖动改时长、任务拖入生成 TimeBlock、重复规则（日/周/月/年 + COUNT/UNTIL/BYDAY/BYMONTHDAY）、单次例外、此后拆分、跨午夜、DST 墙钟保持、⌘Z 撤销、日程分类（工作/学习/健康/个人/社交/事务）与低饱和颜色、标题智能识别分类 |
| **Inbox** | 全局快速收集、URL 本地规范化、显式转换为任务/日程/书籍/笔记、转换日志与撤销、批量转换逐条报告 |
| **Library** | 图书馆首页（下一本、最近加入、编辑书单）、72 本中英双语书目（中文主标题 + 英文原名）、真实封面书架/列表、12 份精选书单（策展人头像与核验状态）、3 个月 12 本阅读计划、ISBN 校验与去重、书名/ISBN 智能匹配作者与封面、阅读进度、ReadingSession、重读 cycle |
| **Reflection** | 纯文本优先编辑器、700ms 防抖自动保存、关闭 flush、版本冲突不覆盖、手动快照与恢复、日记/周月季年复盘模板、决策日志（复查只追加）、原则修订 supersedes 链、DeepSeek「整理为 Markdown」、Obsidian 单向导出 |
| **Health** | 训练记录与动作组、主观强度、入睡时间 + 睡眠时长 + Apple Watch 评分、起床时间自动推算、手动修正保留原因、7/30 天中位数与缺失夜晚、14 晚睡眠柱状图 |
| **Growth** | 5 项核心能力 + 2 个长期支撑、证据时间线（链接真实对象 + 用户解释）、目标与复查日、能力停用不丢证据 |
| **Insights** | 近 12 个月复利账本、累计阅读曲线、月度账本、连续性、本期指标与分母；不做趋势预测 |

基础设施：

- SQLite 数据库 + 8 个只追加迁移（`001_core` → `008_bilingual_titles`），外键、软删、版本号、UUIDv7。
- 附件按 SHA-256 内容寻址去重；封面与附件本地存储。
- FTS5 全文检索（书籍/笔记/来源条目）+ 中文子串回退。
- 在线备份 API（`sqlite3_backup`）+ manifest SHA-256 + 完整性/外键校验 + 原子恢复 + pre-restore 回滚。
- 完整导出：JSONL + Markdown + 附件 + manifest + ICS。
- 每日滚动备份（可关闭）、回收站恢复；切换模块自动回到书架/列表，不保留上一个详情。
- 克制的动效：侧栏选中位移、书目悬停、累计曲线绘制、每日一句切换、勾选反馈、Toast 弹簧；不改变信息层级。
- 日程本地通知（按 occurrence 排程；拒绝权限仍可保存）。
- AI 层默认关闭；支持 DeepSeek（OpenAI-compatible）与本地规则，API Key 存 Keychain，输出永远只是 Suggestion。
- Obsidian 单向导出，Vault 路径可选；数据库仍是事实源。
- 每日一句本地语录库，可按日切换/收藏到 Inbox；不使用语音播放。

## 个性化演进

- [Personalization & Product Evolution Specification](docs/GrowthOS-Personalization-Spec.md)

## 产品基线

当前实现以 **GrowthOS 2.0 产品设计基线** 为准：

- [产品基线（冻结稿）](docs/product-baseline-2.0.md)
- [Design System 1.0](docs/design/growthos-design-system.md)
- [Today / Library / Reflection 页面规范](docs/design/pages-core-three.md)
- [四个核心页面交互规范](docs/ux-core-4-pages.md)
- [现状与目标收敛图](docs/convergence-map.md)

设计原则：Editorial · Minimal · Warm · Precise。产品只做个人成长与生活管理，不承担 Research OS 与 WealthOS 的职责。

## 设计原则

1. **不制造额外工作。** 能自动汇总的内容不要求重复输入；Today 与 Insights 是只读派生视图。
2. **不让收藏取代阅读。** 书架是长期候选，读书是实际 Session 和 note。
3. **不让 AI 代替思考。** AI 只追问、指出证据缺口，不静默改写原文。
4. **不以打卡代替成长。** 能力必须有真实成果证据，不显示伪精确分数。
5. **不依赖外部服务运行。** 核心数据与功能完全本地可用。
6. **所有重要内容可追溯。** 推荐、决策、AI 建议都保留来源与原始对象 ID。

视觉上刻意避开「AI 仪表盘」：暖纸底色、细规则线、New York 衬线标题、SF Pro 正文、墨蓝强调色与赭石点；不使用渐变卡片、发光、阴影堆叠或每个区块都套圆角卡片。品牌标识与 WealthOS 同系列（G + 向上箭头），保留箭形，仅把颜色从绿色改为墨蓝；母版保存在 `Resources/Brand/`。

## 技术架构

- **SwiftUI + 少量 AppKit**（文件选择、窗口、Finder）。
- **SQLite3 C API + 自研轻量数据层**（`Database` / `DatabasePool` / `Migrator`），没有外部 Swift 依赖，保证离线可构建。
- **模块化单体**：Feature → ApplicationService → Database；UI 不接触 SQL。
- 写入统一走 `DatabasePool.write` 事务；服务层返回领域错误（Validation / Conflict / NotFound / Storage / Permission / Network）。
- 时间：UTC 毫秒 + IANA zone / local_date；全天事件用当地日期半开区间；重复事件按墙钟展开。
- 主键：UUIDv7（同毫秒单调计数器），外部接口保持字符串。

详细设计见 [docs/architecture.md](docs/architecture.md)。

## 快速开始

要求：macOS 14+，Swift 6 工具链（Command Line Tools 即可，无需 Xcode）。

```bash
# 1. 构建核心与测试
swift build
swift run growthos-tests

# 2. 打包可双击运行的 .app
./scripts/build-app.sh debug      # 或 release
open dist/GrowthOS.app
```

首次启动会引导选择资料库位置、可选目标、导入（可跳过）与第一条任务。数据默认位于：

```
~/Library/Application Support/GrowthOS/
├── growthos.sqlite
├── attachments/ab/<sha256>
├── backups/
└── exports/
```

可在设置中查看位置、立即备份、验证备份、完整导出、恢复快照、清理孤儿附件与查看回收站。

删除：书籍详情、笔记编辑器、任务 Inspector、日程 Inspector、睡眠/训练行内都有删除入口；删除后进入「设置 → 回收站」，可恢复或彻底删除。

> 开发说明：`--args -route library` 可直接打开指定模块，便于演示与截图；`-route` 仅影响启动页面。

## 数据安全

备份策略、恢复步骤与仍然存在的风险见 [docs/data-safety.md](docs/data-safety.md)。

## 数据、备份与隐私

- 默认不联网。AI 关闭时不发任何请求；开启后当前版本也只运行本地规则审阅。
- API Key 不写入数据库；当前版本没有外部模型调用，因此没有 Keychain 依赖。
- 日志只记录错误码与操作，不写日记正文、健康记录或完整提示词。
- 备份包含 schema 版本、文件 SHA-256 与创建时间；恢复前先验证哈希、`integrity_check` 与外键，再原子替换；失败自动回滚到 pre-restore 副本。
- 导出格式开放：JSONL（逐表）+ Markdown（笔记）+ 附件 + ICS；迁移或停止使用都不会被锁定。
- 书名与封面版权归原出版方；封面取自 Open Library 公开接口，仅用于个人书架展示，可在书籍详情替换。

## 快捷键

| 快捷键 | 行为 |
| --- | --- |
| `⌘K` | 命令面板 |
| `⌘F` | 搜索 |
| `⌘N` | 新建任务 |
| `⇧⌘N` | 新建日程 |
| `⌥⌘N` | 新建笔记 |
| `⇧⌘K` | 快速收集 |
| `⌘,` | 设置 |
| `⌘Z` | 撤销日历拖动/缩放（系统 UndoManager） |
| `⇧⌘B` | 立即备份 |
| `⌘1…⌘8` | 切换模块 |

## 项目结构

```
Sources/
├── GrowthOSCore/          # 领域模型、SQLite、迁移、服务、种子
│   ├── Database/          # Database / Migrator / FTS
│   ├── Domain/            # 实体与值对象
│   ├── Services/          # Task / Calendar / Library / Reflection / ...
│   └── Support/           # UUIDv7 / 日期 / ISBN / 错误
├── GrowthOSApp/           # SwiftUI
│   ├── App/               # AppStore、RootView、Sheets、Inspector、通知
│   ├── DesignSystem/      # Theme、Card、Kicker、Markdown
│   ├── Components/
│   └── Features/          # 八个模块 + Settings
└── growthos-tests/        # 无 XCTest 依赖的验收测试运行器
Resources/
├── AppIcon.icns
├── Covers/                # 种子书的 GrowthOS Library 系列封面
└── Brand/                 # 品牌母版（WealthOS 同系列）
docs/
├── architecture.md
├── requirements-traceability.md
├── adr.md
├── design-system.md
└── test-report.md
```

## 测试与验收

```bash
swift run growthos-tests
```

当前结果：**31 / 31 通过**。覆盖 UUIDv7、ISBN、日期/DST、迁移与完整性、任务状态机与 Focus 上限、重复规则（COUNT/UNTIL/月末/DST/例外/拆分）、跨午夜、时间块撤销与版本冲突、书籍去重与离线手填、阅读周期、自动保存冲突与版本恢复、决策/原则、Inbox 转换撤销、睡眠中位数、能力证据、中文搜索、指标分母、备份篡改检测与恢复、导出、AI 关闭与建议边界、封面附件去重、回收站恢复、Obsidian 导出与精选书单元数据。

详见 [docs/test-report.md](docs/test-report.md) 与 [docs/requirements-traceability.md](docs/requirements-traceability.md)。

## 已知边界与后续

对照蓝图 v0.2，以下部分仍是 Phase 1.5/2 范围，代码中保留数据模型或接口但未声称完成：

- **外部 AI**：已接 DeepSeek（需自备 API Key）；OpenAI/其他 Provider 未接。整理结果仍需确认才写入。
- **内容发现管线**：Source / SourceItem / Claim / Recommendation 表与透明排序已就绪，但 RSS 抓取、播客元数据、访谈抽取未实现；不会伪造推荐。
- **导入**：Onboarding 明确「稍后导入」；CSV / Markdown 批量导入尚未实现。
- **Obsidian**：只做单向导出，不回读 Obsidian 修改；Vault 冲突策略是最小实现。
- **播客**：数据层以 SourceItem 承载，独立节目/单集/播放进度 UI 未实现。
- **Insights 图表**：时间分配为条形列表，其余为带分母的指标卡；未做完整图表库。
- **通知**：本地通知已接入，但未做提醒权限引导的完整首次流程。
- **UI 自动化**：测试覆盖核心领域与数据层；拖拽/键盘等 UI 冒烟目前依赖手工。
- 无云同步、无移动端、无内置播客播放器（与蓝图 Phase 4 一致）。

## 文档

- [架构与数据模型](docs/architecture.md)
- [需求追踪矩阵](docs/requirements-traceability.md)
- [架构决策记录 ADR](docs/adr.md)
- [设计系统](docs/design-system.md)
- [测试报告](docs/test-report.md)

蓝图来源：《GrowthOS 产品设计与软件工程蓝图 v0.2》与《GrowthOS.docx》。
