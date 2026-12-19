---
AIGC:
  ContentProducer: '001191110102MAD55U9H0F10002'
  ContentPropagator: '001191110102MAD55U9H0F10002'
  Label: '1'
  ProduceID: '0d5426ea-857b-40a1-904e-1dd477c465f2'
  PropagateID: '0d5426ea-857b-40a1-904e-1dd477c465f2'
  ReservedCode1: '464eea61-cc6d-4c2c-bf5c-753f0f962bdd'
  ReservedCode2: '464eea61-cc6d-4c2c-bf5c-753f0f962bdd'
---

<div align="center">

<img src="icon-CB-1024.png" width="120" alt="ClipBar Logo">

# ClipBar

**复制即用的划词工具条 · HarmonyOS PC**

[![Platform](https://img.shields.io/badge/platform-HarmonyOS%202in1%20%2F%20Tablet-blue)](https://developer.huawei.com/consumer/cn/)
[![Language](https://img.shields.io/badge/language-ArkTS-orange)](https://developer.huawei.com/consumer/cn/arkts/)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)

在任意应用里 **Ctrl+C**，屏幕上方立刻弹出一排快捷工具——打开链接、搜索、换算单位、查汇率、整理文本，不用切换应用。

</div>

---

## ✨ 功能一览

| 能力 | 说明 |
|---|---|
| 🔗 链接直达 | 自动识别 URL 与裸域名（`example.com/x`），补全协议一键打开 |
| 📧 邮件 / 拨号 | 识别邮箱地址、电话号码（含多候选选择） |
| 🔍 全网搜索 | 百度、Bing、京东、淘宝一键搜索复制的文字 |
| 📏 单位换算 | 重量 / 长度 / 面积 / 体积 / 温度 / 时间 / 功率 / 压力 / 速度 / 电压 / 电流 / 频率 / 数据量等度量衡，**多量词识别**、支持阿拉伯 / 中文 / 英文数字（如「四块三」「twenty dollars」） |
| 💱 汇率参考 | 20 种货币离线参考汇率（基准人民币），`$399` `USD 688` `￥1200` 全写法识别，结果附代码与符号 |
| 🗺️ 地图定位 | 识别地址，PC 走高德 Web（打开即定位），手机走 Petal Maps 深链 |
| 🔤 大小写 | 英文四式格式化 |
| 🧹 整理 | 多行去空行 / 去空格 / 换行替换 / 反转 / 排序 |
| 🔢 计算器 | 算式与化学式摩尔质量（`(6+2*3^2)/4`、`H2SO4 摩尔质量`）直接出结果复制 |
| 🖥️ Large Type | 全屏大字展示，空格翻页（演示 / 教学场景） |
| 📤 分享 | 调起系统分享面板（含华为分享） |
| ➕ 自定义按钮 | 把常用 App 固定到工具条（添加前自动校验包名） |

**规则设计**：功能可用 = 黑底白色图标；内容不适用 / App 未安装 = 黑底红色线条图标，一眼可辨。全部插件可独立启停与排序。

## 📸 界面

<div align="center">
<img src="docs/01-弹条悬浮在桌面.png" width="640" alt="弹条悬浮在任意应用之上">
<p>复制文字后，工具条悬浮在当前应用上方</p>
</div>

<div align="center">
<img src="docs/02-弹条特写.png" width="640" alt="弹条特写">
<p>白色图标 = 可用；红色图标 = 当前内容不适用</p>
</div>

## 📦 安装

1. 下载 [Releases](../../releases) 中的 `.hap` 安装包（需自行签名或使用调试签名安装）
2. 连接设备后执行：
   ```bash
   hdc install ClipBar-unsigned.hap
   ```
3. 首次启动按提示授予剪贴板权限

> 全局悬浮窗（在任意应用上方弹条）需要系统授予 `SYSTEM_FLOAT_WINDOW` 受限权限，正式分发请通过 AGC 审批；未授权时自动降级为普通子窗（仅 ClipBar 前台可用）。

## 🔨 从源码构建

```bash
# 环境：DevEco Studio 或 Command Line Tools（API 26+）
git clone https://github.com/<你的用户名>/ClipBar.git
cd ClipBar

# 命令行构建（Mac/Linux，注意 hvigor 不支持中文路径）
hvigorw assembleHap --mode module -p product=default
# 产物：entry/build/default/outputs/default/entry-default-unsigned.hap
```

或在 DevEco Studio 中打开工程，`Build → Build Hap(s)/APP(s)`。

## 🏗️ 工程结构

```
ClipBar/
├── AppScope/                    # 应用级配置
├── entry/src/main/ets/
│   ├── entryability/            # 入口：剪贴板监听、划词服务、全局 ESC/分享事件
│   ├── selectionext/            # 系统划词服务扩展（选中+CTRL 直达）
│   ├── pages/                   # FloatBar 弹条 / 主窗口设置 / 单位换算 / 选择菜单 / 大字窗
│   └── services/
│       ├── FloatBarController   # 多窗口管理 + 弹层栈（ESC 逐层退出）
│       ├── UnitConverter        # 度量衡/货币引擎（中英数字、多量词）
│       ├── TextInsight          # 特征提取：链接/邮箱/电话/地址/数量/App分享文案
│       ├── MathService          # 表达式与化学式计算
│       ├── PluginRegistry       # 15 个动作注册表与执行
│       └── SettingsService 等   # 偏好持久化、拼音、托盘
└── docs/                        # 截图
```

## 🗺️ 已知限制

- 系统无全局选区通知，依赖剪贴板变化触发（划词服务可选开启）
- 汇率为离线内置参考值，非实时行情
- 词典、托盘真机表现等见 [功能与限制说明.md](功能与限制说明.md)

## 🤝 贡献

欢迎 Issue 与 PR。开发实录（28 轮迭代、88 个踩坑记录）见 [README-dev.md](README-dev.md)。

**Bug 反馈**：skydiving@qq.com

## 📄 License

MIT License © 2026 sky

> AI生成