#!/usr/bin/env python3
"""
Fallback summarizer using the Anthropic SDK directly (vs the `claude` CLI).
Use when claude CLI is unavailable or quota-blocked.

Requires: pip install anthropic
Env: ANTHROPIC_API_KEY

Usage:
  summarize_api.py <urls.tsv> [--filter-category "AI / Claude Code"]
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path

try:
    import anthropic
except ImportError:
    print("pip install anthropic", file=sys.stderr)
    sys.exit(2)


PIPELINE_DIR = Path(__file__).resolve().parent.parent


def slugify(s: str) -> str:
    s = re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")
    return s


def load_prompt() -> str:
    sys_prompt = (PIPELINE_DIR / "prompts" / "summarize-system.md").read_text(encoding="utf-8")
    context = (PIPELINE_DIR / "context" / "project-briefs.md").read_text(encoding="utf-8")
    return f"{sys_prompt}\n\n{context}"


def load_schema() -> dict:
    return json.loads((PIPELINE_DIR / "schemas" / "video-summary.json").read_text(encoding="utf-8"))


def summarize_one(client: anthropic.Anthropic, row: dict, system_prompt: str, schema: dict, model: str) -> dict | None:
    category_slug = slugify(row["category"])
    transcript_path = PIPELINE_DIR / "transcripts" / category_slug / f"{row['video_id']}.txt"
    if not transcript_path.exists():
        return None

    transcript = transcript_path.read_text(encoding="utf-8")

    user = (
        "Produce a structured summary. Output ONLY JSON matching the schema.\n\n"
        f"video_id: {row['video_id']}\n"
        f"title: {row['title']}\n"
        f"uploader: {row['uploader']}\n"
        f"category_hint: {row['category']}\n\n"
        f"<transcript>\n{transcript}\n</transcript>"
    )

    resp = client.messages.create(
        model=model,
        max_tokens=2000,
        system=system_prompt,
        messages=[{"role": "user", "content": user}],
    )

    text = resp.content[0].text

    # Best-effort JSON extraction
    try:
        return json.loads(text)
    except json.JSONDecodeError:
        m = re.search(r"\{[\s\S]*\}", text)
        if m:
            return json.loads(m.group(0))
        raise


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("urls_tsv", nargs="?", default="urls.tsv")
    ap.add_argument("--filter-category", default="")
    ap.add_argument("--model", default="claude-sonnet-4-6")
    args = ap.parse_args()

    if not os.environ.get("ANTHROPIC_API_KEY"):
        print("ANTHROPIC_API_KEY not set — export it or use claude CLI instead", file=sys.stderr)
        return 2

    client = anthropic.Anthropic()
    system = load_prompt()
    schema = load_schema()

    urls_path = PIPELINE_DIR / args.urls_tsv
    ok = skipped = failed = 0

    with urls_path.open(encoding="utf-8") as f:
        next(f)  # header
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 5:
                continue
            cat, vid, title, uploader, url = parts
            if args.filter_category and cat != args.filter_category:
                continue

            category_slug = slugify(cat)
            out_dir = PIPELINE_DIR / "summaries" / category_slug
            out_dir.mkdir(parents=True, exist_ok=True)
            out = out_dir / f"{vid}.json"
            if out.exists():
                skipped += 1
                continue

            print(f"[api-summarize] {vid} {title}")
            try:
                data = summarize_one(client, {"category": cat, "video_id": vid, "title": title, "uploader": uploader}, system, schema, args.model)
                if data is None:
                    continue
                out.write_text(json.dumps(data, indent=2), encoding="utf-8")
                ok += 1
            except Exception as e:
                print(f"  FAIL: {e}", file=sys.stderr)
                failed += 1

    print(f"ok={ok} skipped={skipped} failed={failed}")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
