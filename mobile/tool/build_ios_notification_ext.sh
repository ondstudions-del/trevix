#!/bin/bash
# Compila la extensión de imágenes de notificaciones dentro de Runner.app/PlugIns (sin firmar).
set -euo pipefail

APP="$1"
NAME=TrevixNotices
EXT="$APP/PlugIns/$NAME.appex"
PLIST="$APP/Info.plist"
get() { /usr/libexec/PlistBuddy -c "Print :$1" "$PLIST"; }
BUNDLE="$(get CFBundleIdentifier).notices"
VERSION="$(get CFBundleShortVersionString)"
BUILD="$(get CFBundleVersion)"
MIN="$(get MinimumOSVersion 2>/dev/null || echo 15.5)"

rm -rf "$EXT"
mkdir -p "$EXT"
xcrun --sdk iphoneos swiftc -target "arm64-apple-ios$MIN" -O -parse-as-library \
  -application-extension -module-name "$NAME" -emit-executable \
  -framework UIKit -framework UserNotifications \
  -Xlinker -e -Xlinker _NSExtensionMain \
  packages/trevix_fcm/extension/NotificationService.swift -o "$EXT/$NAME"

cat > "$EXT/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key><string>es</string>
	<key>CFBundleDisplayName</key><string>TREVIX</string>
	<key>CFBundleExecutable</key><string>$NAME</string>
	<key>CFBundleIdentifier</key><string>$BUNDLE</string>
	<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
	<key>CFBundleName</key><string>$NAME</string>
	<key>CFBundlePackageType</key><string>XPC!</string>
	<key>CFBundleShortVersionString</key><string>$VERSION</string>
	<key>CFBundleVersion</key><string>$BUILD</string>
	<key>CFBundleSupportedPlatforms</key><array><string>iPhoneOS</string></array>
	<key>MinimumOSVersion</key><string>$MIN</string>
	<key>UIDeviceFamily</key><array><integer>1</integer></array>
	<key>NSExtension</key>
	<dict>
		<key>NSExtensionPointIdentifier</key><string>com.apple.usernotifications.service</string>
		<key>NSExtensionPrincipalClass</key><string>$NAME.NotificationService</string>
	</dict>
</dict>
</plist>
EOF
plutil -lint "$EXT/Info.plist"
plutil -convert binary1 "$EXT/Info.plist"
echo "Extensión de notificaciones lista: $BUNDLE"
