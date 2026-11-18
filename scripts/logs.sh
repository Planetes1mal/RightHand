#!/bin/zsh
set -euo pipefail

installed_app="$HOME/Applications/RightHand.app"
subsystem=$(/usr/libexec/PlistBuddy -c "Print :RHAppBundleID" "$installed_app/Contents/Info.plist" 2>/dev/null || echo "io.github.planetes1mal.RightHand")

exec /usr/bin/log stream --level debug --style compact --predicate "subsystem == \"$subsystem\""
