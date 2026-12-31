#!/usr/bin/env python3
"""Antigravity lifecycle hook: track active AI execution channel for the macOS menu bar monitor."""

from __future__ import annotations

import fcntl
import json
import os
import re
import sqlite3
import sys
import time
from datetime import datetime
from pathlib import Path

STATE_DIR = Path.home() / ".local" / "state" / "ai-channel-monitor"
STATE_FILE = STATE_DIR / "state.json"
LOCK_FILE = STATE_DIR / "state.lock"
T3_DB_FILE = Path.home() / ".t3" / "userdata" / "statev2.sqlite"
T3_CLIENT_SETTINGS = Path.home() / ".t3" / "userdata" / "client-settings.json"
T3_SETTINGS_FILE = Path.home() / ".t3" / "userdata" / "settings.json"
T3_ENV_ID_FILE = Path.home() / ".t3" / "userdata" / "environment-id"

CHANNEL_META = {
    "2api": {"label": "2API", "fullName": "gemini-app2api", "priority": 30},
    "gemini_app": {"label": "G-App", "fullName": "Gemini App", "priority": 40},
    "t3_delegate": {"label": "T3派发", "fullName": "T3 Code Delegate", "priority": 20},
    "pi": {"label": "Pi", "fullName": "Pi (gemini-app)", "priority": 15},
    "t3_main": {"label": "T3", "fullName": "T3 主会话", "priority": 10},
}

SHORT_2API = {
    "gemini_search": "search",
    "ask_gemini": "ask",
    "gemini_generate_image": "image",
    "gemini_generate_music": "music",
    "gemini_generate_video": "video",
    "gemini_youtube": "youtube",
    "gemini_quota": "quota",
    "gemini_account": "account",
}

GEMINI_APP_CMD_RE = re.compile(r"(?:^|[\s;&|(/\"'])(gemini-app-run|gemini-app)(?:\s|$|\"|')")
GEMINI_APP_2API_SUB_RE = re.compile(r"(?:^|[\s;&|(/\"'])gemini-app\s+(quota|search|image|music|video|ask|account)(?:\s|$|\"|')")
PI_LOCAL_TOOL_DETAIL = {
    "bash": "终端",
    "read": "读文件",
    "edit": "改文件",
    "write": "改文件",
    "grep": "检索",
    "find": "检索",
    "ls": "目录",
}


def _extract_delegate_model(nested: dict) -> str:
    if not isinstance(nested, dict):
        return ""
    target = nested.get("target") if isinstance(nested.get("target"), dict) else {}
    return str((target.get("model") if isinstance(target, dict) else "") or "")


def _truncate_text(text: str, max_len: int = 48) -> str:
    s = " ".join(str(text or "").split()).strip()
    if len(s) <= max_len:
        return s
    return s[: max_len - 1].rstrip() + "…"


