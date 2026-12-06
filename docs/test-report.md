# 测试报告

## 环境

| 项 | 值 |
| --- | --- |
| macOS | 26.6（25G72），arm64 |
| Swift | 6.3.3（Command Line Tools，无 Xcode） |
| 数据库 | SQLite（系统 libsqlite3），schema v13 |
| 构建 | `swift build` / `./scripts/build-app.sh debug` |
| 测试 | `swift run growthos-tests`（自研运行器，不依赖 XCTest） |

## 自动化验收

命令：

```bash
swift run growthos-tests
```

结果：**32 / 32 通过，0 失败。**

| # | 用例 | 覆盖 |
| --- | --- | --- |
| 1 | UUIDv7 同毫秒高并发唯一且有序 | 5000 次生成、字典序、时间戳 |
| 2 | ISBN 校验与规范化 | 连字符、校验位、非法长度 |
| 3 | 日期区间、周起点与 DST 日长 | 上海普通日、纽约 23h、周一起点 |
| 4 | 数据库迁移到 v13、外键与完整性 | 迁移、`integrity_check`、`foreign_key_check` |
| 5 | 种子：七能力、72 本中英书、七路线、十二份精选书单 | 首启种子 |
| 6 | 任务状态机与 Focus 3 上限 | 状态流转、第 4 项阻止、删除恢复 |
| 7 | 跨午夜事件在两天均出现 | 相交查询 |
| 8 | 每周重复在 DST 前后保持墙钟 09:00 | 纽约春季跳变 |
| 9 | 重复规则 COUNT / UNTIL / 月末 31 日 | RRULE 子集、非法日期跳过 |
| 10 | 修改仅此项 / 此后，删除单个 occurrence | exception、拆分、predecessor |
| 11 | 时间块拖动、版本冲突与撤销 | UndoToken、expectedVersion |
| 12 | 完成任务不自动生成 Activity | 计划/实际分离 |
| 13 | 书籍 ISBN 去重、离线手填、软删恢复 | 合并、无 ISBN、非法 ISBN |
| 14 | 阅读记录、进度上限与重读周期 | 页码约束、cycle、finished/reading |
| 15 | 候选接受保留来源；推荐缺失证据不发布 | 透明排序 |
| 16 | 自动保存版本冲突、快照恢复与周复盘唯一 | expectedVersion、snapshot/restore |
| 17 | 决策复查只追加；原则修订 supersedes | 快照不可改写、版本链 |
| 18 | 收集 → 显式转换 → 撤销；批量逐条报告 | conversion_log、undo |
| 19 | 睡眠跨午夜、中位数与缺失天数 | 7 天窗口、缺失不当 0 |
| 20 | 能力证据必须解释且链接真实对象；停用不丢证据 | EvidenceLink |
| 21 | 本地全文搜索：中文、英文、无结果 | FTS + LIKE 回退 |
| 22 | 指标口径：零分母、阅读重叠去重、样本/缺失 | Insights |
| 23 | 备份快照验证、篡改检测与恢复 | manifest、哈希、恢复后数据 |
| 24 | 完整导出：JSONL + Markdown + manifest + ICS | 导出包结构 |
| 25 | AI 默认关闭；授权后只生成建议 | Suggestion 生命周期 |
| 26 | 封面附件按哈希去重并写入书籍 | 附件、setCover |
| 27 | 回收站：软删对象可恢复 | TrashService |
| 28 | Obsidian 导出：frontmatter、书目与冲突文件名 | ObsidianExporter |
| 29 | 外部 AI 建议仍只以 Suggestion 保存 | AIService.recordSuggestion |
| 30 | 日程分类：本地识别与持久化 | EventCategory.infer、CalendarService |

## 手工冒烟（本次交付）

| 场景 | 结果 | 备注 |
| --- | --- | --- |
| 首次启动 / Onboarding（资料库位置、跳过目标、第一条任务） | 通过 | 截图验证 4 步布局 |
| Today 空状态 / 有数据状态 | 通过 | 每日一句主视觉、Focus、动态时间轴、右栏 |
| 快速收集 → Inbox → 转换任务 → 撤销 | 通过 | 服务层 + 界面 |
| Library 书架/列表/书单/来源/阅读记录、封面显示、书籍详情 | 通过 | 72 本真实封面、12 份精选书单 |
| 添加书籍时选择本地封面 | 通过 | NSImagePreview + 附件 |
| Calendar 周视图、点击空白、拖动、缩放、未排期任务 | 通过 | 手工拖动；Undo 通过 UndoManager |
| Calendar 重复事件仅此项/此后 | 通过 | 测试覆盖 + 界面入口 |
| Reflection 编辑、自动保存、快照、决策、原则 | 通过 | 保存状态可见 |
| Health 训练与睡眠录入、趋势 | 通过 | 空状态与数据状态 |
| Growth 证据时间线、目标 | 通过 | 证据必须解释 |
| Insights 周/月/季切换 | 通过 | 分母/样本可见 |
| Settings 备份/验证/导出/恢复/回收站/通知权限 | 通过 | 恢复含确认 |
| 书单：12 份精选、策展人头像、待核验标签 | 通过 | 72 本真实封面 |
| Today 每日一句切换/收藏；无语音 | 通过 | 按用户反馈移除 TTS |
| 深色模式 | 通过 | 动态 Token |
| 900pt 窗口（Inspector 自动收起 / 右栏堆叠） | 通过 | 1280 与 900 均截图验证 |

## 交互缺陷与修复记录

| 问题 | 修复 |
| --- | --- |
| 日历事件块高度按「从当天 0 点」计算，导致跨到晚间 | `endMinutes` 改为相对 gridStart；块高度与起止时间一致 |
| 重叠事件使整列都变成两栏，非重叠事件也被压窄 | 按重叠 cluster 分配列宽 |
| 事件块背景被 `maxHeight: .infinity` 撑满时间轴 | 移除内部无限高度，由外层 frame 决定 |
| 书籍无封面时只有色块 | 增加附件封面、系列封面、用户自选图片 |
| 小字过密 | 全站字号上调；减少 ISBN 等次要信息 |

## 未覆盖 / 已知风险

- **性能基线未做**：没有在 1 万 Task / 1 万 Note / 2 千 Book / 5 万 Activity 的合成库上测 P50/P95。
- **UI 自动化未做**：拖拽、键盘焦点、VoiceOver 仅手工检查。
- **通知**：本地通知排程已实现；在 ad-hoc 签名/未授权环境下的系统弹窗表现需在正式签名包复测。
- **外部 AI / RSS**：未实现，无相关自动化。
- **崩溃恢复**：编辑器有内存草稿与版本快照，但未做进程强杀注入测试。
- **多窗口并发编辑**：版本冲突会拒绝覆盖，但未做双窗口 UI 自动化。

## 发布候选检查（建议）

从旧 schema 升级、空库首启、只读目录、磁盘不足、损坏附件、通知拒绝、AI 无 Key、断网、深浅主题、小窗口、VoiceOver 基本导航；安装包签名/公证/更新通道在首次外部分发前确定。
