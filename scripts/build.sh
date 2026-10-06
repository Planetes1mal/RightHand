#!/bin/zsh
# 构建 RightHand。用法：scripts/build.sh [Debug|Release]
#
# 产物在 build/DerivedData.noindex/Build/Products/<配置>/RightHand.app。
# 目录名带 .noindex，Spotlight 不会索引它，系统就不会把构建目录里的副本也登记成一份访达扩展。
set -euo pipefail
cd "${0:A:h}/.."

configuration="${1:-Debug}"

if [[ ! -f Config/Local.xcconfig ]]; then
  echo "缺少 Config/Local.xcconfig（里面要填 Team ID），参考 Config/Local.xcconfig.example" >&2
  exit 1
fi

xcodebuild \
  -project RightHand.xcodeproj \
  -scheme RightHand \
  -configuration "$configuration" \
  -derivedDataPath build/DerivedData.noindex \
  -allowProvisioningUpdates \
  -allowProvisioningDeviceRegistration \
  -quiet \
  build

echo "构建完成：build/DerivedData.noindex/Build/Products/$configuration/RightHand.app"
