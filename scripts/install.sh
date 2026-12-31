#!/usr/bin/env bash
set -euo pipefail

# Simo Agent Workflow - Quick Setup Installer
# Zero hardcoded user paths; safe by default (never overwrites existing configs without --force).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

PROFILE="minimal"
DRY_RUN=0
FORCE=0
UPDATE=0
NO_LAUNCH=0
WITH_AGY_GEMINI=0
TIMESTAMP="$(date +"%Y%m%d-%H%M%S")"

STATE_BASE="${HOME}/.local/state/simo-agent-workflow"
BACKUP_DIR="${STATE_BASE}/backups/${TIMESTAMP}"

SKILLS_SSOT_DIR="${HOME}/.agents/skills"
PLUGIN_DIR="${HOME}/.gemini/config/plugins/personal-rules"
RULES_TARGET_DIR="${PLUGIN_DIR}/rules"
HOOKS_TARGET_DIR="${PLUGIN_DIR}/hooks"
BIN_DIR="${HOME}/.local/bin"
MONITOR_STATE_DIR="${HOME}/.local/state/ai-channel-monitor"
HUD_APP_DIR="${HOME}/Applications/AIChannelHUD.app"

SKIPPED_ITEMS=()
BACKED_UP_ITEMS=()

usage() {
  cat <<'EOF'
Usage: bash scripts/install.sh [OPTIONS]

Options:
  --profile <minimal|sync|full>  Installation tier (default: minimal)
                                   minimal : Install AGENTS.md baseline + Agent Skills
                                   sync    : minimal + install sync-ai-config & link clients
                                   full    : sync + install channel_tracker.py, hooks.json & build AIChannelHUD.app (macOS)
  --update                       Pull latest repo & update Skills/sync/Hooks/Notch HUD (keeps your AGENTS.md)
  --with-agy-gemini              Also install optional agy-gemini-app Antigravity sidebar plugin (needs agy CLI)
  --no-launch                    Build AIChannelHUD.app without opening it automatically
  --dry-run                      Preview planned actions without modifying any files
  --force                        Backup existing target files/dirs (including AGENTS.md) and replace them
  -h, --help                     Show this help message

Examples:
  bash scripts/install.sh --profile full --dry-run
  bash scripts/install.sh --profile sync
  bash scripts/install.sh --profile full --with-agy-gemini
  bash scripts/install.sh --profile full --update
EOF
}

log_info() { printf '[INFO] %s\n' "$*"; }
log_plan() { printf '[DRY-RUN] %s\n' "$*"; }
log_warn() { printf '[WARN] %s\n' "$*" >&2; }
log_err()  { printf '[ERROR] %s\n' "$*" >&2; }

find_node() {
  if command -v node >/dev/null 2>&1; then
    command -v node
    return 0
  fi
  for candidate in /opt/homebrew/bin/node /usr/local/bin/node; do
    if [[ -x "${candidate}" ]]; then
      printf '%s\n' "${candidate}"
      return 0
    fi
  done
  return 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --profile)
      if [[ $# -lt 2 ]]; then
        log_err "--profile requires a value: minimal, sync, or full"
        exit 2
      fi
      PROFILE="$2"
      shift 2
      ;;
    --profile=*)
      PROFILE="${1#*=}"
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --force)
      FORCE=1
      shift
      ;;
    --update)
      UPDATE=1
      shift
      ;;
    --no-launch)
      NO_LAUNCH=1
      shift
      ;;
    --with-agy-gemini)
      WITH_AGY_GEMINI=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      log_err "Unknown option: $1"
      usage >&2
      exit 2
      ;;
  esac
done

case "${PROFILE}" in
  minimal|sync|full) ;;
  *)
    log_err "Invalid profile '${PROFILE}'. Expected: minimal, sync, or full."
    exit 2
    ;;
esac

