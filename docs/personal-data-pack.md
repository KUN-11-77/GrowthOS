# GrowthOS 个性化数据包

目标：用真实证据计算「能力阶段跃迁」和「长期复利」，而不是用读书数量、打卡天数或自评分。

## 最小数据包（优先）

### 1. research_log.csv

| 列 | 说明 |
| --- | --- |
| date | YYYY-MM-DD |
| project | 项目名，如 VLM-Robustness |
| question | 当天要回答的问题 |
| hypothesis | 当前假设 |
| action | 做了什么 |
| result | 观察到什么，包括失败 |
| next | 下一步最小实验 |
| ai_usage | none / assist / generated |
| evidence_path | 代码、图表、笔记或实验记录路径 |
| minutes | 实际投入 |

### 2. outputs.csv

| 列 | 说明 |
| --- | --- |
| date | 完成/投稿/录用/发布 |
| type | paper / patent / code / prototype / talk / competition / internship / article |
| title | 成果名 |
| role | 你的角色 |
| status | in_progress / submitted / accepted / published / shipped |
| link | DOI、GitHub、 demo、证明 |
| capability | technical / systems / research / communication / business |
| notes | 真实贡献与边界 |

### 3. capability_evidence.csv

| 列 | 说明 |
| --- | --- |
| date | 证据日期 |
| capability | technical_depth / systems_thinking / research_creation / communication / business_social / wellbeing / relationships |
| stage | understand / reconstruct / apply / create |
| evidence | 具体作品或经历 |
| without_ai | true / false（是否离开 AI 也能解释/重建） |
| link | 路径 |
| next_gap | 下一步要补什么 |

### 4. season.csv

| 列 | 说明 |
| --- | --- |
| season | Foundation & Proof |
| start_date | 2026-12-01 |
| end_date | 2027-06-30 |
| main_focus | 一作论文 |
| secondary | 实习 / 数学 / 英语交流 |
| paused | 金融投资主线 / 无边界课程 |
| constraints | 不熬夜；每周运动；每月家庭时间 |
| review_date | 2027-02-15 |

### 5. decisions.csv

| 列 | 说明 |
| --- | --- |
| date | 决策日 |
| decision | 选择什么 |
| options | 其他选项 |
| assumptions | 关键假设 |
| expected | 预期结果 |
| review_date | 复查日 |
| actual | 实际结果（复查后填） |
| judgment | 当时判断 vs 结果 |

## 可选数据包

- `reading.csv`：书名/论文、开始/完成、Session 分钟、输出链接
- `health.csv`：睡眠、训练、精力（已有记录可导出）
- `courses.csv`：学期、周次、课程、地点（课表已导入）
- `time.csv`：深度工作时段、日历导出 ICS

## 曲线怎么算

不做单一「成长分」。按五类资本分开：

1. **能力阶段**：每个能力统计 understand / reconstruct / apply / create 的证据数与最近跃迁。
2. **成果复利**：论文、专利、代码、原型、演讲、竞赛、实习的累计与阶段。
3. **知识→输出转化**：阅读/笔记 → 文章/论文/项目；看转化，不看数量。
4. **Season 进度**：主线里程碑、偏离、暂停项。
5. **生活约束**：睡眠、训练、家庭时间作为底线，不参与排名。

缺失数据显示「—」，不补零，不预测。

## 隐私

- 不要把手机号、邮箱、API Key、健康明细放进公开仓库。
- 个人数据应只存在本地 GrowthOS 数据库；仓库只保留模板与脱敏样例。
- 导入前先备份：`设置 → 立即备份`，或完整导出 JSONL。
