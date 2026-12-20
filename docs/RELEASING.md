# Release procedure

The application runtime has no third-party packages. Release assets are built with Zig 0.17.x and OS developer tools on macOS; the committed icon containers require no image generation during an ordinary build.

1. Update `build.zig.zon`, `src/version.zig`, the bundle plist, manifest, and download documentation together.
2. Run `zig build test`, `zig build test-network`, and `python3 tests/integration.py` against the native build.
3. Run `sh scripts/package-release.sh 1.0` on macOS with Xcode's macOS SDK. The script emits eight archives plus `SHA256SUMS` under `dist/1.0`.
4. Verify the macOS app with its native file/folder dialogs and a transfer, and verify `codesign --verify --deep --strict` against the packaged app. The script uses ad-hoc signatures only; it must not be described as Developer ID signing or notarization.
5. Commit the release implementation and create a **draft** GitHub release targeting that exact commit. Upload all eight archives and `SHA256SUMS`.
6. Dispatch `release-smoke.yml` with tag `1.0`. It downloads the actual release archives, checks their hashes, executes CLI transfer tests on macOS/Linux, and checks Windows transfer, hostname/OS discovery, native window/icon startup, and normal shutdown. Both x86_64 and ARM64 runners are used.
7. After the six jobs pass, create and push the annotated `1.0` tag at the release commit, then publish the draft as the latest release. Do not move an existing published release tag.

The workflow needs repository writer visibility to download a draft release. It does not upload or alter release assets. Distributed archives contain executables/app bundles and the download guide, with no development toolchain or scripts to disable OS protections.

Developer ID signing, Apple notarization, and Windows publisher signing require credentials not present in this repository. Until configured, the release notes and download guide must explain possible OS first-launch warnings.
