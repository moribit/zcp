#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
release_tag=${1:-1.0.1}
case "$release_tag" in *[!0-9.]*|'') echo "Use a numeric release tag" >&2; exit 1;; esac
release_root=$(pwd)
build_root="$release_root/.release-build/$release_tag"
dist_root="$release_root/dist/$release_tag"
stage_root="$build_root/stage"
sdk_path=$(xcrun --sdk macosx --show-sdk-path)
mkdir -p "$build_root" "$dist_root" "$stage_root"

for arch in aarch64 x86_64; do
    zig build -Doptimize=ReleaseSafe -Dtarget="$arch-macos.12.0" -Dmacos-sdk="$sdk_path" --prefix "$build_root/macos-$arch"
    zig build -Doptimize=ReleaseSafe -Dtarget="$arch-windows-gnu" --prefix "$build_root/windows-$arch"
    zig build -Doptimize=ReleaseSafe -Dtarget="$arch-linux-musl" --prefix "$build_root/linux-$arch"
done

mkdir -p "$stage_root/macos-cli" "$stage_root/macos-desktop"
cp -R "$build_root/macos-aarch64/ZCP.app" "$stage_root/macos-desktop/"
xcrun lipo -create "$build_root/macos-aarch64/bin/zcp" "$build_root/macos-x86_64/bin/zcp" -output "$stage_root/macos-cli/zcp"
xcrun lipo -create "$build_root/macos-aarch64/bin/zcp-desktop" "$build_root/macos-x86_64/bin/zcp-desktop" -output "$stage_root/macos-desktop/ZCP.app/Contents/MacOS/zcp-desktop"
chmod 755 "$stage_root/macos-cli/zcp" "$stage_root/macos-desktop/ZCP.app/Contents/MacOS/zcp-desktop"
# Ad-hoc signatures provide binary integrity and satisfy Apple Silicon loading.
# They do not replace a Developer ID signature or Apple notarization.
codesign --force --sign - --timestamp=none "$stage_root/macos-cli/zcp"
codesign --force --deep --sign - --timestamp=none "$stage_root/macos-desktop/ZCP.app"
codesign --verify --deep --strict "$stage_root/macos-desktop/ZCP.app"
cp docs/DOWNLOADS.md "$stage_root/macos-cli/README.txt"
cp docs/DOWNLOADS.md "$stage_root/macos-desktop/README.txt"
COPYFILE_DISABLE=1 tar -C "$stage_root/macos-cli" -czf "$dist_root/zcp-cli-$release_tag-macos-universal.tar.gz" .
ditto --norsrc --noextattr -c -k "$stage_root/macos-desktop" "$dist_root/zcp-desktop-$release_tag-macos-universal.zip"

for arch in aarch64 x86_64; do
    label=$arch
    if [ "$arch" = aarch64 ]; then label=arm64; fi
    mkdir -p "$stage_root/windows-$label-cli" "$stage_root/windows-$label-desktop" "$stage_root/linux-$label-cli"
    cp "$build_root/windows-$arch/bin/zcp.exe" "$stage_root/windows-$label-cli/"
    cp "$build_root/windows-$arch/bin/zcp-desktop.exe" "$stage_root/windows-$label-desktop/"
    cp "$build_root/linux-$arch/bin/zcp" "$stage_root/linux-$label-cli/"
    chmod 755 "$stage_root/linux-$label-cli/zcp"
    cp docs/DOWNLOADS.md "$stage_root/windows-$label-cli/README.txt"
    cp docs/DOWNLOADS.md "$stage_root/windows-$label-desktop/README.txt"
    cp docs/DOWNLOADS.md "$stage_root/linux-$label-cli/README.txt"
    ditto --norsrc --noextattr -c -k "$stage_root/windows-$label-cli" "$dist_root/zcp-cli-$release_tag-windows-$label.zip"
    ditto --norsrc --noextattr -c -k "$stage_root/windows-$label-desktop" "$dist_root/zcp-desktop-$release_tag-windows-$label.zip"
    COPYFILE_DISABLE=1 tar -C "$stage_root/linux-$label-cli" -czf "$dist_root/zcp-cli-$release_tag-linux-$label.tar.gz" .
done
(cd "$dist_root" && shasum -a 256 ./*.zip ./*.tar.gz > SHA256SUMS)
echo "Release assets: $dist_root"
