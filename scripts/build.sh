#!/bin/zsh
# 构建 RightHand。用法：scripts/build.sh [Debug|Release]
#
# 产物在 build/DerivedData.noindex/Build/Products/<配置>/RightHand.app。
# .noindex 避免 Spotlight 索引，但构建仍可能登记扩展，结束时要明确撤销构建副本的登记。
set -euo pipefail
cd "${0:A:h}/.."

configuration="${1:-Debug}"

if [[ ! -f Config/Local.xcconfig ]]; then
  echo "缺少 Config/Local.xcconfig（里面要填 Team ID），参考 Config/Local.xcconfig.example" >&2
  exit 1
fi

# 构建会登记同 Bundle ID 的副本；撤销副本时，系统也可能结束正在运行的安装版。
# 只重载原来已启用的安装版，并在构建或重载失败时恢复启用状态。
installed_extension="$HOME/Applications/RightHand.app/Contents/PlugIns/RightHandFinder.appex"
reload_installed_extension=false
if [[ -d "$installed_extension" ]]; then
  installed_extension_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$installed_extension/Contents/Info.plist")
  election_state=$(pluginkit -m -A -D -v -i "$installed_extension_id")
  if [[ "$election_state" == +* ]]; then
    reload_installed_extension=true
    trap 'pluginkit -e use -i "$installed_extension_id"' EXIT
  fi
fi

# 最后两个设置：scheme 自动生成的测试计划默认开着代码覆盖率，优先级比 xcconfig 高，
# 不在命令行上关掉的话，普通构建也会带插桩，进程退出时往当前目录写 default.profraw。
xcodebuild \
  -project RightHand.xcodeproj \
  -scheme RightHand \
  -configuration "$configuration" \
  -destination "platform=macOS,arch=$(uname -m)" \
  -derivedDataPath build/DerivedData.noindex \
  -allowProvisioningUpdates \
  -allowProvisioningDeviceRegistration \
  -quiet \
  build \
  ENABLE_CODE_COVERAGE=NO \
  CLANG_COVERAGE_MAPPING=NO

built_app="build/DerivedData.noindex/Build/Products/$configuration/RightHand.app"
built_extension="$built_app/Contents/PlugIns/RightHandFinder.appex"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
# 运行版本只有 ~/Applications 里的那一份；不能只注销 App 而留下 PlugInKit 的扩展记录。
extension_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$built_extension/Contents/Info.plist")
registered_extensions=$(pluginkit -m -A -D -v -i "$extension_id")
if [[ "$registered_extensions" == *"${built_extension:A}"* ]]; then
  pluginkit -r "$built_extension"
fi
if ! unregister_output=$("$lsregister" -u "$built_app" 2>&1); then
  # 增量构建可能没有登记 App；-10814 是 kLSApplicationNotFoundErr。
  if [[ "$unregister_output" != *'-10814'* ]]; then
    print -u2 -- "注销构建副本失败：$unregister_output"
    exit 1
  fi
fi

if [[ "$reload_installed_extension" == true ]]; then
  pluginkit -e ignore -i "$installed_extension_id"
  sleep 2
  pluginkit -e use -i "$installed_extension_id"
  trap - EXIT
fi

echo "构建完成：$built_app"
