---
name: gemini-app
description: 派发后台任务给本机 Gemini App（gemini-app-run）、调用 gemini-app2api（含 Google Flow 生图/改图/搜索/问答/查额）以及 Pi 宿主适配的完整操作规范。在调用 gemini-app-run 或 2api 前必须阅读本技能。
---

# Gemini App 与 2api 分流执行规范

## 一、后台任务派发（`gemini-app-run`）

### 调用方式优先顺序（CLI 优先，规避 140s 断连）
- 有宿主机命令执行能力时，将完整需求写入项目内 `.gemini-task/` 或临时 `.md` 文件，调用：
  ```bash
  gemini-app-run --dir "<项目绝对路径>" --brief "<任务书绝对路径>" --timeout 20
  ```
  同一项目目录的连续追问追加 `--conv-id "<conv_id>"`（严禁用旧 `conv_id` 跨不同 `--dir` 目录追问）。
- 仅在宿主没有终端命令工具时，回退使用 `gemini-app` MCP 的 `dispatch` / `followup`。
- 不要让主会话 Agent 与 `gemini-app-run` 并行修改同一批文件。

### 4 类沙盒边界（即使开启黏性全托管也由宿主处理）
1. 宿主机外围命令（`git push`、`gh`、装包、`xcodebuild`、`gomobile`、`swift test`、SSH、真机安装与浏览器操作）；
2. 需读写被 Gemini App 沙盒拦截的系统/个人配置路径；
3. 纯问答确认或需要多轮实时交互澄清的设计/排障；
4. `gemini-app-run` 返回缺少辅助功能权限（退出码 `10`）或目录未挂载/无可用槽位（退出码 `13`）——直接告知用户对应设置步骤，不强行重试或绕过权限。

### 常见退出码
- `0`：成功完成，读取 stdout 最后一行返回的 `result.md`。
- `10`：缺少 macOS 辅助功能权限，提示用户到「系统设置 → 隐私与安全性 → 辅助功能」勾选终端和 `gemini-ax-helper`。
- `13`：目录未关联到 Gemini App 或暂无可用会话槽位，先跑 `gemini-app-run prepare-pool --dir <已连父目录> --count 2` 或引导用户在 App 里关联父目录。
- `16` / `17` / `124`：未写完 `DONE` / 等人工确认超时 / 总超时，先读已生成的 `result.md` 再决定是否 `--conv-id` 追问。
- `19`：存在未恢复的旧任务，先核查对应 `.gemini-task/` 下的 `result.md` 或 `gemini-app-run status`。

---

## 二、`gemini-app2api` 通道规范（跟随 AI 通道菜单 / Antigravity 同步）

### 账号安全与每次请求前必做校验
- **仅使用**你在 AI 通道 / Antigravity 中明确启用且已批准的小号（新小号首次须确认；若在 `~/.config/ai-channel-monitor/protected.json` 配置了受保护主号则自动禁止）。禁止自行猜测、自动换号或替用户批准。
- **每次 `2api` 请求前**按可用脚本顺序核对：
  1. 若存在 AI 通道 `account.py`（`$HOME/Applications/AIChannelHUD.app/Contents/Resources/account.py` 或 `/Applications/AIChannelMonitor.app/Contents/Resources/account.py`）且已有 `selection.json`，先跑 `/usr/bin/python3 -I -B "<account.py>" ai-channel-account status` 取得菜单已批准邮箱；
  2. 再跑 `~/.local/bin/gemini-app status` 核对当前 `signedIn` 为 `true`、无待完成登录且 `accountEmail` 一致（若刚只在 Antigravity 登录、尚未在 HUD 纳管，先提示用户在刘海面板点击一次纳管或确认）。
- 日常核验不用 MCP 的 `gemini_account` / `gemini_account_ui_action`，仅在用户明确要求打开账号面板时使用。额度查询（`gemini_quota`）仅在用户明确要求时执行，不代表 GeminiDock 或 Antigravity 额度。

### 场景路由
- **纯文字生图**：
  - 若本机已配置 Google Flow（存在 `~/.local/share/2api-flow/flow.config.json`），默认走 Google Flow（Nano Banana 3，单张原生 2K），优先调 `gemini_generate_image`（或通过 `~/.local/bin/2api-flow` stdin 传 JSON，如 `{"prompt":"…","aspect_ratio":"3:4"}`）；竖版封面用 `3:4`，普通方图用 `1:1`。Flow 失败时说明原因，不自动换渠道。
  - 若尚未配置 `flow.config.json`，直接走 `gemini_generate_image` 原生 Gemini App 生图。
- **改图或含参考图**：保留原 `2api` Gemini App 通道，调用 `gemini_generate_image` 并传入 `images`（有效图片路径），不把参考图上传至 Flow。
- **公开网页/时效资讯检索**：`gemini_search`。
- **独立问答与重推理**：`ask_gemini`（概念对比、方案第二意见、长文档整理、纯代码/diff 评审）。
- **只读大仓库补充**：可用 `~/.local/bin/gemini-app --tools readonly` CLI 配合。
- **异常兜底**：未授权/限流/配额耗尽时暂停并告知，不改走主号；超时且可能已提交时先核对原任务，不重复派发。

---

## 三、`Pi` 宿主适配（当前主会话为 `Pi` + `gemini-app` 时）
- 日常问答、推理与本地写代码/编测直接由 `Pi` 完成，**不要**再调用 `ask_gemini` / `gemini-app ask` 套娃双扣，也不触发「≥2 文件 / >50 行自动外派 `gemini-app-run`」默认分流。
- 特殊媒体与检索能力：纯文字生图遵循上方 Google Flow / Gemini App 规则；若未挂载 `gemini-app2api` MCP，直接通过终端调用 `~/.local/bin/gemini-app` CLI（`quota` / `search` / `image` 等）。
- 显式点名 `gg` / `G老师` / `G大哥` / `/gemini-app` / `丢给G`（或黏性全托管）时，仍派发 `gemini-app-run`；显式指定 `Codex` / `Antigravity` 等其他模型时，使用 T3 Code `delegate_task`。
