# 快速复用指南（Quick Start）

本指南帮助你按需复用本仓库的 5 层 AI Agent 工作流，并在 **3 分钟内**完成本地配置。

> **说明**：本仓库现已包含**完整版 macOS 刘海 HUD 源码（`hud/NotchHUD.swift`，含 `+ 登录` 入口、Antigravity 在线凭证一键纳管、`2api` 额度条）** 与完整执行引擎安装脚本（`geminidock` + `gemini-app-cli` + `mcp-gemini-app` + `gemini-switch` + `2api-flow`）。运行 `--profile full` 时会在本地编译安装全套工具与 `~/Applications/AIChannelHUD.app`（`--update` 仅在 HUD 源码变更时重编，优先匹配 `Developer ID Application` 证书签名）；若用 Linux 或未装 Xcode Command Line Tools，仍可通过文末的 SketchyBar / Raycast 模板消费 `state.json`。

---

## 一、按使用深度选择配置档位

| 档位 (`--profile`) | 安装内容 | 写入路径 | 适用人群 |
| :--- | :--- | :--- | :--- |
| **`minimal`**（默认） | `rules/AGENTS.md`、`rules/routing-matrix.md` + 全部 6 个内置 `skills/` | `~/.agents/skills/`<br>`~/.gemini/config/plugins/personal-rules/rules/` | 只想直接用完整规则（含分流红线）和内置 Skill |
| **`sync`** | `minimal` + `sync-ai-config` 并自动软链已安装的客户端 | 新增 `~/.local/bin/sync-ai-config` 及各客户端软链 | 同时使用 Codex / Pi / Claude Code / Antigravity / T3，想统一真源 |
| **`full`** | `sync` + `gg` (`geminidock`) + `22` (`gemini-app-cli` / `mcp-gemini-app` / `gemini-switch` / `2api-flow`) + Hook + 编译启动完整版 `AIChannelHUD.app` | 新增 `~/.local/share/{geminidock,2api-flow}`、`~/.local/bin/{gemini-app-run,gemini-app,gemini-switch,2api-flow}`、`hooks/` 与 `~/Applications/AIChannelHUD.app` | 开箱即用完整全套工作流 + 刘海控制面板 |

### 环境前置要求
- **操作系统**：macOS 或 Linux（`hooks/channel_tracker.py` 使用 POSIX `fcntl.flock` 文件锁，暂不支持原生 Windows）。
- **Node.js ≥ 18**：`sync` 与 `full` 档位执行 `sync-ai-config` 所需。
- **Python ≥ 3.9**（推荐 3.10+）：`full` 档位运行 `channel_tracker.py` 所需（仅用标准库，零额外 `pip` 依赖）。
- **Xcode Command Line Tools（仅 macOS 编译刘海 HUD）**：`full` 档位自动检测 `swiftc`，若未安装可执行 `xcode-select --install`。

---

## 二、3 分钟一键安装（推荐）

先克隆本仓库，建议先用 `--dry-run` 预演，确认不会覆盖你现有的配置文件：

```bash
git clone https://github.com/xusimoooo/simo-agent-workflow.git
cd simo-agent-workflow

# 1. 先预演（零文件写入）
bash scripts/install.sh --profile full --dry-run

# 2. 按需选择一档执行（默认安全模式：遇到已存在的同名文件/目录会跳过，绝不强行覆盖）
bash scripts/install.sh --profile minimal   # 仅规则 + 技能
# bash scripts/install.sh --profile sync    # 加上跨客户端 SSOT 同步
# bash scripts/install.sh --profile full    # 再加上 Hook + 本地编译启动 AIChannelHUD.app（加 --no-launch 仅编译不自启）
# bash scripts/install.sh --profile full --with-design-skills  # 额外拉装 ui-closeups + ui-motion
# bash scripts/install.sh --profile full --with-agy-gemini     # 同时装 Antigravity 侧边栏 Gemini App 插件
```

