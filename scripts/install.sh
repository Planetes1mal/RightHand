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
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

if [[ ! -d "$source_app" ]]; then
  echo "找不到 $source_app，先运行 scripts/build.sh" >&2
  exit 1
fi

# 停掉旧版本。后台服务和扩展会在下次用到时由系统按新版本重新拉起
pkill -x RightHand || true
pkill -x RightHandAgent || true
pkill -x RightHandFinder || true

mkdir -p "$HOME/Applications"
rm -rf "$installed_app"
ditto "$source_app" "$installed_app"

# 只登记 ~/Applications 里这一份
"$lsregister" -u "$source_app" >/dev/null 2>&1 || true
"$lsregister" -f "$installed_app"
pluginkit -a "$installed_app/Contents/PlugIns/RightHandFinder.appex"

echo "已安装到 $installed_app"
