#!/usr/bin/env bash
# docs2video — one-shot setup script
# Idempotent. Safe to re-run.

set -euo pipefail

# Pinned hyperframes version. Bump intentionally after testing against a
# real explainer render. Verify with: npm view hyperframes version
HYPERFRAMES_VERSION="0.5.7"

bold() { printf "\033[1m%s\033[0m\n" "$*"; }
ok()   { printf "\033[32m✓\033[0m %s\n" "$*"; }
warn() { printf "\033[33m!\033[0m %s\n" "$*"; }
err()  { printf "\033[31m✗\033[0m %s\n" "$*" >&2; }

bold "docs2video setup"

# --- Node ≥ 22 --------------------------------------------------------------
if ! command -v node >/dev/null 2>&1; then
  err "Node.js is not installed. Install Node ≥ 22 (https://nodejs.org)."
  exit 1
fi

NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]')"
if [ "$NODE_MAJOR" -lt 22 ]; then
  err "Node $NODE_MAJOR detected. Hyperframes requires Node ≥ 22."
  err "Install via nvm: nvm install 22 && nvm use 22"
  exit 1
fi
ok "Node $(node --version)"

# --- FFmpeg -----------------------------------------------------------------
if ! command -v ffmpeg >/dev/null 2>&1; then
  err "FFmpeg is not installed."
  err "  macOS:  brew install ffmpeg"
  err "  Debian: sudo apt-get install ffmpeg"
  exit 1
fi
ok "FFmpeg $(ffmpeg -version | head -1 | awk '{print $3}')"

# --- hyperframes ------------------------------------------------------------
INSTALLED_VERSION="$(npm list -g hyperframes --depth=0 2>/dev/null \
  | awk -F@ '/hyperframes@/ {print $NF}')"

if [ "${INSTALLED_VERSION:-}" = "$HYPERFRAMES_VERSION" ]; then
  ok "hyperframes@$HYPERFRAMES_VERSION already installed globally"
else
  if [ -n "${INSTALLED_VERSION:-}" ]; then
    warn "hyperframes@$INSTALLED_VERSION is installed; pinning to @$HYPERFRAMES_VERSION"
  fi
  bold "Installing hyperframes@$HYPERFRAMES_VERSION ..."
  npm install -g "hyperframes@$HYPERFRAMES_VERSION"
  ok "hyperframes@$HYPERFRAMES_VERSION installed"
fi

# --- Chrome / browser ensure -------------------------------------------------
# Hyperframes uses a managed Chrome for deterministic capture. `ensure` finds
# the system Chrome or downloads chrome-headless-shell if needed.
bold "Ensuring Chrome for hyperframes ..."
npx hyperframes browser ensure || warn "hyperframes browser ensure failed; doctor will report specifics"

# --- doctor -----------------------------------------------------------------
# Doctor exits 0 unless a *required* dependency is missing. Optional items
# (Docker, GPU) may show ✗ but don't fail the run.
bold "Running npx hyperframes doctor ..."
if npx hyperframes doctor; then
  ok "doctor reports required dependencies OK (optional ✗ items like Docker are fine)"
else
  err "hyperframes doctor reported a missing required dependency."
  err "Common fixes:"
  err "  - Missing FFmpeg → install via package manager"
  err "  - Missing Chrome → npx hyperframes browser ensure"
  err "  - Low memory → close other apps; rendering needs ~2GB RAM minimum"
  exit 1
fi

# --- Optional: XAI_API_KEY for B-roll generation ---------------------------
# B-roll is rendered via xAI's Grok Imagine video API. It's per-render
# optional — silent videos with no B-roll still render without this key.
if [ -z "${XAI_API_KEY:-}" ]; then
  warn "XAI_API_KEY not set — B-roll generation will be skipped on render."
  warn "Set with: export XAI_API_KEY=xai-..."
  warn "See references/grok-imagine.md for details."
else
  ok "XAI_API_KEY is set (B-roll generation enabled)"
fi

bold "Setup complete."
echo "  Try:  npx hyperframes init my-test --example swiss-grid --non-interactive"
