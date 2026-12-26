# OMNIServers for Android

Remote control for OMNIServers (Mac today; Windows/Linux when their Remote API lands), written in Kotlin + Jetpack Compose with its own design system (no Material components).

- Pair with the pairing code from the desktop app (Settings → Remote API), or try the built-in demo.
- Servers: start/stop, live status. Detail: overview ring and tiles, console with quick commands, players (op/kick).
- Build: `./gradlew :app:assembleDebug` (JDK 21; Android SDK path in `local.properties`).
- Tests: `./gradlew :app:testDebugUnitTest`.
- Look: `docs/design.md` in the repo root. Colours come from `docs/design-tokens.json` through `scripts/gen_tokens.py` (dark only).
- Allo font: SIL OFL, see `licenses/Allo-OFL.txt`. Lucide icons: ISC, see `licenses/Lucide-LICENSE.txt`. Both licences are also inside the APK.
- Not yet: QR pairing, host-a-server-on-the-phone mode, release signing.

## Android hosting spike

The first runtime check was performed on the arm64 emulator on 2026-11-03. The
bundled OpenJDK 21 runtime starts from an ADB shell when
`LD_LIBRARY_PATH=<runtime>/lib` is set, but the application UID cannot execute
`<runtime>/bin/java` from `/data/local/tmp`, either directly or through
`/system/bin/sh` (`Permission denied`). This confirms Java works on the device,
but does not yet prove that an Android app can launch it.

The next implementation step is an Android-native launcher that loads the Java
runtime through the app's native-library mechanism; copying an executable into
app storage or importing the Fortinet interception certificate is not an
acceptable workaround.
