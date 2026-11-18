#!/bin/zsh
set -euo pipefail

installed_app="$HOME/Applications/RightHand.app"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

if [[ ! -d "$installed_app" ]]; then
  echo "没有找到 $installed_app"
  exit 0
fi

"$installed_app/Contents/MacOS/RightHand" --unregister-agent || true
pluginkit -r "$installed_app/Contents/PlugIns/RightHandFinder.appex" || true
pkill -x RightHand || true
pkill -x RightHandAgent || true
pkill -x RightHandFinder || true
"$lsregister" -u "$installed_app" >/dev/null 2>&1 || true
rm -rf "$installed_app"

echo "已卸载"