### 登录账号与联动 Antigravity / T3 Code MCP
1. **在 AI 通道直接登录小号**：展开刘海面板或菜单栏，点击右上角 **`+ 登录`** 按钮即可直接打开浏览器完成 Google OAuth 登录并自动接受服务条款；若已在 Antigravity 侧边栏登录，刘海面板也会自动识别在线凭证，点一下即可一键纳管。
2. **可选 · 主号防误消耗保护**：在终端运行 `~/.local/bin/gemini-switch protect 你的主号@gmail.com`（仅在本地 `~/.config/ai-channel-monitor/protected.json` 保存加盐哈希），之后切号与登录都会自动拦截主号。
3. **可选 · 启用 Google Flow 2K 生图**：复制 `~/.local/share/2api-flow/flow.config.example.json` 为 `~/.local/share/2api-flow/flow.config.json` 填入你的账号邮箱与 Chrome Profile 名即可（未配置时自动走原生 Gemini App 生图）。
4. **如果你使用 T3 Code**：在任意 T3 会话里让它用 `t3_mcp_server_update` 注册两个本地 MCP 即可跑通完整 `gg` + `22`：
   - `gemini-app`：`python3 ~/.local/share/geminidock/mcp_server.py`
   - `gemini-app2api`：`node ~/.local/share/2api-flow/server.mjs`（或 `npx -y mcp-gemini-app --profile antigravity`）

### 已有配置冲突与后续更新
- **默认模式**：发现目标路径已有文件或目录时会自动跳过并打印 `[WARN]`，保护你的现有配置。
- **更新到最新版（`--update`，推荐）**：运行 `bash scripts/install.sh --profile full --update`（或在仓库目录先 `git pull` 再执行），会自动备份并更新 Skills、`sync-ai-config`、Hook 与重新编译重启 `AIChannelHUD.app`，**同时保留你本地改过的 `AGENTS.md` 与 `routing-matrix.md`**。
- **强制全量覆盖（`--force`）**：如果你连规则基线也想一并替换成最新版本，加上 `--force`。脚本会先把原有文件完整备份到 `~/.local/state/simo-agent-workflow/backups/<时间戳>/`，再写入新文件。
- **多端软链冲突**：若 `~/.codex/AGENTS.md` 或 `~/.claude/CLAUDE.md` 原本是你的实体文件，`sync-ai-config` 会提示 `WARN: Skipped non-symlink existing path` 而不会覆盖。你可以把自己的个性化规则合并进 `~/.gemini/config/plugins/personal-rules/rules/AGENTS.md`，备份删掉旧实体文件后再运行 `sync-ai-config`。

---

## 三、手工安装退路（不运行脚本时）

如果你只想挑其中一两层，或者习惯手工管理点文件：

### 1. 只安装 Skills
```bash
# 方式 1：通过 skills CLI 安装（注意：仅安装 skills/，不含 rules/sync/hooks）
npx skills add xusimoooo/simo-agent-workflow -g

# 方式 2：手工拷贝到共享真源目录
mkdir -p ~/.agents/skills
cp -R skills/* ~/.agents/skills/
```

### 2. 手工接入规则基线
将 `rules/AGENTS.md` 的内容合并到你当前主力客户端的全局指令文件：
- Claude Code：`~/.claude/CLAUDE.md`
- Codex：`~/.codex/AGENTS.md`
- Pi：`~/.pi/agent/AGENTS.md`
- Antigravity / T3：`~/.gemini/config/plugins/personal-rules/rules/AGENTS.md`

### 3. 手工启用多端 SSOT 同步
> **注意前提**：`sync/sync-ai-config` 以 `~/.gemini/config/plugins/personal-rules/rules/AGENTS.md` 为规则真源、以 `~/.agents/skills/` 为技能真源；若规则真源尚不存在，它只会同步技能而跳过规则软链。此外，它会把误建在 `~/.gemini/config/skills/` 下的实体技能目录迁移到 `~/.agents/skills/` 并回链。

```bash
mkdir -p ~/.local/bin
cp sync/sync-ai-config ~/.local/bin/sync-ai-config
chmod +x ~/.local/bin/sync-ai-config

# 先只读巡检
sync-ai-config --check
# 确认无误后执行软链同步
sync-ai-config
```

### 4. 手工挂载 Hook 状态追踪
将 `rules/plugin.json`、`hooks/hooks.json` 放入插件根目录 `~/.gemini/config/plugins/personal-rules/`，并将 `hooks/channel_tracker.py` 放入 `~/.gemini/config/plugins/personal-rules/hooks/`。
> **路径提示**：仓库原版 `hooks/hooks.json` 中命令为 `python3 ./hooks/channel_tracker.py`，依赖宿主以插件根目录（`personal-rules/`）作为工作目录。若你的客户端工作目录不固定，请将 `hooks.json` 中的命令改为绝对路径（`install.sh --profile full` 会自动为你展开并写到 `personal-rules/hooks.json`）。

