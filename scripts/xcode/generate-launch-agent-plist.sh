#!/bin/sh
# Xcode 构建阶段脚本（RightHand target）：生成后台服务的 LaunchAgent 配置，
# 放到 RightHand.app/Contents/Library/LaunchAgents/ 下。
#
# 配置里的 XPC 服务名带 Team ID，没法写成静态文件，所以每次构建时按构建设置生成。
# 设置 App 里的 SMAppService.agent(plistName:) 会在这个目录里找它。
set -eu

dir="${TARGET_BUILD_DIR}/${CONTENTS_FOLDER_PATH}/Library/LaunchAgents"
plist="${dir}/${RH_AGENT_BUNDLE_ID}.plist"
mkdir -p "$dir"

cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>${RH_AGENT_BUNDLE_ID}</string>
	<key>BundleProgram</key>
	<string>Contents/Library/LoginItems/RightHandAgent.app/Contents/MacOS/RightHandAgent</string>
	<key>AssociatedBundleIdentifiers</key>
	<array>
		<string>${RH_APP_BUNDLE_ID}</string>
	</array>
	<key>MachServices</key>
	<dict>
		<key>${RH_AGENT_MACH_SERVICE}</key>
		<true/>
	</dict>
	<key>RunAtLoad</key>
	<true/>
	<key>ProcessType</key>
	<string>Interactive</string>
	<key>LimitLoadToSessionType</key>
	<string>Aqua</string>
</dict>
</plist>
EOF

plutil -lint "$plist" >/dev/null
