# yt-wl-pipeline

Converts Jonathon's YouTube Watch Later list into transcripts + ranked "watch this now" digests + concrete upgrade suggestions for his 4 active projects (FlowCapture V2, Ars Contexta vault, Command Center, Tradesman Voice AI).

## Quickstart

```bash
# Stage 0 — scaffold + live pull (requires Chrome to be quit briefly)
bash scripts/doctor.sh              # preflight checks
bash scripts/build_context.sh       # compile project-briefs.md from MEMORY.md
bash scripts/sync_watch_later.sh    # authenticated live WL via Chrome cookies
python3 scripts/merge_seed.py \
  --live urls.live.tsv \
  --seed ~/Desktop/Active-Projects/youtube-watch-later.md \
  --output urls.tsv

# Stage 1 — MVP on AI/Claude Code category
bash scripts/fetch_transcripts.sh --filter-category "AI / Claude Code" urls.tsv
python3 scripts/clean_vtt.py transcripts/ai-claude-code/
bash scripts/summarize.sh --filter-category "AI / Claude Code" urls.tsv
bash scripts/synthesize_digest.sh ai-claude-code
open digests/DIGEST-ai-claude-code.md

# Stage 2 — rest of the live list
bash scripts/auto_categorize.sh urls.tsv
make all
```

## Requirements

- `yt-dlp` >= 2026.03.17 (`brew install yt-dlp`)
- `claude` CLI (Claude Code)
- `python3`, `jq`, `gh`
- Chrome logged into the right YouTube account

## Troubleshooting

**"Could not copy Chrome cookie database"** — quit Chrome completely (Cmd+Q), then re-run. Alternative: `--browser safari` if you use Safari for YouTube.

**"No captions available"** — some videos (short clips, music) have no auto-captions. Logged to `transcripts/<category>/_MISSING.txt` and skipped. No Whisper fallback in v1.

**YouTube 429 (rate limit)** — baked-in sleeps should prevent this. If hit, wait 30 min and re-run — the pipeline is idempotent.

## Files

- `urls.tsv` — canonical URL list (category | id | title | uploader | url)
- `transcripts/<category>/<id>.txt` — cleaned transcripts
- `summaries/<category>/<id>.{json,md}` — per-video structured summaries
- `digests/DIGEST-<category>.md` — cross-video synthesis + upgrade suggestions
- `manifest.json` — idempotency ledger

## Non-goals (v1)

- No Whisper / audio fallback
- No YouTube Data API
- No translation (English auto-subs only)
- No custom UI — digests are markdown
