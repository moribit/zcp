# ZCP application icon

The original master image is `resources/logo.png`; it was generated with the built-in imagegen tool for this project. Derived assets are `logo-128.png`, `AppIcon.icns`, and `zcp.ico`. They are included in the repository, so ordinary builds do not run image generation or require image-processing packages.

The final generation prompt was:

> Use case: logo-brand. Create the final production application icon for zcp, a fast direct LAN file transfer desktop app for macOS and Windows. A single polished, distinctive geometric Z symbol formed by two streamlined transfer arrows, inside a beautifully proportioned rounded square app tile. Minimal, bold silhouette, crisp edges, highly legible at 16–32 pixels, professional system-app quality. Centered square composition with generous safe margins, isolated on genuinely transparent background outside the tile. No letters or words other than the abstract Z-shaped symbol, no tiny details, no devices, no watermark, no presentation mockup. Output one square 1024x1024 icon asset.

To regenerate icon containers on macOS from the committed master, run `sh scripts/make-icons.sh`. This uses OS-provided `sips`/`iconutil` and the Zig-only `tools/pack_ico.zig`; it adds no runtime dependencies.
