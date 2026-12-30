<div align="center">

<img src="docs/assets/app-icon.png" alt="Codex Context Viewer App Icon" width="96" height="96" />

# Codex Context Viewer

**A native macOS floating HUD & menu bar telemetry companion for ChatGPT / Codex.**<br/>
Track context occupancy, cache hit rate, 5-hour & weekly remaining quotas, and per-request token usage — right beside your window, offline by default.

<p>
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a> · <a href="https://lemon-mmz.github.io/CodexContextViewer/">✨ Live Interactive Demo</a>
</p>

<p>
  <img src="https://img.shields.io/badge/macOS-14%2B-0A0E17?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-Native%20SwiftUI%20%2B%20AppKit-F05138?style=flat-square&logo=swift&logoColor=white" alt="Native SwiftUI + AppKit" />
  <img src="https://img.shields.io/badge/Dependencies-Zero-10B981?style=flat-square" alt="Zero Dependencies" />
  <img src="https://img.shields.io/badge/Network-Offline%20by%20default-3B82F6?style=flat-square" alt="Offline by default" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-8B7BF7?style=flat-square" alt="License: GPL-3.0" /></a>
</p>

<br/>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/en/strip-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/en/strip-light.png" />
  <img alt="Codex Context Viewer Full Floating Strip" src="docs/en/strip-light.png" width="440" />
</picture>

<br/><br/>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/en/panel-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/en/panel-light.png" />
  <img alt="Codex Context Viewer Expanded Panel" src="docs/en/panel-dark.png" width="360" />
</picture>

<p><sub><em>All screenshots are rendered with deterministic demo data. Community-built and unaffiliated with OpenAI.</em></sub></p>

</div>

---

## Why Codex Context Viewer?

Working in long Codex sessions means constantly guessing when context compaction will hit, whether prompt caching is actually saving tokens, or how close you are to the 5-hour and weekly rate limits.

**Codex Context Viewer** attaches a featherweight, display-synced floating strip directly to your ChatGPT / Codex window — built in pure SwiftUI & AppKit with zero third-party frameworks and zero modification to the ChatGPT app bundle.

### Three Adaptive Views

| Compact Half-Strip (Session) | Compact Half-Strip (Quotas) | 7-Day Usage Breakdown |
| :---: | :---: | :---: |
| <img src="docs/en/short-session-dark.png" alt="Short Strip Session" width="210" /> | <img src="docs/en/short-quotas-dark.png" alt="Short Strip Quotas" width="210" /> | <img src="docs/en/days-dark.png" alt="7-Day Chart" width="240" /> |
| Context % & Cache hit rate at a glance | 5-hour & Weekly remaining quota | Rolling 7-day local token totals |

---

## Highlights

- **Display-Synced Window Following** — Snaps to the top-right of the active ChatGPT / Codex window and tracks movement/resizing smoothly via display refresh callbacks, automatically pausing during Mission Control, full-screen transitions, and minimize animations.
- **Fluid Morphing Strip & Panel** — Seamlessly morphs inside a single native window between a half-width pill, a 4-metric floating strip, and a detailed telemetry panel. Respects macOS **Reduce Motion**.
- **Per-Request & 7-Day Charts** — Inspect the last 24 requests in **Fresh** (uncached input + output) or **Total** mode, or switch to **7 days**; hover any bar for exact token counts, cache hit rate, and context delta.
- **Smart Session Matching & Locking** — Automatically follows the active window title (with desktop log and recent-session fallbacks), or click the session title to lock onto any thread.
- **Native Bilingual Support** — Automatically adapts to macOS per-app language preferences (`English` / `简体中文`).
- **Offline by default** — Session analysis stays local. Right-click the strip or menu bar icon and enable “Sync limits online via Codex” to get fresh limits before sending a message.

---

## Quick Start

