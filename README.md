# Simo Agent Workflow

> 一名体验设计师的个人 AI Agent 控制平面（Agent Control Plane）：从 **MacBook 刘海实时进度感知**、**多通道智能分流与账号护栏**、**跨客户端唯一真源同步（SSOT）**，到 **两层项目归档治理** 与 **可复用 Agent Skills**。

大多数 AI 配置仓库只堆砌几份 `AGENTS.md` 或 Prompt 模板；在实际高频并行跑多个 Agent（主会话、后台派发、跨模型审查、生图检索）时，真正的痛点往往在工程外围：
1. **看不见**：后台派了几个 Agent、各自跑到哪一步、卡在哪一个项目里，全靠反复切窗口问“好了吗？”；
2. **乱套了**：在 T3 Code、Antigravity、Codex、Pi 之间切来切去，规则和 Skill 拷贝多份很快分裂；
3. **易越界**：修个小 bug 顺带改坏样式、或长对话压缩后失忆、产出文件平铺污染代码库。

本仓库把这套已经在日常高强度使用中跑通的 **5 层管理架构** 拆解开源（已剥离个人路径、敏感账号与仍在打磨中的实验性视觉 Skill）：

---

## 一、五层全景架构

```mermaid
flowchart TB
  L1["1. 可视化感知层 · 刘海 HUD + Hook 状态追踪"]
  L2["2. 多通道分流与安全护栏 · Routing & Guardrails"]
  L3["3. 跨客户端唯一真源同步 · SSOT Sync"]
  L4["4. 全局规则与两层归档 · Rules & Archive"]
  L5["5. 生命周期技能库 · Agent Skills"]

  L1 --> L2 --> L3 --> L4 --> L5
```

| 层级 | 对应模块 | 解决的核心问题 |
| :--- | :--- | :--- |
| **1. 可视化感知层** | [hud/NotchHUD.swift](hud/NotchHUD.swift) · [hooks/channel_tracker.py](hooks/channel_tracker.py) | 开箱即用的 macOS 刘海 HUD（无刘海退化为菜单栏），实时展示并发与计时 |
| **2. 多通道分流与护栏** | [rules/routing-matrix.md](rules/routing-matrix.md) · [ai-routing.png](docs/assets/ai-routing.png) | 区分本地精修、后台外派与跨模型复核，并隔离受保护主号 |
| **3. 跨客户端 SSOT 同步** | [sync/sync-ai-config](sync/sync-ai-config) · [skills/ai-env-ops](skills/ai-env-ops/SKILL.md) | 维护一份规则与 Skill 真源，自动软链对齐 4 个客户端 |
| **4. 全局规则与分类归档** | [rules/AGENTS.md](rules/AGENTS.md) · [docs/workspace-archive.md](docs/workspace-archive.md) | 局部样式锁、2 轮止损、可观察生效验证、项目日期目录隔离 |
| **5. 生命周期与分流技能库** | [sharpen](skills/sharpen/SKILL.md) · [handoff](skills/handoff/SKILL.md) · [project-audit](skills/project-audit/SKILL.md) · [gemini-app](skills/gemini-app/SKILL.md) | 动工前加深、滚动交接、双步体检与多通道分流执行规范 |

---

## 二、核心模块展示

### 1. 刘海进度显示（Notch HUD）与 `channel_tracker.py`

> 设计思路与 `state.json` 协议见 [docs/notch-hud-architecture.md](docs/notch-hud-architecture.md) · 纯显示端源码见 [hud/NotchHUD.swift](hud/NotchHUD.swift) · Hook 源码见 [hooks/channel_tracker.py](hooks/channel_tracker.py)

本仓提供**已剥离私人账号逻辑、零第三方库依赖的纯开源版 `NotchHUD.swift`**，安装 `--profile full` 时会在 macOS 上现场编译为 `~/Applications/AIChannelHUD.app`（同时兼容 Hook `state.json` 与 T3 Code 本地只读 SQLite，非刘海屏自动退化为菜单栏圆点）：

- **收起态（左右耳翼）**：左翼显示当前最高优先级通道与所在项目/动作（如 `后台 · my-app`、`T3 · 读文件`），右翼实时展示并发数与走表计时（`2路并行` / `T3·00:42`）；
- **展开态（悬停/点击刘海）**：列出全部并发活跃任务（支持点击跳回对应 T3 线程）、最近通道流耗时与 4 通道图例。

| 收起双耳翼（实时通道 + 计时） | 展开态（多 Agent 并发 + 历史流） |
| :---: | :---: |
| ![刘海收起双耳翼状态](docs/assets/notch-active.png) | ![刘海展开面板状态](docs/assets/notch-expanded.png) |

---

### 2. 多模型智能分流决策

> 完整路由矩阵与安全护栏见 [rules/routing-matrix.md](rules/routing-matrix.md) · 完整规则原文与快捷口令已直接保留在 [rules/AGENTS.md](rules/AGENTS.md) · 分流执行细节见 [skills/gemini-app/SKILL.md](skills/gemini-app/SKILL.md)

![AI 智能分流决策图](docs/assets/ai-routing.png)

核心原则：**显式快捷词最高优先**（强制本地 vs 外派），默认由主会话保住“人机协同直接看图调细节”的 0 损耗链路，把**多文件重活**外派给后台独立执行器、把**高风险排查**交给异构模型做第二意见，并在每次回复末尾输出**真实通道角标**防黑盒。

---

### 3. 跨客户端唯一真源同步（SSOT）

