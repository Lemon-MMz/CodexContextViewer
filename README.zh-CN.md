<div align="center">

<img src="docs/assets/app-icon.png" alt="Codex Context Viewer 应用图标" width="96" height="96" />

# Codex Context Viewer

**专为 macOS 打造的 ChatGPT / Codex 原生悬浮用量监测工具**<br/>
紧贴窗口实时查看上下文占用、缓存命中率、5 小时 / 每周剩余额度与单次请求 Token 趋势——默认离线，支持通过 Codex 联网同步额度。

<p>
  <a href="README.md">English</a> · <strong>简体中文</strong> · <a href="https://lemon-mmz.github.io/CodexContextViewer/">✨ 在线交互演示</a>
</p>

<p>
  <img src="https://img.shields.io/badge/macOS-14%2B-0A0E17?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-原生%20SwiftUI%20%2B%20AppKit-F05138?style=flat-square&logo=swift&logoColor=white" alt="原生 SwiftUI + AppKit" />
  <img src="https://img.shields.io/badge/第三方依赖-0-10B981?style=flat-square" alt="零依赖" />
  <img src="https://img.shields.io/badge/联网行为-默认离线-3B82F6?style=flat-square" alt="默认离线" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/开源协议-GPL--3.0-8B7BF7?style=flat-square" alt="GPL-3.0 协议" /></a>
</p>

<br/>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/zh/strip-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/zh/strip-light.png" />
  <img alt="Codex Context Viewer 完整悬浮条" src="docs/zh/strip-light.png" width="440" />
</picture>

<br/><br/>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/zh/panel-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/zh/panel-light.png" />
  <img alt="Codex Context Viewer 展开详情面板" src="docs/zh/panel-dark.png" width="360" />
</picture>

<p><sub><em>所有截图均使用模拟会话与示例数据渲染。本项目由社区独立开发，与 OpenAI 无隶属关系。</em></sub></p>

</div>

---

## 为什么做这个工具？

在长对话里深度使用 Codex 时，常常会遇到几个痛点：不知道上下文什么时候快满、看不出缓存到底省了多少 Token、也不清楚 5 小时和每周额度还剩多少。

**Codex Context Viewer** 采用纯原生 SwiftUI 与 AppKit 编写，独立运行、不修改 ChatGPT 安装包、在窗口旁提供一条如系统原生组件般顺滑的悬浮用量条。

### 三种自适应视图

| 紧凑短条（上下文与缓存） | 紧凑短条（剩余额度） | 近 7 天用量趋势 |
| :---: | :---: | :---: |
| <img src="docs/zh/short-session-dark.png" alt="短条显示上下文和缓存" width="210" /> | <img src="docs/zh/short-quotas-dark.png" alt="短条显示 5 小时和周剩余额度" width="210" /> | <img src="docs/zh/days-dark.png" alt="近 7 天柱状图" width="240" /> |
| 随时掌握当前会话上下文与缓存效率 | 实时紧盯 5 小时与每周剩余额度 | 汇总近 7 天本地主会话 Token 总量 |

---

## 核心特性

- **显示器刷新率同步跟随** — 自动贴靠前台 ChatGPT / Codex 窗口右上角，通过显示器刷新回调平滑跟随移动与缩放；在调度中心、全屏切换和最小化过渡期间自动暂停跟随，避免闪烁跳动。
- **单窗口丝滑变形** — 短条、完整浮条与详情面板在同一原生窗口内平滑伸缩与渐变过渡，并完整遵循系统「减少动态效果」设置。
- **多维度 Token 图表** — 支持切换 **「新增用量」**（未命中缓存输入 + 输出）、**「请求总量」**（最近 24 次请求）与 **「近 7 天」**，鼠标悬停图表或额度条即可查看精确数值与重置时间。
- **智能会话匹配与锁定** — 自动根据前台窗口标题匹配对应会话（不可用时依次回退至桌面日志与最近活跃主会话），也可点击会话名手动锁定。
- **中英双语自适应** — 自动跟随 macOS 应用语言偏好切换中文 / 英文界面。
- **默认离线** — 会话分析只读本机记录。右击浮条或菜单栏图标，勾选「通过 Codex 联网同步额度」可在发消息前更新额度。

