#!/usr/bin/env node
// Thin wrapper over the scripts/ so you can run `ytwl sync`, `ytwl fetch`, etc.
// Not a clever CLI — each subcommand literally shells out.

import { spawnSync } from "node:child_process";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(__dirname, "..");

const HELP = `
ytwl — YouTube Watch Later → ranked upgrade report pipeline

Usage:
  ytwl doctor                         preflight checks
  ytwl sync [--browser chrome|safari] pull live Watch Later
  ytwl merge                          merge live + seed → urls.tsv
  ytwl categorize                     auto-categorize uncategorized rows
  ytwl fetch [--filter-category C]    download auto-captions via yt-dlp
  ytwl clean                          convert .vtt → .txt
  ytwl summarize [--filter-category C] produce per-video structured summaries
  ytwl digest <category-slug>         synthesize one category digest
  ytwl manifest                       refresh manifest.json
  ytwl all                            end-to-end for every category
  ytwl help                           this

Stages 0–1 flow (one-time setup on a new machine):
  ytwl doctor && ytwl sync && ytwl merge && ytwl categorize
  ytwl fetch && ytwl clean && ytwl summarize
  for c in summaries/*; do ytwl digest "$(basename "$c")"; done
`.trim();

function sh(bin, args = []) {
  const res = spawnSync(bin, args, { cwd: ROOT, stdio: "inherit" });
  process.exit(res.status ?? 1);
}

function py(script, args = []) { sh("python3", [resolve(ROOT, "scripts", script), ...args]); }
function bashScript(script, args = []) { sh("bash", [resolve(ROOT, "scripts", script), ...args]); }

const [cmd, ...rest] = process.argv.slice(2);
switch (cmd) {
  case "doctor":     bashScript("doctor.sh"); break;
  case "sync":       bashScript("sync_watch_later.sh", rest); break;
  case "merge":      py("merge_seed.py", [
                        "--live", "urls.live.tsv",
                        "--seed", `${process.env.HOME}/Desktop/Active-Projects/youtube-watch-later.md`,
                        "--output", "urls.tsv"
                      ]); break;
  case "categorize": py("auto_categorize.py", rest); break;
  case "fetch":      bashScript("fetch_transcripts.sh", [...rest, "urls.tsv"]); break;
  case "clean":      py("clean_vtt.py", ["transcripts/"]); break;
  case "summarize":  bashScript("summarize.sh", [...rest, "urls.tsv"]); break;
  case "digest":     bashScript("synthesize_digest.sh", rest); break;
  case "manifest":   py("update_manifest.py"); break;
  case "all":        sh("make", ["all"]); break;
  case "help":
  case "--help":
  case "-h":
  case undefined:
    console.log(HELP); process.exit(0);
  default:
    console.error(`unknown command: ${cmd}\n\n${HELP}`);
    process.exit(1);
}
