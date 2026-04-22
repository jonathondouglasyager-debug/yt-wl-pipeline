#!/usr/bin/env bash
# For rows in urls.tsv where category=="uncategorized", call claude -p to assign
# a category based on title+uploader. Updates urls.tsv in place.
#
# Usage: auto_categorize.sh [urls.tsv]

set -eu

PIPELINE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PIPELINE_DIR"

URLS_TSV="${1:-urls.tsv}"
if [[ ! -f "$URLS_TSV" ]]; then
  echo "ERROR: $URLS_TSV not found" >&2
  exit 1
fi

SYSTEM_PROMPT="$(cat prompts/auto-categorize-system.md)"
SCHEMA="$(cat schemas/category-assignment.json)"
model="${CLAUDE_MODEL:-haiku}"  # cheap model fine for this

# Count uncategorized
uncount=$(awk -F'\t' 'NR>1 && $1=="uncategorized"' "$URLS_TSV" | wc -l | tr -d ' ')
if [[ "$uncount" -eq 0 ]]; then
  echo "No uncategorized rows. Skipping."
  exit 0
fi

echo "Auto-categorizing $uncount uncategorized videos..."

# Build a single batch prompt for efficiency
uncategorized_rows=$(awk -F'\t' 'NR>1 && $1=="uncategorized" {print $2"\t"$3"\t"$4}' "$URLS_TSV")

# For simplicity, do 1 call per video. Could be batched for cost savings later.
declare -A category_by_id

while IFS=$'\t' read -r vid title uploader; do
  if [[ -z "$vid" ]]; then continue; fi
  user_prompt=$(cat <<EOF
Assign a category to this video. Output ONLY JSON matching the schema.

video_id: $vid
title: $title
uploader: $uploader
EOF
)
  result=$(echo "$user_prompt" | claude -p \
    --model "$model" \
    --max-budget-usd 0.05 \
    --fallback-model haiku \
    --output-format json \
    --append-system-prompt "$SYSTEM_PROMPT" \
    --json-schema "$SCHEMA" 2>/dev/null)

  inner=$(echo "$result" | jq -r '.result // .')
  cat=$(echo "$inner" | jq -r '.category // "Misc"')
  echo "  $vid → $cat"
  category_by_id[$vid]="$cat"
done <<<"$uncategorized_rows"

# Rewrite urls.tsv with updated categories
python3 - "$URLS_TSV" <<'PYEOF'
import sys, os, json

urls_tsv = sys.argv[1]

# Parse category assignments from env-provided dict... no, use a simpler approach:
# Re-read from the assoc array exported to a temp file by bash.
PYEOF

# Simpler: use awk + a mapping file
mapfile=$(mktemp)
for vid in "${!category_by_id[@]}"; do
  printf "%s\t%s\n" "$vid" "${category_by_id[$vid]}" >> "$mapfile"
done

awk -F'\t' -v OFS='\t' -v mapfile="$mapfile" '
BEGIN {
  while ((getline line < mapfile) > 0) {
    split(line, a, "\t")
    map[a[1]] = a[2]
  }
  close(mapfile)
}
NR==1 { print; next }
{
  if ($1 == "uncategorized" && ($2 in map)) {
    $1 = map[$2]
  }
  print
}
' "$URLS_TSV" > "$URLS_TSV.tmp"
mv "$URLS_TSV.tmp" "$URLS_TSV"
rm -f "$mapfile"

printf '\033[32m✓ Updated %s\033[0m\n' "$URLS_TSV"
