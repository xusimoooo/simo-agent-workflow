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
WITH_DESIGN_SKILLS=0
SKIP_ENGINES=0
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
                                   full    : sync + install gg (geminidock), 22 (gemini-app-cli / mcp-gemini-app / 2api-flow / gemini-switch), Hooks & full AIChannelHUD.app
  --update                       Pull latest repo & update Skills/sync/Engines/Hooks/Notch HUD (keeps your AGENTS.md)
  --with-agy-gemini              Also install optional agy-gemini-app Antigravity sidebar plugin (needs agy CLI)
  --with-design-skills           Also clone/update upstream ui-closeups & ui-motion skills into ~/.agents/skills/
  --skip-engines                 In --profile full, only build Hooks + Notch HUD (skip geminidock / npm / 2api-flow)
  --no-launch                    Build AIChannelHUD.app without opening it automatically
  --dry-run                      Preview planned actions without modifying any files
  --force                        Backup existing target files/dirs (including AGENTS.md) and replace them
  -h, --help                     Show this help message

Examples:
  bash scripts/install.sh --profile full --dry-run
  bash scripts/install.sh --profile sync
  bash scripts/install.sh --profile full --with-agy-gemini --with-design-skills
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
    --with-design-skills)
      WITH_DESIGN_SKILLS=1
      shift
      ;;
    --skip-engines)
      SKIP_ENGINES=1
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
    if [[ "${target}" == *.app && -d "${target}" ]]; then
      tar -czf "${dest}.tar.gz" -C "$(dirname "${target}")" "$(basename "${target}")"
      BACKED_UP_ITEMS+=("${target} -> ${dest}.tar.gz")
      log_info "Backed up app bundle (tarred to avoid LaunchServices duplicates): ${target} -> ${dest}.tar.gz"
    else
      cp -a "${target}" "${dest}"
      BACKED_UP_ITEMS+=("${target} -> ${dest}")
      log_info "Backed up: ${target} -> ${dest}"
    fi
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

  if [[ "${WITH_DESIGN_SKILLS}" -eq 1 ]]; then
    install_design_skills_upstream
  fi
}

