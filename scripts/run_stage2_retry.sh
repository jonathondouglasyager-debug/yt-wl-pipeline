#!/usr/bin/env bash
# Retry all summaries SEQUENTIALLY (parallel mode hit API rate limits),
# then synthesize digests for every non-empty category.

set -u

PIPELINE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PIPELINE_DIR"

CATEGORIES=(
  "AI / Claude Code / Dev Tools"
  "Business / Money / Income"
  "NotebookLM / Gemini / Google AI"
  "Productivity / Knowledge / Tools"
  "Finance / Investing"
  "Tech / AI General"
  "Faith / Spirituality / Self-Improvement"
  "DIY / Survival / Maker"
  "Health"
  "Politics / News"
  "Misc"
)

slugify() { echo "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//'; }

mkdir -p logs
echo "=== Retry pass (sequential) ==="
for cat in "${CATEGORIES[@]}"; do
  slug=$(slugify "$cat")
  tx=$(find "transcripts/$slug" -maxdepth 1 -name '*.txt' 2>/dev/null | wc -l | tr -d ' ')
  su=$(find "summaries/$slug" -maxdepth 1 -name '*.json' 2>/dev/null | wc -l | tr -d ' ')
  if [[ "$tx" -le "$su" ]]; then
    echo "[skip] $cat (all $su/$tx summarized)"
    continue
  fi
  need=$((tx - su))
  echo "[process] $cat  (need $need / $tx)"
  bash scripts/summarize.sh --filter-category "$cat" urls.tsv >> "logs/summarize-${slug}.log" 2>&1 || true
done

echo ""
echo "=== Synthesize digests ==="
for cat in "${CATEGORIES[@]}"; do
  slug=$(slugify "$cat")
  su=$(find "summaries/$slug" -maxdepth 1 -name '*.json' 2>/dev/null | wc -l | tr -d ' ')
  if [[ "$su" -eq 0 ]]; then continue; fi
  if [[ -f "digests/DIGEST-${slug}.md" ]]; then
    echo "[skip-digest] $cat (already exists)"
    continue
  fi
  bash scripts/synthesize_digest.sh "$slug" || echo "  digest FAIL for $slug"
done

echo ""
echo "=== Manifest refresh ==="
python3 scripts/update_manifest.py

echo ""
echo "=== Final summary ==="
for cat in "${CATEGORIES[@]}"; do
  slug=$(slugify "$cat")
  tx=$(find "transcripts/$slug" -maxdepth 1 -name '*.txt' 2>/dev/null | wc -l | tr -d ' ')
  su=$(find "summaries/$slug" -maxdepth 1 -name '*.json' 2>/dev/null | wc -l | tr -d ' ')
  dg=$([[ -f "digests/DIGEST-${slug}.md" ]] && echo "✓" || echo "✗")
  printf "  %-45s  tx:%3s  sum:%3s  dig:%s\n" "$cat" "$tx" "$su" "$dg"
done
