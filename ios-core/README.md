# FilmCameraCore

Standalone Swift + Metal camera sources for an iOS UIKit target. Add the Swift files, `FilmShaders.metal`, `presets.json`, and `FujiNC.cube` to the target; include the JSON and LUT in **Copy Bundle Resources**. The host app needs camera and photo-library add usage descriptions.

The catalog and Swift fallback include CPM35, Fuji NC, D Classic, CCD-R, and 135 Half. Fuji NC is an original Classic Negative / Pro inspired approximation with clean neutral midtones, very subtle cool-slate shadows, neutral-warm highlights, and crisp contrast. Its JSON and Swift defaults remain in sync (92% LUT, 30% grain, 24% vignette, +0.02 exposure). It is not an official Fujifilm profile. Regenerate its 33³ sRGB LUT with:

```sh
python scripts/generate_fuji_nc.py
```

Call `engine.setAspectRatio(.sixteenByNine)`, `.fourByThree`, or `.oneByOne` to change framing independently of the selected look. The override persists through `apply(preset:)`; preview rendering and offscreen captures use the same crop. Each shutter press snapshots the look and ratio, so changes during processing do not alter the captured frame. The sample controller has only Date, Flip, and Adjust in its slim top bar. A lower tool strip cycles 3:4, 9:16, and 1:1, rotates the frame 90° to 4:3 or 16:9, and cycles Auto/On/Off flash. Rotation is disabled for square frames.

`onAspectRatioChange` runs on the main thread. Custom hosts should use it to size their preview to `ratio.portraitWidthToHeight`, matching the portrait camera connections and saved-photo orientation used here. The legacy 3:2 catalog format remains supported by the engine.

The shutter row contains a recent-photo thumbnail with a count, the shutter, and one active camera button. That button opens a dark action sheet containing all five presets and their Chinese subtitles; selection closes the sheet and provides haptic feedback. Landscape moves the same controls into a right rail beside the viewfinder. The Date control toggles the orange preview and saved-photo stamp for supported presets. `engine.flipCamera(completion:)` switches camera inputs on the session queue, restoring the previous input on failure. `engine.capturePhoto(flashMode:completion:)` uses the selected flash mode when the camera has flash, otherwise Off.

The top-bar sliders button swaps the lower tool strip for Exposure, Intensity, Grain, Vignette, and Reset; tapping it again closes the panel. `engine.adjustments(for: preset)` returns that camera's values; modify a `FilmAdjustments` copy and call `engine.updateAdjustments(values, for: preset)`. `engine.resetAdjustments(for: preset)` restores its catalog defaults. Values are kept by camera ID for the engine session and survive preset switches. Exposure is -1...+1 EV, intensity/vignette are 0...1, and Grain's displayed 0...100% maps to 0...0.15 shader amplitude. Updates are clamped and applied under the same lock used for preview and shutter snapshots; already captured photos retain their settings.

The other four LUT filenames refer to external assets supplied by the host app; missing LUTs use an identity transform while retaining procedural effects. `FujiNC.cube` is included in this folder.

Local syntax, uniform-layout, preset consistency, and crop-geometry checks are available with `python work/validate_milestone2.py` when its validation dependencies are installed. Building against AVFoundation/UIKit and compiling Metal require Xcode and an Apple SDK.
