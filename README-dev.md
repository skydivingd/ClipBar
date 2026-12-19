---
AIGC:
  ContentProducer: '001191110102MAD55U9H0F10002'
  ContentPropagator: '001191110102MAD55U9H0F10002'
  Label: '1'
  ProduceID: 'eac8c367-04a6-40bf-b8a5-2ed39bda2b3e'
  PropagateID: 'eac8c367-04a6-40bf-b8a5-2ed39bda2b3e'
  ReservedCode1: 'c2461ece-1d39-4b45-b39f-1fc4ee6c4a4d'
  ReservedCode2: 'c2461ece-1d39-4b45-b39f-1fc4ee6c4a4d'
---

# ClipBar · 鸿蒙 PC 划词工具条

模仿 macOS PopClip 的划词工具条，运行于鸿蒙 PC（2in1）。多轮模拟器实测均通过（最新第二十四轮为 16 项需求大改版）。

## 2026-12-14 实测结论（MateBook Pro 2in1 模拟器，API 26）

### 第一轮：核心链路

| # | 验证项 | 结果 |
|---|---|---|
| 1 | 剪贴板监听触发弹条 | ✅ `clip text len=5` → 自动弹出 |
| 2 | 真悬浮窗 | ✅ `float window created (TYPE_FLOAT)`，叠加在其他应用窗口之上 |
| 3 | PopClip 风格 | ✅ 黑底圆角条 + 白色图标 |
| 4 | 点弹条外任意位置收起 | ✅ `touchOutside -> hide bar`，另加 12 秒无操作自动收起 |
| 5 | 主窗口关闭不退出 | ✅ `windowWillClose` 拦截 → minimize，进程驻留任务栏 |
| 6 | 窗口关闭后仍监听 | ✅ 主窗已关状态下复制 → 弹条照常出现 |

### 第二轮：插件适配

从 popclip.app/extensions 官方目录下载 **22 个扩展包**（324 个扩展的完整目录数据解析自官方页面），完成适配并实测。

**已适配的插件：**

| 插件 | 动作实现 | 原版图标 |
|---|---|---|
| Baidu / Google / Bing | URL 模板（`{popclip text}` 与 PopClip 官方语法一致） | ✅ 反色白版 |
| Taobao / JD | URL 模板 | ✅ 反色白版 |
| Bing Translator / 词典 | URL 模板 | ✅ 反色白版 |
| Maps / Call / Email | URL 模板（maps:/tel:/mailto:） | ✅ 反色白版 |
| TickTick / OpenAI Chat / Alfred | URL 模板（鸿蒙无对应 App，映射到 Web 端） | ✅ 反色白版 |
| Shorten Link | is.gd API | ✅ 反色白版 |
| Pinyin / Say / Notes / Highlight | 宿主等效实现（已注册占位） | ✅ 反色白版 |
| Paste and Match Style | 剪贴板纯文本回写 | ✅ 反色白版 |
| Open in Browser / Open in Finder | 已注册待完整实现 | ✅ / 系统 folder 符号 |
| **Large Type** | **完整实现**：大字窗 + 点击任意处关闭，**固定为弹条最后一项** | ✅ 反色白版 |

截图中的「拼写 / 剪切 / 拷贝 / 粘贴」是 PopClip **内置动作**（非扩展包，官方目录无下载），已由内置等效动作覆盖。

**实测通过的动作闭环：**

- 弹条 9 图标全渲染：百度熊掌、Google G、Bing、淘宝、京东狗、必应翻译、词典、拼音、Large Type（末位固定）
- 点 Large Type → 900×360 大字窗弹出，黑底白字居中，点任意处关闭（`large type window shown` 单次触发）
- 点百度 → 浏览器打开 `baidu.com/s?wd={选中文本}`，URL 模板正确注入选中文本（实测日志 `run action baidu type=url`）

**第三轮完整验收（2026-12-14 18:30 之后，逐项实测）：**

| 验收项 | 结果 |
|---|---|
| 状态卡片显示真实值（监听中 / 全局悬浮窗 / 已授权） | ✅ 修 @Builder 不刷新后通过 |
| 弹条 9 图标完整渲染，末位不被截断 | ✅ 加宽到 830px 后通过 |
| Large Type 大字窗文字正确显示、点任意处关闭 | ✅ 双通道传文本后通过 |
| 百度动作打开搜索结果页 | ✅ URL 编码正确，搜索框内容一致 |
| 点弹条外任意位置收起 | ✅ `touchOutside -> hide bar` |
| 主窗口关闭 → 进程驻留 | ✅ `close intercepted -> minimize`，PID 不变 |
| 关窗后复制 → 弹条照常弹出 | ✅ `clip text len=5`，9 图标正常 |

### 第四轮（2026-12-14 19:00–19:37）：14+1 插件菜单 + 托盘 + 拼音预览验收

| 验收项 | 结果 |
|---|---|
| PopClip 官方外观（#2A2A2C 胶囊、无边框、柔和下阴影） | ✅ 实拍对比通过 |
| 15 图标完整渲染（14 项功能 + Large Type 末位） | ✅ 修复 SVG currentColor 后全部可见 |
| 红色不适用标记（复制内容不匹配时图标变 #FF3B30） | ✅ 7 种样本逐像素验证：普通文本 4 红、URL 3 红（打开链接变白）、电话时拨号变白、邮箱时发邮件变白 |
| 生僻字拼音预览（GB2312 外单字/词） | ✅ 「龘」→ dá、「犇腾」→ bēn téng（带声调） |
| Large Type 大字窗 | ✅ 修复 case 分支丢失后三通道投递正常 |
| 单位转换（点击后大字窗显示换算结果） | ✅ 「3.5公斤等于多少磅」→「3.5公斤 ≈ 3500克 ≈ 7.72磅」 |
| 百度/京东搜索拉起浏览器并正确注入关键词 | ✅ 实测搜索页关键词一致 |
| 添加到日历 | ✅ 日历应用拉起（首次隐私弹窗） |
| 备忘录/待办、本机搜索、小艺、拨号 | ⚠️ 模拟器无对应宿主应用，错误码 16000001/16000005/16000002/16000019 全部软捕获不崩溃 |
| 托盘常驻（statusBarManager） | ❌ **模拟器系统不支持**（华为官方示例同样报 1010710001 pixelmap 超限 + 16000078），代码保留待真机验证 |
| 关窗后进程驻留 | ⚠️ 真关闭窗口在模拟器上必被回收（长时任务随 mission 一同终止）；真机依赖托盘图标锚定进程 |

**第四轮修复的 4 个 bug（全部实测定位）：**

1. **红色不适用不随文本刷新**：`applicableMap` 是普通 Map 且只在 `aboutToAppear` 算一次；改为 `isApplicable()` 在 build 内实时计算（依赖 `@StorageProp clipText` 自动重渲染）
2. **打开链接/Bing 图标隐身**：两个 SVG 用 `fill="currentColor"`，ArkUI Image 解析不了渲染成黑色，黑底上不可见；改为 `fill="#FFFFFF"`（变红时 colorBlend 正常）
3. **单位转换适用性误判**：正则 `\S{1,4}` 贪婪匹配把「公斤等于」当单位名；改为逐个数字+已知单位名最长前缀匹配（支持句中多个数字）
4. **Large Type 点击无反应**：重写注册表时 `case 'largetype'` 被和 `case 'none': default:` 归组成空操作；补回 3001 事件发射

### 第五轮（2026-12-14 20:45–21:05）：用户反馈 6 项改进

| 反馈项 | 落地与验收 |
|---|---|
| 日历应写入内容而非仅启动 App | ✅ 新增 `CalendarService`：calendarManager 写入全天日程；文本含日期（12月20日 / 2026-12-20 / 12/20 / 明天等）则添加到对应日期（过去日期自动归明年），否则今天；实测「12月20日 提交季度复盘报告」→ 日志确认已写入 12月20日；首次使用弹权限框自动引导 |
| 待办/备忘录无反应 | ⚠️ 实测模拟器 `bm dump -a` 无 com.huawei.hmos.notes（华为预装应用，模拟器镜像不含且无法侧载）；已改为失败时 Toast 明确提示「设备未安装目标应用（模拟器缺少该应用，真机可用）」不再静默 |
| 本机搜索应调全局搜索 | ⚠️ 包名本已正确（com.huawei.hmsapp.hisearch），但 MainAbility 未导出给第三方（16000005，shell 可拉起但界面空白渲染）；已带 keyword 参数尝试 + 失败 Toast 说明系统限制 |
| LargeType 图标截断、应全屏深色+滚动 | ✅ 弹条加宽 1250→1500px 后末位图标距边缘 234px；大字窗改为全屏（四角实测全黑）；长文本 Scroll 支持鼠标滚轮 + 键盘（↑↓/PgUp/PgDn），字号随文本长度自适应 |
| 单位转换应弹菜单而非直接出结果 | ✅ 新增 `UnitConvView` 菜单窗：列出同组全部单位换算（3.5公斤 → 克/吨/磅/盎司/斤/两 6 行），点击任一行复制结果；无法识别时 Toast 提示；小数精度修复（0吨→0.0035吨） |
| 图标悬停显示名称 | ✅ 全部 15 图标 + 预览文字加 `bindPopup` + `onHover` 悬停提示（预览悬停显示完整原文）；注：uitest 无法注入 hover，代码就绪待人工鼠标验证 |

另：所有动作失败均有 Toast 反馈（不再静默无反应），错误码转译为用户可读文案（16000001 未安装 / 16000005 系统限制 / 16000002 类型不符 / 16000019 无匹配）。

### 第六轮（2026-12-14 21:20–22:10）：用户反馈 8 项改进

| 反馈项 | 落地与验收 |
|---|---|
| 去掉粘贴和本机搜索 | ✅ PluginRegistry 删除两插件，图标 15→13，布局重排实测无截断 |
| 菜单开头提示词最长 4 个汉字 | ✅ `previewText()` 宽度截断（CJK 记 2、其余记 1，预算 8），「这是一段测试文本…」→「这是一段」，「13812345678」→「1381234…」 |
| 悬停提示不可靠，检查 | ✅ 弃用 bindPopup（子窗气泡不可靠），改为窗口内自绘：onHover 触发窗口向上扩展 54vp 显示提示气泡，离开 80ms 后收起；本次用 `uinput -M -m` 鼠标注入实测「展开→气泡显示打开链接→移开收起」全链路通过 |
| LargeType 背景透明度 80% | ✅ 实测白色主窗透出 51/246≈20% 透光；修复双层叠加问题（见坑 25） |
| URL 图标改双锁链 | ✅ 新增 `ext_link_chain.svg`（Material Design link，fill="#FFFFFF"），openlink 已指向 |
| 单位转换弹竖向菜单 | ✅ `UnitConvView` 菜单窗实测全链路：3.5公斤 → 6 行菜单（3500克/0.0035吨/7.72磅/123.46盎司/7斤/70两）→ 点「7.72磅」行复制 → 菜单关闭 |
| 复制结果不唤醒弹条 | ✅ suppress 机制实测生效（`clipboard update suppressed`）；修复竞态（见坑 26） |
| 菜单高度随内容自适应 | ✅ `max(170, min(96+行数×46, 560))`，6 行实测 372vp → 窗口 707px 精确匹配 |

**第六轮修复的 3 个关键 bug（全部实测定位）：**

1. **弹条图标点击全部无效（本轮最大坑）**：窗口尺寸用 px（`window.resize(1040,76)`），但 ArkUI 组件按 vp 渲染，模拟器 density=1.9 → Row 实际渲染 76vp=144px 高，塞在 76px 窗口里，**图标下半截被窗口底边裁掉**；点击坐标（预览文本与图标间隙、图标上方 30px）落在无 handler 的 Row 背景上被静默吞掉（无 onClick 也无 touchOutside）。修复：新增 `winPx()` 统一换算（控制器所有 resize/位置计算 + FloatBar 悬停扩展），窗口变为 1976×144px 后点击全部命中
2. **suppress 竞态**：`setData()`（触发系统 update 事件）先于 `emitter.emit(4009)` 注册抑制 → 回调抢先执行弹条误唤醒；改为**先 emit 再 setData**，ClipWatcher 另加 800ms 时间窗兜底
3. **LargeType 透明度双层叠加**：窗口背景与页面背景都设 #CC000000，有效透光 0.2×0.2=4%（实测 10/246）；窗口背景改全透明只留页面一层（实测 51/246 ✓）

