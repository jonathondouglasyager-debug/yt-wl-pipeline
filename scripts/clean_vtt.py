#!/usr/bin/env python3
"""
Convert .vtt caption files to clean .txt by:
1. Stripping WEBVTT header and metadata blocks
2. Removing cue timestamps
3. Stripping inline tags like <c>, <00:00:00.000>
4. De-duplicating YouTube's rolling-cue repeats
   (each phrase emitted 2-3x across overlapping cues)

Usage:
    clean_vtt.py <directory>

Writes <id>.txt next to each <id>.*.vtt and deletes the .vtt when done.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path


TIMESTAMP_RE = re.compile(r"^\d{2}:\d{2}:\d{2}\.\d{3}\s*-->")
INLINE_TAG_RE = re.compile(r"<[^>]+>")


def clean_vtt_text(vtt: str) -> str:
    lines: list[str] = []
    skip_block = False

    for raw in vtt.splitlines():
        line = raw.rstrip("\r\n")

        # Skip metadata header/blocks
        if line.startswith("WEBVTT") or line.startswith("Kind:") or line.startswith("Language:") or line.startswith("NOTE"):
            continue
        if line.startswith("STYLE") or line.startswith("REGION"):
            skip_block = True
            continue
        if skip_block:
            if line == "":
                skip_block = False
            continue

        # Cue timestamp line
        if TIMESTAMP_RE.match(line):
            continue

        # Inline tag stripping
        stripped = INLINE_TAG_RE.sub("", line).strip()

        if not stripped:
            continue

        lines.append(stripped)

    # Deduplicate rolling-cue repeats.
    # Strategy: collapse consecutive identical lines, then for lines where line[i] is
    # a prefix of line[i+1], drop line[i] (the rolling-cue artifact).
    deduped: list[str] = []
    for current in lines:
        if deduped and deduped[-1] == current:
            continue
        if deduped and len(current) > len(deduped[-1]) and current.startswith(deduped[-1]):
            deduped[-1] = current
            continue
        if deduped and len(current) < len(deduped[-1]) and deduped[-1].startswith(current):
            continue
        deduped.append(current)

    # Final pass: collapse back into paragraphs (heuristic — join short lines with spaces)
    paragraph_lines: list[str] = []
    buf: list[str] = []
    for line in deduped:
        buf.append(line)
        if line.endswith((".", "!", "?")) and sum(len(x) for x in buf) > 80:
            paragraph_lines.append(" ".join(buf))
            buf = []
    if buf:
        paragraph_lines.append(" ".join(buf))

    return "\n\n".join(paragraph_lines).strip() + "\n"


def process_directory(root: Path) -> tuple[int, int]:
    """
    Recurse into `root`, converting every .vtt file to .txt.
    Returns (converted_count, error_count).
    """
    converted = 0
    errors = 0
    vtt_paths = sorted(root.rglob("*.vtt"))
    if not vtt_paths:
        print(f"No .vtt files under {root}")
        return (0, 0)

    for vtt_path in vtt_paths:
        # Filename looks like <id>.en.vtt or <id>.en-US.vtt
        video_id = vtt_path.stem.split(".")[0]
        out_path = vtt_path.with_name(f"{video_id}.txt")

        try:
            text = vtt_path.read_text(encoding="utf-8", errors="replace")
            cleaned = clean_vtt_text(text)
            if len(cleaned.strip()) < 30:
                print(f"  WARN too-short {vtt_path.name} ({len(cleaned)} chars)")
            out_path.write_text(cleaned, encoding="utf-8")
            vtt_path.unlink()
            converted += 1
        except Exception as e:
            print(f"  ERROR {vtt_path.name}: {e}", file=sys.stderr)
            errors += 1

    return (converted, errors)


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2

    root = Path(sys.argv[1]).resolve()
    if not root.exists():
        print(f"ERROR: {root} does not exist", file=sys.stderr)
        return 1

    converted, errors = process_directory(root)
    print(f"✓ Converted {converted} .vtt → .txt  (errors: {errors})")
    return 0 if errors == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