ensure_dir() {
  local dir="$1"
  if [[ -d "${dir}" ]]; then
    return 0
  fi
  if [[ "${DRY_RUN}" -eq 1 ]]; then
    log_plan "mkdir -p ${dir}"
  else
    mkdir -p "${dir}"
    log_info "Created directory: ${dir}"
  fi
}

backup_path() {
  local target="$1"
  local rel="${target#${HOME}/}"
  if [[ "${rel}" == "${target}" ]]; then
    rel="$(basename "${target}")"
  fi
  local dest="${BACKUP_DIR}/${rel}"

  if [[ "${DRY_RUN}" -eq 1 ]]; then
    log_plan "backup ${target} -> ${dest}"
  else
    mkdir -p "$(dirname "${dest}")"
    cp -a "${target}" "${dest}"
    BACKED_UP_ITEMS+=("${target} -> ${dest}")
    log_info "Backed up: ${target} -> ${dest}"
  fi
}

install_file() {
  local src="$1"
  local dst="$2"
  local mode="${3:-0644}"
  local allow_update="${4:-1}"
  local can_replace=0
  if [[ "${FORCE}" -eq 1 ]] || [[ "${UPDATE}" -eq 1 && "${allow_update}" -eq 1 ]]; then
    can_replace=1
  fi

  if [[ ! -f "${src}" ]]; then
    log_err "Missing source file: ${src}"
    exit 1
  fi

  if [[ -e "${dst}" || -L "${dst}" ]]; then
    if [[ -f "${dst}" && ! -L "${dst}" ]] && cmp -s "${src}" "${dst}"; then
      log_info "Up to date (unchanged): ${dst}"
      return 0
    fi
    if [[ "${can_replace}" -ne 1 ]]; then
      log_warn "Preserved existing file (use --force to backup & overwrite): ${dst}"
      SKIPPED_ITEMS+=("${dst}")
      return 0
    fi
    backup_path "${dst}"
    if [[ "${DRY_RUN}" -eq 1 ]]; then
      log_plan "replace file ${dst} <- ${src}"
      return 0
    fi
    rm -f "${dst}"
  fi

  ensure_dir "$(dirname "${dst}")"
  if [[ "${DRY_RUN}" -eq 1 ]]; then
    log_plan "install (${mode}) ${src} -> ${dst}"
  else
    cp "${src}" "${dst}"
    chmod "${mode}" "${dst}"
    log_info "Installed: ${dst}"
  fi
}

install_dir() {
  local src="$1"
  local dst="$2"
  local can_replace=0
  if [[ "${FORCE}" -eq 1 || "${UPDATE}" -eq 1 ]]; then
    can_replace=1
  fi

  if [[ ! -d "${src}" ]]; then
    log_err "Missing source directory: ${src}"
    exit 1
  fi

  if [[ -e "${dst}" || -L "${dst}" ]]; then
    if [[ "${can_replace}" -ne 1 ]]; then
      log_warn "Skipped existing directory (use --force to backup & overwrite): ${dst}"
      SKIPPED_ITEMS+=("${dst}")
      return 0
    fi
    backup_path "${dst}"
    if [[ "${DRY_RUN}" -eq 1 ]]; then
      log_plan "replace dir ${dst} <- ${src}"
      return 0
    fi
    rm -rf "${dst}"
  fi

  ensure_dir "$(dirname "${dst}")"
  if [[ "${DRY_RUN}" -eq 1 ]]; then
    log_plan "copy dir ${src} -> ${dst}"
  else
    cp -R "${src}" "${dst}"
    log_info "Installed directory: ${dst}"
  fi
}

