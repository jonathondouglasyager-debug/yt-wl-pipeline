#!/usr/bin/env bash
# Parallel-summarize all categories (3 at a time), then synthesize per-category digests.
# Idempotent: skips videos whose summary already exists.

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

slugify() {
  echo "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//'
}

MAX_PARALLEL=3
mkdir -p logs

echo "=== Summarize all categories (${MAX_PARALLEL} parallel) ==="
i=0
for cat in "${CATEGORIES[@]}"; do
  slug=$(slugify "$cat")
  log="logs/summarize-${slug}.log"
  echo "[launch] $cat → $log"
  (bash scripts/summarize.sh --filter-category "$cat" urls.tsv > "$log" 2>&1; \
     echo "=== done $cat rc=$? ===" >> "$log") &
  i=$((i + 1))
  if (( i % MAX_PARALLEL == 0 )); then
    wait
    echo "  [batch $((i / MAX_PARALLEL)) done]"
  fi
done
wait
echo "=== All summaries complete ==="

echo ""
echo "=== Synthesize per-category digests ==="
for cat in "${CATEGORIES[@]}"; do
  slug=$(slugify "$cat")
  count=$(find "summaries/$slug" -name '*.json' 2>/dev/null | wc -l | tr -d ' ')
  if [[ "$count" -eq 0 ]]; then
    echo "[skip] $cat (no summaries)"
    continue
  fi
  echo "[digest] $cat ($count summaries)"
  bash scripts/synthesize_digest.sh "$slug" > "logs/digest-${slug}.log" 2>&1 || echo "  FAIL"
done

echo ""
echo "=== Updating manifest ==="
python3 scripts/update_manifest.py

echo ""
echo "=== Stage 2 summary ==="
for cat in "${CATEGORIES[@]}"; do
  slug=$(slugify "$cat")
  tx=$(find "transcripts/$slug" -name '*.txt' 2>/dev/null | wc -l | tr -d ' ')
  su=$(find "summaries/$slug" -name '*.json' 2>/dev/null | wc -l | tr -d ' ')
  dg=$([[ -f "digests/DIGEST-${slug}.md" ]] && echo "✓" || echo "✗")
  printf "  %-45s transcripts:%3s  summaries:%3s  digest:%s\n" "$cat" "$tx" "$su" "$dg"
done
