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
| **1. 可视化感知层** | [hooks/channel_tracker.py](hooks/channel_tracker.py) · [hooks/hooks.json](hooks/hooks.json) | 把多 Agent 并发的项目、线程与工具动作实时挂到 Mac 刘海 HUD |
| **2. 多通道分流与护栏** | [rules/routing-matrix.md](rules/routing-matrix.md) · [ai-routing.png](docs/assets/ai-routing.png) | 区分本地精修、后台外派与跨模型复核，并隔离受保护主号 |
| **3. 跨客户端 SSOT 同步** | [sync/sync-ai-config](sync/sync-ai-config) · [skills/ai-env-ops](skills/ai-env-ops/SKILL.md) | 维护一份规则与 Skill 真源，自动软链对齐 4 个客户端 |
| **4. 全局规则与分类归档** | [rules/AGENTS.md](rules/AGENTS.md) · [docs/workspace-archive.md](docs/workspace-archive.md) | 局部样式锁、2 轮止损、可观察生效验证、项目日期目录隔离 |
| **5. 生命周期技能库** | [sharpen](skills/sharpen/SKILL.md) · [handoff](skills/handoff/SKILL.md) · [project-audit](skills/project-audit/SKILL.md) | 动工前加深、滚动交接、Auditor+Defender 双步项目体检 |

---

## 二、核心模块展示

### 1. 刘海进度显示（Notch HUD）与 `channel_tracker.py`

> 设计思路与 `state.json` 协议见 [docs/notch-hud-architecture.md](docs/notch-hud-architecture.md) · Hook 源码见 [hooks/channel_tracker.py](hooks/channel_tracker.py)

为了让多 Agent 并发状态**无需切窗口即可一眼感知**，底层由 [hooks.json](hooks/hooks.json) 挂载 `PreInvocation` / `PostInvocation` / `PreToolUse` / `PostToolUse` / `Stop` 五个生命周期钩子，统一写入 `~/.local/state/ai-channel-monitor/state.json`，再由原生 macOS 刘海 HUD 消费渲染：

- **收起态（左右耳翼）**：左翼显示当前最高优先级通道与所在项目/动作（如 `T3 · 读文件`、`G槽 · 项目名`），右翼实时走表计时（`25s` / `01:14`）；
- **展开态（悬停/点击刘海）**：列出全部并发活跃任务、排队任务、对应线程标题与最近 10 条历史调用耗时。

<!-- TODO: 放入 2 张实机截图（刘海收起态 & 展开态）后取消下方注释 -->
<!--
![刘海收起态](docs/assets/notch-idle.png)
![刘海展开态](docs/assets/notch-expanded.png)
-->

---

### 2. 多模型智能分流决策

> 完整路由矩阵与安全护栏见 [rules/routing-matrix.md](rules/routing-matrix.md) · 配套后台派发器开源项目：[xusimoooo/geminidock](https://github.com/xusimoooo/geminidock)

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

### 5. 开箱即用 Agent Skills

| Skill | 触发 / 用途 | 核心机制 |
| :--- | :--- | :--- |
| [sharpen](skills/sharpen/SKILL.md) | `/sharpen` · 动工前深化需求 | 强迫先补齐“专家做法、一手原料、专用工具、外部客观验收标准”，确认前不动手 |
| [handoff](skills/handoff/SKILL.md) | `/handoff` · 长对话交接 | 输出高密度交接单，区分“只输出代码块”与“固定路径滚动覆盖 `HANDOFF.md`” |
| [project-audit](skills/project-audit/SKILL.md) | `/project-audit` · 项目瘦身 | **Auditor 找冗余 + Defender 反向举证**两步防误删，按收益×风险排序 |
| [ai-env-ops](skills/ai-env-ops/SKILL.md) | SSOT 同步与目录迁移 | 规范跨客户端配置唯一真源与切换项目时的交付物同步迁移 |

*(外部推荐配合的上游设计类开源 Skill：`apple-design`、`ui-closeups`、`ui-motion`，可通过 `npx skills` 单独按需安装。)*

---

## 三、快速复用

> 完整分层教程、手工安装退路与 `state.json` 消费端示例（Raycast / SketchyBar / SwiftUI）见 **[docs/quick-start.md](docs/quick-start.md)**。

1. **按需一键安装（推荐，支持 `--dry-run` 预演与自动备份，默认不覆盖已有配置）**：
   ```bash
   gh repo clone xusimoooo/simo-agent-workflow
   cd simo-agent-workflow

   bash scripts/install.sh --profile full --dry-run   # 先预演
   bash scripts/install.sh --profile minimal          # 仅规则 + Skills
   # bash scripts/install.sh --profile sync           # 加上跨端 SSOT 同步
   # bash scripts/install.sh --profile full           # 加上 Hook 状态追踪（输出 state.json）
   ```
2. **如果只想安装 Skills（兼容 `skills` CLI，不含规则/同步/Hook）**：
   ```bash
   npx skills add xusimoooo/simo-agent-workflow -g
   ```

*(说明：本仓库提供 Hook 状态采集与 `state.json` 协议，不含编译好的 macOS 刘海 HUD 二进制 App；可按 [docs/quick-start.md](docs/quick-start.md) 快速接入 SketchyBar、Raycast 或自建 SwiftUI 浮窗。)*