验证 Hook 是否工作（无需重启客户端即可自测）：
```bash
printf '{"hookEventName":"PreToolUse","conversationId":"demo","cwd":"%s","toolCall":{"id":"c1","name":"read_file","args":{"path":"README.md"}}}\n' "$PWD" \
  | python3 ~/.gemini/config/plugins/personal-rules/hooks/channel_tracker.py

cat ~/.local/state/ai-channel-monitor/state.json

# 清理测试状态
printf '{"hookEventName":"Stop","conversationId":"demo"}\n' \
  | python3 ~/.gemini/config/plugins/personal-rules/hooks/channel_tracker.py
```

---

## 四、如何消费 `state.json`（自接状态栏 / Raycast / 刘海 HUD）

Hook 跑通后，所有实时状态都会原子写入 `~/.local/state/ai-channel-monitor/state.json`（完整字段说明见 [docs/notch-hud-architecture.md](notch-hud-architecture.md)）。下面给出 3 种轻量消费方式：

### 1. SketchyBar（macOS 顶部状态栏）
在 SketchyBar 插件目录新建 `ai_channel.sh`（设置 `update_freq=2`）：

```bash
#!/usr/bin/env bash
STATE="$HOME/.local/state/ai-channel-monitor/state.json"
[ -f "$STATE" ] || exit 0

LABEL=$(python3 - "$STATE" <<'PY'
import json, sys, time
data = json.load(open(sys.argv[1], encoding="utf-8"))
turns = list((data.get("activeTurns") or {}).values())
if not turns:
    print("")
    sys.exit(0)
t = max(turns, key=lambda x: x.get("updatedAt", 0))
elapsed = max(0, int(time.time() - float(t.get("startedAt") or time.time())))
clock = f"{elapsed}s" if elapsed < 60 else f"{elapsed//60:02d}:{elapsed%60:02d}"
proj = t.get("projectName") or t.get("detail") or "running"
print(f"{t.get('label', 'AI')} · {proj} ({clock})")
PY
)

if [ -n "$LABEL" ]; then
  sketchybar --set "$NAME" drawing=on label="$LABEL"
else
  sketchybar --set "$NAME" drawing=off
fi
```

### 2. Raycast Script Command（一键查看并发与历史）
保存为 `ai-channel-status.py` 并添加到 Raycast Script Commands：

```python
#!/usr/bin/env python3
# Required parameters:
# @raycast.schemaVersion 1
# @raycast.title AI Channel Status
# @raycast.mode fullOutput
# @raycast.packageName Agent Workflow

import json, time
from pathlib import Path

p = Path.home() / ".local/state/ai-channel-monitor/state.json"
if not p.exists():
    print("No state.json yet.")
    raise SystemExit(0)

data = json.loads(p.read_text(encoding="utf-8"))
turns = list((data.get("activeTurns") or {}).values())
print(f"Active sessions: {len(turns)}")
for t in turns:
    sec = max(0, int(time.time() - float(t.get("startedAt") or time.time())))
    print(f"- [{t.get('label')}] {t.get('projectName') or '-'} | {t.get('detail')} ({sec}s)")

print("\nRecent tool calls:")
for h in (data.get("history") or [])[:5]:
    print(f"- [{h.get('label')}] {h.get('detail')} ({h.get('durationMs', 0)}ms, {h.get('status')})")
```

### 3. SwiftUI / 原生刘海 HUD 接入要点
- 用 `DispatchSource.makeFileSystemObjectSource` 监听 `~/.local/state/ai-channel-monitor` 目录事件（注意因 `channel_tracker.py` 采用临时文件 `os.replace` 原子替换，监听**父目录**比监听单个文件句柄更稳，不会在替换后断监听）。
- 收起态优先渲染 `activeCalls` / `activeTurns` 中优先级最高的一条（`label` + `projectName`/`detail` + 基于 `startedAt` 的本地每秒走表）；展开态合并同一 `conversationId` 展示并发列表与 `history`。
