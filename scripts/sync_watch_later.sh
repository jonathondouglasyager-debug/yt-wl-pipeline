#!/usr/bin/env bash
# Pull the live Watch Later playlist via authenticated yt-dlp + browser cookies.
# Output: urls.live.tsv with pipe-separated fields: id|title|uploader|webpage_url

set -eu

PIPELINE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PIPELINE_DIR"

BROWSER="${YTWL_BROWSER:-chrome}"
OUT="urls.live.tsv"

red()   { printf '\033[31m%s\033[0m\n' "$*"; }
green() { printf '\033[32m%s\033[0m\n' "$*"; }
yellow(){ printf '\033[33m%s\033[0m\n' "$*"; }

# Chrome-running guard (macOS)
if [[ "$BROWSER" == "chrome" ]] && pgrep -x "Google Chrome" >/dev/null 2>&1; then
  red "Chrome is running — yt-dlp cannot read its locked cookie database."
  yellow "Options:"
  yellow "  1. Quit Chrome (Cmd+Q) and re-run this script"
  yellow "  2. Use Safari instead:  YTWL_BROWSER=safari $0"
  exit 1
fi

echo "Pulling live Watch Later via --cookies-from-browser $BROWSER..."
echo "(macOS may prompt once for keychain access — approve it.)"
echo ""

# Template: id|title|uploader|webpage_url — safe delimiter; TSV with pipe is easier than
# real TSV since titles contain tabs sometimes. merge_seed.py parses accordingly.
yt-dlp \
  --cookies-from-browser "$BROWSER" \
  --flat-playlist \
  --ignore-errors \
  --print "%(id)s|%(title)s|%(uploader)s|%(webpage_url)s" \
  --sleep-requests 0.5 \
  "https://www.youtube.com/playlist?list=WL" \
  > "$OUT.tmp"

count=$(wc -l < "$OUT.tmp" | tr -d ' ')

if [[ "$count" -eq 0 ]]; then
  red "Got 0 videos. Possible causes:"
  yellow "  - Not logged into YouTube in $BROWSER"
  yellow "  - Wrong browser profile (Chrome has multiple profiles; yt-dlp reads default)"
  yellow "  - Cookies expired — log into youtube.com in $BROWSER and retry"
  rm -f "$OUT.tmp"
  exit 2
fi

mv "$OUT.tmp" "$OUT"
green "✓ Pulled $count videos from live Watch Later → $OUT"
