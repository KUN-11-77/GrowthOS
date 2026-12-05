# 设计系统

## 1. 气质

`EDITORIAL · WARM · PRECISE · QUIET`

像一本编辑过的书 / 一份长期使用的桌面工具，而不是生成式 Dashboard。避免：

- 每个区块都套同一种圆角卡片与阴影。
- 高饱和渐变、发光、玻璃拟态。
- 大量 9px 全大写标签堆叠。
- 用颜色单独表达状态（必须同时有文字/图标）。

## 2. 颜色

| Token | Light | Dark | 用途 |
| --- | --- | --- | --- |
| canvas | `#F3F0E9` | `#141619` | 页面底 |
| surface | `#FBF9F4` | `#1C1F23` | 卡片/侧栏 |
| surfaceAlt | `#ECE8DE` | `#24282D` | 输入、次级区域 |
| primaryText | `#1E2226` | `#F2F0EA` | 标题/正文 |
| secondaryText | `#6A675F` | `#A8A39A` | 辅助 |
| tertiaryText | `#99938A` | `#77736B` | 元信息 |
| accent | `#3B6285` | `#9CBFDD` | 链接、选中、主按钮 |
| success | `#4F7A5E` | `#8FB89C` | 完成 |
| warning | `#A06A38` | `#D2A06B` | 重点序号、注意 |
| error | `#A64B46` | `#DF8A84` | 冲突/危险 |
| separator | `#DDD7C9` | `#34383D` | 细规则线 |
| selection | `#E5E7E9` | `#272D33` | 选中底 |

品牌墨蓝用于标识与界面强调；赭石是「种子点」，不是装饰主色。

## 3. 字体

- 界面/正文：SF Pro（系统字体），正文 **14.5pt**，辅助 13pt，元信息 ≥10.5pt。
- 标题/数字/书名：New York（serif），`serifDisplay 36 / serifTitle 27 / serifSection 20`。
- 时间与数字：等宽数字 `.monospacedDigit()`；时间轴用 monospaced 9–10.5pt。
- 行高：正文约 1.4–1.5；长文编辑器 15pt / lineSpacing 5。

规则：不使用第三种字体；不再出现 8px 正文；大写只用于 10–11pt 的 kicker 与品牌副标。

## 4. 间距与形状

- 8pt 基线：4 / 8 / 12 / 16 / 24 / 32 / 44 / 48。
- 页面水平留白 34–40pt；分区间距 34–48pt。
- 圆角：3（输入/标签）、6（卡片）、2（封面/缩略图）；避免 12+ 的大圆角胶囊化。
- 边框优先于阴影；只有 Toaster 使用轻微阴影。

## 5. 组件

| 组件 | 规则 |
| --- | --- |
| `Kicker` | 10.5pt、tracking 1.1、前置 4px 赭石点；只用于分区标题 |
| `Card` | 仅用于需要独立操作边界的对象（设置、详情）；页面主内容不再全部卡片化 |
| `Hairline` | 1px `separator`；列表、分区、标题下使用 |
| `PrimaryButtonStyle` | 深墨底、纸色字、3pt 圆角；危险操作不用主按钮 |
| `SecondaryButtonStyle` | 透明底 + 1px 边框；低优先级 |
| `TagChip` | 3px 圆点 + 10.5pt 文本；不再使用胶囊底色 |
| `EmptyState` | 一句衬线标题 + 一句解释 + 一个文字链动作；不用装饰插画 |
| `BookCoverView` | 有附件图时显示真实图片；否则显示系列排印封面（衬线标题 + 书脊 + 系列标） |
| `EditorialCheckbox` | 15px 方框 + 完成勾；不使用系统圆形 checkbox |
| `DayTimeline` | 细规则线、左侧时间列、事件块仅用 6% 底色 + 2px 类型色条；冲突红条 |
| 图表 | 必须显示样本数/缺失数/口径；无数据不补零 |

状态：default / hover / focus / disabled / loading / error；危险动作先确认或提供回收站恢复。

## 6. 版式

- **Today**：每日一句为第一视觉锚点（32pt 衬线，中文 + 英文原文 + 作者/出处）；右上为深墨翻页时钟（衬线数字、分钟翻动）；下方 Focus 01/02/03 与动态时间轴；右栏只保留 reading / body / reflect 三个入口。
- **Library**：书封网格是主角；标题下方只留作者 + 状态/进度；不使用长 ISBN 干扰。
- **Reflection**：左侧索引 264pt，中间编辑区 720–820pt，右侧 AI 面板可收起；工具栏极简。
- **Calendar**：网格线与事件块低对比，冲突才用红色；未排期任务在右侧 220pt 栏。
- **Health/Growth/Insights**：数字大、说明短；图表说明口径。

## 7. 动效

- 模块切换：180–220ms 透明度过渡；不横向滑动，避免打断阅读。
- 侧栏选中：`matchedGeometryEffect` 位移 + 300ms 弹簧；选中条与文字同时过渡。
- 书目卡片：悬停 1.2% 放大 + 极轻阴影，180ms ease-out；不改变布局。
- 复利曲线：首次出现 850ms 从左到右绘制；面积淡入。
- 每日一句：切换时 240ms 淡入 + 4pt 上移，不自动朗读。
- 勾选：260ms 弹簧缩放 + 勾号淡入。
- 当前时间线：红色圆点 1.6s 呼吸；不做全屏闪烁。
- Toast：360ms 弹簧自底部进入。
- 动效只用于反馈与空间连续性，不用于装饰；避免视差、发光和持续运动。

## 8. 交互

- 全局：⌘K 命令面板、⌘F 搜索、⌘N/⇧⌘N/⌥⌘N 新建、⇧⌘K 收集。
- 日历拖动/缩放提交后注册 UndoManager；Escape 取消。
- 编辑器 700ms 防抖；切换笔记/关闭页面 flush；保存失败保留内存草稿并持续显示警告。
- 删除进回收站，可恢复；彻底删除需在设置中二次操作。
- 所有异步/失败状态必须有文字，不只靠 toast。

## 9. 品牌

- 标识与 WealthOS 同系列：G + 向上箭头；保留箭形，当前为墨蓝渐变 + 深墨底。母版见 `Resources/Brand/growthos-series-source.jpg`。
- 颜色调整通过母版的色相/双色调映射生成，不重新绘制箭形；界面侧栏直接使用 `NSApplication.applicationIconImage`。
- 文档用 `docs/assets/lockup.png`（墨蓝锁版），不要自行替换字体或改箭头。
- 种子书封面是 GrowthOS Library 系列设计，用户可替换；不要声称是出版社原图。