install_design_skills_upstream() {
  if ! command -v git >/dev/null 2>&1; then
    log_warn "git not found; skipping --with-design-skills."
    return 0
  fi
  local pair
  for pair in "ui-closeups|https://github.com/smmd999/ui-closeups.git" "ui-motion|https://github.com/smmd999/ui-motion.git"; do
    local name="${pair%%|*}"
    local repo_url="${pair#*|}"
    local dst="${SKILLS_SSOT_DIR}/${name}"
    if [[ "${DRY_RUN}" -eq 1 ]]; then
      log_plan "clone/update ${repo_url} -> ${dst}"
    elif [[ -d "${dst}/.git" ]]; then
      log_info "Updating external skill ${name}..."
      git -C "${dst}" pull --ff-only >/dev/null 2>&1 || log_warn "Could not fast-forward ${name}; keeping existing checkout."
    elif [[ ! -e "${dst}" ]]; then
      log_info "Cloning ${repo_url} -> ${dst}..."
      git clone --depth 1 "${repo_url}" "${dst}" || log_warn "Failed to clone ${repo_url}"
    fi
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

install_engines() {
  if [[ "${SKIP_ENGINES}" -eq 1 ]]; then
    log_info "Skipping execution engines (--skip-engines)."
    return 0
  fi

  log_info "=== Step 3a/full: gg (geminidock) & 22 (gemini-app-cli / mcp-gemini-app / gemini-switch / 2api-flow) ==="

  if [[ -f "${REPO_DIR}/bin/gemini-switch" ]]; then
    install_file "${REPO_DIR}/bin/gemini-switch" "${BIN_DIR}/gemini-switch" 0755 1
  fi

  local node_bin=""
  node_bin="$(find_node || true)"
  if [[ -n "${node_bin}" ]]; then
    local node_prefix="${HOME}/.local/opt/node"
    local npm_bin=""
    if command -v npm >/dev/null 2>&1; then
      npm_bin="$(command -v npm)"
    elif [[ -x "$(dirname "${node_bin}")/npm" ]]; then
      npm_bin="$(dirname "${node_bin}")/npm"
    fi

    if [[ -n "${npm_bin}" ]]; then
      if [[ "${DRY_RUN}" -eq 1 ]]; then
        log_plan "ensure npm packages mcp-gemini-app & gemini-app-cli under ${node_prefix} and link into ${BIN_DIR}"
      else
        if [[ ! -x "${BIN_DIR}/mcp-gemini-app" || ! -x "${BIN_DIR}/gemini-app" || "${UPDATE}" -eq 1 ]]; then
          ensure_dir "${node_prefix}"
          ensure_dir "${BIN_DIR}"
          log_info "Installing/updating mcp-gemini-app & gemini-app-cli..."
          "${npm_bin}" install -g --prefix "${node_prefix}" mcp-gemini-app gemini-app-cli >/dev/null
          for b in mcp-gemini-app gemini-app gemini-app-cli; do
            if [[ -x "${node_prefix}/bin/${b}" ]]; then
              ln -sfn "${node_prefix}/bin/${b}" "${BIN_DIR}/${b}"
            fi
          done
        fi
        ln -sfn "${node_bin}" "${BIN_DIR}/node" 2>/dev/null || true
      fi
    else
      log_warn "npm not found; install mcp-gemini-app and gemini-app-cli manually if not already present."
    fi
  fi

  if [[ "$(uname -s)" == "Darwin" ]]; then
    local gd_dir="${HOME}/.local/share/geminidock"
    if [[ "${DRY_RUN}" -eq 1 ]]; then
      log_plan "install/update geminidock (gg: gemini-app-run / geminidock) -> ${gd_dir}"
    else
      if [[ ! -d "${gd_dir}" ]] && command -v git >/dev/null 2>&1; then
        log_info "Cloning geminidock (https://github.com/hejingzhouai/geminidock.git)..."
        if git clone --depth 1 https://github.com/hejingzhouai/geminidock.git "${gd_dir}"; then
          bash "${gd_dir}/install.sh" || log_warn "geminidock install.sh exited non-zero; check Gemini.app & Swift CLT."
        else
          log_warn "Failed to clone geminidock."
        fi
      elif [[ -d "${gd_dir}/.git" && "${UPDATE}" -eq 1 ]] && command -v git >/dev/null 2>&1; then
        log_info "Updating geminidock..."
        git -C "${gd_dir}" pull --ff-only >/dev/null 2>&1 || true
        [[ -x "${gd_dir}/install.sh" ]] && bash "${gd_dir}/install.sh" || true
      elif [[ -x "${gd_dir}/install.sh" && ( ! -x "${BIN_DIR}/gemini-app-run" || "${FORCE}" -eq 1 ) ]]; then
        bash "${gd_dir}/install.sh" || true
      fi
    fi

    if [[ -d "${REPO_DIR}/extras/2api-flow" ]] && command -v swiftc >/dev/null 2>&1; then
      if [[ "${DRY_RUN}" -eq 1 ]]; then
        log_plan "build & install 2api-flow -> ${HOME}/.local/share/2api-flow & ${BIN_DIR}/2api-flow"
      else
        log_info "Building & installing 2api-flow..."
        local clt_sdk="/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk"
        if [[ -z "${SDKROOT:-}" && -d "${clt_sdk}" ]]; then
          export SDKROOT="${clt_sdk}"
        fi
        bash "${REPO_DIR}/extras/2api-flow/install.sh" || log_warn "2api-flow install exited non-zero."
      fi
    fi
  fi
}

install_full() {
  log_info "=== Step 3/full: Engines, Lifecycle Hook & Full Notch HUD ==="
  if ! command -v python3 >/dev/null 2>&1; then
    log_err "Python 3 is required for profile 'full', but 'python3' was not found in PATH."
    exit 1
  fi

  install_engines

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

resolve_codesign_identity() {
  if [[ -n "${AICM_SIGN_IDENTITY:-}" ]]; then
    printf '%s\n' "${AICM_SIGN_IDENTITY}"
    return 0
  fi
  if command -v security >/dev/null 2>&1; then
    local found=""
    # Note: Apple Development certs without a provisioning profile fail launch with POSIX 163 on macOS;
    # only Developer ID Application certs preserve TCC across ad-hoc rebuilds without a profile.
    found="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*\([0-9A-F]\{40\}\) "Developer ID Application:[^"]*".*/\1/p' | head -n 1 || true)"
    if [[ -n "${found}" ]]; then
      printf '%s\n' "${found}"
      return 0
    fi
  fi
  printf '%s\n' "-"
}

compute_hud_source_sha() {
  {
    shasum -a 256 "${REPO_DIR}/hud/NotchHUD.swift" "${REPO_DIR}/hooks/channel_tracker.py" "${REPO_DIR}/hooks/hooks.json" 2>/dev/null || true
    [[ -f "${REPO_DIR}/hud/generate_icon.swift" ]] && shasum -a 256 "${REPO_DIR}/hud/generate_icon.swift" 2>/dev/null || true
    if [[ -d "${REPO_DIR}/hud/resources" ]]; then
      find "${REPO_DIR}/hud/resources" -maxdepth 1 -type f | sort | xargs shasum -a 256 2>/dev/null || true
    fi
  } | shasum -a 256 | awk '{print $1}'
}

install_notch_hud_app() {
  local hud_src="${REPO_DIR}/hud/NotchHUD.swift"
  local icon_src="${REPO_DIR}/hud/generate_icon.swift"
  local res_src="${REPO_DIR}/hud/resources"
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

  local src_sha=""
  src_sha="$(compute_hud_source_sha)"
  if [[ "${UPDATE}" -eq 1 && "${FORCE}" -ne 1 && -d "${HUD_APP_DIR}" && -f "${HUD_APP_DIR}/Contents/Resources/.hud-build-sha" ]]; then
    if [[ "$(cat "${HUD_APP_DIR}/Contents/Resources/.hud-build-sha" 2>/dev/null || true)" == "${src_sha}" ]]; then
      log_info "AIChannelHUD.app sources unchanged; skipping rebuild so macOS Accessibility grant stays intact."
      if [[ "${NO_LAUNCH}" -ne 1 ]] && command -v open >/dev/null 2>&1; then
        open "${HUD_APP_DIR}" || true
      fi
      return 0
    fi
  fi

  if [[ "${DRY_RUN}" -eq 1 ]]; then
    if [[ -e "${HUD_APP_DIR}" ]]; then
      backup_path "${HUD_APP_DIR}"
    fi
    log_plan "compile hud/NotchHUD.swift + bundle HUD resources -> ${HUD_APP_DIR}"
    if [[ "${NO_LAUNCH}" -ne 1 ]]; then
      log_plan "launch: open ${HUD_APP_DIR}"
    fi
    return 0
  fi

  local sign_id
  sign_id="$(resolve_codesign_identity)"

  if [[ -e "${HUD_APP_DIR}" ]]; then
    backup_path "${HUD_APP_DIR}"
    if command -v pkill >/dev/null 2>&1; then
      pkill -x AIChannelHUD >/dev/null 2>&1 || true
      sleep 0.3
    fi
    rm -rf "${HUD_APP_DIR}"
  fi

  local lsreg="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
  if [[ -x "${lsreg}" && -d "${HOME}/.Trash/AIChannelHUD.app" ]]; then
    "${lsreg}" -u "${HOME}/.Trash/AIChannelHUD.app" >/dev/null 2>&1 || true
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

  cp "${REPO_DIR}/hooks/channel_tracker.py" "${app_tmp}/Contents/Resources/channel_tracker.py"
  chmod 0755 "${app_tmp}/Contents/Resources/channel_tracker.py"
  cp "${REPO_DIR}/hooks/hooks.json" "${app_tmp}/Contents/Resources/hooks.json"
  if [[ -d "${res_src}" ]]; then
    for f in account.py login.mjs protected.json gemini-switch gemini-app; do
      if [[ -f "${res_src}/${f}" ]]; then
        cp "${res_src}/${f}" "${app_tmp}/Contents/Resources/${f}"
      fi
    done
    chmod 0755 "${app_tmp}/Contents/Resources/account.py" "${app_tmp}/Contents/Resources/gemini-switch" "${app_tmp}/Contents/Resources/gemini-app" 2>/dev/null || true
  fi
  printf '%s\n' "${src_sha}" >"${app_tmp}/Contents/Resources/.hud-build-sha"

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
    if [[ "${sign_id}" == "-" ]]; then
      codesign --force --sign - "${app_tmp}" >/dev/null 2>&1 || true
      if command -v tccutil >/dev/null 2>&1; then
        tccutil reset Accessibility com.agent-workflow.notch-hud >/dev/null 2>&1 || true
      fi
      log_warn "Signed AIChannelHUD.app with ad-hoc signature (-); stale Accessibility entry reset cleanly so one toggle grants access."
    else
      if codesign --force --sign "${sign_id}" "${app_tmp}" >/dev/null 2>&1; then
        log_info "Signed AIChannelHUD.app with Developer ID identity: ${sign_id}"
      else
        codesign --force --sign - "${app_tmp}" >/dev/null 2>&1 || true
      fi
    fi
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
