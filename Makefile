SHELL := /bin/bash
PIPELINE_DIR := $(shell pwd)

.PHONY: help doctor context sync merge stage1 all clean-transcripts clean

help:
	@echo "make doctor     — preflight checks"
	@echo "make context    — compile project-briefs.md from MEMORY.md"
	@echo "make sync       — pull live Watch Later (needs Chrome quit)"
	@echo "make merge      — merge live + seed into urls.tsv"
	@echo "make stage0     — doctor + context + sync + merge"
	@echo "make stage1     — AI/Claude Code category end-to-end"
	@echo "make all        — fetch + summarize + digest all categories"
	@echo "make clean-transcripts — remove transcripts/ (re-runnable)"

doctor:
	bash scripts/doctor.sh

context:
	bash scripts/build_context.sh

sync:
	bash scripts/sync_watch_later.sh

merge:
	python3 scripts/merge_seed.py \
	  --live urls.live.tsv \
	  --seed $(HOME)/Desktop/Active-Projects/youtube-watch-later.md \
	  --output urls.tsv

stage0: doctor context sync merge

stage1:
	bash scripts/fetch_transcripts.sh --filter-category "AI / Claude Code" urls.tsv
	python3 scripts/clean_vtt.py transcripts/ai-claude-code/
	bash scripts/summarize.sh --filter-category "AI / Claude Code" urls.tsv
	bash scripts/synthesize_digest.sh ai-claude-code
	@echo ""
	@echo "=== Stage 1 complete. Review: open digests/DIGEST-ai-claude-code.md ==="

all:
	bash scripts/auto_categorize.sh urls.tsv
	bash scripts/fetch_transcripts.sh urls.tsv
	python3 scripts/clean_vtt.py transcripts/
	bash scripts/summarize.sh urls.tsv
	@for cat_dir in summaries/*/; do \
	  cat_name=$$(basename $$cat_dir); \
	  bash scripts/synthesize_digest.sh $$cat_name; \
	done

clean-transcripts:
	rm -rf transcripts/

clean:
	rm -rf transcripts/ summaries/ digests/ graph-out/ urls.tsv urls.live.tsv
	echo '{"schema_version": 1, "created_at": null, "last_sync_at": null, "entries": {}}' > manifest.json
