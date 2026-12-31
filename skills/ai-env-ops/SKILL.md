---
name: ai-env-ops
description: 跨供应方规则与技能（SSOT）同步维护，以及跨项目切换会话时的产出目录迁移规范。
---

# AI 环境维护与项目归档迁移规范

## 一、跨供应方规则与技能唯一真源（SSOT）

- **全局个人规则唯一真源**：`$HOME/.gemini/config/plugins/personal-rules/rules/AGENTS.md`（软链至 `~/.codex/AGENTS.md`、`~/.pi/agent*/AGENTS.md`、`~/.claude/CLAUDE.md` 与各 Antigravity 配置目录）。
- **跨供应方共享技能唯一真源**：`$HOME/.agents/skills/<name>/SKILL.md`。
- **禁止在各客户端目录重复维护副本**。若需把技能暴露为 Pi 的 `/` 快捷命令，确保 `SKILL.md` 头部包含 `/<name>` 或标注 `slash: true`。

### 同步命令与自动检查
每次新增/改动共享技能、或新增 `~/.pi/agent-*` / Antigravity 账号目录后，执行仓库附带的同步脚本（建议安装到 `~/.local/bin/sync-ai-config`）：
```bash
sync-ai-config --check   # 只读巡检
sync-ai-config           # 执行自动软链对齐
```
该脚本会自动完成：
1. 将误建在 `~/.gemini/config/skills/` 的实体技能目录归并至 `~/.agents/skills/` 并回链；
2. 同步软链至 `~/.gemini/config/skills/`、`~/.codex/skills/` 与 `~/.claude/skills/`（存在时）；
3. 为符合条件的技能在 `~/.pi/agent/prompts/<name>.md` 生成软链，并同步至全部 `~/.pi/agent-*` 配置目录。

---

## 二、会话切换项目时同步迁移产出目录

当当前对话被移动到另一个项目、导致当前工作区与先前产出所在项目不一致时：
1. 自动核查**本次会话此前在旧项目归档目录（如 `闲言碎语/`、`无项目/`）下创建的 `YYYY-MM-DD_<内容>/` 目录**；
2. 确认目标路径不重名冲突后，仅将**本次会话产物**整体迁移至新项目对应的归档目录（`<WorkspaceRoot>/<新项目名>/`）；
   - 若新项目为独立业务仓库，归档目标仍放在工作区归档目录，不放进代码仓库根目录污染 Git；
   - 不动同目录下其他会话的文件；
3. 在回复中告知更新后的新路径。