[Download v1.10.0 for Mac](https://github.com/Lemon-MMz/CodexContextViewer/releases/download/v1.10.0/CodexContextViewer-1.10.0-universal.zip) · [SHA-256 checksum](https://github.com/Lemon-MMz/CodexContextViewer/releases/download/v1.10.0/SHA256SUMS.txt)

The universal ZIP includes Apple silicon and Intel builds for macOS 14+. Unzip and drag the app to Applications. The app has an ad-hoc signature and no Apple notarization. macOS may block it. You can also build from source below.

The menu bar panel and floating window can stay open together and remember separate chart choices. Both layouts are included in the final release.

### Source build requirements
- **macOS 14.0 (Sonoma)** or later (tested on Apple Silicon)
- **Swift compiler & macOS SDK** (Xcode or Apple Command Line Tools: `xcode-select --install`)
- *(Optional)* **zstd** (`brew install zstd`) to read compressed archived sessions

### Build & Run

```sh
git clone https://github.com/Lemon-MMz/CodexContextViewer.git
cd CodexContextViewer
./build.sh
open "build/Codex Context Viewer.app"
```

> **Tip:** To keep it permanently, drag `build/Codex Context Viewer.app` into `~/Applications` and launch it from there. The app runs as a menu bar utility and shows the floating strip automatically whenever ChatGPT is frontmost.
>
> *Note: Local builds are ad-hoc signed (`codesign --sign -`) and not Apple-notarized.*

---

## Gestures & Controls

| Action | Behavior |
| :--- | :--- |
| **… → Panel layout** | Choose Overview or Context dial. You can also right-click the strip or menu bar icon. Both panels share the layout and remember it across launches. |
| **Click the 4-dot grip** | Collapse between the full strip / panel and the compact 2-metric half-strip (hold & drag to move) |
| **Right-click strip / menu bar icon** | Choose which pair the compact strip keeps (**Context & Cache** or **5 hr & Week**), pin always-on-top, pick menu bar metric, switch appearance, or enable launch at login |
| **Click a strip metric** | Open the detail view. Click the up chevron or outside the panel to return to the previous strip width. |
| **Click the macOS menu bar icon** | Open a separate panel below the icon. Click the icon again, the panel title, or anywhere outside to dismiss it. |
| **Appearance** | The strip, panel and menu bar share one glass style. Choose Light, Dark or System. macOS 26+ uses Liquid Glass. Older macOS versions use system material. |
| **Drag anywhere (≥ 4 pt)** | Reposition freely. Drop overlapping the host window to follow relatively; drop outside to pin to screen coordinates; release within 28 pt of the top-right anchor to **magnetically snap back** |
| **Return to top-right anchor** | Click the dynamic **`↗`** button that appears whenever the strip or panel is detached, drag near the top-right corner to magnet-snap, or **double-click** the expanded panel's title bar / non-button body |
| **Click the session title** | Lock onto a specific session or switch back to automatic window following |
| **Switch `Fresh` / `Total` / `7 days`** | Toggle chart modes (persisted across restarts); hover over the chart or quota bars for exact numbers and reset timestamps |

---

## Privacy & Security

You can review the data handling in the Swift source.

- **Read-only local access**: Inspects `state_N.sqlite`, session JSONL files under `~/.codex` (or `$CODEX_HOME`), and `~/Library/Logs/com.openai.codex`.
- **Optional online sync** uses the Codex CLI bundled in /Applications/ChatGPT.app to request `account/rateLimits/read`. The request includes no conversation content, titles, thread IDs or local usage statistics. Turn it off for offline operation.
- **Authentication** is handled by the Codex CLI. The viewer does not read `auth.json`, cookies or login tokens.
- **Minimal system hooks**: Listens for left-mouse drag events only while following a foreground window, and optionally observes Accessibility window notifications when granted. No screen recording, no keystroke logging, and no saved cursor history.
- **Local preferences only**: Strip position, display preferences, and locked session IDs are stored solely in your local `UserDefaults`.

---

<details>
<summary><strong>Metrics & Calculation Methodology</strong></summary>

<br/>

- **Context occupancy**: Estimated from the latest request as `total_tokens / model_context_window`. Warning highlights trigger at `80%` and `90%` (actual compaction timing is determined by the client). Context delta shows the difference between consecutive requests.
- **Request chart** shows up to 24 requests, newest on the right. Overview stacks input and output in blue and green. Context dial plots their sum and shows estimated available tokens beside the dial. Hover over the chart to see a single request or day in place of the range total.
  - **Fresh**: Uncached input tokens + output tokens (shows `—` if valid cache metrics are unavailable).
  - **Total**: All input tokens (including cached) + output tokens.
- **Cache hit rate**: `cached_input_tokens / input_tokens` per request (a single assistant reply may span multiple underlying requests).
- **5 hr & Week quotas**: The latest reading wins separately for each 300-minute and 10,080-minute window. Online sync checks readings older than 45 seconds on activation, wake or menu panel open. While visible, expired, missing or five-minute-old readings also trigger a check. Failures back off and expired values show a dash. Hover for timestamps or right-click for “Refresh limits now”.
- **7 days**: Local-calendar daily totals of unarchived primary sessions (including cached input). Missing history, forks, archived threads, or missing `zstd` can affect totals — do not use as a billing invoice.

</details>

<details>
<summary><strong>Development, Testing & Resource Profiling</strong></summary>

<br/>

```sh
# Run offline unit, synthetic log, and window-state tests
./test.sh

# Benchmark log parsing and thread switching (no UI rendering)
./test.sh --benchmark

# Integration test against real local Codex records
./test.sh --integration

# Build and generate deterministic demo screenshots into ./build
./build.sh
BIN="build/Codex Context Viewer.app/Contents/MacOS/ContextViewer"
"$BIN" --test --english
"$BIN" --test --chinese

# Interactive window & animation verification (add --reduce-motion to test without animations)
"$BIN" --window-test
```

Regenerate the macOS app icon:

```sh
swift Icon.swift && iconutil -c icns Viewer.iconset
```

Profile CPU, physical memory, energy estimate, and wakeups via `libproc` / Mach timebase:

```sh
mkdir -p build
clang -O2 tools/measure.c -o build/measure
build/measure "$(pgrep -x ContextViewer | head -1)" 25
```

</details>

---

## Credits & AI Co-Authors

This project was co-crafted by human direction together with AI collaborators:

- **OpenAI GPT / Codex** — Core macOS SwiftUI & AppKit engineering, incremental local telemetry reader, display-synced window tracking, and test suite.
- **Google Antigravity (Gemini)** — Open-source release preparation, privacy & build verification, bilingual documentation, interactive GitHub Pages showcase, and publishing.

---

## License

This project is licensed under the **GNU General Public License v3.0 (GPL-3.0)** — see the [LICENSE](LICENSE) file for full details.

You are free to use, study, modify, and redistribute this software under the terms of GPL-3.0. Any distributed modifications or derivative works must also be released under GPL-3.0 with full source code.
