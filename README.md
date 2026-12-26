# Your PDF

**Your documents. Your rules.** A private, offline-first Flutter PDF workspace designed for Android and iOS.

## Version 0.1.0 — mobile MVP

- Import PDFs into a private local library; search and share them.
- Read rendered PDF pages with pinch zoom.
- Merge PDF files; reorder, duplicate, rotate and remove individual pages.
- Extract selected pages (for example: `1, 3-5`).
- Convert JPEG/PNG images into an A4 PDF.
- Create image-based compressed copies with three quality presets or a target-size option, plus A4 copies.
- System, light and dark appearance.
- Original documents are preserved by export-as-copy.

All PDF processing occurs on-device; no server, analytics, accounts, or AI keys are required.

## Run locally

Install Flutter **3.32.8**, Android Studio with an Android SDK or Xcode on macOS, and Python 3. On a Mac install CocoaPods if required by Flutter. Then:

```bash
git clone https://github.com/ramisxh/your-pdf.git
cd your-pdf
flutter pub get
flutter analyze
flutter test
flutter run
```

The bootstrap script generates standard Flutter runner projects and integrates the Kotlin Android engine (Android PdfRenderer + Apache-licensed PDFBox-Android) and Swift iOS engine (PDFKit + UIKit). It refuses to overwrite existing runner directories. The generated Android and iOS runners are checked in; use bootstrap only if regenerating them from scratch. Android APK: `flutter build apk --debug`. iOS simulator: `flutter build ios --simulator --debug --no-codesign`; a signed iOS release requires a Mac and Apple Developer account.

## What is intentionally not included

This is an early mobile MVP, not a store-ready release. No advanced existing-text editing, OCR, scanner, AI features, cloud sync, login, billing, web or desktop support yet. Annotations and signatures are saved locally and included in exported copies; editing PDF annotation objects in other apps is not synchronized back to the sidecar. Password-protected PDFs are not supported. Page assembly may not preserve document-level metadata, interactive forms, bookmarks, or links. Compression and A4 sizing rasterize pages, so selectable text, links and form functionality are lost in the new copy. Target-size compression reports the actual size and whether it met the requested target. Originals remain unchanged.

## Architecture

- `lib/src/ui/` — Material 3 workspace, theme and page editor
- `lib/src/data/` — local document storage and filename validation
- `lib/src/engine/` — typed Dart/native PDF method-channel interface
- `native/` — Kotlin and Swift engine source templates
- `tool/bootstrap_platforms.sh` — generated mobile scaffolding and native integration
- `test/` — local storage and UI smoke tests
- `.github/workflows/` — Android/iOS build checks

**Local checks:** Dart analysis reported no issues and all five Flutter tests passed. Both mobile runners were generated. Native builds are checked separately by GitHub Actions and require real device/simulator testing before launch, particularly complex PDFs, rotation, encrypted/corrupted documents, and bulky scans. The Android debug APK is for development, not Play Store distribution. Verify all dependencies and their license notices before distributing.

## Next milestones

1. Test on physical Android and iPhone; harden malformed/large document handling.
2. Persist appearance settings, improve viewer and thumbnail cache, file import/merge ordering.
3. Add annotations, signature, scanner/OCR and accurate target-size compression.
4. Prepare store screenshots, accessibility and localization.
5. Add optional paid AI tools after core user validation.
