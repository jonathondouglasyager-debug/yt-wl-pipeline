#!/usr/bin/env python3
"""
Batch-categorize all rows in urls.tsv where category=="uncategorized".
Sends all titles in ONE claude -p call for cost efficiency, then rewrites urls.tsv.

Usage: auto_categorize.py [urls.tsv]
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

PIPELINE_DIR = Path(__file__).resolve().parent.parent

CATEGORIES = [
    "AI / Claude Code / Dev Tools",
    "Business / Money / Income",
    "NotebookLM / Gemini / Google AI",
    "Productivity / Knowledge / Tools",
    "Finance / Investing",
    "Tech / AI General",
    "Faith / Spirituality / Self-Improvement",
    "DIY / Survival / Maker",
    "Health",
    "Politics / News",
    "Misc",
]

BATCH_SCHEMA = {
    "type": "object",
    "required": ["assignments"],
    "additionalProperties": False,
    "properties": {
        "assignments": {
            "type": "array",
            "items": {
                "type": "object",
                "required": ["video_id", "category"],
                "additionalProperties": False,
                "properties": {
                    "video_id": {"type": "string"},
                    "category": {"type": "string", "enum": CATEGORIES},
                },
            },
        }
    },
}


def main() -> int:
    urls_tsv = Path(sys.argv[1]) if len(sys.argv) > 1 else PIPELINE_DIR / "urls.tsv"
    if not urls_tsv.exists():
        print(f"ERROR: {urls_tsv} not found", file=sys.stderr)
        return 1

    lines = urls_tsv.read_text(encoding="utf-8").splitlines()
    header = lines[0]
    rows = [ln.split("\t") for ln in lines[1:] if ln.strip()]

    uncat = [r for r in rows if r[0] == "uncategorized"]
    if not uncat:
        print("No uncategorized rows. Nothing to do.")
        return 0

    print(f"Auto-categorizing {len(uncat)} videos in a single batched call...")

    batch_payload = [{"video_id": r[1], "title": r[2], "uploader": r[3]} for r in uncat]

    categories_list = "\n".join(f"- {c}" for c in CATEGORIES)
    user_prompt = (
        "Assign each video to EXACTLY ONE category from the taxonomy. "
        "Output ONLY JSON matching the schema: a single object with an `assignments` "
        "array, one entry per video.\n\n"
        f"Taxonomy:\n{categories_list}\n\n"
        f"Videos (JSON):\n{json.dumps(batch_payload)}"
    )

    system_prompt = (PIPELINE_DIR / "prompts" / "auto-categorize-system.md").read_text(encoding="utf-8")

    cmd = [
        "claude", "-p",
        "--model", "sonnet",
        "--max-budget-usd", "2.00",
        "--fallback-model", "haiku",
        "--output-format", "json",
        "--append-system-prompt", system_prompt,
        "--json-schema", json.dumps(BATCH_SCHEMA),
    ]

    try:
        result = subprocess.run(
            cmd,
            input=user_prompt,
            capture_output=True,
            text=True,
            check=True,
            timeout=900,
        )
    except subprocess.CalledProcessError as e:
        print(f"ERROR: claude CLI returned {e.returncode}", file=sys.stderr)
        print(f"stderr: {e.stderr[:1000]}", file=sys.stderr)
        return 2

    events = json.loads(result.stdout)
    structured = events[-1].get("structured_output") or {}
    assignments = structured.get("assignments", [])
    if not assignments:
        print("ERROR: no assignments returned", file=sys.stderr)
        Path(PIPELINE_DIR / "_categorize_raw.json").write_text(result.stdout, encoding="utf-8")
        return 3

    mapping = {a["video_id"]: a["category"] for a in assignments}
    print(f"  got {len(mapping)} assignments")

    updated = 0
    for r in rows:
        if r[0] == "uncategorized" and r[1] in mapping:
            r[0] = mapping[r[1]]
            updated += 1

    out_lines = [header] + ["\t".join(r) for r in rows]
    urls_tsv.write_text("\n".join(out_lines) + "\n", encoding="utf-8")

    # Report category distribution
    dist: dict[str, int] = {}
    for r in rows:
        dist[r[0]] = dist.get(r[0], 0) + 1

    print(f"✓ Updated {updated} rows in {urls_tsv}")
    print("=== Updated category distribution ===")
    for cat, n in sorted(dist.items(), key=lambda x: -x[1]):
        print(f"  {n:>4}  {cat}")

    still_uncat = dist.get("uncategorized", 0)
    if still_uncat:
        print(f"\nWARN: {still_uncat} rows still uncategorized. Re-run or inspect urls.tsv.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
