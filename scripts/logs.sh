#!/bin/zsh
# 实时查看设置 App、访达扩展、后台服务三个进程的日志。用法：scripts/logs.sh
#
# 三个进程的日志 subsystem 都是主 App 的 Bundle ID，从已安装的 App 里读出来。
set -euo pipefail

installed_app="$HOME/Applications/RightHand.app"
subsystem=$(/usr/libexec/PlistBuddy -c "Print :RHAppBundleID" "$installed_app/Contents/Info.plist" 2>/dev/null || echo "com.royh.RightHand")

exec log stream --level debug --style compact --predicate "subsystem == \"$subsystem\""
