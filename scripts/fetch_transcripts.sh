#!/usr/bin/env bash
# For each row in urls.tsv, fetch auto-generated English subtitles via yt-dlp.
# Idempotent: skips videos whose .vtt already exists.
# Logs missing/failed to _MISSING.txt and _FAILED.txt per category.
#
# Usage:
#   fetch_transcripts.sh urls.tsv
#   fetch_transcripts.sh --filter-category "AI / Claude Code" urls.tsv

set -eu

PIPELINE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PIPELINE_DIR"

FILTER_CATEGORY=""
while [[ "${1:-}" == --* ]]; do
  case "$1" in
    --filter-category)
      FILTER_CATEGORY="$2"
      shift 2
      ;;
    *)
      echo "unknown flag: $1" >&2
      exit 1
      ;;
  esac
done

URLS_TSV="${1:-urls.tsv}"

if [[ ! -f "$URLS_TSV" ]]; then
  echo "ERROR: $URLS_TSV not found. Run Stage 0 first (sync + merge)." >&2
  exit 1
fi

slugify() {
  echo "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//'
}

red()   { printf '\033[31m%s\033[0m\n' "$*"; }
green() { printf '\033[32m%s\033[0m\n' "$*"; }
yellow(){ printf '\033[33m%s\033[0m\n' "$*"; }

fetched=0
skipped=0
missing=0
failed=0
total=0

# Skip header row
tail -n +2 "$URLS_TSV" | while IFS=$'\t' read -r category video_id title uploader url; do
  total=$((total + 1))
  if [[ -n "$FILTER_CATEGORY" && "$category" != "$FILTER_CATEGORY" ]]; then
    continue
  fi

  cat_slug=$(slugify "$category")
  out_dir="transcripts/$cat_slug"
  mkdir -p "$out_dir"

  # Idempotency: skip if .vtt or .txt already present
  if ls "$out_dir/${video_id}".* >/dev/null 2>&1; then
    skipped=$((skipped + 1))
    echo "[skip] $video_id (already fetched)"
    continue
  fi

  echo "[fetch] $video_id  $title"

  # Attempt fetch. Capture exit code but don't abort the whole loop.
  set +e
  yt-dlp \
    --skip-download \
    --write-auto-subs \
    --sub-langs "en.*" \
    --convert-subs vtt \
    --output "$out_dir/%(id)s.%(ext)s" \
    --sleep-requests 0.75 \
    --sleep-subtitles 2 \
    --no-warnings \
    --quiet \
    "$url" 2>"$out_dir/_last_error.log"
  rc=$?
  set -e

  if [[ $rc -ne 0 ]]; then
    err=$(tail -5 "$out_dir/_last_error.log" | head -1)
    echo "  FAIL ($rc): $err" >&2
    echo "$video_id|$title|$err" >> "$out_dir/_FAILED.txt"
    failed=$((failed + 1))
    continue
  fi

  # Check whether a .vtt actually appeared (yt-dlp silently produces nothing if no subs)
  if ! ls "$out_dir/${video_id}"*.vtt >/dev/null 2>&1; then
    echo "  MISSING captions"
    echo "$video_id|$title|$url" >> "$out_dir/_MISSING.txt"
    missing=$((missing + 1))
  else
    fetched=$((fetched + 1))
  fi
done

# Cleanup leftover error log
find transcripts -name '_last_error.log' -delete 2>/dev/null || true

green "=== Fetch complete ==="
echo "Check transcripts/*/_MISSING.txt and _FAILED.txt for skipped items."