---

## 快速开始

[下载 v1.10.0 通用版 ZIP](https://github.com/Lemon-MMz/CodexContextViewer/releases/download/v1.10.0/CodexContextViewer-1.10.0-universal.zip) · [SHA-256 校验值](https://github.com/Lemon-MMz/CodexContextViewer/releases/download/v1.10.0/SHA256SUMS.txt)

支持 macOS 14 及以上版本，包含 Apple 芯片和 Intel 两种架构。解压后将应用拖入「应用程序」。安装包使用临时签名，未经 Apple 公证，系统可能阻止打开。也可以按下文自行编译。

菜单栏面板和悬浮窗可以同时显示，各自记住上次选中的图表。最终版安装包已包含下方两种布局。

### 从源码构建所需环境
- **macOS 14.0 (Sonoma)** 或以上版本（已在 Apple Silicon 上测试通过）
- **Swift 编译器与 macOS SDK**（安装 Xcode 或运行 `xcode-select --install` 安装命令行工具）
- *（可选）* **zstd**（`brew install zstd`），用于读取压缩的旧会话归档记录

### 编译与运行

```sh
git clone https://github.com/Lemon-MMz/CodexContextViewer.git
cd CodexContextViewer
./build.sh
open "build/Codex Context Viewer.app"
```

> **使用提示**：如需长期使用，可将生成的 `build/Codex Context Viewer.app` 拖入个人「应用程序」（`~/Applications`）文件夹启动。应用常驻菜单栏，默认仅在 ChatGPT 位于前台时自动显示悬浮条。
>
> *说明：本地构建采用临时签名（`codesign --sign -`），未经过 Apple 公证。*

---

## 交互与操作指南

| 操作 | 效果 |
| :--- | :--- |
| **「…」→「面板布局」** | 选择「原生概览」或「上下文仪表」。也可以右击浮条或菜单栏图标切换。两处共用布局，重启后保留选择。 |
| **点击左侧四个点** | 在完整浮条 / 详情面板与 2 项指标短条间切换（按住拖动可移动位置） |
| **右击浮条或菜单栏图标** | 在「短条保留」中选择左半（上下文与缓存）或右半（5 小时与周额度），以及设置常驻、菜单栏指标、外观、登录时启动等 |
| **点击浮条指标** | 展开详情。单击顶部收起箭头或面板外部，恢复之前的浮条长度。 |
| **点击 Mac 菜单栏图标** | 在图标下方打开独立面板。再次点击图标、点击面板标题或面板外部即可收起。 |
| **外观** | 浮条、详情面板和菜单栏弹窗统一采用玻璃样式，可选择浅色、深色或跟随系统。macOS 26 及以上使用液态玻璃，旧版系统使用原生半透明材质。 |
| **从任意区域拖动（≥ 4 pt）** | 自由移动面板。松手时若与主窗口相交则按相对位置跟随；完全移出则固定在屏幕位置；拖回右上角 28 pt 范围内松手**自动磁吸归位** |
| **恢复贴靠右上角** | 浮条或面板移离默认位后，点击动态浮现的 **`↗` 归位按钮**、拖近右上角自动磁吸，或在**展开面板的标题栏与空白区双击** |
| **点击面板中的会话名** | 锁定当前会话，或切回自动跟随窗口 |
| **切换「新增用量 / 请求总量 / 近 7 天」** | 切换图表维度（重启保留选择）；悬停图表或额度条查看精确 Token 数与重置时间 |

---

## 隐私与安全承诺

可在 Swift 源码中核对以下数据处理方式。

- **只读本地数据**：仅只读访问 `~/.codex`（或环境变量 `CODEX_HOME`）下的 `state_N.sqlite`、会话文件及 `~/Library/Logs/com.openai.codex` 桌面日志。
- **可选联网同步**：开启后，调用 /Applications/ChatGPT.app 内置的 Codex CLI，通过 `account/rateLimits/read` 查询额度。查询不带对话内容、标题、会话 ID 或本地统计。关闭后恢复离线模式。
- **登录凭据**由 Codex CLI 自行管理。悬浮窗不读取 `auth.json`、Cookie 或登录令牌。
- **最小系统权限**：前台跟随时仅监听鼠标左键按下/拖动/松开事件；若已授予辅助功能权限，则订阅目标应用的窗口变化通知。无需录制屏幕，不记录键盘输入或鼠标轨迹。
- **配置仅存本机**：显示偏好、浮条偏移位置和锁定会话 ID 仅保存在本机 `UserDefaults`。

---

<details>
<summary><strong>数据口径与计算说明</strong></summary>

<br/>

- **上下文占用**：按最近一次请求的 `total_tokens / model_context_window` 估算。`80%` 与 `90%` 为本工具的提醒阈值（实际压缩时机由客户端决定）。上下文变化为相邻两次请求总量之差。
- **请求图表**显示最近 24 次请求，最新的在右侧。原生概览用蓝绿叠柱区分输入和输出。上下文仪表用曲线表示两者之和，圆环旁显示估算的上下文剩余容量。图表右上角默认显示所选范围合计，悬停后显示单次或单日明细。
  - **新增用量**：仅计未命中缓存的输入 + 本次输出（缺少有效缓存记录时显示 `—`）。
  - **请求总量**：计入全部输入（含缓存输入）与输出。
- **缓存命中率**：单次请求的 `cached_input_tokens / input_tokens`（一条回复可能包含多次底层请求）。
- **5 小时与周额度**：按 300 分钟和 10,080 分钟分别取最新读数。开启联网同步后，回到前台、唤醒或打开菜单栏面板时，超过 45 秒的读数会触发查询。显示期间遇到到期、缺失或超过 5 分钟未更新也会查询。失败时延迟重试，过期读数显示为「—」。悬停查看更新时间，右击可选「立即刷新额度」。
- **近 7 天统计**：按本地自然日统计未归档主会话的输入与输出总量（含重复缓存）。历史丢失、分叉、归档或缺少 `zstd` 会影响统计结果，请勿作为账单依据。

</details>

<details>
<summary><strong>开发、测试与性能采样</strong></summary>

<br/>

```sh
# 运行临时数据库、合成日志与窗口状态测试
./test.sh

# 性能基准测试（仅测读取与切换，不含界面绘制）
./test.sh --benchmark

# 读取本机真实会话的集成测试（需已有本地记录）
./test.sh --integration

# 编译并生成双语模拟演示截图至 ./build
./build.sh
BIN="build/Codex Context Viewer.app/Contents/MacOS/ContextViewer"
"$BIN" --test --chinese
"$BIN" --test --english

# 交互窗口与动画验证（追加 --reduce-motion 可验证无动画模式）
"$BIN" --window-test
```

重新生成应用图标：

```sh
swift Icon.swift && iconutil -c icns Viewer.iconset
```

使用 `libproc` 与 Mach 时间基准采样进程 CPU、物理内存、能耗估算与唤醒频率：

```sh
mkdir -p build
clang -O2 tools/measure.c -o build/measure
build/measure "$(pgrep -x ContextViewer | head -1)" 25
```

</details>

---

## 致谢与协同贡献

本项目由作者主导，并与以下 AI 伙伴协同打造：

- **OpenAI GPT / Codex** — 核心 macOS 原生 SwiftUI + AppKit 程序开发、本地数据增量读取引擎、窗口跟随交互与测试套件。
- **Google Antigravity（反重力 / Gemini）** — 开源发布整理、隐私与测试验收、中英双语仓库主页与交互式产品展示官网设计及 GitHub 上线。

---

## 开源协议

本项目采用 **GNU General Public License v3.0 (GPL-3.0)** 开源协议发布，详见 [LICENSE](LICENSE)。

你可以在遵守 GPL-3.0 协议的前提下自由使用、学习、修改和分发本项目；如果你基于本项目修改并对外发布衍生软件，也必须同样以 GPL-3.0 协议完整公开源代码。