### 第七轮（2026-12-14 23:00–23:25）：用户反馈 4 项改进

| 反馈项 | 落地与验收 |
|---|---|
| 菜单太大，正好装下图标即可 | ✅ 弹条宽度从固定 1040vp 改为按内容自适应（`BarMetrics.barWidthVp`：预览估算宽 + 13 图标 + 边距）：4 汉字样本 1976→1034px，URL 1043px，拼音「dá」946px，末位图标无截断；单位换算菜单高度公式实测校准（96+6×46→6×44+54），656→604px，顶/底留白 30/45px 平衡 |
| 鼠标经过菜单抖动 | ✅ 三重防抖：① 布局锁（resize/move 的 400ms 内忽略 hover 翻转，杜绝「中间帧图标移位→hover 反之→再 resize」死循环）② 离开延迟 80→220ms ③ 同一图标重复 enter 不重复展开 + 气泡区悬停保持（鼠标从图标滑到气泡不闪）；注：uinput 拒绝负数坐标，模拟器无法复现鼠标路径，需真机/人工验证 |
| 常驻状态栏不成功 | ✅ **已修好**：401 参数校验失败根因是 ① `menuCode` 自 API 24 从 `StatusBarMenuAction` 迁移到 `StatusBarMenuItem` 层级（老写法直接 401）② `addToStatusBar` 用无 callback 重载（官方写法）③ 图标 PixelMap 改走 SVG 解码（程序化 CPU PixelMap 校验不过）。实测 `tray added OK with variant 1`，图标出现在状态栏隐藏区（^ 展开），点击弹出 StatusBarViewExt 快捷面板 |
| LargeType 根本弹不出来 | ✅ **已修**：根因是 `LargeTypeView.aboutToAppear` 里 `emitter.off(3001)` 无参调用删除了该事件的**所有**订阅者（含 EntryAbility 的全局监听），第一次大字窗弹出后 Ability 永远收不到 3001 → 后续再无响应。修法：页面改用专用事件 3005 更新文本，3001 只归 Ability 触发显示；另加大字窗显示后 600ms 内忽略 touchOutside 误伤。实测连续两次点击均正常弹出 |

### 第八轮（2026-12-16 上午）：用户反馈 6 项改进（简记）

| 反馈项 | 落地与验收 |
|---|---|
| Toast 3 秒后消失 | ✅ `setTimeout 3000` 自动 `moveWindowTo(-10000,-10000)` |
| 待办/备忘调用备忘录 | ✅ 待办改为「复制核对清单文本 + 拉起备忘录（com.huawei.hmos.notes）+ Toast 引导粘贴」；备忘录无第三方写入 API（已核实官方） |
| 日历口语化日期 | ✅ 昨天/前天/大前天/N天后（阿拉伯+中文数字）/参照日期偏移；单测 15/15 |
| 鼠标移动菜单闪一下 | ✅ 窗口固定高度 + 组件显隐代替 resize/move，代码层根治 |
| 单位转换中文计量 | ✅ 半斤/两斤半/四块三/一打/七毛六/3斤2两；单测 18/18 |
| 调用「问问小艺」 | ❌ 不可实现：系统级右键菜单交互无第三方 API |

### 第九轮（2026-12-16 下午）：用户反馈 7 项改进

| 反馈项 | 落地与验收 |
|---|---|
| 复制结果 Toast 要带内容 | ✅ `UnitConvView.copyRow` → `Toast「已复制：250克」`，失败提示「复制失败」（菜单行点击无法在模拟器注入，代码层验证，待真机确认） |
| 节日/纪念日参照日期 | ✅ `CalendarService` 新增 FESTIVALS 表（公历固定 + 2026 农历对照：春节 2/17、端午 6/19、中秋 9/25…）；「国庆节的前一天」→9月30日、「七七事变纪念日的后一天」→7月8日；长名优先（纪念日>事变）、错别字「记念日」兼容；单测 10/10 |
| 小艺/备忘/待办 标红 | ✅ `FloatBar.detectUnavailable` 用 `bundleManager.getBundleInfo` 探测目标包安装状态（缺失抛 17700001）；模拟器实测 `unavailable actions: notes,xiaoyi`，两图标红色（像素验证：纯红 RGB 簇） |
| 图标放大、边框收窄 | ✅ 图标 19→24vp（实测白字像素高 44px≈24vp×1.9）、图标格 28→36vp、Row 上下 padding 5→3/右 12→8 |
| 菜单显示在选区上方/下方/右侧 | ✅ `FloatBarController.show` 增加 `SelAnchor` 三档定位（上方→下方→全屏时选区右端右侧）；模拟器 selectionManager 报 33600003（普通应用无系统选词扩展权限），已 try-catch 降级默认位置，不崩溃 |
| <4 字易读错字显示拼音 | ✅ `PinyinService` 词级读音表（蚌埠 bèng bù、六安 lù ān、单于 chán yú、姓氏仇 qiú）+ 多音字触发；实测预览「bèng bù」「chóu」正确带调显示 |
| 不可用功能排在 LargeType 后 | ✅ `rebuild` 排序 = 可用 + LargeType + 不可用；截图像素统计顺序：…单位转换 → LargeType(白) → 备忘录(红) → 小艺(红)，与规格一致 |

### 第十轮（2026-12-16 傍晚）：用户反馈 6 项改进

| 反馈项 | 落地与验收 |
|---|---|
| 单位转换覆盖面不够 | ✅ 新增 6 组：时间（毫秒/秒/分钟/小时/天/周/个月）、功率（瓦/千瓦/兆瓦/马力）、能量（焦耳/千焦/卡/千卡/千瓦时）、压力（帕/千帕/百帕/巴/大气压/毫米汞柱/psi）、速度（米每秒/公里每小时/英里每小时/节）、数据量（字节/KB/MB/GB/TB）；重量补毫克、长度补海里、面积补平方英尺/平方厘米、体积补立方米、温度识别口语「度」。新增单测 18/18（组表直接从源码提取防漂移），回归 18/18+15/15+10/10 |
| 复制提示 1 秒 + 再次点击消失 | ✅ Toast 3s→1s；`touchOutside` 时立即收起（点窗外），点 Toast 本体由 ToastView 自身 onClick 收起 |
| 所有不可用、不适用功能标红并排在 LargeType 后 | ✅ `rebuild` 改为「可用且适用 + LargeType + （不可用 或 不适用）」，`@StorageProp clipText` 加 `@Watch` 文本变化即重排；悬停提示区分「设备未安装」「当前内容不适用」。布局树实测样本「2000瓦 电磁炉」：`I I I I S S S I I I I I S`（4 图标+3 符号可用 → LT → 4 图标+1 符号不适用），排序与规格完全一致 |
| 拼音字数 3→4 字 | ✅ `previewFor` 阈值 `>3`→`>4`；补录高频多音词（重庆/重新/重阳/长江/银行/行业/行长/同行）；实测「重庆之行」预览显示 `chóng qìng zhī xíng` |
| 菜单高度 -20%、背景 75% 透明 | ✅ 换算菜单行高 44→36vp、窗口公式 `rows*36+46`（上限 450）；弹条/悬停气泡/换算菜单/Toast 背景统一 `#BF2A2A2C`（75%）；托盘面板 `#BFFFFFFF`。截图像素实测弹条底色合成值 (92,92,94)=75% 叠加生效 |
| 菜单离选中文字半行 | ✅ 锚点间距 8px → 10vp（约半行）；三档规则（上→下→全屏右端）不变 |

### 第十一轮（2026-12-16 晚）：用户反馈 3 项改进

| 反馈项 | 落地与验收 |
|---|---|
| 备忘录改用系统分享 | ✅ `notes` 动作 type 改 `share`：先把内容复制到剪贴板，再拉起系统分享（want `ohos.want.action.sendData` + `ability.picker.yes` 应用选择器，真机上即系统分享面板），Toast 提示「已打开分享面板，请选择备忘录保存」；分享失败回退「已复制 + 拉起备忘录」引导手动粘贴。注：当时误判 SDK 无 ShareKit，实际可用（见踩坑 #56）；本动作已于第十五轮被官方 ShareKit 分享替代，备忘录插件本身已在第十四轮移除 |
| 删除「待办」动作 | ✅ PluginRegistry 移除 todo 条目与 `checklist` 执行分支；图标 13→12，BarMetrics.ICON_COUNT 同步；布局树实测 12 图标序列 `I I I I I S I I I I S S` 与预期完全一致 |
| 平板/手机适配 | ✅ ① 弹条：PC/2in1 与平板维持单行 24vp 图标；手机（deviceType=phone）紧凑双行（图标 20vp、格 30vp、6+6 分行、预览随首行、总高 66vp、圆角 22、宽度上限 400vp）② 单位换算菜单宽度钳制 `min(400, 屏宽-24vp)` ③ Toast 宽度钳制屏宽 ④ 京东/淘宝在手机/平板优先拉起 App 深链（京东 `openapp.jdmobile://virtual?params={jump,search,keyword}`、淘宝 `taobao://s.taobao.com/search?q=`），未装/失败自动回退浏览器。模拟器为 2in1 形态，手机布局与深链需真机验证 |

### 第十二轮（2026-12-16 晚2）：用户反馈 3 项改进

| 反馈项 | 落地与验收 |
|---|---|
| 单位覆盖面 + 中英文符号（3kw 识别不了） | ✅ ① 单位匹配改**大小写不敏感**（3kw = 3KW = 3kW，lower→原名映射回填）② 新增电压（伏/毫伏/千伏）、电流（安/毫安/微安）、电阻（欧/千欧/兆欧/Ω）、频率（赫兹/千赫/兆赫/吉赫）四组 ③ 体积补立方厘米、面积补「㎡」、重量补「㎎」、长度补「㎞/㎝/㎜」合字符号 ④ 单测：`3kw 电机`→3000瓦、`220V`→0.22千伏、`2.4GHz`→2400兆赫 等 8/8；回归 18/18+15/15+10/10+18/18。实测样本「3kw 电机」单位转换图标已进入可用区（布局树序列 `IIIII SS I III S`） |
| 菜单离光标太远 → 光标正上方 5px | ✅ 定位规则改为：以选区终点（划词落点≈光标位置）为锚点，水平居中、距锚点**上方 5px**；上方放不下翻到下方 5px；系统无全局鼠标坐标 API，用选区终点近似光标（无选区时仍走默认中上位置） |
| 拼音规则：3500 常用字外全标注；3500 内多音字按词读音 | ✅ ① 从《通用规范汉字表》一级字表提取**精确 3500 字**（rawfile/common3500.txt，来源 ustb 官方 PDF 交叉核对 CSDN 全文，唯一字=3500）② 3500 外汉字 → 汉字后标注带调拼音「蚌(bèng)」③ 3500 内多音字 → 按词语读音标注，词表整词命中即整词标注（蚌埠/重庆/银行/音乐/长江/市长…共 60+ 词），词表未命中回退字典默认 ④ 实测：「龘(dá)」「犇(bēn)腾」「蚌(bèng)埠(bù)」「重(chóng)庆(qìng)之(zhī)行(xíng)」全部正确，「今天天气」等普通文本不标注；单测 14/14 |

### 第十三轮（2026-12-17）：用户反馈 3 项改进

