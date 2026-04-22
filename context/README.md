# context/

This directory holds `project-briefs.md` — the per-project context that gets injected into every summarization call so Claude can suggest concrete upgrades grounded in YOUR projects.

## Generate it

```bash
bash scripts/build_context.sh
```

By default this concatenates MEMORY.md fragments from `~/.claude/projects/.../memory/` for these projects:
- FlowCapture V2
- Ars Contexta vault
- Command Center dashboard
- Tradesman Voice AI

## For your own projects

Edit `scripts/build_context.sh` and change the `pair` loop to point at your own brief files. Any plain-text file that describes what a project is, its stack, and its current goals will work. Keep total size under ~20KB to avoid bloating every summary call.

`project-briefs.md` is gitignored — it's personal context about your work.
