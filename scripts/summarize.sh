#!/usr/bin/env bash
# For each row in urls.tsv with an existing transcript, run claude -p to produce
# a structured summary. Idempotent: skips rows whose summary already exists.
#
# Usage:
#   summarize.sh urls.tsv
#   summarize.sh --filter-category "AI / Claude Code" urls.tsv

set -eu

PIPELINE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PIPELINE_DIR"

FILTER_CATEGORY=""
while [[ "${1:-}" == --* ]]; do
  case "$1" in
    --filter-category) FILTER_CATEGORY="$2"; shift 2 ;;
    *) echo "unknown flag: $1" >&2; exit 1 ;;
  esac
done

URLS_TSV="${1:-urls.tsv}"

slugify() {
  echo "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//'
}

green(){ printf '\033[32m%s\033[0m\n' "$*"; }
red()  { printf '\033[31m%s\033[0m\n' "$*"; }
yellow(){ printf '\033[33m%s\033[0m\n' "$*"; }

SYSTEM_PROMPT="$(cat prompts/summarize-system.md)
$(cat context/project-briefs.md)"

SCHEMA="$(cat schemas/video-summary.json)"

model="${CLAUDE_MODEL:-sonnet}"
# Each call pays ~$0.15 cache creation overhead + input tokens. Give ample budget.
max_budget="${CLAUDE_MAX_BUDGET_USD:-0.75}"
# Cap transcript size to ~60K chars (~15K tokens) to keep costs predictable.
MAX_TRANSCRIPT_CHARS=60000

ok=0
skipped=0
failed=0

tail -n +2 "$URLS_TSV" | while IFS=$'\t' read -r category video_id title uploader url; do
  if [[ -n "$FILTER_CATEGORY" && "$category" != "$FILTER_CATEGORY" ]]; then
    continue
  fi

  cat_slug=$(slugify "$category")
  transcript_path="transcripts/$cat_slug/${video_id}.txt"
  summary_dir="summaries/$cat_slug"
  summary_json="$summary_dir/${video_id}.json"
  summary_md="$summary_dir/${video_id}.md"

  mkdir -p "$summary_dir"

  # Skip if no transcript
  if [[ ! -f "$transcript_path" ]]; then
    continue
  fi

  # Idempotent
  if [[ -f "$summary_json" ]]; then
    skipped=$((skipped + 1))
    continue
  fi

  echo "[summarize] $video_id  $title"

  # Truncate long transcripts to keep cost predictable
  full_transcript="$(cat "$transcript_path")"
  if [[ ${#full_transcript} -gt $MAX_TRANSCRIPT_CHARS ]]; then
    transcript="${full_transcript:0:$MAX_TRANSCRIPT_CHARS}

[... transcript truncated at $MAX_TRANSCRIPT_CHARS chars ...]"
    yellow "  (truncated from ${#full_transcript} to $MAX_TRANSCRIPT_CHARS chars)"
  else
    transcript="$full_transcript"
  fi

  # Build user prompt
  user_prompt=$(cat <<EOF
Produce a structured summary of the following YouTube video. Output ONLY JSON matching the provided schema.

video_id: $video_id
title: $title
uploader: $uploader
category_hint: $category

<transcript>
$transcript
</transcript>
EOF
)

  set +e
  result=$(echo "$user_prompt" | claude -p \
    --model "$model" \
    --max-budget-usd "$max_budget" \
    --fallback-model haiku \
    --output-format json \
    --append-system-prompt "$SYSTEM_PROMPT" \
    --json-schema "$SCHEMA" \
    2>"$summary_dir/_last_error.log")
  rc=$?
  set -e

  if [[ $rc -ne 0 || -z "$result" ]]; then
    err=$(tail -3 "$summary_dir/_last_error.log" 2>/dev/null | head -1 || echo "(no error log)")
    red "  FAIL ($rc): $err"
    failed=$((failed + 1))
    continue
  fi

  # claude -p --output-format json emits an ARRAY of stream events.
  # The final event has type=result and the schema-conformant JSON in `.structured_output`.
  set +e
  structured=$(echo "$result" | jq -c '.[-1].structured_output // empty' 2>/dev/null)
  set -e
  if [[ -z "$structured" || "$structured" == "null" ]]; then
    red "  FAIL: no structured_output in result"
    echo "$result" > "$summary_dir/_bad_${video_id}.json"
    failed=$((failed + 1))
    continue
  fi

  # Validate
  if ! echo "$structured" | jq -e . >/dev/null 2>&1; then
    red "  FAIL: structured_output is not valid JSON"
    echo "$result" > "$summary_dir/_bad_${video_id}.json"
    failed=$((failed + 1))
    continue
  fi

  echo "$structured" | jq . > "$summary_json"

  # Render .md view from the json
  python3 scripts/render_summary_md.py "$summary_json" > "$summary_md"

  ok=$((ok + 1))
done

rm -f summaries/*/_last_error.log 2>/dev/null || true

green "=== Summarize complete ==="
echo "ok=$ok skipped=$skipped failed=$failed"
