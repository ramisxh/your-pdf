# Your PDF — release preparation

## Store listing draft

**App name:** Your PDF  
**Short description:** Read, organize and compress PDFs on your device.  
**Subtitle:** A private workspace for PDFs

**Full description**

Your PDF is a simple workspace for your documents. Import PDFs and images, read pages, combine files, reorder or rotate pages, extract pages, and save compressed or print-ready copies.

Your files stay on your device. Your PDF does not require an account and does not upload documents to a cloud service.

Compression and A4 resizing create image-based copies. Those copies can lose selectable text, links, forms and other interactive features. Your original file is kept unchanged.

**Privacy summary draft:** The current app has no account, analytics or document upload service. Documents and annotation sidecars are stored locally. Review this statement again if any dependency, permission, or feature changes before store submission.

## Screenshots to capture on real devices

Capture actual app screens after the product flows pass on physical Android and iPhone devices. Keep the same story and wording on both platforms.

1. Library and recent documents
2. PDF reader with page navigation
3. Page organizer with reorder controls
4. Annotation/signature editor after export round-trip is verified
5. Compression result showing actual size and the rasterization warning
6. Image-to-PDF or scanner flow, after scanner/OCR is implemented

Use final store-required dimensions and locale-specific screenshots at submission time. No screenshots are included yet because only CI simulators are available here, and the export flow is still under repair.

## Release build preparation

### Android

The current Gradle release build type signs with the debug key. That is development-only and must be replaced before release. Create a private upload key outside the repository, store its credentials in a secure CI secret store or local ignored file, and configure the release signing block to read those values. Never commit the keystore or passwords.

After release signing is configured and verified:

```sh
flutter build appbundle --release
```

Confirm the Android application ID, version code, version name, app icon, permission declarations, and Play Console listing before uploading.

### iOS

A signed iOS archive requires macOS, an Apple Developer team, a distribution certificate and provisioning. Configure signing in Xcode or protected CI secrets. Then archive and validate the app using the selected distribution method. Do not commit certificates, profiles, or passwords.

Confirm the bundle identifier, version/build number, privacy answers, icon, screenshots and App Store Connect listing before uploading.

## Release blockers

- Android annotation/signature PDF export passed CI; the iOS simulator job is still queued, so cross-platform export is not closed.
- Scanner and on-device image OCR are implemented, but no device-recognition test has passed yet. Scan output is image-only; OCR text is not embedded as a searchable layer.
- A bounded thumbnail cache is implemented and unit-tested; before/after performance measurements on physical devices are still missing.
- Accessibility and Hindi localization have not had a completed audit.
- No real-device screenshots or Android/iOS signing credentials are available here.
- No production build has been signed or uploaded. Store publication needs an explicit release decision.

## Pre-submit checks

- Android: analysis, unit/widget tests, debug build and native emulator integration.
- iOS: simulator build and native simulator integration.
- Physical Android and iPhone: import, open, annotate, export, scan/OCR, compression, share, cancellation and large-file behavior.
- Check text scaling, screen reader labels, contrast, localization, privacy disclosures, dependency licenses, app icons and store screenshots.
- Sign Android and iOS artifacts with the owner's release credentials and verify the final artifacts before store upload.
