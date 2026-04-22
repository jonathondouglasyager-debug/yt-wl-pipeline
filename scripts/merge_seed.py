#!/usr/bin/env python3
"""
Merge live Watch Later URLs (urls.live.tsv) with the manual export seed
(~/Desktop/Active-Projects/youtube-watch-later.md) so hand-categorized videos
keep their category.

Output: urls.tsv with columns: category | video_id | title | uploader | url

Rules:
- Video in both live + seed → use seed's category
- Live only (new) → category="uncategorized"
- Seed only (user removed from WL) → dropped
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path
from urllib.parse import urlparse, parse_qs


YT_ID_RE = re.compile(r"(?:v=|youtu\.be/|/watch\?v=)([A-Za-z0-9_-]{11})")


def extract_video_id(url_or_text: str) -> str | None:
    m = YT_ID_RE.search(url_or_text)
    return m.group(1) if m else None


def parse_seed(seed_path: Path) -> dict[str, str]:
    """
    Parse manual-export .md. Returns {video_id: category}.
    Category = most recent "## Heading" above the link.
    """
    if not seed_path.exists():
        print(f"WARN: seed {seed_path} not found — proceeding with all-uncategorized", file=sys.stderr)
        return {}

    result: dict[str, str] = {}
    current_category = "Misc"
    for raw_line in seed_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if line.startswith("## "):
            header = line[3:].strip()
            header = re.sub(r"\s*\(\d+\s+videos?\)\s*$", "", header)
            current_category = header
            continue
        if line.startswith("- ["):
            vid = extract_video_id(line)
            if vid:
                result[vid] = current_category
    return result


def parse_live(live_path: Path) -> list[dict[str, str]]:
    """
    Parse urls.live.tsv — lines of id|title|uploader|webpage_url.
    """
    rows: list[dict[str, str]] = []
    if not live_path.exists():
        print(f"ERROR: live file {live_path} not found. Run sync_watch_later.sh first.", file=sys.stderr)
        sys.exit(1)

    for raw_line in live_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.rstrip("\n")
        if not line:
            continue
        parts = line.split("|", 3)
        if len(parts) < 4:
            print(f"WARN: malformed live line skipped: {line[:80]!r}", file=sys.stderr)
            continue
        vid, title, uploader, url = parts
        rows.append({
            "video_id": vid,
            "title": title,
            "uploader": uploader,
            "url": url,
        })
    return rows


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--live", type=Path, required=True, help="urls.live.tsv from sync_watch_later.sh")
    ap.add_argument("--seed", type=Path, required=True, help="manual export .md for category seeding")
    ap.add_argument("--output", type=Path, required=True, help="canonical urls.tsv")
    args = ap.parse_args()

    seed = parse_seed(args.seed)
    live = parse_live(args.live)

    # Build output rows
    out_lines = ["category\tvideo_id\ttitle\tuploader\turl"]
    inherited = 0
    uncategorized = 0

    seen: set[str] = set()
    for row in live:
        vid = row["video_id"]
        if vid in seen:
            continue
        seen.add(vid)
        category = seed.get(vid, "uncategorized")
        if category == "uncategorized":
            uncategorized += 1
        else:
            inherited += 1
        # Sanitize tabs in title (rare but possible)
        title_safe = row["title"].replace("\t", " ")
        uploader_safe = row["uploader"].replace("\t", " ")
        out_lines.append(f"{category}\t{vid}\t{title_safe}\t{uploader_safe}\t{row['url']}")

    args.output.write_text("\n".join(out_lines) + "\n", encoding="utf-8")

    dropped_from_seed = sum(1 for vid in seed if vid not in seen)

    print(f"✓ Wrote {args.output} ({len(live)} rows)")
    print(f"  - Inherited category from seed: {inherited}")
    print(f"  - Uncategorized (new or not in seed): {uncategorized}")
    print(f"  - Dropped from seed (no longer in live WL): {dropped_from_seed}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
