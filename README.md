# Codex Context Viewer

在 Mac 的 ChatGPT / Codex 窗口旁查看上下文、缓存命中率、5 小时和每周剩余额度。原生 SwiftUI 与 AppKit 应用，独立运行，不修改 ChatGPT 安装包。

<img alt="折叠条示例" src="docs/strip-light.png" width="419">

<img alt="展开面板示例" src="docs/panel-dark.png" width="350">

截图使用模拟会话和示例数据。此项目由社区独立开发，与 OpenAI 无隶属关系。

## 运行

需要 macOS 14 或以上版本、Swift 编译器和 macOS SDK。已在 Apple Silicon、macOS 27.3 和 Apple Command Line Tools 的 Swift 6.4.4 上测试。应用按本机架构编译，只有本地临时签名，未做 Apple 公证。读取压缩的旧记录还需要 zstd，程序会查找 Homebrew 和系统常见安装路径。

在项目目录执行以下命令。

```sh
./build.sh
open "build/Codex Context Viewer.app"
```

长期使用可以把生成的应用移到个人「应用程序」文件夹，再从那里启动。应用出现在菜单栏，默认只在 ChatGPT 位于前台时显示悬浮条。

## 使用

| 操作 | 结果 |
| --- | --- |
| 点击浮条或菜单栏波形图标 | 展开或收起面板 |
| 从按钮、数字、图表或空白区域拖动 | 移动面板。移动达到 4 个屏幕点时取消点击，松手记住位置 |
| 拖到与主窗口相交的位置 | 按相对位置跟随主窗口移动和缩放。完全移出可固定到屏幕位置 |
| 点击面板中的会话名 | 锁定会话或恢复自动选择 |
| 鼠标悬停在请求直方图上 | 查看最近 24 次请求中的单次输入、输出、命中和上下文变化 |
| 悬停在额度进度条上 | 查看回传和重置时间 |
| 右击菜单栏图标，或点击面板右上方的更多按钮 | 选择常驻、菜单栏指标、外观、登录时启动、恢复贴靠或退出 |

窗口移动时通过显示器的刷新回调更新位置。系统调度中心、全屏切换和最小化动画会产生临时坐标。程序识别过渡后暂停跟随，等主窗口稳定约 0.1 秒后再显示，开启「减少动态效果」时跳过淡入。这个判断依赖系统窗口元数据，可能随 macOS 版本变化。对话和窗口是两个独立选择，锁定会话只影响统计内容。

## 数据口径

- 上下文按最近一次请求的 `total_tokens / model_context_window` 估算。80% 和 90% 为本工具的提醒阈值。实际压缩时机由客户端决定。上下文变化是相邻两次请求总量的差。
- 缓存命中率等于单次 `cached_input_tokens / input_tokens`。一个回答可能包含多次请求。
- 5 小时和周额度显示从本地 Codex 记录取得的剩余百分比，分别按 300 和 10080 分钟窗口选择最新有效回传。超过重置时间会等待新数据。切换账号后可能仍显示上一账号的快照。
- 近 7 天按本地日期统计未归档主会话的输入与输出，含重复缓存。历史丢失、分叉、归档或缺少解压工具会影响合计。请勿将此值作为账单依据。

## 隐私与兼容性

- 只读访问 Codex 的 `state_N.sqlite`、会话文件和本机 ChatGPT 桌面日志。默认目录为 `~/.codex`，亦可通过进程环境变量 `CODEX_HOME` 指定。桌面端需要生成相应的本地记录。
- 读取窗口列表，按前台 ChatGPT 窗口标题匹配会话。若标题不可用或有重名，依次尝试桌面日志中的会话标识、最近活跃主会话。多窗口或跨账号使用时请核对标题，必要时手动锁定。
- 前台跟随时监听鼠标左键按下、拖动和松开事件。若已有辅助功能权限，还会订阅目标应用的窗口通知。无需录制屏幕，不保存鼠标轨迹或键盘输入。
- 不主动读取登录凭据，不向网络发送数据。显示偏好、浮条位置和锁定的会话标识保存在本机 UserDefaults 中。展示真实数据的截屏可能包含会话标题和额度，分享前请检查。

## 开发与验证

```sh
./test.sh                         # 临时数据库、合成日志和窗口状态测试
./test.sh --benchmark             # 仅测读取与切换，不含界面绘制
./test.sh --integration           # 额外读取本机实际会话，需有本地记录
./build.sh
BIN="build/Codex Context Viewer.app/Contents/MacOS/ContextViewer"
"$BIN" --test                     # 在 build 中生成模拟截图
"$BIN" --window-test              # 短暂显示测试窗口，验证拖动和点击
```

图标可以用 `swift Icon.swift && iconutil -c icns Viewer.iconset` 重新生成。可选的进程采样工具使用 macOS 的 libproc 与 Mach 时间基准，输出单核 CPU、平均物理内存占用、进程能耗估算及中断唤醒频率。结果受硬件、系统和工作负载影响，不能代表整机耗电量。

```sh
mkdir -p build
clang -O2 tools/measure.c -o build/measure
build/measure "$(pgrep -x ContextViewer | head -1)" 25
```
