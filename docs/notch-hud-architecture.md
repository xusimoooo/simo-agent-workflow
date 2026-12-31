# 刘海进度显示（Notch HUD）设计思路与 Hook 协议

> 对应采集实现：[hooks/channel_tracker.py](../hooks/channel_tracker.py) · 生命周期挂载：[hooks/hooks.json](../hooks/hooks.json)

## 1. 为什么把进度挂到 MacBook 刘海？

当同时跑多个 AI Agent（例如主会话改前端、后台槽位跑 Swift 构建、另一个通道在检索文档）时，传统终端或编辑器窗口存在两个盲区：
- **注意力打断**：为了确认“后台到底还在跑还是已经卡死”，人会频繁切回聊天窗口；
- **黑盒耗时**：多个任务并发时，看不到究竟是哪个项目、哪条线程在消耗时间。

把实时状态挂到 MacBook 刘海左右两侧耳翼与下拉面板，可以做到 **零切换感知**：工作区全屏或专注看设计稿时，余光即可确认通道、所在项目与实时计时。

---

## 2. 生命周期采集链路

`hooks.json` 监听 5 个事件并通过 `stdin` 将上下文传给 `channel_tracker.py`（带文件锁 `fcntl.flock` 防并发竞态，所有写入采用临时文件原子替换）：

1. **`PreInvocation`**：区分首轮与续轮（`invocationNum == 0` 清理该会话残留调用并初始化 `activeTurns`）。
2. **`PostInvocation`**：刷新当前 `projectName`、`threadTitle`、`userTopic` 与 `updatedAt`。
3. **`PreToolUse`**：按工具名与参数分类归并通道（`t3_main` / `t3_delegate` / `gemini_app` / `2api` / `pi`），提炼人可读动作（如 `读 main.swift`、`改 README.md`、`子代理: Research`、`Flow · 检索`），写入 `activeCalls` 并更新 `activeTurns`。
4. **`PostToolUse`**：计算 `durationMs`，记录至 `lastCall` 与最近 10 条 `history`，同时推进 `lastStep`。
5. **`Stop`**：清理该会话的 `activeCalls` / `activeTurns`，按优先级结算该轮最高通道写入 `lastTurnChannel`。

### 通道优先级仲裁

单轮对话可能同时触达多个工具，显示时按固定优先级取最高通道代表本轮身份：

| 通道 ID | 显示短标 | 优先级 | 典型触发 |
| :--- | :--- | :---: | :--- |
| `gemini_app` | `G-App` | 40 | 后台独立客户端任务（`gemini-app-run`） |
| `2api` | `2API` | 30 | 独立检索 / 生图 / 第二意见通道 |
| `t3_delegate` | `T3派发` | 20 | `delegate_task` 跨模型或 Worktree 子任务 |
| `pi` | `Pi` | 15 | Pi CLI 宿主执行 |
| `t3_main` | `T3` | 10 | 当前主会话本地读写与终端操作 |

---

## 3. 输出协议：`~/.local/state/ai-channel-monitor/state.json`

任意前端（Swift `NSPanel` 刘海浮窗、Raycast 插件、SketchyBar 或菜单栏小组件）只需监听这一个 JSON 文件即可渲染状态：

```json
{
  "updatedAt": 1735641000.12,
  "activeCalls": {
    "call_123": {
      "id": "call_123",
      "conversationId": "conv-abc",
      "channel": "t3_main",
      "label": "T3",
      "fullName": "T3 主会话",
      "detail": "读 main.swift",
      "projectName": "AI通道刘海版",
      "threadTitle": "重构几何层",
      "toolName": "read_file",
      "startedAt": 1735640998.5
    }
  },
  "activeTurns": {
    "conv-abc": {
      "conversationId": "conv-abc",
      "channel": "t3_main",
      "label": "T3",
      "detail": "刚完成 读 main.swift",
      "projectName": "AI通道刘海版",
      "threadTitle": "重构几何层",
      "lastStep": "读 main.swift",
      "invocationNum": 1,
      "startedAt": 1735640980.0,
      "updatedAt": 1735641000.12
    }
  },
  "lastTurnChannel": {
    "channel": "t3_main",
    "label": "T3",
    "fullName": "T3 主会话",
    "detail": "刚完成 读 main.swift",
    "finishedAt": 1735641000.12,
    "channels": ["t3_main"]
  },
  "history": []
}
```

### 视觉呈现原则（刘海 HUD 实践总结）
- **左翼只留最高信噪比两行**：第 1 行通道短标（如 `T3` / `G槽`），第 2 行去日期前缀的项目名或当前动作（如 `my-app` / `读文件`），避免长标题撑爆耳翼宽度。
- **右翼固定等宽计时器**：`<60s` 显示 `25s`，`>=60s` 切换 `01:14`，用数字跳动提供“活着在跑”的心跳感。
- **去重并发数**：同一 `conversationId` 的 `activeCall` 与 `activeTurn` 合并计数，防止把单条线程当成多个并发任务。
- **过期自动兜底**：普通通道超时 300s、长时后台槽位超时 1800s 自动清理，避免异常中断导致刘海永远卡在“运行中”。
