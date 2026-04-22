#!/usr/bin/env python3
"""
Manually move a video to a different category.
Usage: recategorize.py <video_id> <new_category>

Moves transcripts/<old-slug>/<id>.txt and summaries/<old-slug>/<id>.{json,md}
to the new category's dir. Rewrites urls.tsv entry.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path


PIPELINE_DIR = Path(__file__).resolve().parent.parent


def slugify(s: str) -> str:
    return re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    vid = sys.argv[1]
    new_cat = sys.argv[2]
    new_slug = slugify(new_cat)

    urls = PIPELINE_DIR / "urls.tsv"
    lines = urls.read_text(encoding="utf-8").splitlines()
    header, rows = lines[0], lines[1:]

    old_cat = None
    updated_rows: list[str] = []
    for row in rows:
        parts = row.split("\t")
        if parts[1] == vid:
            old_cat = parts[0]
            parts[0] = new_cat
        updated_rows.append("\t".join(parts))

    if old_cat is None:
        print(f"video_id {vid} not found in urls.tsv", file=sys.stderr)
        return 1

    urls.write_text("\n".join([header, *updated_rows]) + "\n", encoding="utf-8")

    old_slug = slugify(old_cat)
    for stream in ("transcripts", "summaries"):
        old_dir = PIPELINE_DIR / stream / old_slug
        new_dir = PIPELINE_DIR / stream / new_slug
        new_dir.mkdir(parents=True, exist_ok=True)
        for pattern in (f"{vid}.txt", f"{vid}.json", f"{vid}.md"):
            src = old_dir / pattern
            if src.exists():
                dst = new_dir / pattern
                src.rename(dst)
                print(f"  moved {src.relative_to(PIPELINE_DIR)} → {dst.relative_to(PIPELINE_DIR)}")

    print(f"✓ {vid}: {old_cat} → {new_cat}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