install_minimal() {
  log_info "=== Step 1/minimal: Rules baseline & Agent Skills ==="
  install_file "${REPO_DIR}/rules/plugin.json" "${PLUGIN_DIR}/plugin.json" 0644 1
  # Preserve user-customized rules during --update unless --force is explicitly set.
  install_file "${REPO_DIR}/rules/AGENTS.md" "${RULES_TARGET_DIR}/AGENTS.md" 0644 0
  install_file "${REPO_DIR}/rules/routing-matrix.md" "${RULES_TARGET_DIR}/routing-matrix.md" 0644 0

  ensure_dir "${SKILLS_SSOT_DIR}"
  for skill_path in "${REPO_DIR}"/skills/*; do
    [[ -d "${skill_path}" ]] || continue
    [[ -f "${skill_path}/SKILL.md" ]] || continue
    local name
    name="$(basename "${skill_path}")"
    install_dir "${skill_path}" "${SKILLS_SSOT_DIR}/${name}"
  done
}

install_sync() {
  log_info "=== Step 2/sync: Cross-client SSOT sync tool ==="
  local node_bin
  if ! node_bin="$(find_node)"; then
    log_err "Node.js (>= 18) is required for profile '${PROFILE}', but 'node' was not found in PATH."
    exit 1
  fi

  install_file "${REPO_DIR}/sync/sync-ai-config" "${BIN_DIR}/sync-ai-config" 0755

  if [[ ":${PATH}:" != *":${BIN_DIR}:"* ]]; then
    log_warn "${BIN_DIR} is not in your PATH. Add: export PATH=\"\$HOME/.local/bin:\$PATH\""
  fi

  if [[ "${DRY_RUN}" -eq 1 ]]; then
    log_plan "run: ${node_bin} ${REPO_DIR}/sync/sync-ai-config --check"
    "${node_bin}" "${REPO_DIR}/sync/sync-ai-config" --check || true
  else
    log_info "Running sync-ai-config to link installed clients..."
    "${node_bin}" "${BIN_DIR}/sync-ai-config"
  fi
}

write_hooks_json() {
  local tracker_abs="${HOOKS_TARGET_DIR}/channel_tracker.py"
  local target_json="${PLUGIN_DIR}/hooks.json"
  local tmp_json
  tmp_json="$(mktemp)"

  # Use absolute path to tracker_abs so hooks work regardless of host CWD.
  cat >"${tmp_json}" <<EOF
{
  "ai-channel-monitor": {
    "PreInvocation": [
      {
        "type": "command",
        "command": "python3 \"${tracker_abs}\"",
        "timeout": 5
      }
    ],
    "PostInvocation": [
      {
        "type": "command",
        "command": "python3 \"${tracker_abs}\"",
        "timeout": 5
      }
    ],
    "PreToolUse": [
      {
        "matcher": "*",
        "hooks": [
          {
            "type": "command",
            "command": "python3 \"${tracker_abs}\"",
            "timeout": 5
          }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "*",
        "hooks": [
          {
            "type": "command",
            "command": "python3 \"${tracker_abs}\"",
            "timeout": 5
          }
        ]
      }
    ],
    "Stop": [
      {
        "type": "command",
        "command": "python3 \"${tracker_abs}\"",
        "timeout": 5
      }
    ]
  }
}
EOF

  install_file "${tmp_json}" "${target_json}" 0644
  rm -f "${tmp_json}"
}

install_full() {
  log_info "=== Step 3/full: Lifecycle Hook & state.json tracker ==="
  if ! command -v python3 >/dev/null 2>&1; then
    log_err "Python 3 is required for profile 'full', but 'python3' was not found in PATH."
    exit 1
  fi

  install_file "${REPO_DIR}/hooks/channel_tracker.py" "${HOOKS_TARGET_DIR}/channel_tracker.py" 0755
  write_hooks_json
  ensure_dir "${MONITOR_STATE_DIR}"

  if [[ "${DRY_RUN}" -eq 1 ]]; then
    log_plan "smoke-test channel_tracker.py (writes ${MONITOR_STATE_DIR}/state.json)"
  else
    # Verify hook script runs cleanly and cleans up its synthetic probe turn.
    printf '{"hookEventName":"PreInvocation","conversationId":"install-smoke-test","invocationNum":0}\n' \
      | python3 "${HOOKS_TARGET_DIR}/channel_tracker.py" >/dev/null
    printf '{"hookEventName":"Stop","conversationId":"install-smoke-test"}\n' \
      | python3 "${HOOKS_TARGET_DIR}/channel_tracker.py" >/dev/null
    if [[ -f "${MONITOR_STATE_DIR}/state.json" ]]; then
      log_info "Verified hook state output: ${MONITOR_STATE_DIR}/state.json"
    fi
  fi

  install_notch_hud_app
}

install_notch_hud_app() {
  local hud_src="${REPO_DIR}/hud/NotchHUD.swift"
  local icon_src="${REPO_DIR}/hud/generate_icon.swift"
  if [[ ! -f "${hud_src}" ]]; then
    log_warn "hud/NotchHUD.swift not found; skipping Notch HUD app build."
    return 0
  fi

  if [[ "$(uname -s)" != "Darwin" ]]; then
    log_info "Non-macOS host detected; skipping AIChannelHUD.app build (state.json Hook is active)."
    return 0
  fi

  if ! command -v swiftc >/dev/null 2>&1; then
    log_warn "Xcode Command Line Tools (swiftc) not found; skipping AIChannelHUD.app build. Run 'xcode-select --install' and re-run with --force."
    return 0
  fi

  if [[ -e "${HUD_APP_DIR}" && "${FORCE}" -ne 1 && "${UPDATE}" -ne 1 ]]; then
    log_warn "Skipped existing app (use --update or --force to backup & rebuild): ${HUD_APP_DIR}"
    SKIPPED_ITEMS+=("${HUD_APP_DIR}")
    return 0
  fi

  if [[ "${DRY_RUN}" -eq 1 ]]; then
    if [[ -e "${HUD_APP_DIR}" ]]; then
      backup_path "${HUD_APP_DIR}"
    fi
    log_plan "compile hud/NotchHUD.swift -> ${HUD_APP_DIR}"
    if [[ "${NO_LAUNCH}" -ne 1 ]]; then
      log_plan "launch: open ${HUD_APP_DIR}"
    fi
    return 0
  fi

  if [[ -e "${HUD_APP_DIR}" ]]; then
    backup_path "${HUD_APP_DIR}"
    if command -v pkill >/dev/null 2>&1; then
      pkill -x AIChannelHUD >/dev/null 2>&1 || true
      sleep 0.3
    fi
    rm -rf "${HUD_APP_DIR}"
  fi

  local arch
  arch="$(uname -m)"
  local clt_sdk="/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk"
  if [[ -z "${SDKROOT:-}" && -d "${clt_sdk}" ]]; then
    export SDKROOT="${clt_sdk}"
  fi

  local stage_dir
  stage_dir="$(mktemp -d)"
  local app_tmp="${stage_dir}/AIChannelHUD.app"
  mkdir -p "${app_tmp}/Contents/MacOS" "${app_tmp}/Contents/Resources"

  log_info "Compiling native macOS Notch HUD (${arch})..."
  /usr/bin/swiftc -O -target "${arch}-apple-macosx13.0" \
    "${hud_src}" -o "${app_tmp}/Contents/MacOS/AIChannelHUD"

  if [[ -f "${icon_src}" ]] && command -v iconutil >/dev/null 2>&1; then
    local iconset="${stage_dir}/AppIcon.iconset"
    /usr/bin/swift "${icon_src}" "${iconset}" >/dev/null
    iconutil -c icns "${iconset}" -o "${app_tmp}/Contents/Resources/AppIcon.icns"
  fi

  cat >"${app_tmp}/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleDisplayName</key>
  <string>AI Channel HUD</string>
  <key>CFBundleExecutable</key>
  <string>AIChannelHUD</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>com.agent-workflow.notch-hud</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>AI Channel HUD</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>LSUIElement</key>
  <true/>
</dict>
</plist>
PLIST

  if command -v codesign >/dev/null 2>&1; then
    codesign --force --sign - "${app_tmp}" >/dev/null 2>&1 || true
  fi

  ensure_dir "$(dirname "${HUD_APP_DIR}")"
  mv "${app_tmp}" "${HUD_APP_DIR}"
  rm -rf "${stage_dir}"
  log_info "Installed Notch HUD app: ${HUD_APP_DIR}"

  if [[ "${NO_LAUNCH}" -ne 1 ]] && command -v open >/dev/null 2>&1; then
    open "${HUD_APP_DIR}" || true
    log_info "Launched AIChannelHUD.app (check your MacBook notch / menu bar)."
  fi
}

install_agy_gemini_plugin() {
  log_info "=== Optional: Antigravity sidebar Gemini App plugin (agy-gemini-app) ==="
  local agy_bin=""
  if command -v agy >/dev/null 2>&1; then
    agy_bin="$(command -v agy)"
  elif [[ -x "${HOME}/.local/bin/agy" ]]; then
    agy_bin="${HOME}/.local/bin/agy"
  fi

  if [[ -z "${agy_bin}" ]]; then
    log_warn "'agy' CLI not found; install manually in Antigravity: agy plugin install https://github.com/ShawTim/gemini-app2api/tree/main/extensions/antigravity"
    return 0
  fi

  if [[ "${DRY_RUN}" -eq 1 ]]; then
    log_plan "run: ${agy_bin} plugin install https://github.com/ShawTim/gemini-app2api/tree/main/extensions/antigravity"
  else
    "${agy_bin}" plugin install https://github.com/ShawTim/gemini-app2api/tree/main/extensions/antigravity
    log_info "Installed agy-gemini-app."
    log_info "Next: open Antigravity -> Gemini App sidebar -> Sign in with Google & accept terms once."
    log_info "If using T3 Code, ask your T3 thread to register MCP: npx -y mcp-gemini-app --profile antigravity (via t3_mcp_server_update)."
  fi
}

log_info "Simo Agent Workflow installer | profile=${PROFILE} | update=${UPDATE} | dry_run=${DRY_RUN} | force=${FORCE}"
log_info "Target HOME: ${HOME}"

if [[ "${UPDATE}" -eq 1 && -d "${REPO_DIR}/.git" ]] && command -v git >/dev/null 2>&1; then
  if [[ "${DRY_RUN}" -eq 1 ]]; then
    log_plan "run: git -C ${REPO_DIR} pull --ff-only"
  else
    log_info "Pulling latest updates from git..."
    if ! git -C "${REPO_DIR}" pull --ff-only; then
      log_warn "git pull --ff-only failed (continuing with current local checkout)."
    fi
  fi
fi

install_minimal
if [[ "${PROFILE}" == "sync" || "${PROFILE}" == "full" ]]; then
  install_sync
fi
if [[ "${PROFILE}" == "full" ]]; then
  install_full
fi
if [[ "${WITH_AGY_GEMINI}" -eq 1 ]]; then
  install_agy_gemini_plugin
fi

printf '\n'
log_info "Done (profile=${PROFILE}, dry_run=${DRY_RUN})."
if [[ "${#BACKED_UP_ITEMS[@]}" -gt 0 ]]; then
  log_info "Backups saved under: ${BACKUP_DIR}"
fi
if [[ "${#SKIPPED_ITEMS[@]}" -gt 0 ]]; then
  log_warn "Skipped ${#SKIPPED_ITEMS[@]} existing path(s) to protect your current config. Re-run with --force to backup & overwrite, or merge manually."
fi
if [[ "${WITH_AGY_GEMINI}" -ne 1 ]]; then
  log_info "Tip (Antigravity users): add the sidebar Gemini App login panel anytime via:"
  log_info "  agy plugin install https://github.com/ShawTim/gemini-app2api/tree/main/extensions/antigravity"
fi
