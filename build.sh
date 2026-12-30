#!/bin/zsh
# Builds Perch.app next to this script. Needs only the Xcode Command Line Tools.
# Anything after the script's name goes to `swift build`, such as `--arch x86_64`.
set -e
cd "${0:A:h}"
swift build -c release --product Perch "$@"
work=$(mktemp -d); app="$work/Perch.app/Contents"
trap 'rm -rf "$work"' EXIT
mkdir -p "$app/MacOS" "$app/Resources"
cp "$(swift build -c release --show-bin-path "$@")/Perch" "$app/MacOS/Perch"
strip -S "$app/MacOS/Perch"   # drops debug info, which holds the path of this folder
# Swift records the oldest macOS as the one Perch was made for, and macOS would then give it
# the older look. Record the real one, up to the newest Perch was tested with.
sdk=$(xcrun --show-sdk-version); [[ ${sdk%%.*} -ge 26 ]] && sdk=26.0
note=$(vtool -set-build-version macos 14.0 "$sdk" -replace -output "$app/MacOS/Perch" "$app/MacOS/Perch" 2>&1) || { print -u2 -- "$note"; exit 1 }
cat Support/Info.plist > "$app/Info.plist"   # unlike cp, leaves any "downloaded" mark behind
swift Support/icon.swift "$work/AppIcon.iconset"
iconutil -c icns "$work/AppIcon.iconset" -o "$app/Resources/AppIcon.icns"
codesign --force --sign - "$work/Perch.app"
rm -rf Perch.app
mv "$work/Perch.app" Perch.app
echo "Built $PWD/Perch.app"
