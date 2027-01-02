# Publishing guide

Matriks builds for the web, Android, Windows, Linux, iOS and macOS. This guide covers the web, Google Play, the App Store and the Microsoft Store. Accounts, fees, production signing and store submission belong to the release owner. Store rules change, so check the linked guides when submitting.

## Before any release

1. Set the version in `pubspec.yaml`.
2. Run the checks in [CONTRIBUTING.md](../CONTRIBUTING.md). Try the main flows on the target device, including a screen reader and large text.
3. Prepare screenshots and descriptions in all five languages, a support address and a privacy page. The app has no accounts and stores its preferences on the device; the web host keeps its own access logs.
4. Say in the description that eigen analysis covers 2×2 and 3×3 matrices only. Within those sizes its results are exact.
5. To change the app icon, replace `assets/branding/matriks.png` and run `python tool/export_branding.py` (needs Pillow).

## Web

Every push to `main` that passes CI is deployed to <https://iacbi.github.io/matriks/>. To host it elsewhere:

1. Build with `flutter build web --release --no-web-resources-cdn`. The flag bundles CanvasKit instead of loading it from Google's CDN. Add `--base-href /path/` when the site is not at the root of its domain.
2. Run `node tool/add_csp.mjs` to add the Content Security Policy, then `node --test tool/web_smoke_test.mjs` to start the build in Chrome.
3. Upload all of `build/web` to a static host that serves HTTPS.
4. On the live address, check a page reload, the five languages, saved settings, math symbols and a mobile browser. Then turn the network off and reload: `web/offline_worker.js` should open the app after one online visit.
5. Keep the previous build so it can be restored.

[Flutter: web deployment](https://docs.flutter.dev/deployment/web)

## Google Play

1. Open a Play Console developer account and complete identity verification.
2. Keep the application ID `com.matrixeducator.matriks`. It cannot change after the first release, because the store treats another ID as another app.
3. Create an upload key and back it up outside the source tree:

   ```sh
   keytool -genkeypair -v -keystore <safe-path>/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

4. Create `android/key.properties`. Git ignores this file and every `.jks` and `.keystore` file. A relative `storeFile` is resolved from `android/app`.

   ```properties
   storePassword=<password>
   keyPassword=<password>
   keyAlias=upload
   storeFile=<safe-path>/upload-keystore.jks
   ```

   Without this file a release build is signed with the debug key, which the store rejects, and the build ends with a warning that says so.
5. Build with `flutter build appbundle --release`.
6. Check the signature with `keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab`. The certificate must not be `CN=Android Debug`. For an APK, use `apksigner verify --print-certs`.
7. Upload the bundle, then complete the data safety form, the content rating and the testing your account requires.
8. Test on devices, submit for review, and roll out in stages.

[Flutter: Android deployment](https://docs.flutter.dev/deployment/android)

## Apple App Store

CI compiles the iOS app without signing it, and it has never been run. Signing and testing it need a Mac with Xcode.

1. Join the Apple Developer Program and set the team and signing in Xcode.
2. Test on an iPhone and an iPad, then build with `flutter build ipa --release`.
3. Upload to App Store Connect and test through TestFlight.
4. Complete the privacy details, age rating and store content, then submit for review.

[Flutter: iOS deployment](https://docs.flutter.dev/deployment/ios)

## Microsoft Store

1. Reserve the app name in Partner Center and note the identity and publisher it assigns.
2. Turn on Windows Developer Mode, because Flutter plugins need symbolic links, and install the Visual Studio C++ tools.
3. Build with `flutter build windows --release`.
4. Package the whole `build/windows/x64/runner/Release` folder as MSIX with that identity. The executable needs its DLLs and `data` folder.
5. Test the package on a clean Windows machine, then submit it.

The store is also the simplest way to a signed app: [Microsoft signs an MSIX package itself](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options) after certification, free of charge. It does not do so for MSI or EXE installers.

Outside the store the executable is unsigned until the owner has a certificate. Checked on 2027-01-02:

- **[SignPath Foundation](https://signpath.org/terms)** signs open source projects free of charge, with its own name as the publisher. The project has to apply, have a release already, and publish a code signing policy.
- **An OV certificate** costs about 150 to 300 US dollars a year and needs a hardware token or HSM.
- **Azure Artifact Signing** accepts individuals only from the USA and Canada, and organizations also from the EU and the UK.

A certificate does not remove the SmartScreen warning at once; a new file first has to gain reputation.

[Flutter: Windows deployment](https://docs.flutter.dev/deployment/windows)
