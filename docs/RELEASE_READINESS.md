# Your PDF — release preparation

## Store listing draft

**App name:** Your PDF  
**Short description:** Read, organize and compress PDFs on your device.  
**Subtitle:** A private workspace for PDFs

**Full description**

Your PDF is a simple workspace for documents. Import PDFs and images, read pages, combine files, reorder or rotate pages, extract pages, add notes and signatures, scan paper pages into PDFs, and save compressed or print-ready copies.

Files stay on your device. The app has no account requirement or cloud document upload. Image-to-PDF scanning and OCR use on-device processing.

Compression and A4 resizing create image-based copies. Those copies can lose selectable text, links, forms and other interactive features. The original file is kept unchanged. OCR text can be copied from the scan flow but is not embedded as a searchable layer in the PDF.

**Privacy summary draft:** The current app has no account, analytics or document upload service. Documents and annotation sidecars are stored locally. Review this statement against the final permissions and dependencies before store submission.

## Screenshots to capture on real devices

Capture actual screens after the flows pass on physical Android and iPhone devices:

1. Library and recent documents
2. PDF reader with page navigation
3. Page organizer with reorder controls
4. Annotation/signature editor and exported PDF
5. Compression result with actual size and rasterization warning
6. Multi-page scan and OCR text extraction

Use store-required dimensions and locale-specific screenshots at submission time. No screenshots are included yet.

## Release build preparation

### Android

The current Gradle release build type uses the debug signing key. It is not a production release configuration. Create an upload key outside the repository and configure the build to read the keystore and credentials from protected CI secrets or a local ignored file. Never commit the keystore or passwords.

Then build and inspect:

```sh
flutter build appbundle --release
```

Confirm the application ID, version code/name, app icon, permission declarations, privacy disclosures and Play Console listing before upload.

### iOS

A signed iOS archive requires macOS, an Apple Developer team, a distribution certificate and provisioning. Configure signing in Xcode or protected CI secrets, then archive and validate it. Do not commit certificates, profiles or passwords.

Confirm the bundle identifier, version/build number, privacy answers, icon, screenshots and App Store Connect listing before upload.

## Current verification

**Android CI run 98 (commit `775537a`): passed.** Flutter analysis, all 16 Flutter tests, debug APK build and Android emulator integration passed. The emulator's native OCR integration recognized `YOUR PDF TEST 12345`; annotation export rendered 68 red signature pixels; page assembly and compression stages passed.

**iOS:** the iOS job remains queued without a runner. The latest iOS simulator build, native integration and Vision OCR have not been verified. Do not treat the app as cross-platform release-ready until those checks complete.

## Remaining release work

- Get an iOS GitHub Actions runner and pass iOS build/native integration, including OCR and annotation export.
- Audit and fix screen-reader labels, contrast and text scaling.
- Add and verify Hindi localization (or explicitly choose the supported language set).
- Measure viewer/thumbnail performance before and after cache changes on representative devices.
- Test import, merge ordering, scan, export, compression, cancellation and large/error files on physical Android and iPhone devices.
- Capture genuine store screenshots and finalize icons, privacy disclosures and store copy.
- Configure and verify signed Android/iOS release builds with the owner's signing credentials.
- Store upload and publication require the owner's explicit approval.

## Known functional limits

- OCR results are available to copy, but are not embedded as a searchable text layer in scanned PDFs.
- Camera scanning does not currently provide automatic crop or deskew.
- Compression and A4 resize rasterize pages and may remove selectable text, links and forms; originals are preserved.
- Hindi glyph coverage for flattened Android text annotations still needs device verification.
