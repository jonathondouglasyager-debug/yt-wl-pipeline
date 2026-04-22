#!/usr/bin/env bash
# Concatenates per-project memory fragments into context/project-briefs.md.
# This file is loaded into every claude -p summary call via --append-system-prompt.

set -eu

PIPELINE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MEMORY_DIR="$HOME/.claude/projects/-Users-yagershome/memory"
OUT="$PIPELINE_DIR/context/project-briefs.md"

mkdir -p "$PIPELINE_DIR/context"

{
  cat <<'HEADER'
# Jonathon's active projects — context for YouTube Watch Later analysis

When suggesting upgrades in `upgrades_for.*`, use these briefs to ground your recommendations.
Prefer specific file paths, function names, and feature names over generic advice.

---
HEADER

  for pair in \
    "FlowCapture V2:project_canvas_vision.md" \
    "Ars Contexta vault:project_arscontexta.md" \
    "Command Center dashboard:command_center_project.md" \
    "Tradesman Voice AI:project_tradesman_voice_ai.md"
  do
    name="${pair%%:*}"
    file="${pair##*:}"
    echo ""
    echo "## $name"
    echo ""
    if [[ -f "$MEMORY_DIR/$file" ]]; then
      cat "$MEMORY_DIR/$file"
    else
      echo "(memory file $file not found — using name only)"
    fi
    echo ""
    echo "---"
  done
} > "$OUT"

bytes=$(wc -c < "$OUT")
echo "Wrote $OUT ($bytes bytes)"
if [[ $bytes -gt 20000 ]]; then
  echo "WARN: context > 20KB — may slow per-video calls. Consider trimming."
fi
