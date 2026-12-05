# GrowthOS Design System 1.0

**A Personal Growth Studio.**  
EDITORIAL · REFINED · INTELLIGENT · HUMAN

状态：Foundation Freeze  
适用范围：macOS 全应用  
参考：Apple Books 的材质与字体、Linear 的层级与反馈、Are.na 的编辑节奏  
不参考：企业后台、彩色效率工具、圆角卡片堆叠的 AI Dashboard

---

## 1. 品牌方向

GrowthOS 不是「日历 + 笔记 + 健康」的拼装，而是一间安静的个人成长工作室：

- 有编辑物的秩序：标题、栏、留白、引用、注释。
- 有专业工具的精度：键盘、焦点、状态、密度。
- 有人的温度：暖纸、墨色、少量赭石，不用冷白与荧光色。

### 三条视觉原则

1. **内容决定布局**：Today 是日报，Calendar 是仪表，Library 是杂志，Reflection 是手稿；不机械套用三栏。
2. **层级靠排版，不靠装饰**：字号、字重、行距、留白、细线；卡片只用于真正需要分组的区域。
3. **动效是反馈，不是表演**：只在状态变化、空间关系、拖拽落点出现；支持 Reduce Motion。

### 禁止

- 所有页面同一套 Sidebar + 内容 + Inspector。
- 每个区块都套 20px 圆角卡片。
- 八个模块各自一套高饱和主题色。
- 大量渐变、玻璃拟态、发光、粒子。
- 无意义持续动画、过度弹跳。
- 把「留白多」当成高级。

---

## 2. Color Tokens

### Light — Quiet Editorial

| Token | Hex | 用途 |
| --- | --- | --- |
| `canvas` | `#F6F5F1` | 全局页面背景 |
| `surface` | `#FFFFFF` | 主要内容面 |
| `secondary` | `#ECEBE6` | 次级区域、选中背景 |
| `ink` | `#222522` | 正文、标题 |
| `muted` | `#777C77` | 辅助说明、次级标签 |
| `faint` | `#9EA39D` | 时间、占位、极弱信息 |
| `accent` | `#617B91` | 主操作、链接、当前选中 |
| `accentStrong` | `#506A7F` | 小字号链接、悬停 |
| `success` | `#77917E` | 完成、积极状态 |
| `warm` | `#B68B5F` | 少量提醒、编辑性强调 |
| `danger` | `#A65E57` | 删除、冲突、错误 |
| `separator` | `#E3E1D9` | 细线、边框 |
| `selection` | `#ECEBE6` | 列表选中 |

### Dark — Quiet Editorial

| Token | Hex | 用途 |
| --- | --- | --- |
| `canvas` | `#171A19` | 页面背景 |
| `surface` | `#202523` | 内容面 |
| `secondary` | `#292F2C` | 次级区域、选中 |
| `ink` | `#ECEEE9` | 正文、标题 |
| `muted` | `#A1AAA3` | 辅助说明 |
| `faint` | `#7C847E` | 时间、占位 |
| `accent` | `#91A9BC` | 主操作、链接 |
| `accentStrong` | `#A9C0D2` | 小字号链接 |
| `success` | `#91AC96` | 完成 |
| `warm` | `#C5A078` | 编辑性强调 |
| `danger` | `#D89A92` | 删除、冲突 |
| `separator` | `#343A36` | 细线 |
| `selection` | `#292F2C` | 选中 |

### 使用规则

- `canvas` / `surface` 的差异必须极轻；不要用大块白卡切碎页面。
- `accent` 不用于大面积填充；主按钮可用 `ink` 填充，`accent` 用于链接/选中/图表主线。
- `warm` 只做「种子点 / 引用 / 时间提示」，不承担正文。
- `success` / `danger` 不做大面积背景；用文字、细线、2–4px 标记。
- 每个模块只允许一个强调色；图表最多 3 色（accent、warm、muted）。
- 对比度：正文 ≥ 7:1，辅助 ≥ 4.5:1，大字号 ≥ 3:1；`warm` 不用于小字号正文。

---

## 3. Typography Tokens

### 字体角色

| 角色 | 字体 | 场景 |
| --- | --- | --- |
| UI 正文 | SF Pro Text | 表单、列表、按钮、导航 |
| 页面标题 | SF Pro Display | Calendar、Health、Settings 等工具页 |
| 编辑性标题 | New York / 系统 Serif | Today 引言、Library 书名与栏目、Reflection 标题、Growth 能力名、Insights 报告标题 |
| 数字与数据 | SF Mono | 时间、计数、版本、统计、快捷键 |

Serif 是「内容」的声音，不是全局装饰。Calendar、Inbox、Health 的控制文字不用 Serif。