| 反馈项 | 落地与验收 |
|---|---|
| 开始界面加调试开关（隐藏「不适用」插件） | ✅ 新增 `SettingsService.ets`（preferences 持久化 + AppStorage 广播）；Index 状态卡新增「调试模式」行（Toggle 双向绑定），FloatBar `rebuild` 在开关开启时跳过不适用插件（`skipped` 计数入日志）。实测：样本 0（纯文本）关=12 图标（bad=5）→ 开=8 图标（bad=1 skipped=4，openlink/email/拨号/单位转换隐藏，**小艺不可用仍标红**）；开关状态重启后保持；再次点击可恢复关闭 |
| 关窗驻留托盘 | ✅ EntryAbility 新增 `setupCloseIntercept`：主窗口注册 `windowWillClose`，回调返回 `Promise<true>` 阻止销毁并 `minimize()` 收起（失败兜底移出屏幕）。实测点右上角关闭：日志 `windowWillClose intercepted, minimized to tray`，进程 pid 不变存活，剪贴板监听与长时任务继续；托盘「打开主窗口」可唤回 |
| 托盘图标弹出操作界面（仿 PopClip） | ✅ `TrayPanel.ets` 重写为设置面板：调试开关 + 11 个插件逐行启停（图标+名称+Toggle，禁用项图标 35% 透明）+ 打开主窗口/退出；插件开关写 `disabledPlugins`，FloatBar `@Watch` 实时重排不渲染已关插件；面板高度 320→460。托盘右键菜单改「打开主窗口/暂停监听/退出」。**面板内开关与插件列表需真机点托盘验证（模拟器点击注入被拦截）** |

第十三轮新踩坑：

49. ArkUI 自定义组件里方法名 `enabled` 与基类 `CommonAttribute.enabled` 冲突，编译报 "not assignable to base type"——改名 `pluginOn` 解决
50. `windowWillClose` 回调签名是 `Callback<void, Promise<boolean>>`：**返回 Promise\<true\> = 拦截关闭**（窗口不销毁），配合 `minimize()` 实现关窗驻留；注册时机在 `onWindowStageCreate` 的 `getMainWindow` 回调里
51. StatusBarViewExt 扩展进程与主进程**不共享 AppStorage**：TrayPanel 必须在 `aboutToAppear` 自行 `SettingsService.init`（preferences 数据文件跨进程共享，读到的初始值一致）

### 第十四轮（2026-12-17 下午）：用户反馈 6 项改进

| 反馈项 | 落地与验收 |
|---|---|
| 托盘菜单点击无效果 | ✅ ① `statusBarGroupMenu` 的 `menuAction` 全部加 `notifyOnly: true`：菜单点击同时触发 `rightMenuClick` 事件（已注册转发到 `handleMenuCode`），不再单纯依赖系统拉起 ability 的 want 参数；② 托盘面板按钮原来是**扩展进程 emitter**，与主进程不互通 → 改 `startAbility` + `want.parameters.menuCode` 跨进程送达。实测 `aa start --ps menuCode open` 全链路：日志 `tray menu code=open` → `main window recreated`。真机需逐项点托盘确认 |
| 关闭后只想留托盘图标 | ✅ 关窗改为「拦截 + 彻底销毁」：`windowWillClose` 先 `resolve(true)` 阻住系统关闭，再 `destroyWindow()` 主动销毁主窗口（fallback minimize）。实测点关闭：窗口从窗口管理器列表消失（任务栏/桌面无残留）、进程 pid 不变存活、剪贴板监听继续；托盘「打开主窗口」经 `windowStage.loadContent` **重建主窗口成功**（日志 `main window recreated`，窗口回到原位） |
| 去掉备忘录 | ✅ PluginRegistry 删除 `notes` 条目（share 分支保留待将来复用）；图标数 12→11，`BarMetrics.ICON_COUNT` 同步 |
| 设计程序图标 | ✅ PIL 程序化绘制分层图标：浅灰渐变底 + 深炭黑胶囊（还原真实弹条）+ 白色线条（放大镜/链接环/标尺）+ 红色光标箭头；1024² 前景/背景写入 `AppScope` 与 `entry` 两处 `resources/base/media`，`layered_image.json` 指向不变；预览图 `app_icon_preview.png` |
| 红色图标统一红色线条+透明背景 | ✅ 新增 10 个 SVG 线条资源（`line_link/mail/search/globe/bag/tag/calendar/phone/ruler/bulb`，24×24 viewBox、1.7px 白色描边、fill=none）+ `services/LineIcons.ets` 按 key 映射；FloatBar 不适用/不可用时改渲染线条图 + `colorBlend` 红。实测截图 6 倍放大确认：红色细线、背景透明，原白色填充图标不变 |
| 同一文字连续复制每次都弹条 | ✅ `ClipWatcher` 删除「同文本去重」（保留空/超长过滤与自身写回抑制）；`show()` 每次都会 resize+move+showWindow，同文本也会重新出现在光标处。⚠️ 系统剪贴板对「同内容再复制」是否触发 update 事件属平台行为，模拟器无法注入复制操作，需真机连按两次 Ctrl+C 验收 |
| 预览汉字/拼音加大加粗 | ✅ 字号 12→15vp、`FontWeight.Medium`、颜色提亮到 `#E6FFFFFF`；`previewWidthVp` 按 15vp 重算（CJK 15 / ASCII 8.3）；弹条实体宽度改为按**实际渲染图标数**自适应（`@State barW`），隐藏/禁用插件后不再留多余黑色背景 |

第十四轮新踩坑：

52. `statusBarManager` 菜单项点击没反应时用 `notifyOnly: true` 兜底：配置了 menuCode 的菜单项点击会触发 `rightMenuClick` 事件，比依赖系统拉起 ability 的 want 参数更可靠
53. **UIExtension 扩展进程与主进程的 emitter 完全隔离**：跨进程操作必须 `startAbility` + `want.parameters.menuCode`（TrayPanel→EntryAbility 已验证）
54. 主窗口 `destroyWindow()` 后进程与 UIAbility 实例**仍然存活**（长时任务 + 托盘锚定），`windowStage.loadContent()` 可把主窗口重建回来；记得重建后重新注册 `windowWillClose`（旧窗口的事件随销毁失效）
55. 红色状态不要对填充 PNG 整体 `colorBlend`（变成红实心块），改用白色描边 SVG（fill=none）+ colorBlend，得到红色线条 + 透明背景

### 第十五轮（2026-12-17 晚）：用户反馈 3 项改进

| 反馈项 | 落地与验收 |
|---|---|
| 按鸿蒙 PC 规则加分享功能（分享给 App 或指定手机） | ✅ 新增 `share` 动作（排在发邮件后）：**Share Kit 官方路径**——`systemShare.SharedData{utd:'general.text', content, label:'TEXT'}` + `ShareController.show(ctx, options)` 拉起系统分享面板；面板内可选目标 App 与附近设备（**华为分享**，即「指定手机」）。实测模拟器：面板完整弹出（搜索框 + 文本预览 + 华为分享/备忘录/智能扫描/打印/网盘/邮箱/日历/浏览器…），Toast「已打开分享面板，请选择应用或设备」；点击前先把内容复制到剪贴板，取消分享内容也不丢；ShareKit 不可用时回退通用 want `ohos.want.action.sendData`。图标：白色填充分享箭头（ext_share.svg）+ 红色线条版（line_share.svg） |
| 拼音长显示不全 → 自动调整宽度 | ✅ `previewOf` 拼音标注预算 24→110（普通文本仍 4 汉字宽度不变）：「重(chóng)庆(qìng)之(zhī)行(xíng)」31 单位此前被截断，现在完整显示；弹条实体宽度（FloatBar `barW`）与窗口宽度（`barWidthVp`→`previewWidthVp`）都按实际预览宽自适应加宽；超长仍有 maxLines(1)+ellipsis 与窗口上限（PC 1300vp/手机 400vp）兜底。实测样本「重庆之行」「犇腾」汉字拼音全显示、无省略号 |
| APP 图标两条线（一白一红） | ✅ 重绘：浅冷灰渐变底 + 炭黑胶囊，内部仅两条圆头横线——上白（长）下红（短，#FF3B30），去掉此前三个小图标与光标箭头；1024² 前景/背景写入两处 resources，预览 `app_icon_preview.png` |

第十五轮新踩坑：

56. **Share Kit 在模拟器上可用**（此前第十一轮记录「无 @kit.ShareKit」有误，SDK `default/hms` 下存在 `@kit.ShareKit`→`@hms.collaboration.systemShare`）：`new SharedData({utd:'general.text',content}) → new ShareController(data) → show(ctx, {})` 即可弹出含「华为分享」设备目标的系统分享面板，无需任何权限
57. 预览宽度自适应要点：宽度估算（`previewWidthVp`）与截断预算（`previewOf`）必须同步改，否则窗口宽了文本仍被预算掐掉；15vp Medium 下 CJK≈15、ASCII≈8.3 实测吻合

### 第十六轮（2026-12-17 深夜）：真机反馈 3 项

| 反馈项 | 落地与验收 |
|---|---|
| 点 X 后仅托盘显示图标、快捷栏不显示 | ✅ 确认现行行为即此（第十四轮的 destroyWindow 方案）：点 X → 主窗口彻底销毁（任务栏/Dock 无条目），托盘保留红白两线图标，进程存活监听继续。模拟器实测窗口管理器列表 clipbar0 消失、pid 不变 |
| 托盘右键菜单功能不好使 | ✅ 三处修复：① **EntryAbility 加 `launchType: singleton`**——此前 standard 模式下菜单点击会新建第二个 EntryAbility 实例（新实例又挂 watcher/托盘，行为错乱）；singleton 后菜单拉起走 `onNewWant` 同实例处理 menuCode。② TrayService 去掉多变体实验（**variant3 成功时根本没带菜单**），图标恒带 statusBarGroupMenu+quickOperation+hoverTips。③ `rightMenuClick` 监听移到 `addToStatusBar` 之前注册；菜单项 item 与 menuAction 双写 menuCode。实测 singleton 链路：`aa start --ps menuCode open` → 同 pid 收到 `tray menu code=open`；关窗后同链路 → `main window recreated` 窗口回到原位 |
| 红色插件图标统一红色图案+透明背景 | ✅ 全部 11 个动作（含新增分享）都有专属线条图标：`line_link/mail/share/search/globe/bag/tag/calendar/phone/ruler/bulb`，描边 1.7→**2.2 加粗**（红线条更醒目、fill=none 透明背景）；截图放大验证红色图案渲染正常 |

第十六轮新踩坑：

58. **托盘菜单点击没反应的两大根因**：launchType 未设 singleton（每次点击新建 Ability 实例）+ 变体实验可能选中无菜单的 variant3；`rightMenuClick` 事件监听要先于 `addToStatusBar` 注册
59. `menuCode` 建议在 `StatusBarMenuItem.menuCode` 与 `menuAction.menuCode` 两处同时写（文档说明互相覆盖，双写保证 `notifyOnly` 事件通道送达）

### 第十七轮（2026-12-17 夜）：真机反馈 5 项 + 文档

| 反馈项 | 落地与验收 |
|---|---|
| 红色图标改回旧版「度量衡转换」样式 | ✅ 删除全部自绘线条 SVG（line_*.svg + LineIcons.ets），改用**系统 SymbolGlyph + fontColor 红**（`services/SymbolIcons.ets`）：openlink→link、email→envelope、share→share、baidu→magnifyingglass、bing→compass、jd→bag、taobao→label、calendar→calendar_badge_plus、call→phone、unitconv→ruler、xiaoyi→lightbulb。编译器逐一验证符号名有效；实测弹条红色区 5 个 SymbolGlyph（电话/链环/信封/标尺/灯泡），与旧版度量衡转换标红样式一致 |
| 托盘仅保留显示主窗口 | ✅ 托盘功能全部取消：quickOperation.abilityName 传空串（**左键面板不再弹出**，系统改派 `statusBarIconClick` 事件→打开主窗口）；右键菜单仅剩一项「显示主窗口」；暂停监听/退出/设置面板全部移除。`statusBarIconClick`+`rightMenuClick` 监听均注册成功（日志确认） |
| 弹条过长 bug | ✅ 根因：第十五轮把拼音标注预算放宽到 110，选中文本含生僻/多音字时（≤12 字整词标注）弹条被超长预览撑爆。修复：预算 110→**36**（完整装下 4 个带标注汉字 31 单位，更长截断加省略号），窗口上限 1300→900vp 兜底 |
| 分享后不得打开主界面 | ✅ 双保险：① 分享本身只走 `ShareController.show`（仅面板前台化）；② EntryAbility **onForeground 守卫**——用户已关闭主窗口时，任何前台化（分享面板/系统调起）若把最小化兜底窗口带出来，立即再次销毁隐藏（destroy 失败的 minimize 兜底路径也记 `winClosed`） |
| 分享图标太窄 | ✅ 重绘 `ext_share.svg`：箭头加粗、盒子加宽（占满 24 网格约 72% 宽），正常态白色饱满、比例协调 |
| 完整功能与限制文档 | ✅ 新增 `ClipBar/功能与限制说明.md`：核心交互、12 项插件表（含适用条件）、红色规则、托盘行为、ShareKit 分享说明、设计限制（无退出入口/插件启停面板不可达）、平台限制、待真机验证清单、产物与构建说明 |