> 同步脚本见 [sync/sync-ai-config](sync/sync-ai-config) · 维护规范见 [skills/ai-env-ops/SKILL.md](skills/ai-env-ops/SKILL.md)

- **规则真源**：只改一份 `AGENTS.md`，脚本自动回链至 Codex (`~/.codex/AGENTS.md`)、Pi (`~/.pi/agent*/AGENTS.md`)、Claude (`~/.claude/CLAUDE.md`) 与全部 Antigravity / T3 Code 账号配置目录；
- **技能真源**：全部共享技能只存放在 `~/.agents/skills/<name>/`，支持 `--check` 只读巡检断链与跨目录冲突，并自动将带 `slash: true` 的技能映射为 Pi 的 `/命令`。

---

### 4. 分类归档与项目隔离

> 完整规范见 [docs/workspace-archive.md](docs/workspace-archive.md)

- **两层归档结构**：`<WorkspaceRoot>/<项目名>/YYYY-MM-DD_<内容>/`，杜绝临时文件平铺污染根目录；
- **独立仓库零污染**：已有业务 Git 仓库时，代码改动留原仓，调研报告/原型交付归档进对应的工作区日期目录；
- **会话迁移同步搬家**：对话在工具内被挪到其他项目时，自动把当次会话创建的日期目录整体迁往新项目归档位。

---

### 5. 开箱即用 Agent Skills（5 个）

| Skill | 触发 / 用途 | 核心机制 |
| :--- | :--- | :--- |
| [sharpen](skills/sharpen/SKILL.md) | `/sharpen` · 动工前深化需求 | 强迫先补齐“专家做法、一手原料、专用工具、外部客观验收标准”，确认前不动手 |
| [handoff](skills/handoff/SKILL.md) | `/handoff` · 长对话交接 | 输出高密度交接单，区分“只输出代码块”与“固定路径滚动覆盖 `HANDOFF.md`” |
| [project-audit](skills/project-audit/SKILL.md) | `/project-audit` · 项目瘦身 | **Auditor 找冗余 + Defender 反向举证**两步防误删，按收益×风险排序 |
| [ai-env-ops](skills/ai-env-ops/SKILL.md) | SSOT 同步与目录迁移 | 规范跨客户端配置唯一真源与切换项目时的交付物同步迁移 |
| [gemini-app](skills/gemini-app/SKILL.md) | 多通道分流与账号护栏参考 | `gemini-app-run` 退出码兜底、`account.py + status` 前置双校验、Flow vs 2api 与 `Pi` 防套娃 |

*(注：`rules/AGENTS.md` 与 `skills/gemini-app/SKILL.md` 均未做概念阉割，原样保留了完整快捷口令与分流红线；若暂未部署 `gemini-app-run` / `account.py`，可按需将外派段落替换为你自己的子代理入口。外部推荐配合的上游设计类开源 Skill：`apple-design`、`ui-closeups`、`ui-motion`，可通过 `npx skills` 单独按需安装。)*

---

## 三、快速复用

> 完整分层教程、手工安装退路与 `state.json` 消费端示例（Raycast / SketchyBar / SwiftUI）见 **[docs/quick-start.md](docs/quick-start.md)**。

1. **按需一键安装（推荐，支持 `--dry-run` 预演与自动备份，默认不覆盖已有配置）**：
   ```bash
   git clone https://github.com/xusimoooo/simo-agent-workflow.git
   cd simo-agent-workflow

   # 先预演看写入路径（零改动）
   bash scripts/install.sh --profile full --dry-run

   # 全家桶安装（规则 + 5 Skills + 多端 SSOT 同步 + Hook + 编译启动 Mac 刘海 HUD）
   bash scripts/install.sh --profile full

   # 只装其中几层时可选：
   # bash scripts/install.sh --profile minimal   # 仅规则 + Skills
   # bash scripts/install.sh --profile sync      # 加上跨端 SSOT 同步
   ```
2. **可选 · Antigravity 侧边栏 `Gemini App` 登录插件（只需登录自己的 Google 账号）**：
   ```bash
   # 安装时加 --with-agy-gemini，或单独运行：
   agy plugin install https://github.com/ShawTim/gemini-app2api/tree/main/extensions/antigravity
   ```
   *(基于上游开源 [ShawTim/gemini-app2api](https://github.com/ShawTim/gemini-app2api)，与本工作流零硬绑定；装好后在 Antigravity 侧边栏登录自己的 Google 账号即可启用检索/生图/Worker，且动作会自动进刘海 HUD。)*
3. **装完后只需 2 步开跑**：
   - 在你主力客户端（T3 Code / Antigravity / Claude Code / Codex）登录自己的账号并重启一次加载插件与 Hook；
   - macOS 顶部刘海（或非刘海屏顶部菜单栏）出现 `AIChannelHUD` 指示点后，若需要多 App 避让提示，按弹窗点一下开启「辅助功能」权限即可。
4. **后续更新到最新版（保留你自己的 `AGENTS.md` 定制内容）**：
   ```bash
   cd simo-agent-workflow
   bash scripts/install.sh --profile full --update
   ```
   *(会自动 `git pull --ff-only`，备份并更新 Skills、`sync-ai-config`、Hook 与刘海 `AIChannelHUD.app` 并重启，同时保留你已有的 `AGENTS.md`；如只通过 `skills` CLI 安装，执行 `npx skills add xusimoooo/simo-agent-workflow -g -y` 即可更新 Skills。)*
5. **如果只想单独安装 Skills（兼容 `skills` CLI，不含规则/同步/Hook/HUD）**：
   ```bash
   npx skills add xusimoooo/simo-agent-workflow -g
   ```
