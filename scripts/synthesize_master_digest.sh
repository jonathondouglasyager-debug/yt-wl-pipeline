#!/usr/bin/env bash
# Take every digests/DIGEST-*.md and produce digests/MASTER-DIGEST.md — a
# single top-level report answering "what's in my Watch Later and what should I
# do about it, across all categories?"
#
# Usage: synthesize_master_digest.sh

set -u

PIPELINE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PIPELINE_DIR"

shopt -s nullglob
digests=( digests/DIGEST-*.md )
if [[ ${#digests[@]} -eq 0 ]]; then
  echo "no category digests in digests/" >&2
  exit 1
fi

echo "[master-digest] rolling up ${#digests[@]} category digests"

# Build system prompt
SYSTEM_PROMPT="$(cat prompts/digest-system.md)
$(cat context/project-briefs.md)

## Master digest role

You are writing the TOP-LEVEL digest that cross-cuts every category digest below. The goal: one scannable document that tells Jonathon, across his ENTIRE Watch Later queue, what he should do next — and what patterns show up across unrelated categories."

# Aggregate: concat every digest with a clear separator
aggregate=""
for d in "${digests[@]}"; do
  cat_slug=$(basename "$d" .md | sed 's/^DIGEST-//')
  aggregate+="
====== CATEGORY: $cat_slug ======

$(cat "$d")
"
done

user_prompt="Below are ${#digests[@]} per-category digests, each with its own Top 5 WATCH, upgrade suggestions for FlowCapture V2 / Ars Contexta / Command Center / Tradesman Voice AI, and signal assessment.

Produce MASTER-DIGEST.md with EXACTLY these H2 sections:

## Executive summary
One paragraph (≤150 words). What's in the queue, what's the highest-leverage action, what's the noise.

## Top 10 videos to actually watch (across all categories)
Ranked. Format: \`[Title](url)\` — why this one, which category, which project it upgrades.

## The five things that matter most
Cross-video, cross-category themes that came up multiple times. Each a 1-sentence distillation + where it appeared.

## Consolidated upgrade roadmap — FlowCapture V2
## Consolidated upgrade roadmap — Ars Contexta vault
## Consolidated upgrade roadmap — Command Center
## Consolidated upgrade roadmap — Tradesman Voice AI
For each project: the top 5-7 concrete upgrades, ranked by how many videos reinforced them × specificity × relevance score. Checklist format.

## Categories at a glance
One line per category: total videos, watch count, skim count, skip count, one-sentence judgment of its value.

## Signal hygiene
Channels/creators Jonathon should unsubscribe from (low signal to him specifically) vs. creators he should subscribe to more (high signal, repeat hits).

Keep ALL of this under 3 pages when printed. Jonathon has limited bandwidth — density and specificity win over completeness.

=== CATEGORY DIGESTS ===
$aggregate"

out="digests/MASTER-DIGEST.md"
mkdir -p digests

echo "$user_prompt" | claude -p \
  --model sonnet \
  --max-budget-usd 4.00 \
  --fallback-model haiku \
  --disallowed-tools "Write,Edit,NotebookEdit,Bash" \
  --append-system-prompt "$SYSTEM_PROMPT

IMPORTANT OUTPUT RULE: Do NOT call any tools. Do NOT use the Write tool. Output the markdown digest directly as your text response. The caller will redirect your stdout to the target file." \
  > "$out.tmp" 2>"logs/master-digest.err"
rc=$?

if [[ $rc -ne 0 || ! -s "$out.tmp" ]]; then
  echo "  FAIL (rc=$rc). see logs/master-digest.err" >&2
  rm -f "$out.tmp"
  exit $rc
fi

if head -1 "$out.tmp" | grep -q '^```'; then
  sed -e '1{/^```/d}' -e '${/^```$/d}' "$out.tmp" > "$out"
  rm -f "$out.tmp"
else
  mv "$out.tmp" "$out"
fi

printf '\033[32m✓ Wrote %s\033[0m\n' "$out"
