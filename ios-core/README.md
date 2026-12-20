# FilmCameraCore

Standalone Swift + Metal camera sources for an iOS UIKit target. Add the Swift files, `FilmShaders.metal`, `presets.json`, and `FujiNC.cube` to the target; include the JSON and LUT in **Copy Bundle Resources**. The host app needs camera and photo-library add usage descriptions.

The catalog and Swift fallback include CPM35, Fuji NC, D Classic, CCD-R, and 135 Half. Fuji NC is an original Classic Negative / Pro inspired approximation with clean neutral midtones, very subtle cool-slate shadows, neutral-warm highlights, and crisp contrast. Its JSON and Swift defaults remain in sync (92% LUT, 30% grain, 24% vignette, +0.02 exposure). It is not an official Fujifilm profile. Regenerate its 33³ sRGB LUT with:

```sh
python scripts/generate_fuji_nc.py
```

Call `engine.setAspectRatio(.sixteenByNine)`, `.fourByThree`, or `.oneByOne` to change framing independently of the selected look. The override persists through `apply(preset:)`; preview rendering and offscreen captures use the same crop. Each shutter press snapshots the look and ratio, so changes during processing do not alter the captured frame. The sample view controller cycles these three ratios with a top-bar pill and fits its preview above the preset strip and shutter.

`onAspectRatioChange` runs on the main thread. Custom hosts should use it to size their preview to `ratio.portraitWidthToHeight`, matching the portrait camera connections and saved-photo orientation used here. The legacy 3:2 catalog format remains supported by the engine.

The top-bar sliders button swaps the preset strip for Exposure, Intensity, Grain, Vignette, and Reset. `engine.adjustments(for: preset)` returns that camera's values; modify a `FilmAdjustments` copy and call `engine.updateAdjustments(values, for: preset)`. `engine.resetAdjustments(for: preset)` restores its catalog defaults. Values are kept by camera ID for the engine session and survive preset switches. Exposure is -1...+1 EV, intensity/vignette are 0...1, and Grain's displayed 0...100% maps to 0...0.15 shader amplitude. Updates are clamped and applied under the same lock used for preview and shutter snapshots; already captured photos retain their settings.

The other four LUT filenames refer to external assets supplied by the host app; missing LUTs use an identity transform while retaining procedural effects. `FujiNC.cube` is included in this folder.

Local syntax, uniform-layout, preset consistency, and crop-geometry checks are available with `python work/validate_milestone2.py` when its validation dependencies are installed. Building against AVFoundation/UIKit and compiling Metal require Xcode and an Apple SDK.
