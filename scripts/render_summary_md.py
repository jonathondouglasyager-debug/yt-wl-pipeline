#!/usr/bin/env python3
"""Render a summary JSON as a human-readable .md with YAML frontmatter."""

from __future__ import annotations

import json
import sys
from pathlib import Path


def render(summary: dict) -> str:
    fm_lines = [
        "---",
        f"video_id: {summary['video_id']}",
        f"title: {json.dumps(summary['title'])}",
        f"category: {json.dumps(summary['category'])}",
        f"watch_priority: {summary['watch_priority']}",
        "---",
        "",
        f"# {summary['title']}",
        "",
        f"**TL;DR** — {summary['tldr']}",
        "",
        f"**Priority:** {summary['watch_priority']} — {summary['priority_reason']}",
        "",
        "## Key insights",
        "",
    ]
    for insight in summary.get("key_insights", []):
        fm_lines.append(f"- {insight}")

    fm_lines += ["", "## Upgrades for active projects", ""]

    project_titles = {
        "flowcapture_v2": "FlowCapture V2",
        "ars_contexta": "Ars Contexta vault",
        "command_center": "Command Center",
        "tradesman_voice_ai": "Tradesman Voice AI",
    }
    for key, label in project_titles.items():
        u = summary.get("upgrades_for", {}).get(key, {})
        rel = u.get("relevance", 0)
        suggestion = u.get("suggestion", "")
        change = u.get("specific_change", "")
        fm_lines.append(f"### {label}  (relevance: {rel}/5)")
        fm_lines.append("")
        if rel == 0 or not suggestion:
            fm_lines.append("_Not relevant._")
        else:
            fm_lines.append(f"**Suggestion:** {suggestion}")
            fm_lines.append("")
            fm_lines.append(f"**Specific change:** {change}")
        fm_lines.append("")

    return "\n".join(fm_lines)


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    p = Path(sys.argv[1])
    data = json.loads(p.read_text(encoding="utf-8"))
    sys.stdout.write(render(data))
    return 0


if __name__ == "__main__":
    sys.exit(main())
