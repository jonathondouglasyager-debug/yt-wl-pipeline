#!/usr/bin/env bash
# Read all summaries/<category-slug>/*.json → one digest via claude -p.
# Output: digests/DIGEST-<category-slug>.md
#
# Usage:  synthesize_digest.sh <category-slug>

set -u

PIPELINE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PIPELINE_DIR"

CATEGORY_SLUG="${1:-}"
if [[ -z "$CATEGORY_SLUG" ]]; then
  echo "usage: synthesize_digest.sh <category-slug>" >&2
  exit 1
fi

summary_dir="summaries/$CATEGORY_SLUG"
out="digests/DIGEST-$CATEGORY_SLUG.md"
mkdir -p digests

if [[ ! -d "$summary_dir" ]]; then
  echo "no summaries/$CATEGORY_SLUG directory" >&2
  exit 1
fi

count=$(find "$summary_dir" -maxdepth 1 -name '*.json' | wc -l | tr -d ' ')
if [[ "$count" -eq 0 ]]; then
  echo "no summary JSONs in $summary_dir" >&2
  exit 1
fi

echo "[digest] $CATEGORY_SLUG  ($count summaries)"

# Merge summaries with urls.tsv to produce video_id → {url,title,...} enriched input
enriched=$(python3 <<PYEOF
import json, pathlib, sys
summary_dir = pathlib.Path("$summary_dir")
urls_map = {}
for line in pathlib.Path("urls.tsv").read_text(encoding="utf-8").splitlines()[1:]:
    parts = line.split("\t")
    if len(parts) >= 5:
        urls_map[parts[1]] = parts[4]
out = []
for jp in sorted(summary_dir.glob("*.json")):
    try:
        data = json.loads(jp.read_text(encoding="utf-8"))
    except Exception:
        continue
    data["url"] = urls_map.get(data.get("video_id"), "")
    out.append(data)
print(json.dumps(out))
PYEOF
)

SYSTEM_PROMPT="$(cat prompts/digest-system.md)
$(cat context/project-briefs.md)"

model="${CLAUDE_MODEL:-sonnet}"
max_budget="${CLAUDE_MAX_BUDGET_USD:-1.50}"

user_prompt="Write the digest for category \"$CATEGORY_SLUG\". The summaries JSON array follows (each has title, tldr, key_insights, watch_priority, upgrades_for, url). Output ONLY the markdown digest — no preamble, no fences.

$enriched"

echo "$user_prompt" | claude -p \
  --model "$model" \
  --max-budget-usd "$max_budget" \
  --fallback-model haiku \
  --append-system-prompt "$SYSTEM_PROMPT" \
  > "$out.tmp" 2>"logs/digest-${CATEGORY_SLUG}.err"
rc=$?

if [[ $rc -ne 0 || ! -s "$out.tmp" ]]; then
  echo "  FAIL (rc=$rc). see logs/digest-${CATEGORY_SLUG}.err" >&2
  rm -f "$out.tmp"
  exit $rc
fi

# Strip leading/trailing code fences if claude wrapped output
if head -1 "$out.tmp" | grep -q '^```'; then
  sed -e '1{/^```/d}' -e '${/^```$/d}' "$out.tmp" > "$out"
  rm -f "$out.tmp"
else
  mv "$out.tmp" "$out"
fi

printf '\033[32m✓ Wrote %s\033[0m\n' "$out"
