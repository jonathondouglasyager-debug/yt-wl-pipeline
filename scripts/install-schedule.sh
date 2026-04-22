#!/usr/bin/env bash
# Install a launchd agent that runs `make all` weekly (Monday 7am).
# Opt-in; not installed by default.

set -eu

PIPELINE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLIST="$HOME/Library/LaunchAgents/com.yager.ytwl.plist"

cat > "$PLIST" <<PLIST_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.yager.ytwl</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>-c</string>
    <string>cd "$PIPELINE_DIR" && /usr/bin/make sync merge all &gt;&gt; ytwl.log 2&gt;&amp;1</string>
  </array>
  <key>StartCalendarInterval</key>
  <dict>
    <key>Weekday</key><integer>1</integer>
    <key>Hour</key><integer>7</integer>
    <key>Minute</key><integer>0</integer>
  </dict>
  <key>StandardOutPath</key>
  <string>$PIPELINE_DIR/ytwl.log</string>
  <key>StandardErrorPath</key>
  <string>$PIPELINE_DIR/ytwl.log</string>
</dict>
</plist>
PLIST_EOF

launchctl unload "$PLIST" 2>/dev/null || true
launchctl load "$PLIST"

echo "✓ Installed $PLIST"
echo "Runs Monday 7am. Logs to $PIPELINE_DIR/ytwl.log"
echo "Uninstall: launchctl unload \"$PLIST\" && rm \"$PLIST\""
