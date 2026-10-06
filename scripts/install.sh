#!/bin/zsh
# 把构建好的 RightHand.app 安装到 ~/Applications，并向系统登记访达扩展。
# 用法：scripts/install.sh [Debug|Release]
#
# 开发时统一从 ~/Applications 运行，不要和 Xcode 里的 ⌘R 混用：
# 两份 RightHand.app 都被系统登记的话，访达可能加载到旧的那份扩展。
set -euo pipefail
cd "${0:A:h}/.."

configuration="${1:-Debug}"
source_app="build/DerivedData.noindex/Build/Products/$configuration/RightHand.app"
installed_app="$HOME/Applications/RightHand.app"
source_extension="$source_app/Contents/PlugIns/RightHandFinder.appex"
installed_extension="$installed_app/Contents/PlugIns/RightHandFinder.appex"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

unregister_app() {
  local unregister_output
  if ! unregister_output=$("$lsregister" -u "$1" 2>&1); then
    # App 未登记时无需注销；其他失败要保留错误并停止安装。
    if [[ "$unregister_output" != *'-10814'* ]]; then
      print -u2 -- "注销 App 登记失败：$unregister_output"
      return 1
    fi
  fi
}

if [[ ! -d "$source_app" ]]; then
  echo "找不到 $source_app，先运行 scripts/build.sh" >&2
  exit 1
fi

# 替换包期间先停用扩展，避免 Finder 在旧包尚未删除时把被终止的扩展重新拉起。
# 保存用户原有的启用状态，安装失败时也恢复该状态。
extension_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$source_extension/Contents/Info.plist")
if [[ -d "$installed_extension" ]]; then
  election_state=$(pluginkit -m -A -D -v -i "$extension_id")
  previous_election=default
  if [[ "$election_state" == +* ]]; then
    previous_election=use
  elif [[ "$election_state" == -* ]]; then
    previous_election=ignore
  fi
  trap 'pluginkit -e "$previous_election" -i "$extension_id"' EXIT
  pluginkit -e ignore -i "$extension_id"
  if [[ "$election_state" == *"${installed_extension:A}"* ]]; then
    pluginkit -r "$installed_extension"
  fi
  unregister_app "$installed_app"
fi

# 停掉旧版本。扩展停用期间不会被 Finder 重新拉起。
pkill -x RightHand || true
pkill -x RightHandAgent || true
pkill -x RightHandFinder || true

mkdir -p "$HOME/Applications"
rm -rf "$installed_app"
ditto "$source_app" "$installed_app"

# 只登记 ~/Applications 里这一份
registered_extensions=$(pluginkit -m -A -D -v -i "$extension_id")
if [[ "$registered_extensions" == *"${source_extension:A}"* ]]; then
  pluginkit -r "$source_extension"
fi
unregister_app "$source_app"
"$lsregister" -f "$installed_app"
pluginkit -a "$installed_extension"
if [[ -n "${previous_election:-}" ]]; then
  pluginkit -e "$previous_election" -i "$extension_id"
  trap - EXIT
fi

echo "已安装到 $installed_app"
