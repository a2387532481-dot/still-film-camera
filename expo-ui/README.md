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

- Choose **CPM35**, **Fuji NC**, **D Classic**, **CCD-R**, or **135 Half** from the compact horizontal preset strip. Fuji NC uses a subtle sand tint (`#c89674` at 0.09 default opacity), neutral-warm highlights, crisp contrast, and a charcoal/slate card.
- Tap the top-bar **Adjust** icon to swap the strip for four sliders with live values and **Reset**. Tap or drag Exposure (-1...+1 EV), Intensity, Grain, and Vignette (0...100%). Each camera keeps its own values during the session; Reset restores only the current camera. Grain's percentage maps to the core's 0...0.15 amplitude. Keyboard arrows/Home/End and screen-reader adjustable actions are also supported. Close Adjust to switch cameras.
- Tap the top-bar ratio pill to cycle **16:9 → 4:3 → 1:1** for any camera. The ratio stays selected when changing cameras, and each captured preview keeps the framing used at shutter time.
- Cycle **AUTO / ON / OFF** flash, toggle the date, or flip cameras. CCD-R dims and disables the date switch. Flash hardware behavior depends on the device; the demo does not simulate physical illumination.
- Tap **Enable camera** for the native permission prompt. Declining keeps the bundled sample photo and working demo shutter. Permanently denied permission offers **Open settings**; unavailable camera hardware offers retry. Camera pauses while the preview modal or another app is open.
- Press the shutter for haptics, a white flash, and an updated thumbnail. Exposure, tint intensity, grain, and vignette update the viewfinder immediately. The thumbnail and latest frame retain the adjustments used at shutter time, even after further tweaks, Reset, or camera switches. Tap the thumbnail or reel button for the latest frame; close it with **×**, **Back to camera**, or Android back.

The screen uses three fixed zones: a compact control bar, a measured center viewfinder, and a minimal bottom dock. The center frame animates within its available space while the shutter stays above the bottom safe area, including with Adjust open at 390 × 844 and 320 × 568.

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

With a web preview running, `node work/verify-adjustments.cjs` runs the headless gesture, per-camera state, Reset, capture snapshot, Fuji styling, and 390 × 844 / 320 × 568 fit checks. It uses an existing Puppeteer installation; set `PUPPETEER_MODULE` to that package's absolute directory if it is installed outside this project. Results and screenshots go to `outputs/adjustments-verification.json` and the adjacent PNG files. Stop the preview server after verification.

Physical camera permission, flash hardware, front/back capture, and haptics should be inspected in Expo Go on a phone. Browser demo testing does not substitute for device verification.
