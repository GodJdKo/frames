# Frames for Android

The Windows app's interface (`windows/src/renderer`) running in a [Capacitor](https://capacitorjs.com) shell.
`web/studio.ts` does on the phone what the Electron main process does on Windows: it keeps the library in
the app's data folder with the same layout (`library.json`, `Assets/`, `Background/`, `Backups/`), downloads
pictures, imports files picked on the phone and shares exports and backups through Android's share sheet.

## Build

Needs Node 24, JDK 21 and the Android SDK.

    npm ci
    npm run build
    npx cap sync android
    cd native && ./gradlew assembleDebug   # → native/app/build/outputs/apk/debug/app-debug.apk

GitHub Actions builds the same APK (`.github/workflows/android.yml`). Run it by hand with "publish" ticked to
put it on the `android-preview` release.

The APK is signed with `native/app/frames-debug.keystore`, kept in the repository so that every build
installs over the previous one without losing the library.

## Not on Android yet

Research (the built-in browser), PDF and video export, sync with other devices.