### 字号与行高

| Token | Size / Line | Weight | 用途 |
| --- | --- | --- | --- |
| `display` | 40 / 46 | Regular | Today 日期、Insights 报告标题 |
| `h1` | 30 / 36 | Semibold | 页面标题（工具页） |
| `h2` | 22 / 28 | Semibold | 分区标题 |
| `h3` | 17 / 22 | Semibold | 卡片/内容标题 |
| `bodyLarge` | 16.5 / 26 | Regular | 阅读正文、Reflection |
| `body` | 14.5 / 21 | Regular | 常规正文 |
| `label` | 12.5 / 16 | Medium | 导航、按钮、标签 |
| `caption` | 11.5 / 15 | Regular | 时间、来源、辅助 |
| `data` | 14 / 18 | Medium / Mono | 统计数字 |
| `editorialDisplay` | 40 / 48 | Regular Serif | Today 引言、Library 大标题 |
| `editorialH1` | 32 / 40 | Regular Serif | Library 栏目、Reflection 标题 |
| `editorialH2` | 23 / 30 | Regular Serif | 书单/能力名 |
| `editorialBody` | 17.5 / 29 | Regular Serif | 长文阅读 |

### 规则

- 页面最多 3 个层级同时出现；不要所有标题都加粗。
- 大标题字距 `-0.4 ~ -0.8`；正文 `0`；Kicker `+0.8 ~ +1.1`。
- 正文行高 1.45；阅读正文 1.55–1.65。
- 数字使用等宽，避免跳动。
- 不用全大写长句；Kicker 可全大写但不超过 3 个词。

---

## 4. Spacing / Radius / Shadow

### Spacing（4pt 基础，8pt 节奏）

| Token | 值 | 用途 |
| --- | --- | --- |
| `xxs` | 4 | 图标与文字 |
| `xs` | 8 | 紧凑元素 |
| `sm` | 12 | 表单/列表内 |
| `md` | 16 | 组件内部 |
| `lg` | 24 | 内容分组 |
| `xl` | 32 | 区块 |
| `xxl` | 48 | 页面分区 |
| `xxxl` | 64 | 大留白 |

页面左右留白 36；内容最大宽度 1200；阅读列 760–820。

### Radius

| Token | 值 | 用途 |
| --- | --- | --- |
| `control` | 6 | 小控件、标签 |
| `input` | 8 | 输入框、按钮 |
| `content` | 10 | 内容容器 |
| `card` | 12 | 卡片（少用） |
| `overlay` | 16 | 弹层、Popover |
| `pill` | 999 | 仅状态标签 |

### Shadow

- `none`：默认卡片只用 1px separator，不用阴影。
- `raised`：菜单/Popover `0 8 24 rgba(0,0,0,0.10)`。
- `modal`：`0 24 64 rgba(0,0,0,0.18)`。
- 不用彩色阴影、发光。

---

## 5. App Shell

### 窗口

- 默认 1440 × 900；最小 1100 × 720。
- Sidebar 224（可收起至 64）。
- Inspector 300，按需出现；< 1200 时覆盖，不挤压内容。
- 内容区左右 36；顶部工具栏 52。

### Sidebar

- 品牌区 72：34 图标 + 字标 + `PERSONAL GROWTH OS` 10px。
- 模块项 32 高、8 圆角；默认透明，悬停 `secondary` 0.5，选中 `selection` 实底 + `ink` 文字。
- 分组标签 `PLAN / LEARN / LIFE` 10.5、字距 1.0、`faint`。
- 底部「本地资料库」一行，不加卡片。

### Toolbar

- 左：模块名（14 medium）；中：搜索/筛选；右：主操作 + Inspector 开关。
- 不为每个页面加不同的工具栏颜色。

---

## 6. 页面布局语言

| 页面 | 布局 | 视觉重心 |
| --- | --- | --- |
| Today | 非对称 7/5 | 日报：日期、引言、Focus、时间线 |
| Calendar | 全宽网格 + 可折叠任务区 | 时间与空间 |
| Inbox | 紧凑列表 + 详情 | 快速处理 |
| Library | 编辑式 12 栏 | 封面、栏目、发现 |
| Reflection | 单栏 780 | 文字与专注 |
| Health | 分区 + 趋势图 | 状态与恢复 |
| Growth | 档案式 12 栏 | 能力与证据 |
| Insights | 报告式 12 栏 | 图表与解释 |

不要为了统一而牺牲页面个性；统一的是 token、组件语言和交互反馈。

---

## 7. Components