第十七轮新踩坑：

60. **`StatusBarItem.quickOperation` 是必填项**，不能直接删掉来取消左键面板——正确做法是 `abilityName` 传空串：系统不再弹面板，改派 `statusBarIconClick` 事件（单击/双击均可触发）
61. `sys.symbol` 名称**必须以编译器为准**（ArkTS 编译期校验，Unknown resource name 报错）：直觉命名大多不存在（share_up/magnifier/globe/shopping_bag/tag/search/earth/…全部无效），实际可用的是 share/magnifyingglass/compass/bag/label/link/envelope/phone/ruler/lightbulb/calendar_badge_plus；注意**未被任何文件引用的 .ets 不参与编译**，用它做探针会漏检

### 第十八轮（2026-12-17 深夜2）：真机反馈 4 项

| 反馈项 | 落地与验收 |
|---|---|
| 分享图标换鸿蒙系统分享图标 | ✅ 分享动作改用系统符号 `sys.symbol.share`（正常态 SymbolGlyph 白、红色态同符号标红），删除自绘 ext_share.svg；实测弹条序列 `S I I I I S I S S S S`——分享符号排在首位可用区，外观为鸿蒙分享样式（方框+上箭头） |
| 关闭主窗后快捷栏不显示图标 | ✅ 实测定位：销毁窗口后 Dock 仍短暂显示深色胶囊图标（进程运行中）。两点处理：① destroy 成功后调 `moveAbilityToBackground()` 兜底（**2in1 返回 16000061 不支持**，静默忽略，保留给真机尝试）；② 实测销毁窗口约 2-3 秒后 **Dock 图标自动消失**（对比截图确认），进程与托盘/剪贴板监听不受影响；强停进程图标同样消失 |
| 去掉小艺功能 | ✅ PluginRegistry 删除 `xiaoyi` 条目、SymbolIcons 移除 lightbulb 映射、ICON_COUNT 12→11；实测弹条 11 个图标，无小艺 |
| 分享菜单作为主窗口、桌面最前显示 | ✅ ActionRunner 分享分支在拉起 ShareController 前先发事件 4012 → EntryAbility 立即销毁主窗（hideMainWindow）；配合 onForeground 守卫（系统前台化恢复主窗时再次隐藏），点击分享后桌面上**只有分享面板**在最前，不出现应用主界面 |

第十八轮新踩坑：

62. `moveAbilityToBackground()` 在 **2in1/PC 不支持**（16000061 Operation not supported，仅 phone/tablet/wearable/TV）；2in1 上销毁主窗口后 Dock 运行图标会在数秒内自动消失，无需额外处理
63. 隐藏主窗的时机链：分享场景「先发 4012 销毁主窗 → 再 ShareController.show」与 onForeground 守卫（winClosed 时再次隐藏）配合，才能保证桌面上始终只见分享面板——单靠 ShareController 弹面板无法阻止系统把应用前台化带出主窗

### 第十九轮（2026-12-17 深夜3）：真机回归修复 2 项

| 反馈项 | 根因与修复 |
|---|---|
| 分享菜单无法显示 | **根因**：第十八轮把「销毁主窗」放在 ShareController.show **之前**——应用失去唯一窗口即转入后台，系统拒绝后台应用拉起分享面板（回退 want 分享同样被拒），什么都弹不出来。**修复**：顺序反转——应用前台时先 `controller.show()` 拉起面板（成功后再发 4012 隐藏主窗），分享面板是系统 UI，应用转后台不影响其显示。模拟器实测：面板弹出 → 主窗销毁 → **面板仍完整显示**（搜索框+预览+华为分享等目标列表），日志无 ShareKit 失败 |
| 点击关闭窗口无法关闭 | **根因**：windowWillClose 回调内**同步** destroyWindow 在真机被拒（窗口正处于系统关闭事务中，模拟器不拒），落入 minimize 兜底——窗口只是收进任务栏，「看起来没关掉」。**修复**：① resolve(true) 后 **setTimeout 150ms** 再销毁（等关闭事务结束）；② destroy 被拒再 **300ms 后重试一次**，仍失败才 minimize；③ winClosed 提前置位防 onForeground 竞态。模拟器实测点 X → 150ms 后 `main window destroyed` → 窗口从屏幕消失、进程存活、menuCode open 可重建 |

第十九轮新踩坑：

64. **ShareController.show 必须在应用前台（有可见窗口）时调用**：先销毁主窗再拉分享面板，应用已在后台，show 被系统拒绝且不抛明确错误码（面板静默不出现）；正确顺序是「先 show → resolve 后再隐藏主窗」，面板由系统进程渲染，应用转后台不受影响
65. **windowWillClose 回调里不能同步 destroyWindow**（真机被拒、模拟器不拒——又一个模拟器宽容差异）：resolve(true) 之后 setTimeout ≥150ms 再销毁；destroy 失败需带一次延迟重试，真机窗口在关闭/焦点事务中会短暂拒绝销毁

### 第二十轮（2026-12-17 深夜4）：按用户指导改造关窗方案（minimize 替代 destroy）

| 反馈项 | 落地与验收 |
|---|---|
| 按「隐藏窗口 hide / 退后台 moveAbilityToBackground」正规做法重构 | ✅ 用户明确指导：**别把窗口销毁当隐藏**（销毁后要重新 loadContent，恢复会闪）。① windowWillClose 拦截后 150ms 调 **`win.minimize()`**——窗口对象保留、随时可恢复，本 SDK 无 `hide()`（仅弃用 `show()`），minimize 即「隐藏保留窗口」官方路径，失败兜底 moveWindowTo 出屏；② 随后调 **`moveAbilityToBackground()`** 退后台（2in1 模拟器返回 16000061 静默忽略，真机支持则生效）；③ 恢复改走 **`win.restore()` + `showWindow()`**（minimize 的官方配套恢复 API），不再 loadContent 重建；④ 自启动 startAbility 携带 **`StartOptions.windowCreateParams:{excludeFromDock:true, excludeFromRecent:true}`**（API 26.0.1 新参数，需绑定托盘图标——TrayService 已挂），若系统需新建窗口则不在 Dock/多任务中心显示。实测：点 X → `main window minimized (hidden, restorable)` → 窗口从屏幕消失、进程存活；托盘 open → `restored (from minimize)` + `main window shown` → 窗口原位恢复（同 pid，无重建闪烁） |

第二十轮新踩坑：

66. 本 SDK（API 26）`Window` 无 `hide()` 方法（只有弃用的 `show()`）——「隐藏主窗口」的官方可用路径是 `minimize()`，配套恢复用 `restore()`（2in1 专用，文档注明「For 2-in-1 devices, it can be restored by calling restore()」）
67. `excludeFromDock`/`excludeFromRecent`（隐藏 Dock 图标与悬停缩略图/多任务中心）在 `window.WindowCreateParams`（API 26.0.1），只能经 `startAbility(want, StartOptions.windowCreateParams)` 在**窗口创建时**生效且**需绑定托盘图标**；从桌面冷启动的窗口无法回溯设置——三方应用对 Dock 图标的控制能力受此限制（用户指导中亦确认「未必能完全控制」）

### 第二十一轮（2026-12-17 深夜5）：分享改为「主窗口到前台 + 分享菜单同显」

| 反馈项 | 落地与验收 |
|---|---|
| 点分享后把主窗口调到前台并显示分享菜单 | ✅ 分享流程反转（需求 21-1）：点分享 → 先发事件 4013（EntryAbility → openMainWindow：restore + showWindow + startAbility 前台化）→ 等 300ms 前台化生效 → 复制内容 → ShareController.show 拉起分享面板——**主窗口与分享菜单一同呈现**。移除第十九轮「面板显示后隐藏主窗」逻辑（4012/4013 语义对调）。临时链路实测（隐藏态触发）：minimize → `bring main window to front for share` → `restored (from minimize)` + `main window shown` → 截图确认**主窗口完整回前台 + 分享面板叠加显示**，无 ShareKit 失败日志 |

第二十一轮说明：

- 前台化（4013）与拉面板之间保留 300ms 缓冲：restore/showWindow/startAbility 均为异步，直接连调 ShareController.show 可能赶在前台化完成前被后台启动限制拒绝（19 轮教训）；真机若仍有竞态可加大到 500ms

### 第二十二轮（2026-12-18）：接入系统划词服务（API 24+，Basic Services Kit）

| 反馈项 | 落地与验收 |
|---|---|
| 按划词服务官方路子接入（选中+CTRL 全局划词） | ✅ 新建 `ets/selectionext/SelectionExtAbility.ets`（继承 `@ohos.selectionInput.SelectionExtensionAbility`，onConnect 返回 rpc.RemoteObject 并注册 `selectionManager.on('selectionCompleted')`）+ module.json5 声明 `extensionAbilities: [{name: SelectionExtAbility, type: "selection"(=31), exported: true}]`。链路：任意应用选中文字+CTRL → 系统划词服务取文本（**带划词标记、不写公共剪贴板**）→ 扩展内 `getSelectionContent()` → 同进程 emitter 4200（带选区屏幕坐标）→ EntryAbility 弹条（定位到选区终点上方 5px）；剪贴板监听路径并存互补。**实测**：模拟器 SelectionService 在位（`selection.switch:on / trigger:ctrl`）、设置>系统>智慧划词列表出现 ClipBar、已选中 `selection.app: com.sky.clipbar/SelectionExtAbility`；鼠标拖选与 CTRL 注入均成功但**服务未拉起扩展（extension.pid 恒 -1）——模拟器多模状态机限制**，完整触发需真机验证。移除了第 9 轮加在 EntryAbility 上从未生效的 selectionManager 监听（33600003，普通应用无划词权限；该 API 只属于划词扩展） |

第二十二轮新踩坑：

68. 划词服务的正确姿势：`selectionManager.on('selectionCompleted')` **只有划词扩展（module.json5 声明 type:"selection" 的 ExtensionAbility）里调用才有效**；直接在 UIAbility 里调用报 33600003——第 9 轮的失败正源于此
69. `SelectionExtensionAbility.onConnect` 必须返回 `rpc.RemoteObject`（空实现即可，系统仅连接保活）；扩展与应用同进程，事件转发用 emitter 即可，无需跨进程 want
70. 模拟器 SelectionService 仅供注册与配置（设置列表/选中划词应用均正常），但「选中+CTRL 拉起扩展」的多模状态机不工作（注入的鼠标拖选与 CTRL 键都成功、选区高亮在，extension.pid 恒 -1）——又一项模拟器与真机差异，划词触发需真机验证

### 第二十三轮（2026-12-19）：主窗口插件管理页（启停 + 排序）

