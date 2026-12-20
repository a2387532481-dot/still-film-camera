# Still — a pocket film camera

A Dazz-inspired Expo / React Native / TypeScript UI prototype. Runs in **Expo Go** without prebuild, native projects, Swift, or Metal. Built with Expo SDK 58; use the matching current version of Expo Go.

## Open on your phone

```powershell
cd C:\Users\wuhaoming\.gemini\antigravity\scratch\FilmCameraExpoUI
npm.cmd install
npm.cmd start
```

Connect your phone and computer to the same Wi-Fi. Scan the Metro QR code with Camera on iPhone, or the scanner inside Expo Go on Android. If LAN access is blocked, run `npm.cmd start -- --tunnel` (Expo may offer to install its tunnel helper). Stop Metro with **Ctrl+C** when finished.

PowerShell users can use `npm.cmd` and `npx.cmd` if local execution policy blocks the `.ps1` shims. `npm run web` also provides a browser preview.

## Try it

- Tap the single active camera button to the right of the shutter to open **选择相机**. Choose **CPM35**, **Fuji NC**, **D Classic**, **CCD-R**, or **135 Half**; selection provides haptic feedback and immediately closes the sheet. Each entry has its camera glyph, Chinese subtitle, and current-selection indicator.
- The slim top bar contains only **日期**, **翻转**, and **调节** icons. Tap Adjust to smoothly replace the lower tool strip with four sliders and **重置**. Tap it again to close. Each camera keeps its Exposure (-1...+1 EV), Intensity, Grain, and Vignette values during the session; Reset restores only the current camera. Grain's percentage maps to the core's 0...0.15 amplitude. Keyboard arrows/Home/End and screen-reader adjustable actions are also supported.
- The lower tool strip sits above the shutter. Cycle **3:4 → 9:16 → 1:1**, tap **90°** to rotate to **4:3** or **16:9**, or cycle flash **自动 / 开启 / 关闭**. Rotation is disabled on square frames. Framing persists across camera changes, and captured previews keep their shutter-time framing.
- Toggle the date or flip cameras from the top bar. CCD-R dims and disables the date switch. Flash hardware behavior depends on the device; the demo does not simulate physical illumination.
- Tap **Enable camera** for the native permission prompt. Declining keeps the bundled sample photo and working demo shutter. Permanently denied permission offers **Open settings**; unavailable camera hardware offers retry. Camera pauses while the preview modal or another app is open.
- Press the shutter for haptics, a white flash, and an updated thumbnail with a photo count. Exposure, tint intensity, grain, and vignette update the viewfinder immediately. The thumbnail and latest frame retain the adjustments used at shutter time, even after further tweaks, Reset, or camera switches. Tap the left thumbnail for the latest frame; close it with **×**, **返回拍摄**, or Android back.

The screen uses a slim control bar, a measured center viewfinder, and a minimal bottom dock with Thumbnail / Shutter / Active Camera. Landscape places the viewfinder on the left and the same top actions, lower tools or adjustments, and shutter row in a right rail. All controls fit at 390 × 844, 844 × 390, 320 × 568, and 568 × 320, including with Adjust open. Short camera sheets scroll to keep all five choices reachable.

## Presets and prototype scope

`src/data/presets.json` is a complete snapshot of `../FilmCameraCore/presets.json`, including the LUT filenames and effect parameters. Metro bundles the local snapshot, so the phone does not depend on files outside this project. After editing the core presets, run:

```powershell
npm.cmd run sync:presets
npm.cmd run check:presets
```

This is a UI prototype: film looks use lightweight tinted views, a soft inset vignette, and grain dots. The `.cube` LUTs are metadata; no LUT renderer is applied in Expo. The Swift core includes an original `FujiNC.cube` LUT for its Metal renderer. Aspect ratios crop the display; tint, framing, and date are composed over the image in the app rather than baked into exported pixels. Real captures use Expo Camera and live in the session's temporary cache. Only the latest capture is kept in state, and there is no photo-library save/export or persistent gallery.

The fallback landscape photograph is bundled for offline use ([Unsplash image source](https://images.unsplash.com/photo-1470770841072-f978cf4d019e)).

## Verify

```powershell
npx.cmd tsc --noEmit
npx.cmd eslint App.tsx src scripts --max-warnings 0
npm.cmd run check:presets
npx.cmd expo install --check
npx.cmd expo-doctor
```

With a web preview running, `node work/verify-minimal-v2.cjs` verifies top and lower control placement, the single camera entry, all five picker selections, all five frame shapes, square rotation disabling, flash cycling, thumbnail preview, and clipping in normal and adjustment states at all four sizes. It uses an existing Puppeteer installation; set `PUPPETEER_MODULE` to that package's absolute directory if it is installed outside this project. Set `CAMERA_URL` if the preview is not at `http://localhost:8081`. Results go to `outputs/minimal-v2-verification.json`; screenshots include `minimal-v2-portrait-390x844.png` and `minimal-v2-picker-390x844.png`. Stop the preview server after verification.

Physical camera permission, flash hardware, front/back capture, and haptics should be inspected in Expo Go on a phone. Browser demo testing does not substitute for device verification.
