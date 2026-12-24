#!/bin/sh
# Builds Blood Bank on macOS or Linux. On Windows, use build.ps1.
#   ./build.sh              build it into dist/
#   ./build.sh --install    build it and install it for you
#   ./build.sh --test       run the tests
#   ./build.sh --shots      draw every screen to target/shots
set -eu
cd "$(dirname "$0")"
want=${1:-}
version=$(sed -n 's/^ *version: "\(.*\)"/\1/p' package.blood)
grep -q "VERSION: str = \"$version\"" renew.blood || { echo "build.sh: package.blood and renew.blood have different versions" >&2; exit 1; }
blood=$(sed -n 's/^ *toolchain: "\(.*\)"/\1/p' package.blood)

linux() {
    # Blood 0.0.22 refuses to compile its own window library for a project outside its source
    # (github.com/anomalyco/blood/issues/229), so on Linux the project is built inside a copy of it.
    tree=${XDG_CACHE_HOME:-$HOME/.cache}/blood-bank/blood-$blood
    if [ ! -d "$tree/.git" ]; then
        rm -rf "$tree"
        git clone --quiet --depth 1 --branch "v$blood" https://github.com/anomalyco/blood "$tree"
    fi
    grep -q '"bank", "std"' "$tree/workspace.blood" || sed -i 's/members: \["std"/members: ["bank", "std"/' "$tree/workspace.blood"
    grep -q '"bank", "std"' "$tree/workspace.blood" || { echo "build.sh: Blood's workspace.blood isn't what it was in 0.0.22" >&2; exit 1; }
    rm -rf "$tree/bank"
    mkdir "$tree/bank"
    cp ./*.blood "$tree/bank/"
    # Inside the tree, packages are found by name.
    sed -i -E 's/, source: \.Blood//; s/, allow_callbacks: \[[^]]*\]//; /toolchain:/d' "$tree/bank/package.blood"

    case "$want" in
    --test) (cd "$tree" && blood test bank); return ;;
    --shots)
        (cd "$tree" && blood build bank.shots.main -o bank/shots)
        "$tree/bank/shots"
        return ;;
    esac

    app=dist/blood-bank
    rm -rf "$app"
    mkdir -p "$app/lib"
    here=$PWD
    (cd "$tree" && blood build bank.main --release -o "$here/$app/blood-bank")
    cp -R assets/fonts "$app/fonts"
    cp assets/icon.png "$app/blood-bank.png"
    # The one library a Linux desktop doesn't come with.
    gpu=$(ldd "$app/blood-bank" | sed -n 's/.*libwgpu_native[^ ]* => \(\/[^ ]*\).*/\1/p')
    if [ -z "$gpu" ]; then
        echo "build.sh: built without wgpu-native, so the window can't draw. See the README." >&2
        exit 1
    fi
    cp -L "$gpu" "$app/lib/"
    patchelf --set-rpath '$ORIGIN/lib' "$app/blood-bank"

    if [ "$want" = --install ]; then
        home=$HOME/.local/lib/blood-bank
        rm -rf "$home"
        mkdir -p "$home" "$HOME/.local/bin" "$HOME/.local/share/applications"
        cp -R "$app/." "$home/"
        ln -sf "$home/blood-bank" "$HOME/.local/bin/blood-bank"
        cat > "$HOME/.local/share/applications/blood-bank.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Blood Bank
Comment=Build and open programs written in Blood
Exec="$home/blood-bank"
Icon=$home/blood-bank.png
Categories=Development;
DESKTOP
        echo "installed blood-bank in $home"
    else
        tar -C dist -czf "dist/blood-bank-$version-linux-$(uname -m).tar.gz" blood-bank
        echo "built $app"
    fi
}

mac() {
    blood pkg fetch
    case "$want" in
    --test) blood test; return ;;
    --shots) blood run bank.shots.main; return ;;
    esac
    app="dist/Blood Bank.app"
    rm -rf "$app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    export MACOSX_DEPLOYMENT_TARGET=15.0
    blood build bank.main --release -o "$app/Contents/MacOS/Blood Bank"
    cp -R assets/fonts "$app/Contents/Resources/fonts"

    icons=$(mktemp -d)/Icon.iconset
    mkdir "$icons"
    for size in 16 32 128 256 512; do
        sips -z $size $size assets/icon.png --out "$icons/icon_${size}x${size}.png" >/dev/null
        sips -z $((size * 2)) $((size * 2)) assets/icon.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$icons" -o "$app/Contents/Resources/Icon.icns"

    cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Blood Bank</string>
    <key>CFBundleIdentifier</key><string>com.github.gcole14.blood-bank</string>
    <key>CFBundleExecutable</key><string>Blood Bank</string>
    <key>CFBundleIconFile</key><string>Icon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSRequiresAquaSystemAppearance</key><false/>
</dict>
</plist>
PLIST
    plutil -lint "$app/Contents/Info.plist" >/dev/null
    # Signed for this Mac only. Giving it to someone else needs a Developer ID and notarization.
    codesign --force --sign - "$app"
    codesign --verify --strict "$app"

    if [ "$want" = --install ]; then
        rm -rf "/Applications/Blood Bank.app"
        cp -R "$app" /Applications/
        echo "installed /Applications/Blood Bank.app"
    else
        ditto -c -k --keepParent "$app" "dist/blood-bank-$version-macos-$(uname -m).zip"
        echo "built $app"
    fi
}

case "$(uname -s)" in
Darwin) mac ;;
Linux) linux ;;
*) echo "build.sh: use build.ps1 on Windows" >&2; exit 1 ;;
esac