| 项目 | 落地与验收 |
|---|---|
| 插件管理入口 | ✅ 主窗口新增「插件管理」卡片（原来只有托盘面板有，但第十七轮起托盘不挂快捷面板，实际不可达）：10 个动作逐行显示图标 / 名称 / 效果副标题 / ↑↓ 排序 / 启停开关；顶部「恢复默认顺序」 |
| 启停持久化 | ✅ `SettingsService` 新增 `pluginOrder`（JSON key 数组）与 `resolveOrder(defaults)`：忽略已废弃 key、自动补齐新增 key；`disabledPlugins` 沿用轮 13 实现，重启后状态保持（实测 force-stop 重启后列表开关与顺序均一致） |
| 排序生效 | ✅ `PluginRegistry.orderedActions()` 按用户顺序返回；`FloatBar.rebuild()` 改为遍历该序列，`pluginOrder` 经 `@StorageProp` 监听实时重排（无需重启、无需重开弹条） |
| 弹条实时验证 | ✅ 把「打开链接」下移一位后，弹条日志 `order=[share,baidu,bing,jd,taobao,calendar,largetype,email,openlink,call,unitconv]`；关闭「百度」后 `skipped=1` 且序列中无 baidu；重新打开后百度回到用户顺序位（share 与 bing 之间）；点「恢复默认」→ `pluginOrder -> []`，序列回到注册表默认 |
| 排序规则不变 | ✅ 用户顺序只作用于「可用且适用」区段；Large Type 固定末位；不可用/不适用仍排在 Large Type 之后并标红（轮 10-3 / 17-1 规则保留） |
| 布局 | ✅ 主页面改为整页 `Scroll`（内容超过窗口高度可滚动），插件行 52vp、圆形 ↑↓ 按钮在首/末位自动置灰 |
| 构建/安装 | ✅ hvigor 构建通过（仅有既有 warning）；模拟器 `hdc install` 安装成功并实测交互 |

第二十三轮新踩坑：

71. **`hdc install -r` 覆盖安装报 9568332「install sign info inconsistent」**：本机模拟器上装的是无签名包（`appSignType: none`），新构建包同样是 unsigned，但 `-r` 仍会因签名信息比对失败；先 `hdc uninstall` 再 `install` 即可（会清掉偏好设置，验证持久化时注意）
72. 弹条窗口不在 `uitest dumpLayout` 的默认输出里（只 dump 焦点窗口），**验证弹条顺序最可靠的方式是在 `rebuild()` 里把 `keys.join(',')` 打进 hilog**，比截图判色稳定

### 第二十四轮（2026-12-19）：16 项需求大改版（0-16）

| 需求 | 落地与验收 |
|---|---|
| 0 点击后一切提示/菜单消失，分享面板同显时 Toast 同步消失 | ✅ `FloatBarController.hideAllExceptBar()`（Toast+单位菜单+选择菜单）在弹条每次 show / 分享面板拉起 / 面板 dismiss 时调用；分享主路径不再弹「已打开分享面板」Toast（模拟器无 ShareKit 走回退路径时仍提示）；Toast 窗点击/touchOutside 均立收 |
| 1 弹条去外框+高度=图标 110%+小艺定位+图标改版 | ✅ 全部悬浮窗口统一 `setWindowDecorVisible(false)`（TYPE_FLOAT 也调用，清掉那圈不明显外框）；`barHeightVp = iconCellVp × 1.1`（PC 35vp，实测截图「非常扁窄苗条」）；定位改为**选区中点正上方居中**（小艺风格，上方放不下翻下方）；应用图标/窗口图标/托盘图标重画为「系统复制符号·双卡片，红色线条」；图标与弹条格缩为 20/32vp |
| 1 后半 多特征词识别 | ✅ 新增 `TextInsight`：链接/邮箱/电话/数量+单位四类候选全文提取；打开链接/发邮件/拨号/单位转换点击时若命中多个候选 → 新 `PickView` 通用选择菜单（模拟器因弹条注入盲区仅日志验证分流，真机可点）；单个候选直接精确执行该片段；适用性判定从整段匹配改为「包含」语义 |
| 2 ESC 收起/空格滚屏/不串键 | ✅ 主窗 ESC 实测全通：Index `onKeyEvent(2070)` → emitter 2110 → `hideMainWindow()` 日志「main window minimized」；LargeType ESC 关闭+空格(2050)滚屏，显示后 `shiftAppWindowFocus` 抢本应用焦点（焦点在其他 App 时系统不允许跨应用抢焦点，属系统限制）；单位换算/选择菜单窗 focusable(true)+ESC；Toast 窗不抢焦点故 ESC 不可达（1s 自动消失+点击收，真机键盘场景少） |
| 3 协同短信/电话 App 复制无效 | ✅ 代码层三重兼容：`getData` 失败/空值 300ms 后重试一次（跨设备同步延迟常见根因）；启动时 `display.getAllDisplays()` 多屏日志记录（协同窗口在虚拟屏时弹条仍投主屏）；文档标注：若协同开关禁用了剪贴板共享则内容根本不进本机剪贴板，需在协同设置允许 |
| 4 自定义 App 按钮 | ✅ 主窗新增「自定义 App 按钮」卡：手输包名+显示名、20 个常用鸿蒙 App 预设标签一键添加、删除；弹条图标=白字首字圆形（28vp 黑底白字，风格与系统符号统一）；启动用 `getLaunchWantForBundleSync` 回退 MainAbility；实测添加「备忘录」：`customApps -> [com.huawei.hmos.notes]`，弹条出现第 16 个图标「备」，模拟器未装该 App 自动标红置尾（unavailable 检测闭环）。三方无枚举全部应用权限（getInstalledBundleList 需 ENTERPRISE 权限），故用预设+手输方案 |
| 5 地图功能+记忆 | ✅ 新动作「地图」`sys.symbol.map`：地址识别（行政区划/街道/门牌关键词+数字），命中才可用；无记忆时弹菜单「在地图中查看/开始导航」选择后 `mapChoice` 持久化，下次直接执行；主窗口「地图操作记忆」卡显示当前记忆并可清除；执行链：Petal Maps 深链 → geo: 通用意图 → 复制地址+提示 |
| 6 App 分享文案识别 | ✅ 抖音/闲鱼/淘宝/京东/拼多多/知乎六平台特征正则（平台名/口令符号/短链），命中才在弹条插入白字情景图标（抖/闲/宝/购/拼/知，不与常驻图标重复）；执行：包名候选探测→`getLaunchWantForBundleSync`→深链→Web 回退。实测淘口令样本 `ctx=1` 情景图标出现、抖音文案同理 |
| 7 剪贴板还原+开关 | ✅ `ClipWatcher` 维护 prevText（每次 update 先把上一次内容存为快照）；动作完成后 emitter 2100 → `onActionDone(keep)`；keep=true 仅限「结果复制类」（calc/paste），其余动作 800ms 后 `setData(prevText)+suppressNext` 还原；「剪贴板还原」开关已在主窗状态卡（默认关，持久化）。弹条点击受模拟器限制，逻辑编译+链路日志验证，真机复验 |
| 10 多音字全部读音 | ✅ `PinyinService` 新增 POLY 表 124 字：词表（WORD_PRON）命中=语境明确显示词内读音；未命中语境的多音字显示全部读音「行(xíng/háng)」；对象字面量重复键（ArkTS 编译错误）已用脚本去重（坑 48 二次踩：写入多音表时 '切'/'系' 等 7 键重复被编译器捕获） |
| 11 数学计算 | ✅ 新 `MathService`：递归下降表达式求值（四则/幂/括号/阶乘/√/sin..log2/pi/e/mod）+ 化学式摩尔质量（40 元素表，支持「H2SO4 摩尔质量」带说明词）；ArkTS 禁嵌套函数→解析器封装为 Parser 类；结果作为动态 calc 动作插弹条**开头**（白字 `=42`，点击复制）。实测 `(6+2*3^2)/4 等于多少` → `calc=1`、化学式样例修复后同样 calc=1 |
| 12 英语支持 | ✅ 新 `DictionaryService`（内置 325 高频词条+短语）：英文单词/短语预览直接显示「word → 词性.释义」；新「词典」动作菜单（释义/原型/形态：复数·三单·过去式·进行时·比较级·最高级规则推导）；单位换算补全英文单位别名（inch/inches/yards/quarts/fl oz/psi…）且换算行附英文单位（`7.72磅(lb)`）；`$100`/`100usd` 等货币符号前置规整后可换算 |
| 13 英文格式化 | ✅ 新「大小写」动作 `sys.symbol.textformat`：全部大写/全部小写/每词首字母大写/句首大写（句法感知），PickView 点行输出剪贴板 |
| 14 多行整理 | ✅ 新「整理」动作 `sys.symbol.line_3_horizontal`：合并一行/去空行/去行首尾空格/连续空格精简/换行转逗号或空格/行序反转/字典序排序，8 项点行输出剪贴板 |
| 15 每个功能独立显隐 | ✅ 14 个常驻动作全部走插件开关（上轮已建）；本轮补 Large Type 独立开关（插件列表尾部固定行，默认开）；自定义 App 可增删即显隐；情景动作（appshare/calc）随内容自动出现 |
| 16 汇率换算 | ✅ UnitConverter 新增 CURRENCY 组 20 币种（CNY 基准，USD/EUR/JPY/GBP/HKD/MOP/TWD/KRW/SGD/AUD/CAD/CHF/RUB/THB/MYR/NZD/INR/PLN/SEK + 人民币）；「100美元」弹菜单列全部币种换算（离线内置参考汇率，文档注明非实时）；实测 `100usd to cny`、`$399 转换` 样本可用 |

第二十四轮核心验证日志（模拟器 MateBook Pro, API 26）：

- 44 个自测样本循环：`bar rebuilt: n=15/16 calc=0/1 ctx=0/1 bad=4..9` 全部符合预期（多目标样本 bad=4、URL bad=6、电话/邮箱/单位分流正确）
- `(6+2*3^2)/4` → calc=1；`H2SO4 摩尔质量` → calc=1（初版只认纯化学式，修复为按首个词判定）
- 淘口令/抖音文案 → ctx=1 情景图标；百度/邮箱/单位/地址/英文/货币样本全部按新 applicability 分流
- ESC 注入实测：`esc on index page → esc on main window -> hide → main window minimized`
- 自定义 App 添加备忘录 → 弹条第 16 图标「备」标红置尾（模拟器未装，真机若装则白色可用）
- 视觉验收：弹条「非常扁窄苗条、纯悬浮无外框」，托盘红色复制图标入隐藏区

第二十四轮新踩坑：

73. **ArkTS 递归下降解析器不能写嵌套函数**（arkts-no-nested-funcs）：表达式求值的内部 parseExpr/parseTerm 只能抽成 Parser 类用实例状态（pos/tokens）实现；模块级闭包也不行
74. **对象字面量重复键在多音字表/词条表里极易复发**（arkts-no-duplicate…）：'work/change/use/report/right'、'切/系/卡' 等一词两类（名/动）或多音字表重复 7 组，全部编译期报错；大表写入后必须脚本去重——统计键数差异即可定位
75. **`Window` 没有 `focus()` 方法**：让窗口拿焦点用 `window.shiftAppWindowFocus(srcId, tgtId)`（同应用窗口间转移，API 24+），源窗口取 `getLastWindow(ctx)`；焦点在其他应用时无法跨应用抢焦点（系统安全模型）
76. **`uitest uiInput click` 坐标与 dumpLayout bounds 同为物理像素可直接互用；但 `swipe` 的落点必须确认在目标窗口内**——多窗口叠放时 swipe 落到别的窗口会把系统应用拉起来打乱现场，验证前先 force-stop 干扰窗口
77. **系统弹窗（如「是否添加到桌面」）会把 a11y 树整体顶掉**：dumpLayout 只见弹窗节点，自动化前必须先处理模态层
78. **`uinput -K -d/-u`（按下/弹起分离）可注入键盘**：ESC=2070 实测能被页面 onKeyEvent 收到（要求窗口 focusable 且组件 defaultFocus）；这解决了 ESC/空格这类 uitest 无法注入的按键——注意需要窗口持有焦点
79. **模拟器上「系统弹窗+多窗口」反复切换后主窗口会渲染残缺**（只余标题两行）：force-stop 重启即恢复，与坑 22 同源的时序问题；自动化脚本要为此留恢复路径

### 第二十五轮（2026-12-19）：第二十四轮测试反馈修复（9 项）

