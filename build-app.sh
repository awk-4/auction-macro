#!/bin/sh
# Builds "Auction Macro.app" (the window + the macro inside it), for Apple-chip and Intel Macs.
cd "$(dirname "$0")" || exit 1
APP="Auction Macro.app"; M="$APP/Contents/MacOS"; T=$(mktemp -d)
rm -rf "$APP"; mkdir -p "$M"
for a in arm64 x86_64; do
  swiftc -O -target $a-apple-macos12 ui.swift -o "$T/ui-$a" || exit 1
  swiftc -O -target $a-apple-macos12 main.swift -o "$T/l-$a" 2>/dev/null || exit 1
done
lipo -create "$T/ui-arm64" "$T/ui-x86_64" -output "$M/Auction"
lipo -create "$T/l-arm64" "$T/l-x86_64" -output "$M/auction-lister"
mkdir -p "$APP/Contents/Resources" && cp AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Auction Macro</string>
<key>CFBundleIdentifier</key><string>local.auction-macro</string>
<key>CFBundleExecutable</key><string>Auction</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.1</string>
<key>LSMinimumSystemVersion</key><string>12.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
KC="$HOME/Library/Keychains/auction-macro-signing.keychain-db"
# Signed with a fixed local key, so macOS keeps the Accessibility permission after a rebuild.
security unlock-keychain -p "$(cat signing/keychain-password.txt)" "$KC" 2>/dev/null
SIGN=15EB35C2D0758026336860E1482086C56E349C4F
codesign -s $SIGN --keychain "$KC" -f "$M/auction-lister" 2>/dev/null && codesign -s $SIGN --keychain "$KC" -f "$APP" 2>/dev/null || codesign -s - -f --deep "$APP"
true && rm -rf "$T" && echo "Built $APP"