| 组件 | 规范 |
| --- | --- |
| Button Primary | `ink` 填充、`canvas` 文字、高 32、radius 8、hover 0.9、press 0.82、focus ring accent 2px offset 2 |
| Button Secondary | 透明底、1px separator、`ink` 文字、hover `secondary` 0.6 |
| Button Ghost | 无边框、`accent` 文字、hover `accent` 0.08 底 |
| Sidebar Item | 32 高、8 圆角、图标 14、文字 13 |
| Card | 仅在分组时使用；`surface`、1px separator、radius 12、无阴影 |
| Input | 32 高、radius 8、`surface`、1px separator、focus accent |
| Search | 32 高、圆角 8、`⌘K` 提示、结果分组 |
| Table | 36 行高、1px 横向分隔、无斑马纹、数字右对齐 |
| Chart | accent 主线、warm 辅线、muted 网格；标题、范围、单位、注释齐全 |
| Tag | 20 高、radius 6、低饱和底；不用药丸堆叠 |
| Modal | 480/640 宽、radius 16、dim 0.25、主操作右下 |
| Toast | 底部居中、radius 10、220ms、3 秒消失 |
| Empty | 一句说明 + 一个动作；不堆插画 |
| Inspector | 300 宽、`surface`、顶部对象名、分区用细线 |

### 卡片使用边界

- 用：设置分组、独立统计、需要边界的内容块。
- 不用：Today 时间线、Calendar 网格、Reflection 正文、Library 书架、Insights 图表。
- 一屏不超过 3 个卡片；超过说明布局需要重做。

---

## 8. Motion

| 场景 | 时长 | 曲线 |
| --- | --- | --- |
| Hover | 100–140ms | ease-out |
| Press | 80–120ms | ease-out |
| Menu/Popover | 140–180ms | ease-out + 4px 位移 |
| Inspector | 200–260ms | spring 0.34 / 0.9 |
| 页面切换 | 160–220ms | ease-in-out，仅淡入 |
| Modal | 180–240ms | ease-out + 0.98 缩放 |
| 拖拽 | 手势跟随 | 无延迟；落点高亮 80ms |

必须：Sidebar 选中位移、勾选反馈、日历拖拽落点、Inspector 平滑、图表绘制、搜索不闪屏。  
禁止：持续动画、过度弹跳、卡片悬浮、玻璃拟态、粒子、每次切换复杂转场。  
Reduce Motion：关闭位移/缩放/图表绘制，只保留 100ms 透明度。

---

## 9. Accessibility

- 键盘可达：Tab 顺序、⌘K、Esc、方向键。
- Focus ring 2px `accent`，offset 2。
- 对比度：正文 ≥ 7:1；辅助 ≥ 4.5:1；大字号 ≥ 3:1。
- 最小可点击区域 28×28；图标按钮 28。
- 支持 Reduce Motion、Increase Contrast、深色模式。
- 不用颜色作为唯一状态；配合文字/图标。
- 阅读正文 17.5/29，不使用 11px 正文。

---

## 10. Visual QA Checklist

在 1440×900、1280×800、1100×720 三种窗口、Light/Dark 两种模式下截图检查：

- [ ] 页面有明确视觉重心，3 秒内知道先看哪里。
- [ ] 字号/字重/行高来自 Token，没有随手 13/15/17 混用。
- [ ] 一屏卡片 ≤ 3；没有用卡片代替布局。
- [ ] 八个模块品牌色一致；模块差异来自内容与排版。
- [ ] 图表有标题、范围、单位、注释，不做装饰。
- [ ] 动效时长/曲线统一，Reduce Motion 正常。
- [ ] 空/错/加载状态完整，不是白屏。
- [ ] 窗口缩放不重叠、不截断、不出现横向滚动。
- [ ] 深色模式不是简单反色；对比与层级成立。
- [ ] 正文 ≥ 14.5，阅读 ≥ 17.5，辅助 ≥ 11.5。
- [ ] 键盘焦点可见，菜单/弹层可 Esc 关闭。
- [ ] 没有无意义渐变、发光、玻璃、持续动画。

---

## 11. 代码映射

- `Sources/GrowthOSApp/DesignSystem/Theme.swift`：颜色、字体、间距、圆角、按钮、Card、Kicker、Hairline。
- `RootView`：Sidebar 224、Inspector 300、内容留白 36。
- 页面只使用 Token，不写死 hex/字号；新增 token 先改本文件。
- 深色模式通过 `Color.dynamic(light:dark:)`；禁止在页面里判断 appearance。

---

## 12. 交付顺序

1. Design System（本文件）+ Token 落地。
2. Today 高保真。
3. Library 高保真。
4. Reflection 高保真。
5. Calendar / Growth / Health / Insights。
6. 全页面 Visual QA（Light/Dark × 3 尺寸）。

每一页完成后必须过第 10 节清单，再进入下一页。
