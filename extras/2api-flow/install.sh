#!/usr/bin/env bash
set -euo pipefail
umask 077

cd "$(dirname "$0")"
dst="${HOME}/.local/share/2api-flow"

./build.sh
mkdir -p "${dst}/.build" "${HOME}/.local/bin"

if [[ -f flow.config.json && ! -e "${dst}/flow.config.json" ]]; then
  cp flow.config.json "${dst}/flow.config.json"
  chmod 600 "${dst}/flow.config.json"
fi

for f in .build/flow-chrome flow.mjs adapter.mjs route.mjs server.mjs check.mjs image.mjs flow.config.example.json; do
  cp "$f" "${dst}/$f.next"
  mv "${dst}/$f.next" "${dst}/$f"
done

chmod 700 "${dst}/.build/flow-chrome" "${dst}/image.mjs"
ln -sfn "${dst}/image.mjs" "${HOME}/.local/bin/2api-flow"

if [[ ! -f "${dst}/flow.config.json" ]]; then
  printf '[INFO] 2api-flow installed (Flow 2K disabled until you create %s/flow.config.json from flow.config.example.json; gemini_generate_image falls back to native Gemini App).\n' "${dst}"
fi
