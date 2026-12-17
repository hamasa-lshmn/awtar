# Android APK (Capacitor) — build notes

The web app in the repo root is the core. Capacitor wraps it in a WebView and produces an
installable, sideloaded APK with no Play Store.

## What is already done

* The app is a static site with no build step, no server calls and no analytics.
* Fonts, the Basic Pitch model (0.9 MB) and the JS bundle are committed, so the first launch
  works offline. The only runtime fetches are same-origin files.
* `mobile/capacitor.config.json` points the WebView at the bundled `www/` copy of the site.

## Build (needs Android SDK + JDK 17 on the build machine)

```bash
# 1. copy the web app into the Capacitor web dir
mkdir -p mobile/www && rsync -a --delete ./ ./mobile/www \
  --exclude mobile --exclude .git --exclude node_modules --exclude tests --exclude bench

# 2. install Capacitor
cd mobile
npm install                     # @capacitor/core, @capacitor/cli, @capacitor/android
npx cap add android             # first time only
npx cap sync android

# 3. build the APK
cd android
./gradlew assembleDebug         # debug build, installable by sideload
./gradlew assembleRelease       # signed release build (needs the keystore below)
```

Environment this needs: `ANDROID_HOME` with `platform-tools`, `build-tools;34.0.0`,
`platforms;android-34`, and JDK 17. You do not need any of it locally: `.github/workflows/android.yml`
builds a debug APK on GitHub's runners on every push and uploads it as the `awtar-debug-apk`
artifact. The APK has not been installed or run on a phone yet, so its runtime behaviour
(microphone, fps, analysis time) is unverified.

## Signing (do this once, keep the file forever)

```bash
keytool -genkeypair -v \
  -keystore awtar-release.keystore \
  -alias awtar \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -storepass "$(openssl rand -base64 24)" \
  -dname "CN=Hamasa El Shamy, O=Awtar, C=EG"
```

* `awtar-release.keystore` **must never be committed** (`.gitignore` already excludes `*.keystore`, `*.jks`, `keystore.properties`).
* The store password and key password must be kept with the file. Losing either means new
  builds can never update the same installs — Android will refuse to install over the old app
  and the user would have to uninstall first, losing their library.
* Put the passwords in `mobile/android/keystore.properties` (git-ignored) and reference them from
  `android/app/build.gradle` `signingConfigs.release`.

## WebView capability check (flag before promising a feature)

| Feature | Android WebView reality | Decision |
| --- | --- | --- |
| `getUserMedia` (microphone) | Works, but the host app must handle `WebChromeClient.onPermissionRequest` and hold `RECORD_AUDIO`. Capacitor does not grant it by default. | Needs a small native patch (grant `RESOURCE_AUDIO_CAPTURE` in `MainActivity`) before the tuner works in the APK. **Must be tested on device.** |
| `AudioContext` / decode | Works | fine |
| `AudioWorklet` | Supported in modern WebView (Chrome 66+); requires the WebView to be updated on the device | fine on Android 8+ with an updated WebView |
| Canvas 2D visuals | Works, but the WebView is slower than Chrome; measure fps on device | measure |
| tfjs WebGL (Basic Pitch) | Works on most devices, falls back to CPU. CPU is ~2× realtime on this machine, slower on a phone | keep the 2-minute cap and progress bar |
| **WebGPU (Demucs HQ mode)** | **Not available in Android WebView.** Chrome on Android ships WebGPU only on recent versions/flags, and the WebView does not expose it. | **Do not ship Demucs in the APK.** Fallback: run Demucs server-side (Vercel function + GPU is not available on Vercel's free tier) or offer stem separation as a desktop-only web feature. Needs a decision. |
| PWA install prompt | Not applicable inside an APK | drop from the APK |

## What is measured so far (desktop Chrome, not the APK)

* Page load on the live site: 1.1 s (`networkidle2`, 390 px viewport).
* 21 s audio file → full analysis: 370 ms.
* Basic Pitch: 3 s audio → 6.0 s inference (CPU), 12 s clip → 25 s end-to-end in the app.
* These must be re-measured inside the APK on a real phone; nothing above is a device number.
