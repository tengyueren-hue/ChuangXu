#!/bin/zsh
set -eu
cd "${0:A:h}"
app="$PWD/build/窗序.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
cp Info.plist "$app/Contents/"
swiftc -O -target arm64-apple-macos15.0 Sources/*.swift -o "$app/Contents/MacOS/Autobj"
swift Tests/Icon.swift
iconutil -c icns build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
identity="${SIGNING_IDENTITY:-$(security find-identity -v -p codesigning | awk '/"Apple Development:/ {print $2;exit}')}"
[[ -n "$identity" ]] || { echo "需要 Apple Development 签名证书"; exit 1; }
codesign --force --sign "$identity" --identifier local.tengyueren.autobj "$app"
codesign --verify --strict "$app"