def _t3_ui_language() -> str:
    try:
        if T3_CLIENT_SETTINGS.is_file():
            data = json.loads(T3_CLIENT_SETTINGS.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                return str(data.get("language") or "").strip().lower()
    except Exception:
        pass
    return ""


def _localized_no_project(lang: str | None = None) -> str:
    eff = (lang if lang is not None else _t3_ui_language()).lower()
    return "无项目" if eff.startswith("zh") else "No project"


def _normalize_project_title(title: str, lang: str | None = None) -> str:
    clean = str(title or "").strip()
    if not clean:
        return ""
    if clean.lower() == "no project":
        return _localized_no_project(lang)
    clean = re.sub(r"^\d{4}-\d{2}-\d{2}[_-]+", "", clean).strip()
    return clean


def _resolve_thread_group_name(
    conn: sqlite3.Connection,
    own_group: str,
    parent_id: str,
    root_id: str,
    is_side_chat: bool,
    rel_to_parent: str,
) -> str:
    """Resolve sidebar group name, inheriting from ancestor for hidden side chats and subagents."""
    if own_group:
        return own_group
    # Side chats and subagents inherit their parent thread's group in T3's sidebar
    # even though T3 leaves $.group null on the child thread row itself.
    if not (is_side_chat or rel_to_parent == "subagent"):
        return ""

    seen: set[str] = set()
    queue: list[str] = []
    for tid in (parent_id, root_id):
        if tid and tid not in queue:
            queue.append(tid)

    hops = 0
    while queue and hops < 8:
        cur_id = queue.pop(0)
        if cur_id in seen:
            continue
        seen.add(cur_id)
        hops += 1
        anc = conn.execute(
            """
            SELECT
                TRIM(IFNULL(json_extract(payload_json, '$.group.name'), '')),
                TRIM(IFNULL(json_extract(payload_json, '$.lineage.parentThreadId'), '')),
                TRIM(IFNULL(json_extract(payload_json, '$.lineage.rootThreadId'), ''))
            FROM orchestration_v2_projection_threads
            WHERE thread_id = ? AND deleted_at IS NULL
            LIMIT 1
            """,
            (cur_id,),
        ).fetchone()
        if not anc:
            continue
        anc_group = str(anc[0] or "").strip()
        if anc_group:
            return anc_group
        next_parent = str(anc[1] or "").strip()
        next_root = str(anc[2] or "").strip()
        if next_parent and next_parent not in seen and next_parent not in queue:
            queue.insert(0, next_parent)
        if next_root and next_root not in seen and next_root not in queue:
            queue.append(next_root)
    return ""


def _t3_environment_id() -> str:
    try:
        if T3_ENV_ID_FILE.is_file():
            return T3_ENV_ID_FILE.read_text(encoding="utf-8").strip()
    except Exception:
        pass
    return ""


def _parse_iso_epoch(raw: str) -> float:
    text = str(raw or "").strip()
    if not text:
        return 0.0
    try:
        if text.endswith("Z"):
            text = text[:-1] + "+00:00"
        return datetime.fromisoformat(text).timestamp()
    except Exception:
        return 0.0


def _lookup_t3_details(conv_id: str, raw_path: str) -> tuple[str, str, str, str, str]:
    if not T3_DB_FILE.is_file():
        return "", "", "", "", ""
    lang = _t3_ui_language()
    try:
        conn = sqlite3.connect(f"file:{T3_DB_FILE}?mode=ro", uri=True, timeout=0.05)
        try:
            if conv_id and conv_id != "default":
                row = conn.execute(
                    """
                    SELECT
                        TRIM(IFNULL(json_extract(t.payload_json, '$.group.name'), '')),
                        p.title,
                        t.title,
                        TRIM(IFNULL(json_extract(t.payload_json, '$.lineage.parentThreadId'), '')),
                        TRIM(IFNULL(json_extract(t.payload_json, '$.lineage.rootThreadId'), '')),
                        IFNULL(json_extract(t.payload_json, '$.lineage.sideChat'), 0),
                        TRIM(IFNULL(json_extract(t.payload_json, '$.lineage.relationshipToParent'), '')),
                        t.thread_id,
                        TRIM(IFNULL(pt.owner_node_id, '')),
                        TRIM(IFNULL(json_extract(t.payload_json, '$.environmentId'), '')),
                        TRIM(IFNULL(pt.provider, ''))
                    FROM orchestration_v2_projection_provider_threads pt
                    JOIN orchestration_v2_projection_threads t ON pt.thread_id = t.thread_id
                    LEFT JOIN projection_projects p ON t.project_id = p.project_id
                    WHERE pt.provider_thread_id LIKE '%' || ? || '%'
                       OR json_extract(pt.payload_json, '$.nativeThreadRef.nativeId') = ?
                       OR pt.thread_id = ?
                    ORDER BY t.deleted_at IS NULL DESC,
                             CASE WHEN pt.status = 'active' THEN 0 ELSE 1 END,
                             pt.updated_at DESC
                    LIMIT 1
                    """,
                    (conv_id, conv_id, conv_id),
                ).fetchone()
                if row:
                    group_name = _resolve_thread_group_name(
                        conn,
                        own_group=str(row[0] or "").strip(),
                        parent_id=str(row[3] or "").strip(),
                        root_id=str(row[4] or "").strip(),
                        is_side_chat=bool(row[5]),
                        rel_to_parent=str(row[6] or "").strip(),
                    )
                    proj = _normalize_project_title(group_name or str(row[1] or ""), lang)
                    thread_t = _truncate_text(str(row[2] or ""), 32)
                    t3_thread_id = str(row[7] or "").strip()
                    t3_env_id = str(row[9] or row[8] or "").strip() or _t3_environment_id()
                    t3_provider = str(row[10] or "").strip()
                    if proj or thread_t or t3_thread_id:
                        return proj, thread_t, t3_thread_id, t3_env_id, t3_provider

            if raw_path:
                norm_path = os.path.normpath(raw_path)
                rows = conn.execute(
                    """
                    SELECT title, workspace_root
                    FROM projection_projects
                    WHERE deleted_at IS NULL AND workspace_root IS NOT NULL AND workspace_root != ''
                    """
                ).fetchall()
                best_title = ""
                best_len = -1
                for title, root in rows:
                    if not root or not title:
                        continue
                    norm_root = os.path.normpath(str(root))
                    if norm_path == norm_root or norm_path.startswith(norm_root + os.sep):
                        if len(norm_root) > best_len:
                            best_len = len(norm_root)
                            best_title = str(title)
                if best_title:
                    return _normalize_project_title(best_title, lang), "", "", "", ""
        finally:
            conn.close()
    except Exception:
        pass
    return "", "", "", "", ""


def _lookup_t3_meta(conv_id: str, raw_path: str) -> tuple[str, str]:
    proj, thread_t, _, _, _ = _lookup_t3_details(conv_id, raw_path)
    return proj, thread_t


def resolve_gar_task_caller(task_json_path: str) -> dict:
    p = Path(str(task_json_path or "").strip())
    if not p.is_file() or not T3_DB_FILE.is_file():
        return {}
    try:
        task = json.loads(p.read_text(encoding="utf-8"))
    except Exception:
        return {}
    if not isinstance(task, dict):
        return {}

    brief_src = str(task.get("brief_src") or "").strip()
    brief_copy = str(task.get("brief_copy") or "").strip()
    dir_path = str(task.get("dir") or "").strip()
    conv_title = str(task.get("conv_title") or "").strip()
    task_id = str(task.get("task_id") or "").strip()
    target_ts = 0.0
    for key in ("queued_at", "started_ts", "updated_at"):
        val = task.get(key)
        if val is not None:
            try:
                target_ts = float(val)
                if target_ts > 0:
                    break
            except (TypeError, ValueError):
                parsed_ts = _parse_iso_epoch(str(val))
                if parsed_ts > 0:
                    target_ts = parsed_ts
                    break

    brief_name = Path(brief_src).name if brief_src else ""
    env_id = _t3_environment_id()
    best_thread_id = ""
    best_score = -1.0

    try:
        conn = sqlite3.connect(f"file:{T3_DB_FILE}?mode=ro", uri=True, timeout=0.05)
        try:
            rows = conn.execute(
                """
                SELECT
                    ti.thread_id,
                    IFNULL(json_extract(ti.payload_json, '$.input'), ''),
                    IFNULL(json_extract(ti.payload_json, '$.data.command'), ''),
                    IFNULL(json_extract(ti.payload_json, '$.startedAt'), ''),
                    ti.updated_at,
                    TRIM(IFNULL(json_extract(th.payload_json, '$.environmentId'), ''))
                FROM orchestration_v2_projection_turn_items ti
                JOIN orchestration_v2_projection_threads th ON ti.thread_id = th.thread_id
                WHERE ti.type IN ('command_execution', 'dynamic_tool')
                  AND th.deleted_at IS NULL
                  AND (
                    IFNULL(json_extract(ti.payload_json, '$.input'), '') LIKE '%gemini-app-run%'
                    OR IFNULL(json_extract(ti.payload_json, '$.data.command'), '') LIKE '%gemini-app-run%'
                  )
                ORDER BY ti.updated_at DESC
                LIMIT 120
                """
            ).fetchall()
            for row in rows:
                tid = str(row[0] or "").strip()
                if not tid:
                    continue
                cmd_text = str(row[1] or row[2] or "")
                if not cmd_text or "orchestration_v2_projection_turn_items" in cmd_text:
                    continue

                score = 0.0
                if brief_src and brief_src in cmd_text:
                    score += 100.0
                elif brief_name and brief_name in cmd_text:
                    score += 60.0
                if brief_copy and brief_copy in cmd_text:
                    score += 80.0
                if dir_path and dir_path in cmd_text:
                    score += 40.0
                if conv_title and conv_title in cmd_text:
                    score += 30.0
                if task_id and task_id in cmd_text and "ack-task" not in cmd_text:
                    score += 50.0

                lowered = cmd_text.lower()
                if ("ack-task" in lowered or "pool-status" in lowered or "resolve-mount" in lowered) and score < 80.0:
                    score -= 60.0

                item_ts = _parse_iso_epoch(str(row[3] or "")) or _parse_iso_epoch(str(row[4] or ""))
                if target_ts > 0 and item_ts > 0:
                    dt = abs(item_ts - target_ts)
                    if dt <= 120.0:
                        score += 20.0 * (1.0 - dt / 120.0)
                    elif dt <= 600.0:
                        score += 5.0 * (1.0 - (dt - 120.0) / 480.0)
                    elif dt > 3600.0:
                        score -= 40.0

                if score > best_score:
                    best_score = score
                    best_thread_id = tid
                    row_env = str(row[5] or "").strip()
                    if row_env:
                        env_id = row_env
        finally:
            conn.close()
    except Exception:
        return {}

    if best_score < 30.0 or not best_thread_id:
        return {}
    return {"threadId": best_thread_id, "environmentId": env_id}


def _extract_t3_context(payload: dict) -> tuple[str, str, str, str, str]:
    conv_id = str(payload.get("conversationId") or "").strip()
    raw_path = str(payload.get("cwd") or "").strip()
    if not raw_path:
        ws = payload.get("workspacePaths")
        if isinstance(ws, list):
            for item in ws:
                if isinstance(item, str) and item.strip():
                    raw_path = item.strip()
                    break

    db_title, thread_title, t3_thread_id, t3_env_id, t3_provider = _lookup_t3_details(conv_id, raw_path)
    if db_title:
        return db_title, thread_title, t3_thread_id, t3_env_id, t3_provider

    if not raw_path:
        return "", thread_title, t3_thread_id, t3_env_id, t3_provider
    p = Path(raw_path)
    parent_name = p.parent.name.strip() if p.parent else ""
    if parent_name == "scratch" or "/.t3/scratch/" in raw_path:
        return _localized_no_project(), thread_title, t3_thread_id, t3_env_id, t3_provider
    raw_name = p.name.strip()
    name = raw_name
    if re.fullmatch(r"(?:\d{4}-\d{2}-\d{2}[_-]+)?[0-9a-f]{6,16}", raw_name) and parent_name:
        if parent_name in ("worktrees", "scratch", "tmp"):
            return _localized_no_project(), thread_title, t3_thread_id, t3_env_id, t3_provider
        name = parent_name
    name = re.sub(r"^\d{4}-\d{2}-\d{2}[_-]+", "", name).strip()
    return (name or _localized_no_project()), thread_title, t3_thread_id, t3_env_id, t3_provider


def _extract_project_name(payload: dict) -> str:
    return _extract_t3_context(payload)[0]


def _extract_user_topic(payload: dict) -> str:
    raw = str(payload.get("lastUserInput") or "").strip()
    if not raw:
        return ""
    req_matches = re.findall(r"<user_request>\s*(.*?)\s*</user_request>", raw, flags=re.DOTALL | re.IGNORECASE)
    if req_matches:
        raw = req_matches[-1].strip()
    raw = re.sub(r"<t3_code_instructions>.*?</t3_code_instructions>", " ", raw, flags=re.DOTALL | re.IGNORECASE)
    raw = re.sub(r"<CONTEXT_SUMMARY>.*?</CONTEXT_SUMMARY>", " ", raw, flags=re.DOTALL | re.IGNORECASE)
    raw = re.sub(r"<t3_context[^>]*>.*?</t3_context>", " ", raw, flags=re.DOTALL | re.IGNORECASE)
    raw = re.sub(r"<runtime_info>.*?(?:</runtime_info>|$)", " ", raw, flags=re.DOTALL | re.IGNORECASE)
    raw = re.sub(r"<workspace_folders>.*?(?:</workspace_folders>|$)", " ", raw, flags=re.DOTALL | re.IGNORECASE)
    raw = re.sub(r"<ADDITIONAL_METADATA>.*?(?:</ADDITIONAL_METADATA>|$)", " ", raw, flags=re.DOTALL | re.IGNORECASE)
    raw = re.sub(r"</?user_request>", " ", raw, flags=re.IGNORECASE)
    raw = re.sub(r"\[Attached image[^\]]*\]", " ", raw, flags=re.IGNORECASE)
    raw = re.sub(r"\[Image:[^\]]*\]", " ", raw, flags=re.IGNORECASE)
    raw = re.sub(r"\[User attached[^\]]*\]", " ", raw, flags=re.IGNORECASE)
    first_nonempty = ""
    for line in raw.splitlines():
        cleaned = re.sub(r"^[>#*\-\s]+", "", line).strip()
        if cleaned:
            first_nonempty = cleaned
            break
    if not first_nonempty:
        return ""
    return _truncate_text(first_nonempty, 44)


def _short_file_arg(args: dict) -> str:
    for key in ("Path", "path", "TargetFile", "targetFile", "AbsolutePath", "absolutePath"):
        val = str(args.get(key) or "").strip()
        if val:
            return Path(val).name or val
    return ""


def _tool_summary_arg(args: dict) -> str:
    return _truncate_text(str(args.get("toolSummary") or "").strip(), 42)


AGY_FAST_ACTION = {
    "batch_search": "批量检索",
    "apply_edits": "批量改文件",
    "run_checks": "批量检查",
    "quick_outline": "文件大纲",
    "read_slices": "读片段",
}


def classify_tool(tool_call: dict, base_channel: str = "t3_main") -> tuple[str, str]:
    name = str(tool_call.get("name") or "").strip()
    lname = name.lower()
    args = tool_call.get("args") or {}
    if not isinstance(args, dict):
        args = {}

    server = str(
        args.get("ServerName")
        or args.get("serverName")
        or args.get("server_name")
        or ""
    ).strip()
    mcp_tool = str(
        args.get("ToolName")
        or args.get("toolName")
        or args.get("tool_name")
        or ""
    ).strip()

    if server == "gemini-app2api" or lname in SHORT_2API or lname.startswith(("mcp_gemini-app2api_", "mcp__gemini-app2api__")):
        tname = mcp_tool or name
        for prefix in ("mcp_gemini-app2api_", "mcp__gemini-app2api__"):
            if tname.lower().startswith(prefix):
                tname = tname[len(prefix):]
                break
        short = SHORT_2API.get(tname, tname)
        return "2api", short

    if server == "gemini-app" or lname.startswith(("mcp_gemini-app_", "mcp__gemini-app__")):
        tname = mcp_tool or name
        for prefix in ("mcp_gemini-app_", "mcp__gemini-app__"):
            if tname.lower().startswith(prefix):
                tname = tname[len(prefix):]
                break
        return "gemini_app", tname or "mcp"

    if (
        (server == "t3-code" and mcp_tool == "delegate_task")
        or lname in ("delegate_task", "mcp_t3-code_delegate_task", "mcp__t3-code__delegate_task")
    ):
        nested = args.get("Arguments") if isinstance(args.get("Arguments"), dict) else args
        model = _extract_delegate_model(nested)
        title = _truncate_text(str(nested.get("title") or _tool_summary_arg(args) or "").strip(), 32)
        if model and title:
            return "t3_delegate", f"{model} · {title}"
        return "t3_delegate", title or model or "delegate"

    if (
        lname in ("tool_call", "mcp_t3-code_tool_call", "mcp__t3-code__tool_call")
        and str(args.get("name") or "").strip() == "delegate_task"
    ):
        nested = args.get("arguments") if isinstance(args.get("arguments"), dict) else {}
        model = _extract_delegate_model(nested)
        title = _truncate_text(str(nested.get("title") or _tool_summary_arg(args) or "").strip(), 32)
        if model and title:
            return "t3_delegate", f"{model} · {title}"
        return "t3_delegate", title or model or "delegate"

    if server == "agy-fast_fast" or lname.startswith("mcp_agy-fast_fast_"):
        summary = _tool_summary_arg(args)
        short_name = mcp_tool or lname.replace("mcp_agy-fast_fast_", "")
        return base_channel, summary or AGY_FAST_ACTION.get(short_name, short_name)

    if server:
        summary = _tool_summary_arg(args)
        return base_channel, summary or f"{server}:{mcp_tool or name}"

    if lname in ("run_command", "bash"):
        cmd = str(args.get("command") or args.get("CommandLine") or args.get("commandLine") or "")
        m = GEMINI_APP_CMD_RE.search(cmd)
        if m:
            bin_name = m.group(1)
            if "--tools readonly" in cmd:
                return "gemini_app", "readonly"
            if bin_name == "gemini-app-run":
                return "gemini_app", "run"
            sub_m = GEMINI_APP_2API_SUB_RE.search(cmd)
            if sub_m:
                return "2api", sub_m.group(1)
            return "gemini_app", "cli"
        if "acp-mcp-call" in cmd and "delegate_task" in cmd:
            return "t3_delegate", "delegate"
        summary = _tool_summary_arg(args)
        if base_channel == "pi":
            return "pi", summary or "终端"
        if summary:
            return "t3_main", summary
        first_tok = Path(cmd.strip().split()[0]).name if cmd.strip() else ""
        return "t3_main", (f"终端: {first_tok}" if first_tok else "shell")

    if lname == "invoke_subagent":
        role = str(args.get("Role") or args.get("TypeName") or "subagent").strip()
        return base_channel, f"子代理: {role}"

    if base_channel == "pi":
        return "pi", PI_LOCAL_TOOL_DETAIL.get(lname, name or "工具")

    if lname in ("read_file", "view_file"):
        fname = _short_file_arg(args)
        return "t3_main", f"读 {fname}" if fname else "读文件"

    if lname in ("edit_file", "replace_file_content", "multi_replace_file_content"):
        fname = _short_file_arg(args)
        return "t3_main", f"改 {fname}" if fname else "改文件"

    if lname == "write_file":
        fname = _short_file_arg(args)
        return "t3_main", f"写 {fname}" if fname else "写文件"

    if lname == "search_web":
        q = _truncate_text(str(args.get("query") or "").strip(), 32)
        return "t3_main", f"搜 {q}" if q else "检索"

    summary = _tool_summary_arg(args)
    if summary:
        return "t3_main", summary

    return "t3_main", name or "tool"


def load_state() -> dict:
    if STATE_FILE.exists():
        try:
            data = json.loads(STATE_FILE.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                return data
        except Exception:
            pass
    return {
        "updatedAt": 0,
        "activeCalls": {},
        "activeTurns": {},
        "turnChannels": {},
        "lastCall": None,
        "lastTurnChannel": None,
        "history": [],
    }


def save_state(state: dict) -> None:
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    tmp = STATE_DIR / f"state.{os.getpid()}.tmp"
    tmp.write_text(json.dumps(state, ensure_ascii=False, indent=2), encoding="utf-8")
    os.replace(tmp, STATE_FILE)


def prune_stale_calls(active: dict, now: float) -> dict:
    cleaned = {}
    for cid, item in active.items():
        started = float(item.get("startedAt") or 0)
        ch = item.get("channel")
        ttl = 1800 if ch == "gemini_app" else 300
        if now - started < ttl:
            cleaned[cid] = item
    return cleaned


def prune_stale_turns(active_turns: dict, now: float) -> dict:
    cleaned = {}
    for cid, item in active_turns.items():
        ts = float(item.get("updatedAt") or item.get("startedAt") or 0)
        ch = item.get("channel")
        ttl = 1800 if ch == "gemini_app" else 300
        if now - ts < ttl:
            cleaned[cid] = item
    return cleaned


def pick_highest_channel(channels: list[str]) -> str | None:
    if not channels:
        return None
    return max(channels, key=lambda c: CHANNEL_META.get(c, {}).get("priority", 0))


def _t3_instance_drivers() -> dict[str, str]:
    drivers: dict[str, str] = {}
    try:
        if T3_SETTINGS_FILE.is_file():
            data = json.loads(T3_SETTINGS_FILE.read_text(encoding="utf-8"))
            instances = data.get("providerInstances") if isinstance(data, dict) else None
            if isinstance(instances, dict):
                for inst_id, info in instances.items():
                    if isinstance(info, dict):
                        drv = str(info.get("driver") or "").strip()
                        if drv:
                            drivers[str(inst_id)] = drv
    except Exception:
        pass
    return drivers


def _resolve_t3_driver(t3_provider: str) -> str:
    p = str(t3_provider or "").strip()
    if not p:
        return ""
    drivers = _t3_instance_drivers()
    if p in drivers:
        return drivers[p]
    low = p.lower()
    if low == "codex" or low.startswith(("codex_", "codex-")):
        return "codex"
    if low == "antigravity" or low.startswith(("antigravity_", "antigravity-")):
        return "antigravity"
    if low == "claudeagent" or low.startswith("claude"):
        return "claudeAgent"
    if low == "pi" or low.startswith(("pi_", "pi-")):
        return "pi"
    return p


def channel_meta(
    channel: str,
    model_detail: str = "",
    t3_thread_id: str = "",
    t3_provider: str = "",
) -> dict:
    meta = dict(CHANNEL_META.get(channel) or CHANNEL_META["t3_main"])
    if channel == "pi" and model_detail:
        meta["fullName"] = f"Pi ({model_detail})"
    elif channel == "t3_main":
        is_t3_host = (
            bool(t3_thread_id)
            or bool(os.environ.get("T3CODE_THREAD_ID"))
            or "/.t3/" in os.environ.get("ANTIGRAVITY_APP_DATA_DIR", "")
        )
        if is_t3_host:
            meta["label"] = "T3"
            meta["fullName"] = "T3 主会话"
        elif os.environ.get("CLAUDECODE") or os.environ.get("CLAUDE_PROJECT_DIR"):
            meta["label"] = "Claude"
            meta["fullName"] = "Claude Code"
        else:
            meta["label"] = "AGY"
            meta["fullName"] = "AGY (Antigravity)"
    return meta


def handle_event(payload: dict) -> None:
    event = str(payload.get("hookEventName") or "")
    conv_id = str(payload.get("conversationId") or "default")
    base_channel = str(payload.get("baseChannel") or "t3_main")
    if base_channel not in CHANNEL_META:
        base_channel = "t3_main"
    model_detail = str(payload.get("modelDetail") or "").strip()
    project_name, thread_title, t3_thread_id, t3_env_id, t3_provider = _extract_t3_context(payload)
    user_topic = _extract_user_topic(payload)
    now = time.time()

    def _meta(ch: str) -> dict:
        return channel_meta(
            ch,
            model_detail=model_detail if ch == base_channel else "",
            t3_thread_id=t3_thread_id,
            t3_provider=t3_provider,
        )

    STATE_DIR.mkdir(parents=True, exist_ok=True)
    with open(LOCK_FILE, "w", encoding="utf-8") as lf:
        fcntl.flock(lf.fileno(), fcntl.LOCK_EX)
        try:
            state = load_state()
            active = prune_stale_calls(state.get("activeCalls") or {}, now)
            active_turns = prune_stale_turns(state.get("activeTurns") or {}, now)
            turn_channels = state.get("turnChannels") or {}
            history = state.get("history") or []

            if event == "PreInvocation":
                try:
                    inv_num = int(payload.get("invocationNum") or 0)
                except (TypeError, ValueError):
                    inv_num = 0
                if inv_num == 0:
                    for cid in [k for k, v in active.items() if v.get("conversationId") == conv_id]:
                        active.pop(cid, None)
                    turn_channels[conv_id] = [base_channel]
                    meta = _meta(base_channel)
                    init_detail = (
                        model_detail
                        if (base_channel == "pi" and model_detail)
                        else (user_topic or "思考中")
                    )
                    active_turns[conv_id] = {
                        "conversationId": conv_id,
                        "channel": base_channel,
                        "label": meta["label"],
                        "fullName": meta["fullName"],
                        "detail": init_detail,
                        "projectName": project_name,
                        "threadTitle": thread_title,
                        "t3ThreadId": t3_thread_id,
                        "t3EnvironmentId": t3_env_id,
                        "userTopic": user_topic,
                        "lastStep": "",
                        "invocationNum": 0,
                        "startedAt": now,
                        "updatedAt": now,
                    }
                else:
                    conv_list = list(turn_channels.get(conv_id) or [base_channel])
                    if base_channel not in conv_list:
                        conv_list.append(base_channel)
                    turn_channels[conv_id] = conv_list
                    top_ch = pick_highest_channel(conv_list) or base_channel
                    meta = _meta(top_ch)
                    prev_turn = active_turns.get(conv_id) or {}
                    prev_detail = str(prev_turn.get("detail") or "")
                    eff_project = project_name or str(prev_turn.get("projectName") or "")
                    eff_thread = thread_title or str(prev_turn.get("threadTitle") or "")
                    eff_thread_id = t3_thread_id or str(prev_turn.get("t3ThreadId") or "")
                    eff_env_id = t3_env_id or str(prev_turn.get("t3EnvironmentId") or "")
                    eff_topic = user_topic or str(prev_turn.get("userTopic") or "")
                    eff_last = str(prev_turn.get("lastStep") or "")
                    if top_ch == "pi" and model_detail:
                        detail = model_detail
                    elif prev_turn.get("channel") == top_ch and prev_detail and prev_detail != "思考中":
                        detail = prev_detail
                    elif top_ch == "t3_main":
                        detail = eff_topic or (f"刚完成 {eff_last}" if eff_last else "思考中")
                    else:
                        detail = ""
                    active_turns[conv_id] = {
                        "conversationId": conv_id,
                        "channel": top_ch,
                        "label": meta["label"],
                        "fullName": meta["fullName"],
                        "detail": detail,
                        "projectName": eff_project,
                        "threadTitle": eff_thread,
                        "t3ThreadId": eff_thread_id,
                        "t3EnvironmentId": eff_env_id,
                        "userTopic": eff_topic,
                        "lastStep": eff_last,
                        "invocationNum": inv_num,
                        "startedAt": float(prev_turn.get("startedAt") or now),
                        "updatedAt": now,
                    }

            elif event == "PostInvocation":
                if conv_id in active_turns:
                    if project_name:
                        active_turns[conv_id]["projectName"] = project_name
                    if thread_title:
                        active_turns[conv_id]["threadTitle"] = thread_title
                    if t3_thread_id:
                        active_turns[conv_id]["t3ThreadId"] = t3_thread_id
                    if t3_env_id:
                        active_turns[conv_id]["t3EnvironmentId"] = t3_env_id
                    if user_topic:
                        active_turns[conv_id]["userTopic"] = user_topic
                    active_turns[conv_id]["updatedAt"] = now

            elif event == "PreToolUse":
                tc = payload.get("toolCall") or {}
                call_id = str(tc.get("id") or f"{conv_id}:{payload.get('stepIdx', 0)}:{int(now*1000)}")
                channel, detail = classify_tool(tc, base_channel=base_channel)
                meta = _meta(channel)
                prev_turn = active_turns.get(conv_id) or {}
                eff_project = project_name or str(prev_turn.get("projectName") or "")
                eff_thread = thread_title or str(prev_turn.get("threadTitle") or "")
                eff_thread_id = t3_thread_id or str(prev_turn.get("t3ThreadId") or "")
                eff_env_id = t3_env_id or str(prev_turn.get("t3EnvironmentId") or "")
                eff_topic = user_topic or str(prev_turn.get("userTopic") or "")
                active[call_id] = {
                    "id": call_id,
                    "conversationId": conv_id,
                    "channel": channel,
                    "label": meta["label"],
                    "fullName": meta["fullName"],
                    "detail": detail,
                    "projectName": eff_project,
                    "threadTitle": eff_thread,
                    "t3ThreadId": eff_thread_id,
                    "t3EnvironmentId": eff_env_id,
                    "userTopic": eff_topic,
                    "toolName": str(tc.get("name") or ""),
                    "startedAt": now,
                }
                conv_list = list(turn_channels.get(conv_id) or [])
                if channel not in conv_list:
                    conv_list.append(channel)
                turn_channels[conv_id] = conv_list

                top_ch = pick_highest_channel(conv_list) or channel
                top_meta = _meta(top_ch)
                turn_detail = detail if top_ch == channel else str(prev_turn.get("detail") or "")
                active_turns[conv_id] = {
                    "conversationId": conv_id,
                    "channel": top_ch,
                    "label": top_meta["label"],
                    "fullName": top_meta["fullName"],
                    "detail": turn_detail,
                    "projectName": eff_project,
                    "threadTitle": eff_thread,
                    "t3ThreadId": eff_thread_id,
                    "t3EnvironmentId": eff_env_id,
                    "userTopic": eff_topic,
                    "lastStep": detail if top_ch == channel else str(prev_turn.get("lastStep") or ""),
                    "invocationNum": int(prev_turn.get("invocationNum") or 0),
                    "startedAt": float(prev_turn.get("startedAt") or now),
                    "updatedAt": now,
                }

            elif event == "PostToolUse":
                tc = payload.get("toolCall") or {}
                call_id = str(tc.get("id") or "")
                entry = active.pop(call_id, None)
                if entry is None:
                    channel, detail = classify_tool(tc, base_channel=base_channel)
                    meta = _meta(channel)
                    prev_turn = active_turns.get(conv_id) or {}
                    entry = {
                        "id": call_id,
                        "conversationId": conv_id,
                        "channel": channel,
                        "label": meta["label"],
                        "fullName": meta["fullName"],
                        "detail": detail,
                        "projectName": project_name or str(prev_turn.get("projectName") or ""),
                        "threadTitle": thread_title or str(prev_turn.get("threadTitle") or ""),
                        "t3ThreadId": t3_thread_id or str(prev_turn.get("t3ThreadId") or ""),
                        "t3EnvironmentId": t3_env_id or str(prev_turn.get("t3EnvironmentId") or ""),
                        "userTopic": user_topic or str(prev_turn.get("userTopic") or ""),
                        "toolName": str(tc.get("name") or ""),
                        "startedAt": now,
                    }
                finished_entry = {
                    **entry,
                    "finishedAt": now,
                    "durationMs": max(0, int((now - float(entry.get("startedAt") or now)) * 1000)),
                    "status": "error" if payload.get("error") else "done",
                }
                state["lastCall"] = finished_entry
                history.insert(0, finished_entry)
                history = history[:10]

                conv_list = list(turn_channels.get(conv_id) or [])
                if finished_entry["channel"] not in conv_list:
                    conv_list.append(finished_entry["channel"])
                turn_channels[conv_id] = conv_list

                top_ch = pick_highest_channel(conv_list)
                if top_ch:
                    top_meta = _meta(top_ch)
                    top_detail = finished_entry["detail"] if finished_entry["channel"] == top_ch else (
                        (state.get("lastTurnChannel") or {}).get("detail") or ""
                    )
                    eff_thread_id = t3_thread_id or str(entry.get("t3ThreadId") or "")
                    eff_env_id = t3_env_id or str(entry.get("t3EnvironmentId") or "")
                    state["lastTurnChannel"] = {
                        "channel": top_ch,
                        "label": top_meta["label"],
                        "fullName": top_meta["fullName"],
                        "detail": top_detail,
                        "t3ThreadId": eff_thread_id,
                        "t3EnvironmentId": eff_env_id,
                        "finishedAt": now,
                        "channels": conv_list,
                    }
                    if conv_id in active_turns:
                        prev_turn = active_turns[conv_id]
                        eff_project = project_name or str(entry.get("projectName") or prev_turn.get("projectName") or "")
                        eff_thread = thread_title or str(entry.get("threadTitle") or prev_turn.get("threadTitle") or "")
                        eff_topic = user_topic or str(entry.get("userTopic") or prev_turn.get("userTopic") or "")
                        eff_thread_id = eff_thread_id or str(prev_turn.get("t3ThreadId") or "")
                        eff_env_id = eff_env_id or str(prev_turn.get("t3EnvironmentId") or "")
                        last_step = str(finished_entry.get("detail") or "")
                        next_turn_detail = top_detail
                        if top_ch == "t3_main":
                            next_turn_detail = f"刚完成 {last_step}" if last_step else (eff_topic or "思考中")
                        elif top_ch == "pi" and model_detail:
                            next_turn_detail = model_detail
                        active_turns[conv_id].update({
                            "channel": top_ch,
                            "label": top_meta["label"],
                            "fullName": top_meta["fullName"],
                            "detail": next_turn_detail,
                            "projectName": eff_project,
                            "threadTitle": eff_thread,
                            "t3ThreadId": eff_thread_id,
                            "t3EnvironmentId": eff_env_id,
                            "userTopic": eff_topic,
                            "lastStep": last_step,
                            "updatedAt": now,
                        })

            elif event == "Stop":
                # Clean any lingering active calls and active turn for this conversation
                for cid in [k for k, v in active.items() if v.get("conversationId") == conv_id]:
                    active.pop(cid, None)
                stopped_turn = active_turns.pop(conv_id, None) or {}
                conv_list = turn_channels.pop(conv_id, [])
                top_ch = pick_highest_channel(conv_list)
                if top_ch:
                    meta = _meta(top_ch)
                    prev_last = state.get("lastTurnChannel") if isinstance(state.get("lastTurnChannel"), dict) else {}
                    prev_detail = ""
                    if top_ch == "pi" and model_detail:
                        prev_detail = model_detail
                    elif top_ch != "t3_main" and prev_last.get("channel") == top_ch:
                        prev_detail = str(prev_last.get("detail") or "")
                    eff_thread_id = t3_thread_id or str(stopped_turn.get("t3ThreadId") or (prev_last.get("t3ThreadId") if prev_last.get("channel") == top_ch else "") or "")
                    eff_env_id = t3_env_id or str(stopped_turn.get("t3EnvironmentId") or (prev_last.get("t3EnvironmentId") if prev_last.get("channel") == top_ch else "") or "")
                    state["lastTurnChannel"] = {
                        "channel": top_ch,
                        "label": meta["label"],
                        "fullName": meta["fullName"],
                        "detail": prev_detail,
                        "t3ThreadId": eff_thread_id,
                        "t3EnvironmentId": eff_env_id,
                        "finishedAt": now,
                        "channels": conv_list,
                    }

            state["activeCalls"] = active
            state["activeTurns"] = active_turns
            state["turnChannels"] = turn_channels
            state["history"] = history
            state["updatedAt"] = now
            save_state(state)
        finally:
            fcntl.flock(lf.fileno(), fcntl.LOCK_UN)


def main() -> None:
    if len(sys.argv) >= 3 and sys.argv[1] == "--resolve-gar-task":
        try:
            res = resolve_gar_task_caller(sys.argv[2])
            sys.stdout.write(json.dumps(res, ensure_ascii=False) + "\n")
        except Exception:
            sys.stdout.write("{}\n")
        sys.stdout.flush()
        return
    event = ""
    try:
        raw = sys.stdin.read()
        if raw.strip():
            payload = json.loads(raw)
            if isinstance(payload, dict):
                event = str(payload.get("hookEventName") or "")
                handle_event(payload)
    except Exception:
        pass

    if event in ("PreToolUse", "Stop"):
        sys.stdout.write('{"decision": "allow"}\n')
    else:
        sys.stdout.write("{}\n")
    sys.stdout.flush()


if __name__ == "__main__":
    main()