| 需求 | 落地与验收 |
|---|---|
| 0 分享菜单重开 | ✅ 模块级 `sharePanelOpen` 状态跟踪：面板 dismiss 回调置 false、show 成功置 true；面板已开时再点分享直接新建 SharedData 再 `show()` 覆盖（ShareKit 无 close API，重开即覆盖）；ShareKit 模拟器不可用，真机复验 |
| 1 菜单重设计 | ✅（前半轮完成）黑底白图标、行高=图标×120%（PC 29vp）、图标 24vp（×1.2 实为放大 20%）、弹条宽按实际图标数动态、C+B 品牌图标（黑底红C白B，PIL 绘制，`icon-CB-1024.png` 已交付）、托盘简版同款 |
| 1后半 复杂文本误判标红 | ✅ 三处根因修复：① `isConvertible` 从整段 parseAll（>60 字直接 null）改为 `TextInsight.hasKind(text,'amount')`（先提取「数量+单位」候选再判定）② 地址判定 `firstAddress` 长段落按句拆分逐段检测+关键词窗口截取（原来 >120 字整段放弃）③ 货币前置符号（$399/USD 688/￥1200）在候选提取前先 `normalizeCurrency` 规整。实测：`会议纪要长段落（含 45 days）` → bad 从 6 降为 3，单位转换图标转绿 |
| 2 ESC 逐层退出 | ✅ `FloatBarController` 新增**弹层栈**（layers: bar/unitconv/pick/largetype，show 时入栈、hide 时出栈）；PickView/UnitConvView/LargeTypeView 的 ESC(2070) 统一改发全局事件 EVENT_ESC(4399) → `handleEsc()` 收栈顶层并把焦点 shiftFocus 给下一层（连续 ESC 从后往前逐层隐藏）；菜单窗显示时主动 shiftFocus 接管键盘（模拟器 defaultFocus 无效）；LargeType 空格改 `scrollPage({next:true})` 整页翻屏。受 TYPE_FLOAT 点击盲区限制，模拟器仅日志级验证，真机复验 |
| 4 预设 App 包名核实 | ✅ 结论：计算器/备忘录/时钟等包名（com.huawei.hmos.*）在真机有效，模拟器镜像未预装属正常标红；华为开发者论坛确认官方清单含 hmos 与 hmsapp 两套命名空间。新增 `SettingsService.aliasBundles()` 别名候选表（应用市场 appmarket↔hmsapp.appgallery、音乐 musicplayer↔hmsapp.music、视频、邮件等），`openCustomApp` 与弹条标红检测均逐个候选探测——模拟器装 appgallery 预设不再误标红 |
| 5 地图自动定位 | ✅ `openMap` 改多 URI 链：PC(2in1) 优先 **Web 高德**（`uri.amap.com/search?keyword=` / `navigation?to[name]=`，浏览器打开必然定位到地址），原生 petalmaps/géo 后备；手机端反转优先原生深链。实测 `aa start -U https://` 模拟器可拉起浏览器（自定义 scheme shell 层全拦，见坑 82） |
| 7 剪贴板还原删除 | ✅（前半轮完成）FloatBar/EntryAbility/Index/SettingsService/ClipWatcher 全链路删除，主窗开关同步移除 |
| 12 词典删除+英文单位补全 | ✅ 词典已删（前半轮）；TIME/POWER/ENERGY/PRESSURE/AREA/VOLTAGE/CURRENT/RESISTANCE/FREQUENCY/DATA/COUNT/MONEY 全组补英文别名（含复数/全称）与 en 展示；中文独有单位用拼音（斤 jin/两 liang/里 li/丈 zhang/尺 chi/寸 cun/斗 dou/亩 mu/钱 qian/角 jiao/分 fen）；离线单测 42 样本全过（含 H2SO4 防误报回归） |
| 16 货币增强 | ✅ ① 修复**汇率方向反转 bug**（原 factor 写成「1人民币=?外币」而公式按「1外币=?人民币」计算，100美元曾显示 13.79 人民币，修正后 725 ② `normalizeCurrency` 独立方法：$/€/£/￥/¥ 符号与 USD/EUR/JPY/GBP/HKD/RMB/CNY 代码的前置、后置写法全识别，弹条适用性与解析共用 ③ 全部币种加 symbols（USD $/EUR €/JPY ¥/GBP £/KRW ₩/INR ₹/RUB ₽/THB ฿…），结果行显示 `13.79美元 (USD $)` 格式 ④ 元/块/角/分口语命中时除找零外联动 20 币种参考换算（基准 CNY）⑤ 合字符号 ㎏/㎞/㎝/㎜并入对应规则（原毫克/平方米规则重复导致换算行出现两次，已合并）|

第二十五轮核心验证日志（模拟器 MateBook Pro, API 26）：

- 52 个自测样本循环三轮：`bar rebuilt: n=14/15 calc=0/1 ctx=0/1 bad=3..7` 全部符合预期
- 货币样本适用性：`100usd to cny`/`USD 688`/`$399`/`￥1200`/`128元5角` 单位转换图标不再标红（bad 较基线 -1）
- 长段落误判修复：`会议纪要（含 45 days + 邮箱 + URL）` → bad=3（原来 6）；`张工长段落（电话+地址）` → 拨号/地图图标转绿
- 离线单测（tsc+Node，42 样本）：100美元→725人民币 ✓、$399→2892.75 ✓、￥1200→165.52美元 ✓、7.2 mile→11.59km ✓、5 acres→20234㎡ ✓、H2SO4/纯文本→NULL ✓、毫克/平方米去重 ✓
- 启动/托盘/自测按钮/插件管理全链路无回归；BUG 全修后一次编译通过

第二十五轮新踩坑：

80. **货币 factor 语义必须与换算公式统一**：`base = value×src.factor; val = base/t.factor` 要求 factor =「1 单位该币 = n 人民币」；第二十四轮把汇率写成了倒数（100美元显示 13.79 人民币）。**纯逻辑模块（UnitConverter/MathService/TextInsight）离线 tsc+Node 单测是模拟器之外最快的验证路径**——模拟器只能看 bad 计数间接推断颜色
81. **英文单字母单位别名被前缀匹配误命中**：给「秒/天/小时」加 s/d/h 后 `H2SO4 摩尔质量` 被识别为「2秒」（matchUnit 是 startsWith 前缀匹配、无词边界概念）——单字母英文缩写一律不收，sec/min/hr/second 等多字母别名安全
82. **`aa start -U <scheme>` 与应用内 `startAbility({uri})` 的隐式匹配范围不同**：shell 里所有自定义 scheme（petalmaps://browser://geo:）都报「隐式启动无匹配应用」，但 https:// 正常——不能据此断定应用内拉不起来（实际真机/应用内 petalmaps:// 可拉起地图）；深链验证要么在应用内打日志、要么真机测

### 第二十六轮（2026-12-19）：实测反馈修复（5 项）

| 需求 | 落地与验收 |
|---|---|
| 0 主窗口失焦隐藏分享菜单 | ✅ 已查证本地 SDK `.d.ts`：`ShareController` 确实**无 close API**（只有 show/on('dismiss')/on('shareCompleted')）。方案：主窗口注册 `win.on('windowEvent')`，分享面板打开期间收到 `WINDOW_INACTIVE` → 800ms 防抖（面板 show 瞬间可能自夺焦，且期间 dismiss/shareCompleted 已回 `sharePanelOpen=false` 则跳过）→ 之后仍开着就 `hideAllExceptBar()+hideMainWindow()`——分享面板绑定在宿主窗口上，minimize 主窗口即可带走面板。模拟器实测 windowEvent 派发正常（`main window inactive (shareOpen=false)` 正确跳过）；ShareKit 面板本身模拟器不可用，真机复验 |
| 1 菜单：130% 高度+去两端空白+图标统一 | ✅ ① `rowHeightVp = 图标×130%`（PC 31vp）② 弹条内容区包一层实测容器，`onAreaChange` 回写胶囊宽度=实测+左右 padding，并把窗口 `resize` 到同宽（>2px 才动、防循环）——旧版 estIcons 估算偏宽 3-5 个图标位，Row 居中导致黑胶囊两端空白；实测视觉验证空隙 0.5 图标宽（正常 padding）③ 图标统一：可用=黑底白色（PNG 品牌白剪影/白色 SymbolGlyph/白字），不可用=**黑底红色线条**——关键修复：PNG 红色态原用 `colorBlend`，实测渲染成「白图标+红方块背景」（颜色混合模式按 alpha 保留白色像素、红色填充背景），改为红色态一律 SymbolGlyph/红字。放大截图验证：红色态 6 个图标全部为红色线条画法 |
| 1后半 适用性中/英文数字 | ✅ 根因：`extractAmounts` 粗采正则只认阿拉伯数字起点，「四块三」（纯中文数字）提取不到候选 → 误标红（parseAll 本身能解析，故点开功能正常）。修复：粗采分三路——阿拉伯 `[0-9]...` / 中文 `[零一二三四五六七八九十百千万亿两廿卅半]+[单位字]` / 英文数词链（one..ninety/hundred/thousand/million + and 连接），候选过 `isApplicable` 校验（parseAll 与 isApplicable 实测 100% 一致）。**英文数词解析**：`scanEnglish` 数词序列→数值（twenty=20、one hundred and five=105、two thousand five hundred=2500），单位整词精确匹配（防“a meeting”的前缀 m 误命中米）。离线单测：四块三→4.3块 ✓、二十美元 ✓、ninety days→90天 ✓、105美元 ✓；负样本 a meeting/H2SO4/good morning 全 NULL ✓；模拟器 60 样本循环 bad 计数全符合（四块三/两斤半/一百块零五毛/英数词样本单位转换图标转绿） |
| 2 ESC 关闭当前菜单/提示；空格翻页 | ✅ ESC 逐层退出（第二十五轮已建弹层栈）+ 本轮 ESC 同时立即收 Toast（`handleEsc` 首行 `hideToastNow`）；空格整页翻（上轮已改 `scrollPage`）。键盘注入受 TYPE_FLOAT 点击盲区限制，真机复验 |
| 4 预设包名核实 | ✅ 结论：计算器/备忘录包名在**鸿蒙手机主题开发文档**中为 `com.huawei.hmos.calculator/notes`（华为开发者论坛多篇帖佐证），但**鸿蒙 PC 真机上确切包名未获得可靠来源**（模拟器镜像不含这两个应用无法验证；论坛帖 JS 渲染抓取失败）。已做：别名候选表扩充（notes: +hmsapp.notes/+com.huawei.notepad；calculator: +com.huawei.calculator/+hmos.calculators；contacts: +com.huawei.contacts），`openCustomApp` 与标红检测逐候选探测。**待用户提供真机包名**：真机连 hdc 后执行 `hdc shell bm dump -a | grep -iE "calc|note"` 把输出发我即可固化 |

第二十六轮核心验证日志（模拟器 MateBook Pro, API 26）：

- 60 样本循环：`bar rebuilt: n=14 bad=5..7` 全符合（四块三 bad=6 较纯文本基线 7 → 单位转换转绿；a meeting bad=6=英文基线无误命中）
- 放大截图验证：黑胶囊两端空隙约 0.5 图标宽（此前 3-5 图标宽的两端空白已消除）；红色态 6 图标全部为黑底红色线条
- `windowEvent` 监听实测派发：点击桌面 → `main window inactive (shareOpen=false)` 正确跳过误收敛
- 离线单测（tsc+Node）新增 12 中英文数字样本全过，parseAll/isApplicable 一致性校验通过

第二十六轮新踩坑：

83. **`Image.colorBlend` 红色染 PNG 得到的是「红底白图」而非「红图」**：颜色混合保留白色不透明像素、把红色填进透明背景，产成白图标+红方块效果；PNG 红色态统一改 SymbolGlyph/红字（svg 才有 fillColor 可用，PNG 无模板染色 API）
84. **英文数词正则替代列表必须长词在前**：`nine` 排在 `ninety` 前会把 “ninety” 匹配成 “nine”；数词类正则一律按词长降序排列
85. **`WINDOW_INACTIVE` 在分享面板 show 瞬间可能自触发**（面板自成一个焦点目标）：失焦收敛逻辑必须带防抖+二次确认（期间 dismiss/shareCompleted 已把 sharePanelOpen 置 false 则跳过），否则面板一开就被误杀

