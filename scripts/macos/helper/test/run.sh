#!/bin/bash
# Prüflauf des Belvin Helfers auf einem Mac: übersetzt Helfer und Test-App und bedient sie wirklich.
set -e
cd "$(dirname "$0")"
OUT=$(mktemp -d)
SDK=$(xcrun --show-sdk-path)
xcrun swiftc -O -D SELFTEST -sdk "$SDK" -target arm64-apple-macos12.0 -o "$OUT/helfer" ../JunelsHelper.swift
APP="$OUT/BelvinTest.app/Contents"
mkdir -p "$APP/MacOS"
cat > "$APP/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>io.t24.test</string><key>CFBundleName</key><string>BelvinTest</string>
<key>CFBundleExecutable</key><string>TestApp</string><key>CFBundlePackageType</key><string>APPL</string><key>NSPrincipalClass</key><string>NSApplication</string></dict></plist>
P
xcrun swiftc -O -sdk "$SDK" -target arm64-apple-macos12.0 -o "$APP/MacOS/TestApp" TestApp.swift
codesign -s - --force "$OUT/BelvinTest.app" 2>/dev/null || true
python3 test.py "$OUT"
