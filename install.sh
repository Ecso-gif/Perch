#!/bin/zsh
# Builds Perch, copies it to your Applications folder and opens it. Run it again to update.
# It doesn't need your password. To install somewhere else: zsh install.sh ~/SomeFolder
set -e
here="${0:A:h}"
stop() { print -u2 -- "\n$1"; exit 1 }

[[ $(uname) == Darwin ]] || stop "Perch only works on a Mac."
[[ $EUID -ne 0 ]] || stop "Please run this without sudo. Perch doesn't need an administrator."

macos=$(sw_vers -productVersion)
[[ ${macos%%.*} -ge 14 ]] || stop "Perch needs macOS 14 or later, and this Mac has macOS $macos.
To see if a newer version is available, open System Settings > General > Software Update."

if ! xcode-select -p &>/dev/null; then
    xcode-select --install &>/dev/null || true
    stop "Perch needs Apple's free Command Line Tools.
A window should have opened. Click Install, wait until it finishes, then run this command again.
If there is no window, run: xcode-select --install"
fi

if ! sdk=$(xcrun --sdk macosx --show-sdk-version 2>&1); then
    stop "Apple's Command Line Tools aren't working. They said:
$sdk"
fi
[[ ${sdk%%.*} -ge 15 ]] || stop "Apple's Command Line Tools on this Mac are too old for Perch (version $sdk, needs 15 or later).
Open System Settings > General > Software Update, install the Command Line Tools update, then run this again."

if [[ -n $1 ]]; then apps=${1:A}; mkdir -p "$apps"
elif [[ -w /Applications ]]; then apps=/Applications
else apps=~/Applications; mkdir -p "$apps"
fi
app="$apps/Perch.app"

# Another app could have the same name. Only ever replace Perch itself.
if [[ -e $app ]]; then
    id=$(defaults read "$app/Contents/Info" CFBundleIdentifier 2>/dev/null) || id=unknown
    [[ $id == app.perch.menubar ]] || stop "There is already a different app at $app. Move it first, then run this again."
fi

print "Building Perch. This can take a few minutes the first time."
zsh "$here/build.sh" || stop "The build didn't finish. The messages above say why. For help, see docs/SETUP.md."

# Copy next to the old version first, so a failed copy leaves the old one working.
new="$apps/.Perch-new.app"
trap 'rm -rf "$new"' EXIT
rm -rf "$new"
ditto "$here/Perch.app" "$new"
codesign --verify --strict "$new"
pkill -U $EUID -xf "$app/Contents/MacOS/Perch" && sleep 1 || true
rm -rf "$app"
mv "$new" "$app"
open "$app"

print "
Done. Perch is in $apps and is now open.
Look for a temperature in the menu bar at the top of the screen, and click it."
