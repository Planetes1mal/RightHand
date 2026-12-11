#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."

configuration="${1:-Debug}"

if [[ ! -f Config/Local.xcconfig ]]; then
  echo "缺少 Config/Local.xcconfig（里面要填 Team ID），参考 Config/Local.xcconfig.example" >&2
  exit 1
fi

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
extension_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$built_extension/Contents/Info.plist")
registered_extensions=$(pluginkit -m -A -D -v -i "$extension_id")
if [[ "$registered_extensions" == *"${built_extension:A}"* ]]; then
  pluginkit -r "$built_extension"
fi
for build_copy in "$built_app" "$built_app/Contents/Library/LoginItems/RightHandAgent.app" "${built_app:h}/RightHandAgent.app"; do
  if ! unregister_output=$("$lsregister" -u "$build_copy" 2>&1); then
    if [[ "$unregister_output" != *'-10814'* ]]; then
      print -u2 -- "注销构建副本失败：$build_copy $unregister_output"
      exit 1
    fi
  fi
done

if [[ "$reload_installed_extension" == true ]]; then
  pluginkit -e ignore -i "$installed_extension_id"
  sleep 2
  pluginkit -e use -i "$installed_extension_id"
  trap - EXIT
fi

echo "构建完成：$built_app"
