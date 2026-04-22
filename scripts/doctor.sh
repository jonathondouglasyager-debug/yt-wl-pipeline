#!/usr/bin/env bash
# Preflight checks for yt-wl-pipeline.

set -eu

PIPELINE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PIPELINE_DIR"

red()   { printf '\033[31m%s\033[0m\n' "$*"; }
green() { printf '\033[32m%s\033[0m\n' "$*"; }
yellow(){ printf '\033[33m%s\033[0m\n' "$*"; }

fail_count=0
warn_count=0

check() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then
    green "  ✓ $label"
  else
    red "  ✗ $label"
    fail_count=$((fail_count + 1))
  fi
}

echo ""
echo "=== yt-wl-pipeline doctor ==="
echo ""
echo "Binaries:"
check "yt-dlp installed"    command -v yt-dlp
check "claude CLI installed" command -v claude
check "gh CLI installed"    command -v gh
check "python3 installed"   command -v python3
check "jq installed"        command -v jq

echo ""
echo "yt-dlp version:"
if command -v yt-dlp >/dev/null 2>&1; then
  ver=$(yt-dlp --version)
  if [[ "$ver" > "2026.03.00" || "$ver" == "2026.03.00" ]]; then
    green "  ✓ yt-dlp $ver (>= 2026.03.00 required)"
  else
    yellow "  ⚠ yt-dlp $ver — recommend >= 2026.03.00 (brew upgrade yt-dlp)"
    warn_count=$((warn_count + 1))
  fi
fi

echo ""
echo "Auth:"
if gh auth status >/dev/null 2>&1; then
  acct=$(gh auth status 2>&1 | grep -E "Active account" -B1 | head -1 | awk '{print $NF}')
  green "  ✓ gh authenticated ($acct)"
else
  red "  ✗ gh not authenticated — run: gh auth login"
  fail_count=$((fail_count + 1))
fi

if claude auth status >/dev/null 2>&1; then
  green "  ✓ claude CLI authenticated"
else
  yellow "  ⚠ claude CLI auth unclear — if summarize step fails, run: claude auth"
  warn_count=$((warn_count + 1))
fi

echo ""
echo "Browsers (for Stage 0 cookie auth):"
if [[ -d "/Applications/Google Chrome.app" ]]; then
  green "  ✓ Chrome installed"
  if pgrep -x "Google Chrome" >/dev/null 2>&1; then
    yellow "  ⚠ Chrome is running. Before Stage 0 sync, quit Chrome (Cmd+Q) so yt-dlp can read cookies."
    warn_count=$((warn_count + 1))
  else
    green "  ✓ Chrome is not running (good — cookies accessible)"
  fi
else
  yellow "  ⚠ Chrome not installed — will need --browser safari for sync"
  warn_count=$((warn_count + 1))
fi

if [[ -d "/Applications/Safari.app" || -L "/Applications/Safari.app" ]]; then
  green "  ✓ Safari available as fallback"
fi

echo ""
echo "Project files:"
for f in prompts/summarize-system.md prompts/digest-system.md \
         schemas/video-summary.json schemas/category-assignment.json \
         scripts/sync_watch_later.sh scripts/fetch_transcripts.sh; do
  if [[ -f "$f" ]]; then
    green "  ✓ $f"
  else
    red "  ✗ $f MISSING"
    fail_count=$((fail_count + 1))
  fi
done

echo ""
if [[ $fail_count -gt 0 ]]; then
  red "=== $fail_count failures, $warn_count warnings ==="
  exit 1
elif [[ $warn_count -gt 0 ]]; then
  yellow "=== 0 failures, $warn_count warnings — proceed with caution ==="
  exit 0
else
  green "=== All checks passed. Ready to run. ==="
  exit 0
fi
