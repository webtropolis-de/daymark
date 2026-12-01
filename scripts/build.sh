#!/bin/bash
set -euo pipefail

if [[ $# -gt 1 || ( $# -eq 1 && "$1" != "--run" ) ]]; then
    printf 'Aufruf: %s [--run]\n' "$0" >&2
    exit 2
fi
run=false
if [[ $# -eq 1 ]]; then run=true; fi
set --

cd "$(dirname "$0")/.."
project_dir="$PWD"
build_dir="$project_dir/build"
resources="$project_dir/Resources"
developer_dir="${DEVELOPER_DIR:-$(/usr/bin/xcode-select -p)}"
sdk_platform="$developer_dir/Platforms/MacOSX.platform/Developer"
swiftc="$developer_dir/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"
sdk="$sdk_platform/SDKs/MacOSX.sdk"

if [[ -x "$swiftc" && -d "$sdk" ]]; then
    set -- -plugin-path "$sdk_platform/usr/lib/swift/host/plugins"
else
    swiftc="$developer_dir/usr/bin/swiftc"
    sdk="$developer_dir/SDKs/MacOSX.sdk"
    if [[ -d "$developer_dir/SDKs/MacOSX26.sdk" ]]; then
        sdk="$developer_dir/SDKs/MacOSX26.sdk"
    fi
fi

if [[ ! -x "$swiftc" || ! -d "$sdk" ]]; then
    printf 'Kein macOS-SDK mit Swift-Compiler gefunden. Wähle eine Xcode-Installation oder installiere die Command Line Tools.\n' >&2
    exit 1
fi

mkdir -p "$build_dir"
stage="$(mktemp -d "${TMPDIR:-/tmp}/daymark-build.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

if [[ "${DAYMARK_BUILD_IN_WORKSPACE_SANDBOX:-0}" == "1" ]]; then
    set -- "$@" -Xfrontend -disable-sandbox
fi

app="$stage/Daymark.app"
animation_bundle="$app/Contents/Resources/Animations"
mkdir -p "$app/Contents/MacOS" "$animation_bundle"
cp -X "$resources/Info.plist" "$app/Contents/Info.plist"
cp -X "$resources/Daymark.icns" "$app/Contents/Resources/Daymark.icns"
cp -X "$resources"/Animations/*.png "$resources"/Animations/*.apng "$animation_bundle/"

"$swiftc" -swift-version 6 -O -sdk "$sdk" -target "$(uname -m)-apple-macosx14.0" \
    -module-cache-path "$build_dir/.module-cache" "$@" \
    -module-name Daymark -o "$app/Contents/MacOS/Daymark" "$project_dir"/Sources/Daymark/*.swift

/usr/bin/xattr -cr "$app"
/usr/bin/codesign --force --sign - --options runtime \
    --entitlements "$resources/Daymark.entitlements" "$app"
/usr/bin/codesign --verify --strict "$app"
/usr/bin/ditto -c -k --keepParent "$app" "$stage/Daymark.zip"

verify_bundle() {
    local bundle="$1"
    # File Provider can attach FinderInfo when a bundle enters a synced folder.
    if /usr/bin/xattr -p com.apple.FinderInfo "$bundle" >/dev/null 2>&1; then
        /usr/bin/xattr -d com.apple.FinderInfo "$bundle" || return 1
    fi
    /usr/bin/codesign --verify --strict "$bundle"
}

destination="$build_dir/Daymark.app"
if [[ -d "$destination" ]]; then
    mv "$destination" "$stage/Previous.app"
fi
if ! mv "$app" "$destination" || ! verify_bundle "$destination"; then
    if [[ -d "$destination" ]]; then mv "$destination" "$stage/Rejected.app"; fi
    if [[ -d "$stage/Previous.app" ]]; then mv "$stage/Previous.app" "$destination"; fi
    exit 1
fi

archive="$build_dir/Daymark.zip"
mv -f "$stage/Daymark.zip" "$archive"
printf '%s\n' "$destination" "$archive"
if $run; then
    launch_dir="$(mktemp -d "${TMPDIR:-/tmp}/daymark-start.XXXXXX")"
    /usr/bin/ditto -x -k "$archive" "$launch_dir"
    /usr/bin/open "$launch_dir/Daymark.app"
fi