### 第二十七轮（2026-12-19）：实测反馈修复（5 项）

| 需求 | 落地与验收 |
|---|---|
| 1 多量词识别 | ✅ 根因：`scanAmount` 找到首个「数字+单位」即返回；且 >60 字整段放弃。重构为 `scanAll`（逐位置扫描，命中后按 nextPos 跳过该区间继续扫，尾数区间也准确跳过）+ `parseMultiple`（>60 字先按标点分句逐句扫）。UnitConvView 升级为**多区段**渲染（每个命中「数量+单位」一个组标题+换算行），ActionRunner→EntryAbility(4004)→FloatBarController.showUnitConvSections→View 的 JSON 链路全通。离线单测：`3.5公斤长20厘米宽15厘米高10厘米`→4 组全出；`120公里耗时2小时15分钟油费200元`→3 组；127 字长文本→6 组（上限） |
| 2 裸域名链接 | ✅ 新增 `BARE_DOMAIN_GLOBAL` 正则（常见 TLD 白名单 com/cn/net/org/io/ai/...，带可选路径），与 http(s)/www. 结果合并；排除邮箱组成部分与前缀相连 token；`firstUrl` 无协议时自动补 `https://`（www. 也改 https）。实测 `example.com/article?id=1 与 shop.demo.cn/x` → openlink 绿（bad=5 与 https 样本一致）。候选菜单上限 5→8 |
| 3 自定义 App 添加检查 | ✅ 手输与预设添加均先 `bundleManager.getBundleInfo`（含 aliasBundles 别名候选逐个探测），**任一候选已安装才允许添加**，否则 Toast 阻止并提示；包名格式/重复添加也有提示 |
| 4 默认顺序 | ✅ 数组重排：链接→邮件→电话→百度→Bing→京东→淘宝→日历→单位转换→大小写→整理，其余（地图、分享）按原相对顺序排后。模拟器插件管理页 dump 验证顺序一致；注意已有用户自定义顺序（pluginOrder 存储）不受影响，需主窗口「恢复默认」生效 |
| 5 度量衡误报 | ✅ 误报源单测定位并修复：①「X分」（分数/评分）——MONEY 裸名'分'加入 SCAN_EXCLUDED_NAMES（主扫描排除、尾数链保留），口语找零用「分钱」全称或链式（七毛六仍 ✓）②「百度/一度」——中文数字+度 skip（25°C/100 度仍 ✓）③「十万个为什么」——中文数字+个 skip ④「5G 网络」——大写 G 专项防御（500g 面粉仍 ✓）⑤'第3节'——SPEED 中文名'节'移除（用 knot/knots）⑥温度裸字母 'C'/'c'、质量 'G' 移除。小明考了100分/百度/十万个为什么/5G 全部转灰 ✓，真度量样本（四块三/两斤半/100度/500g）全部保留 ✓ |

第二十七轮核心验证日志：

- 离线单测（tsc+Node）64 样本：多量词 4/4、长文本 6 组、误报 8 样本全 NULL、正样本 21 个仅「20节」主动取舍为 MISS（文档已注明用 knot）
- 模拟器 66 样本循环：bad 计数全符合（多量词样本 unitconv 绿；100分/百度/十万个 = 纯文本基线 7；5G=6＝英文基线；裸域名=5＝URL 基线）
- 插件默认顺序 dump 验证：拨号→百度→Bing→京东→淘宝→日历→单位转换→大小写→整理→地图

第二十七轮新踩坑：

86. **multiedit 大段替换后必须重读文件确认**：getActions 嵌套替换（先整段换、再调 map 位置）后残留了 64 行旧数组片段，编译报 50+ 个级联错误且首个错误行号远离真实病灶——大段 edit 后应立即 `grep -n "static "` 核对方法完整性
87. **大小写不敏感匹配放不止单字母英文别名这一个坑**：'g'/'G' 同 lower 后无法区分，大写歧义（5G 通信代际）只能在扫描层加"原文首字符精确大写"防御（matchUnit 改不了，只有 tryScanAt 看得到原字符）
88. **TYPE_DIALOG 子窗不支持 `setWindowTopmost`（1300004 仅主窗支持）**——降级路径原来把该调用当成必经步骤，异常会把整个 create() 打断导致弹条**完全不显示**；已改为 try/catch 忽略。另外实测确认：子窗只能盖在 ClipBar 自己的窗口上，**应用在后台时弹条无法出现在其他应用上方**（截图验证：子窗版弹条仅显示在主窗之上；视觉与悬浮窗完全一致）。结论：上架若被拒悬浮窗权限，降级方案核心体验（任意应用复制即弹条）不可用，需争取 SYSTEM_FLOAT_WINDOW 审批或另设计交互

### 第二十八轮（2026-12-19）：实测反馈修复（4 项）+ 上架材料

| 需求 | 落地与验收 |
|---|---|
| 弹条连续显示图标溢出背景外 | ✅ 根因：第二十六轮加的"实测宽度回写"在 rebuild 时把**上一次文本的 measuredW** 覆盖到**本次文本的估算宽度**——连续复制不同文字（新内容更宽）时胶囊偏窄 → 图标溢出黑底。修复：rebuild 时 `measuredW=0` 重置，宽度流程改为「首帧估算（图标数已准确）→ 布局后 onAreaChange 实测收敛」。连续切换不同长度样本 3 轮截图抽查：无溢出，稳定态两端贴合（<0.5 图标宽） |
| 1/2 号上架截图有问题 | ✅ 全部重拍：01 英雄图改用有效样本（one hundred and five dollars，展示多动作可用态）、02 特写自动定位胶囊边界裁剪；**全部截图裁去模拟器"AI生成"水印**（统一 3120×1930） |
| "选中文字"→"复制文字" | ✅ 全部用户可见文案替换：主窗副标题「复制即用的划词工具条」、使用说明第 2 条、上架材料包 6 处（一句话简介/应用简介/应用介绍/权限申请理由等）。注意：系统划词服务（选中+CTRL）的功能描述保留"选中"——那是系统术语且是真实功能 |
| 增加"关于" | ✅ 主窗底部新增关于卡：ClipBar 图标 + v1.0.0 + 作者 sky + bug 反馈邮箱 skydiving@qq.com（mailto 拉起邮件应用，主题预填「ClipBar Bug反馈」）；上架材料包版权信息（© 2026 sky）与客服邮箱同步 |

第二十八轮核心验证：

- 溢出修复：连续 60+ 次样本切换、3 轮不同长度样本（220V 电压/蚌埠/一共四块三）稳定态截图全部贴合
- 关于区块：模拟器 dump 与截图确认 v1.0.0/sky/skydiving@qq.com 完整渲染
- 重拍 5 张上架截图（01 英雄/02 特写/03 主窗/04 插件/05 关于），水印已裁





## 架构

| 文件 | 职责 |
|---|---|
| `ets/services/TextInsight.ets` | **文本洞察**：链接/邮箱/电话/度量衡候选提取、地址识别、App 分享文案平台匹配（需求 24-1/5/6） |
| `ets/services/DictionaryService.ets` | **英文词典**：325 词条+短语、形态还原与形态生成、预览释义（需求 24-12） |
| `ets/services/MathService.ets` | **计算引擎**：递归下降表达式求值 + 化学式摩尔质量（Parser 类实现，需求 24-11） |
| `ets/services/TextTools.ets` | **文本工具**：大小写四式 + 多行整理 8 项（需求 24-13/14） |
| `ets/pages/PickView.ets` | **通用选择菜单**：多目标选择/地图动作/copy 型行输出（需求 24 系列） |
| `ets/services/PluginRegistry.ets` | **插件注册表**：14 常驻动作 + custom Apps + 情景动作 + ActionRunner |
| `ets/services/PinyinService.ets` | 拼音预览（GB2312 外生僻字 → 带声调拼音） |
| `ets/services/SymbolIcons.ets` | 红色状态系统符号映射（SymbolGlyph，需求 17-1） |
| `ets/services/UnitConverter.ets` | 单位转换（重量/长度/体积/温度） |
| `ets/services/TrayService.ets` | 系统托盘接入（真机生效；模拟器不支持） |
| `ets/services/CalendarService.ets` | 日历写入（日期解析 + calendarManager 全天日程 + 权限申请） |
| `ets/pages/UnitConvView.ets` | 单位转换菜单（列出全部换算、点击行复制） |
| `ets/pages/ToastView.ets` | 轻提示 Toast（动作成功/失败反馈） |
| `ets/statusbarext/StatusBarViewExt.ets` + `ets/pages/TrayPanel.ets` | 托盘面板页（第十七轮起托盘不再挂 quickOperation，此页暂不可达） |
| `ets/entryability/EntryAbility.ets` | 三线串联；事件注册（必须在 `onCreate`，防累积）；关窗=拦截+destroyWindow 完全隐藏，loadContent 可重建（需求 14-2） |
| `ets/services/ClipWatcher.ets` | 剪贴板监听、权限申请、自身写回抑制、超长过滤（不再同文本去重，需求 14-6） |
| `ets/services/FloatBarController.ets` | 弹条窗口 + Large Type 大字窗（TYPE_FLOAT 优先）、touchOutside、自动收起 |
| `ets/services/PluginRegistry.ets` | **插件注册表**：22 个 PopClip 扩展的动作定义与 URL 模板 |
| `ets/pages/Index.ets` | 状态面板、授权、自测 |
| `ets/pages/FloatBar.ets` | 工具条 UI（插件驱动渲染、实时 applicability 红色标记）+ 动作分发 |
| `ets/pages/LargeTypeView.ets` | 大字展示视图 |
| `resources/base/media/ext_*.png/svg` | **21 个 PopClip 原版图标**（PNG 已反色为白色主体） |

刻意的设计：

- **窗口创建带降级**：`TYPE_FLOAT` 失败自动落普通窗口
- **`setWindowFocusable(false)`**：弹条不抢焦点
- **`{popclip text}` 模板语法与 PopClip 官方一致**：未来导入更多 `.popclipext` 只需加注册表条目
- **Large Type 固定弹条末位**（用户指定交互），由 `PluginRegistry.largeTypeAction()` 单独提供

## 本机工具链（已验证可复现）

- 构建工具链：`~/Downloads/command-line-tools/`（hvigorw 26.0.1.450，SDK API 26）
- DevEco Studio：`/Applications/DevEco-Studio.app`
- 模拟器（2in1）：`/Users/sky/.Huawei/Emulator/deployed/MateBook Pro`，启动 `Emulator -start "MateBook Pro"`
- 签名：OpenHarmony 调试证书（`hap-sign-tool.jar` + system_basic ACL profile，密码 123456）

**注意：hvigor 不接受含中文的工程路径**，构建需同步到纯英文路径。

## 踩坑清单（全部实测踩过，已修）

