# Course Fisher

Flutter student app for the Course Fisher platform — course discovery, enrolment,
eSewa checkout, lecture playback, and push notifications.

- **Bundle id / applicationId:** `com.coursefisher.app`
- **Backend:** `https://linking-dreams-backend.onrender.com` (`AppConfig.baseUrl`)
- **Firebase project:** `course-fisher-2f8f2` (FCM + Crashlytics)

## Getting started

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # freezed / json_serializable
flutter run
```

`android/local.properties` and `android/key.properties` are untracked — see
signing, below.

## Checks

```bash
flutter analyze   # must be clean for lib/ and test/
flutter test      # 170 tests
```

The only expected `analyze` output is a handful of `info`s from the vendored
`esewa_flutter_sdk/`, which is third-party code kept verbatim.

## Release signing

The upload keystore is **not** in the repo. Without it, release builds fall back
to the debug key and print a warning — fine for `flutter run --release` locally,
rejected by Play on upload.

```bash
keytool -genkey -v -keystore ~/course-fisher-upload.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias upload
cp android/key.properties.example android/key.properties   # then fill it in
```

> Back the `.jks` and its passwords up somewhere outside the repo. Losing the
> upload key means never being able to publish an update to the same listing.

## Building for release

```bash
flutter build appbundle --release \
  --obfuscate --split-debug-info=build/symbols

flutter build ipa --release \
  --obfuscate --split-debug-info=build/symbols
```

`--obfuscate` strips Dart symbol names; `--split-debug-info` writes the symbol
files needed to read a crash trace afterwards. **Keep `build/symbols` for every
version you ship** — without the matching files, that release's Crashlytics
traces cannot be deobfuscated. Android's R8 mapping file is uploaded
automatically by the Crashlytics Gradle plugin.

### Google Sign-In on Play builds

Play re-signs every upload with its App Signing key, so the upload keystore's
SHA-1 is never what Play users run — and the SHA-1 shown in Play Console ›
Setup › App signing has been observed to differ from the certificate Play
actually ships. Google matches the app by package name + SHA-1 of the
**installed** APK, so read it off a phone that installed from Play:

```bash
scripts/play_installed_signer.sh            # one device connected
scripts/play_installed_signer.sh prod SERIAL # pick a device
```

Register the printed package name + SHA-1 as an Android OAuth client in Google
Auth Platform › Clients (same Cloud project as the web `serverClientId`), and
also the certificates from Play Console › App signing › "Download certificates"
(`keytool -printcert -file deployment_cert.der`). Nothing in the app changes:
only the web client id is referenced in code. Re-run the script after every key
change or if Play sign-in breaks while sideloads still work.

## Crash reporting

Everything funnels into `ErrorReporter` (`lib/core/error/`):

- `bootstrap()` routes `FlutterError.onError`, `PlatformDispatcher.onError`, the
  guarded zone, and the bloc observer into it.
- `CrashlyticsErrorReporter` logs to the console *and* uploads. Uploads are
  skipped in debug so hot-reload noise stays out of the dashboard.
- `ConsoleErrorReporter` is the console-only variant, kept for tests.

To verify the pipeline end to end, ship a release build to a device, trigger a
crash, relaunch (reports upload on the *next* start), then check the Firebase
console.

## Logging and debug tooling

Nothing logs and no debug surface exists in a release build. Every gate leads
with `kDebugMode`, which is a compile-time constant, so the AOT compiler folds
the branch away and drops the code behind it — the tooling isn't merely inert in
a shipped build, it isn't linked into it.

| Gate | What it drops |
| --- | --- |
| `AppLogger._emit` / `.e` | `developer.log`, `debugPrint`, and the log strings themselves |
| `NotificationPayloadLog.page/row/push` | Full `jsonEncode` of every push and notification page |
| `AppRouter.debugLogDiagnostics` | go_router printing every redirect and route change |
| `ApiClient` | `PrettyDioLogger` and the `debug_deck` network interceptor |
| `App.builder` | `DebugToolsHost` overlay around the whole widget tree |
| `main()` | `DebugTools.init` and the `debug_deck` route observer |

Consequences worth knowing:

- **Crashlytics is the only error sink in release.** `CrashlyticsErrorReporter`
  still calls `AppLogger.e` first, but that is a no-op in a shipped build; the
  upload below it is what survives. Don't add an early return above it.
- **`kDebugMode` must come first** in any `&&` you add — e.g.
  `if (kDebugMode && DebugTools.enabled)`. It short-circuits, so
  `DebugTools.enabled` is never evaluated in release, where `DebugTools.init`
  never ran.
- **`debug_deck` stays a regular dependency**, not a dev dependency: `lib/`
  imports it, and imports are resolved at compile time regardless of what
  tree-shaking later removes. Moving it would break the release build.
- To debug a release-mode problem, build `--profile` (where `kDebugMode` is also
  false) or temporarily flip `AppConfig.enableLogging`.

## Release checklist

1. Bump `version:` in `pubspec.yaml` **and** `AppConstants.appVersion` —
   `test/app_version_test.dart` fails if they disagree.
2. `flutter analyze && flutter test` are clean.
3. `android/key.properties` is present and points at the real upload keystore.
4. Build with `--obfuscate --split-debug-info`, and archive `build/symbols`.
5. Smoke-test on a physical device in release mode: sign-in (email + Google),
   an eSewa checkout end to end, a push notification tap into a deep link.

## Known follow-ups

- **Push notification title.** The FCM `notification.title` is set by the
  backend and still reads "Linking Dreams". The app was renamed to
  "Course Fisher"; the server needs the same change.
- **eSewa live merchant.** The real checkout takes `environment`, `clientId`,
  and `secretId` from the backend's `initiatePayment` response, so going live is
  a *backend* merchant-config change. The credentials in `AppConfig` are eSewa's
  public `EPAYTEST` pair and feed only `debugOpenEsewaBypassIntent()`, which is
  `kDebugMode`-gated.
- **Duplicate `appName`.** Both `AppConstants.appName` and `AppNames.appName`
  hold the display name; they must be changed together.
- **iOS push capability.** "Push Notifications" + an APNs key must be added in
  Xcode; that can't be committed from here.
