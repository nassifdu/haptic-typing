#!/bin/sh
# Builds Haptic Typing.
#
#   ./scripts/build.sh            build "build/Haptic Typing.app" for this Mac
#   ./scripts/build.sh run        build it and open it
#   ./scripts/build.sh release    test, then make dist/Haptic-Typing-<version>.dmg for Apple silicon and Intel
#
# A release that opens without a warning on other Macs needs a "Developer ID Application" certificate in the keychain
# and Apple's notarization. Save the notarization login once:
#
#   xcrun notarytool store-credentials haptic-typing
set -e
cd "$(dirname "$0")/.."
mode="$1"
name="Haptic Typing"
version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
profile="${NOTARY_PROFILE:-haptic-typing}"

identity() { security find-identity -v -p codesigning | awk -v kind="$1" 'index($0, kind) { print $2; exit }'; }

# bundle <app path> <swift build flags...>
bundle() {
    app="$1"; shift
    swift build -c release --product HapticTyping "$@"
    bin=$(swift build -c release --product HapticTyping "$@" --show-bin-path)
    rm -rf "$app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build
    cp Resources/Info.plist "$app/Contents/Info.plist"
    cp "$bin/HapticTyping" "$app/Contents/MacOS/HapticTyping"
    if [ ! -f build/AppIcon.icns ] || [ scripts/icon.swift -nt build/AppIcon.icns ]; then
        swift scripts/icon.swift build/AppIcon.iconset
        iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
    fi
    cp build/AppIcon.icns "$app/Contents/Resources/"
}

if [ "$mode" != "release" ]; then
    app="build/$name.app"
    bundle "$app"
    # With any real certificate macOS remembers the Input Monitoring permission between builds. Without one it has to
    # be granted again after every build.
    id=$(identity '"')
    codesign --force --sign "${id:--}" "$app"
    [ -n "$id" ] || echo "note: signed ad hoc, so Input Monitoring must be granted again after each build"
    echo "built $app"
    if [ "$mode" = "run" ]; then
        pkill -x HapticTyping && sleep 1 || true
        open "$app"
    fi
    exit 0
fi

swift test
stage="dist/stage"
dmg="dist/Haptic-Typing-$version.dmg"
rm -rf "$stage" "$dmg"
mkdir -p "$stage"
app="$stage/$name.app"
bundle "$app" --arch arm64 --arch x86_64
strip -x "$app/Contents/MacOS/HapticTyping"   # drops debug paths that name the folder it was built in

id=$(identity "Developer ID Application")
if [ -n "$id" ]; then
    codesign --force --options runtime --timestamp --sign "$id" "$app"
    ditto -c -k --keepParent "$app" dist/notarize.zip
    xcrun notarytool submit dist/notarize.zip --keychain-profile "$profile" --wait
    xcrun stapler staple "$app"
    rm dist/notarize.zip
else
    # Never a development certificate: it isn't trusted on other Macs and puts your name in every copy.
    codesign --force --options runtime --sign - "$app"
fi
codesign --verify --strict --deep "$app"

ln -s /Applications "$stage/Applications"
hdiutil create -quiet -volname "$name" -srcfolder "$stage" -format UDZO -ov "$dmg"
if [ -n "$id" ]; then
    codesign --timestamp --sign "$id" "$dmg"
    xcrun notarytool submit "$dmg" --keychain-profile "$profile" --wait
    xcrun stapler staple "$dmg"
fi
rm -rf "$stage"
shasum -a 256 "$dmg"
[ -n "$id" ] || echo "warning: no Developer ID certificate, so macOS will block this on other Macs until the user allows it"
