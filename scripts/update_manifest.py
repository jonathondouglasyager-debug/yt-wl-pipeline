#!/usr/bin/env python3
"""
Update manifest.json with the current state of urls.tsv + transcripts/ + summaries/.
Called at the end of each stage. Primary use: Stage 5 (scheduled refresh) to
detect new videos for incremental runs.
"""

from __future__ import annotations

import hashlib
import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path


PIPELINE_DIR = Path(__file__).resolve().parent.parent
MANIFEST_PATH = PIPELINE_DIR / "manifest.json"


def slugify(s: str) -> str:
    return re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")


def sha256_file(p: Path) -> str:
    if not p.exists():
        return ""
    h = hashlib.sha256()
    with p.open("rb") as f:
        for chunk in iter(lambda: f.read(8192), b""):
            h.update(chunk)
    return h.hexdigest()[:16]


def main() -> int:
    urls = PIPELINE_DIR / "urls.tsv"
    if not urls.exists():
        print("no urls.tsv", file=sys.stderr)
        return 1

    manifest = {
        "schema_version": 1,
        "created_at": None,
        "last_sync_at": datetime.now(timezone.utc).isoformat(),
        "entries": {},
    }
    if MANIFEST_PATH.exists():
        existing = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
        manifest["created_at"] = existing.get("created_at") or manifest["last_sync_at"]

    if manifest["created_at"] is None:
        manifest["created_at"] = manifest["last_sync_at"]

    with urls.open(encoding="utf-8") as f:
        next(f)  # header
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 5:
                continue
            cat, vid, title, uploader, url = parts
            slug = slugify(cat)
            transcript = PIPELINE_DIR / "transcripts" / slug / f"{vid}.txt"
            summary = PIPELINE_DIR / "summaries" / slug / f"{vid}.json"
            manifest["entries"][vid] = {
                "category": cat,
                "title": title,
                "url": url,
                "transcript_ok": transcript.exists(),
                "transcript_sha": sha256_file(transcript),
                "summary_ok": summary.exists(),
                "summary_sha": sha256_file(summary),
            }

    tmp = MANIFEST_PATH.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    tmp.replace(MANIFEST_PATH)
    print(f"✓ Updated manifest.json ({len(manifest['entries'])} entries)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
