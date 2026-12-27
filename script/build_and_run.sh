#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source script/env.sh
mode="${1:-run}"
config="${CONFIGURATION:-debug}"
case "${NAVIE_CHANNEL:-stable}" in
  stable) name="Navie Lab"; identifier="local.navielab.desktop" ;;
  beta) name="Navie Lab Beta"; identifier="local.navielab.beta" ;;
  *) echo "NAVIE_CHANNEL must be stable or beta" >&2; exit 2 ;;
esac
bundle="$PWD/dist/$name.app"
contents="$bundle/Contents"
binary="$contents/MacOS/NavieLab"
if [[ "$mode" != --build-only ]]; then
  pkill -f "^$binary( |$)" 2>/dev/null || true
fi
spm build -c "$config"
bin="$(spm build -c "$config" --show-bin-path)"
mkdir -p .build/AppIcon.iconset "$contents/MacOS" "$contents/Resources"
if [[ ! -f .build/AppIcon.icns || script/Icon.swift -nt .build/AppIcon.icns ]]; then
  swift script/Icon.swift
fi
for tool in NavieLab navie; do
  cp "$bin/$tool" "$contents/MacOS/$tool.tmp"
  mv "$contents/MacOS/$tool.tmp" "$contents/MacOS/$tool"
done
cp .build/AppIcon.icns README.md README.zh-CN.md AGENTS.md "$contents/Resources/"
mkdir -p "$contents/Resources/docs"
cp docs/AGENT_INSTALL.md docs/ARCHITECTURE.md docs/USER_GUIDE.zh-CN.md "$contents/Resources/docs/"
cat > "$contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>NavieLab</string>
<key>CFBundleIdentifier</key><string>$identifier</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleDisplayName</key><string>$name</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.2.3</string>
<key>CFBundleVersion</key><string>6</string>
<key>CFBundleDevelopmentRegion</key><string>zh-Hans</string>
<key>CFBundleLocalizations</key><array><string>zh-Hans</string></array>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
codesign -fs - "$contents/MacOS/navie"
codesign -fs - "$bundle"
codesign --verify --strict --deep "$bundle"
launch() {
  /usr/bin/open -n "$bundle"
}
case "$mode" in
  run) launch ;;
  --build-only) echo "$bundle" ;;
  --verify) launch; sleep 2; pgrep -x NavieLab ;;
  --logs) launch; /usr/bin/log stream --info --style compact --predicate 'process == "NavieLab"' ;;
  --telemetry) launch; /usr/bin/log stream --info --style compact --predicate "subsystem == \"$identifier\"" ;;
  --debug) lldb -- "$binary" ;;
  *) echo "usage: $0 [--verify|--build-only|--logs|--telemetry|--debug]" >&2; exit 2 ;;
esac