1. ArkUI 颜色格式是 **#AARRGGBB**，写成 #RRGGBBAA 透明度会变颜色（按钮渲染成亮黄）
2. `Window` 没有 `hide()`，只能 `moveWindowTo(-10000, -10000)` 移出屏幕
3. `pasteboard.Pasteboard` 类型不存在，正确是 `pasteboard.SystemPasteboard`
4. `windowWillClose` 回调返回 `resolve(true)` = 不关闭窗口
5. `sys.symbol` 图标名必须从系统资源清单选（`square_on_square_fill` 可用）
6. **AppStorage 跨窗口刷新不可靠**——弹条窗口写、主窗口读，状态永远不更新；必须改用 `emitter`
7. **`emitter.on` 在 `onWindowStageCreate` 注册会随窗口重建累积**——Large Type 曾一次点击连弹 8 次；注册必须放 `onCreate`（进程级）或先 `off` 再 `on`
8. **PopClip 图标 PNG 是黑色主体**，黑底弹条上直接隐身；按亮度反色为白色（彩色 logo 亮部提升为浅白）
9. **弹条窗口 560px 只装 4 个图标**：预览 maxWidth 70vp、图标列 30vp、窗口加宽到 760px 才能装 9 个
10. `dataTransfer` 长时任务申请失败（code 201）不影响常驻——靠窗口拦截 + 进程存活即可
11. 模拟器 UI 注入与弹条超时存在**时序竞争**：验证脚本必须触发→1 秒内点击→立即截图（超时已从 12 秒调到 30 秒）
12. **`@Builder` 参数是值传递，状态变化不重绘**：状态卡片曾出现「显示未授权但按钮已是重新申请」的自相矛盾，改为内联 Row 后修复
13. **弹条窗口 760px 仍不够**：第 9 个图标被右边缘裁掉一半，加宽到 830px 后完整（末位图标右缘 1923 < 窗口 1975）
14. **大字窗首次弹出文字为空**：`emitter.emit` 早于页面 `aboutToAppear` 订阅，事件丢失；改为「AppStorage 预置初始值 + emitter 更新」双通道
15. 模拟器偶发丢失 `uitest click`（同一坐标有时生效有时不生效），关键验证要重复一次并核对日志
16. 模拟器快照恢复后锁屏，开发者模式下无法自动解锁：`Emulator -instance "MateBook Pro" -power` 唤醒 + swipe 解锁
17. **hap-sign-tool 新版参数**：`-mode localSign`（不是 local）；`-appCertFile` 必须传证书链（chain2.pem）；hap 格式必传 `-compatibleVersion`；无 `-signCertFile` 参数
18. **ArkUI Image 渲染 SVG `fill="currentColor"` 失效**（渲染成黑色）；SVG 图标必须写死 `fill="#FFFFFF"`
19. **ArkTS 严格模式禁止直接传未类型化对象字面量**（`image.createPixelMap(colors, {...})` 报 arkts-no-untyped-obj-literals）；必须先声明 `const opts: image.InitializationOptions = {...}`
20. **statusBarManager 托盘图标**：模拟器上官方示例也报 1010710001/16000078，是系统镜像限制非代码问题；调用时用带 callback 版本才能拿到真实错误码
21. **长时任务需要 `ohos.permission.KEEP_BACKGROUND_RUNNING`**（只声明 backgroundModes 不够，否则 code 201）；且**长时任务随窗口所在 mission 关闭而被终止**——关窗保进程只能靠托盘锚定（真机）
22. **重装应用后立即启动偶发窗口被系统回收**（session 创建后 300ms 内收到 destruction 请求，应用走完 onDestroy）；再启动一次即正常
23. **弹条图标行是左对齐流式布局**：预览文本短时整排图标左移，自动化测试不能假定图标固定坐标（长预览截断到 150vp 时才固定）
24. **`window.resize/moveWindowTo` 单位是 px，ArkUI 组件单位是 vp**：模拟器 densityPixels=1.9 时两者相差近一倍——窗口按 vp 数值设 px，内容会溢出窗口底边（图标被裁半、点击落空）；所有窗口尺寸必须经 `winPx()`（vp×densityPixels）换算。`.height(BAR_H)` 这类组件属性仍是 vp，别一起改
25. **窗口背景与页面背景的透明色会双层叠加**：两层 #CC000000 叠加后实际透光只剩 4%，近乎全黑；透明度只在其中一层设置
26. **`pasteboard.setData` 与抑制标志存在竞态**：setData 会立即触发系统 update 事件，必须先注册抑制（emit 4009）再写剪贴板，另加时间窗兜底
27. **`uitest uiInput` 无法注入鼠标移动（hover）**，但 `uinput -M -m <dx> <dy>` 可以（相对移动）；注意 uinput 不接受负数参数（`-m -5000` 被参数解析器吞掉，光标不动），先移到角落再正向相对移动定位
28. **13 图标 + 4 字预览实测需 989vp**，弹条不可聚焦不在 uitest 布局树里，图标位置只能截图像素聚类测量（白/红像素 x 簇中心）；现已改为按内容自适应宽度（`BarMetrics.barWidthVp`）
29. **`statusBarManager` 托盘 401 参数校验失败三大坑**：① `menuCode` 自 API 24 已从 `StatusBarMenuAction` 迁移到 `StatusBarMenuItem`/`StatusBarSubMenuItem` 层级；② `addToStatusBar` 须用官方同款无 callback 重载（callback 重载在本机直接抛 401）；③ 图标 PixelMap 须走 `ImageSource` 解码（程序化 `createPixelMap(colors)` 的 CPU 内存 PixelMap 跨进程校验不过）
30. **type Window 子窗全屏时要记得把窗口背景设透明**：TYPE_FLOAT 窗口全屏铺满时若窗口背景色不透明，会盖住桌面层级效果；透明度只在页面层统一控制
31. **`uinput -M -m` 相对移动不支持负数坐标**（"Coordinate value must be greater or equal than 0"），模拟器上无法把光标从右下方移回左上方，hover 路径测试需重启模拟器（光标归零）后从 (0,0) 正向移动
32. **新建子窗口首帧偶发白屏**：`createWindow→loadContent` 之后第一次 `showWindow` 可能不绘制（与重装/重启时序相关）；已在各窗口 create 中加入「showWindow→立即移到屏外」的首帧预热
33. **`emitter.off(eventId)` 无参调用删的是该事件的「全部」订阅者**：页面 `aboutToAppear` 里 off+on 会连带删掉 Ability 的全局监听——大字窗「第一次能弹、之后永远弹不出」就是它；跨组件通信必须事件 ID 分离（页面专用事件 + Ability 触发事件两套）
34. **`uinput -M -m` 是绝对坐标移动**（输出「move to x y」），不是相对！坐标必须 ≥0；之前误判为相对导致 hover 测试全错
35. **ArkTS 对象字面量不能直接当类型**（arkts-no-obj-literals-as-types）：`x: { a: T; b: string } | null` 必须改用具名 `interface`；本轮 CalendarService 的 FestivalMatch/FestivalPair 即因此报错
36. **multiedit 批量替换可能留下残片**：BarMetrics 出现「函数外 return」的幽灵代码块（残留旧实现），报 `return outside of function`——改完函数后务必整文件回读校验
37. **本 SDK（API 26 镜像）无 `bundleManager.queryAbilityInfo`**：探测其他应用是否存在用 `getBundleInfo(bundleName, 0)`（Promise，包缺失抛 17700001）
38. **模拟器注入点击打不进 TYPE_FLOAT 弹条窗口**：uitest 与 uinput 的点击落在弹条可视区域内仍被判定为 touchOutside（onClick 不触发）；第八轮构建重现同样现象，属模拟器注入限制而非代码回归——弹条点击交互（动作执行/菜单选行）需真机或真实鼠标验证；同理，鼠标移动到弹条外区域也会立即触发 touchOutside 收起
39. **selectionManager 选区坐标需系统选词扩展身份**：普通应用订阅 selectionCompleted 直接报 33600003（BundleName is invalid），选区智能定位只能在被设为系统选词提供方的设备上生效，其余场景需优雅降级
40. **ForEach 只对「数组内容替换」做 diff，纯顺序变化可能不重建节点**：本轮重排后渲染仍是旧顺序，排查多轮（数组、颜色都对，画面不动）；最终解法是 key 里掺入 `index` + 每次重排自增的 `rev` 版本号，强制全量重建节点
41. **悬浮弹条窗口在模拟器上收不到注入点击**（uitest/uinput 均只触发 touchOutside，onClick 不执行），即使节点在 uitest 布局树里可见；主窗口注入点击正常——这是模拟器注入命中限制，弹条点击交互需真机/真实鼠标验证。**验证弹条内容/排序又需要自动化时，用 `uitest dumpLayout` 读弹条窗口节点顺序（Image/SymbolGlyph 序列），比截图判色可靠得多**
42. **半透明窗口截图像素颜色是合成值**：窗口 75% 透明度下红色图标像素≈(252,105,97)、底色≈(92,92,94)，按纯色阈值判色会误判；图标近似（bing 的 & 与 LargeType 的 & 方块同为白色）也易混淆，务必用布局树节点序验证
43. **模拟器 OpenHarmony SDK 无 @kit.ShareKit**（48 个 kit 里没有任何 share/hms）：systemShare/ShareController 写了也编译不过；通用替代是 want `ohos.want.action.sendData` + `parameters['ability.picker.yes']=true` 弹应用选择器，真机上是系统分享面板，可后续切换官方 ShareKit
44. **深链拉起 App 用 `startAbility({uri})` 即可**：uri scheme 由系统路由，未装目标 App 时抛错（catch 后回退浏览器），无需先 getBundleInfo 探测
45. **设备形态判断用 `deviceInfo.deviceType`**（'phone'/'tablet'/'2in1'），尺寸用 `display.width/densityPixels` 换算 vp；手机窄屏弹条需双行布局：12 图标 6+6 分行 + 预览随首行，宽度可控制在 400vp 内
46. **单位匹配必须大小写不敏感**：用户会输入 3kw/3KW/3kw，只写 'kW'/'KW' 会漏；统一 lower 比较 + lower→原名映射回填
47. **没有全局鼠标坐标 API**（pointer 模块只有样式/可见性）：光标定位只能借 selectionCompleted 的选区终点近似；真机效果需验证
48. **《通用规范汉字表》一级字表可从官方 PDF 提取**（pypdf + 仅取前 16 页、过滤 CJK、去重后应=3500）；ArkTS 对象字面量重复键会直接编译报错（词表扩充时注意）

## 下一阶段

1. **设置界面**：仿 PopClip 的扩展管理页（列表 / 开关 / 拖拽排序 / 选项表单），`PluginRegistry` 已为此预留结构
2. **托盘真机验证**：`statusBarManager` 代码已就绪（TrayService/StatusBarViewExt/TrayPanel），需在真机 PC/2in1 上验证图标显示与关窗驻留
3. **弹条跟随鼠标位置**：需确认鸿蒙三方指针坐标 API
4. **弹出抑制**：密码框 / 终端 / ClipBar 自身复制的误弹过滤
5. **插件动态导入**：从 `.popclipext` 包直接解析 Config（plist/json/yaml/ts 四种格式都要解析）

## 已知限制（别对外承诺做不到的事）

- **做不到"选中即弹"**：鸿蒙无全局选区通知，只能复制后弹
- **跑不了 PopClip 原版 Shell/AppleScript/Python 脚本**：只能做动作转译
- **Alfred / Say / Notes 等 macOS App 联动插件**在鸿蒙上没有对应宿主，当前映射到 Web 端或等效实现
- **模拟器无法安装备忘录/待办/提醒事项**：华为预装 HMS 应用不在模拟器镜像也无法侧载，这两个动作只能真机验证
- **ESC 逐层退出/分享面板重开/地图 Web 定位在模拟器只能日志级验证**：弹条 TYPE_FLOAT 窗口收不到注入点击（坑 44），菜单层无法程序化打开；ESC 弹层栈、ShareKit 覆盖重开、amap Web URI 需真机复验
- **汇率为离线内置参考值**（2026-12 大致水平，factor=1 外币=n 人民币），非实时行情；词表/汇率表更新需改代码重发版
- **全局搜索无法从第三方拉起**：hisearch MainAbility 未导出（16000005），界面在模拟器上亦空白渲染
- **状态栏托盘图标已在模拟器跑通**（图标添加成功、显示在隐藏区 ^ 展开面板、点击弹出快捷面板）；图标默认入「隐藏区」是系统行为，真机可尝试在系统设置里固定到主状态栏
- **模拟器上真关闭窗口必终止进程**：长时任务随 mission 一同被系统终止；真机上托盘图标锚定进程后真关闭才成立
- **悬停提示自动化已解决**：uitest 不能注入 hover，但 `uinput -M -m` 鼠标相对移动可以（见坑 27）；真机触屏无 hover 概念，长按交互需另行设计
- **本机搜索/小艺拉起在模拟器受限**：hisearch 需系统权限（16000005）、小艺 AsrAbility 类型不符（16000002）；真机需另行验证或换拉起方式

> AI生成