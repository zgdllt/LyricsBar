#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-release}
output=${OUTPUT_DIR:-"$PWD/dist"}
mkdir -p "$output" "$PWD/.build"
output=$(cd "$output" && pwd)
stage=$(mktemp -d "$output/.build-package.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/LyricsBar.app"
destination="$output/LyricsBar.app"
minimum=$(plutil -extract LSMinimumSystemVersion raw Info.plist)

# This is the adapter revision used by media-control v0.9.1.
revision=ca788dc4375c50433e64c7891a8002eda2018a3d
archive="$PWD/.build/mediaremote-adapter-$revision.tar.gz"
checksum=bccf5d8b06592c55385f804e9a55b36d45feffdc801f7e4733f40a9e571d3e26
if [[ -f "$archive" ]]; then
    source_archive="$archive"
else
    source_archive="$stage/adapter.tar.gz"
    curl -fsSL --retry 3 --retry-connrefused --connect-timeout 10 --max-time 30 \
        "https://codeload.github.com/ungive/mediaremote-adapter/tar.gz/$revision" -o "$source_archive"
fi
if [[ "$(shasum -a 256 < "$source_archive" | awk '{print $1}')" != "$checksum" ]]; then
    echo "MediaRemoteAdapter source checksum mismatch: $source_archive" >&2
    exit 1
fi
if [[ "$source_archive" != "$archive" ]]; then
    cp "$source_archive" "$archive"
fi

adapter="$stage/adapter"
mkdir -p "$adapter"
tar -xzf "$source_archive" -C "$adapter" --strip-components=1
cmake -S "$adapter" -B "$stage/framework" -G "Unix Makefiles" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$minimum" \
    -DCMAKE_OSX_SYSROOT="$(xcrun --sdk macosx --show-sdk-path)"
cmake --build "$stage/framework" --target MediaRemoteAdapter --parallel

swift_args=(build -c "$mode" --arch arm64 --arch x86_64 --scratch-path "$PWD/.build/package-swift")
xcrun swift "${swift_args[@]}"
bin=$(xcrun swift "${swift_args[@]}" --show-bin-path)
mkdir -p "$app/Contents/"{MacOS,Frameworks,Resources}
cp "$bin/LyricsBar" "$app/Contents/MacOS/LyricsBar"
if [[ "$mode" == release ]]; then
    # SwiftPM's debug symbols contain absolute build paths.
    xcrun strip -S "$app/Contents/MacOS/LyricsBar"
fi
cp Info.plist "$app/Contents/"
cp Assets/LyricsBar.icns "$adapter/bin/mediaremote-adapter.pl" "$app/Contents/Resources/"
cp "$adapter/LICENSE" "$app/Contents/Resources/MediaRemoteAdapter-LICENSE.txt"
framework="$app/Contents/Frameworks/MediaRemoteAdapter.framework"
ditto "$stage/framework/MediaRemoteAdapter.framework" "$framework"
# The upstream CMake template does not declare this bundle key.
plutil -replace LSMinimumSystemVersion -string "$minimum" "$framework/Resources/Info.plist"

for binary in "$app/Contents/MacOS/LyricsBar" "$framework/MediaRemoteAdapter"; do
    for arch in arm64 x86_64; do
        actual=$(xcrun vtool -arch "$arch" -show-build "$binary" | awk '$1 == "minos" {print $2}')
        if [[ "$actual" != "$minimum" ]]; then
            echo "$binary ($arch) targets $actual; expected macOS $minimum" >&2
            exit 1
        fi
    done
done
codesign -fs - "$framework"
codesign -fs - "$app"
codesign --verify --deep --strict "$app"

if [[ -e "$destination" ]]; then
    mv "$destination" "$stage/previous.app"
fi
if ! mv "$app" "$destination"; then
    if [[ -e "$stage/previous.app" ]]; then mv "$stage/previous.app" "$destination"; fi
    exit 1
fi
echo "$destination"
