# Your PDF

**Your documents. Your rules.** A private, offline-first Flutter PDF workspace designed for Android and iOS.

## Version 0.1.0 — mobile MVP

- Import PDFs into a private local library; search and share them.
- Read rendered PDF pages with pinch zoom.
- Merge PDF files; reorder, duplicate, rotate and remove individual pages.
- Extract selected pages (for example: `1, 3-5`).
- Convert JPEG/PNG images into an A4 PDF.
- Create image-based compressed copies with three quality presets or a target-size option, plus A4 copies.
- Add local text notes, ink and drawn signatures in the app; native PDF export of these marks is under cross-platform verification.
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

This is an early mobile MVP, not a store-ready release. No advanced existing-text editing, OCR, scanner, AI features, cloud sync, login, billing, web or desktop support yet. Annotations and signatures are saved locally. Exporting them into PDF copies is currently under cross-platform verification; do not rely on exported marks until that check passes. Password-protected PDFs are not supported. Page assembly may not preserve document-level metadata, interactive forms, bookmarks, or links. Compression and A4 sizing rasterize pages, so selectable text, links and form functionality are lost in the new copy. Target-size compression reports the actual size and whether it met the requested target. Originals remain unchanged.

## Architecture

- `lib/src/ui/` — Material 3 workspace, theme and page editor
- `lib/src/data/` — local document storage and filename validation
- `lib/src/engine/` — typed Dart/native PDF method-channel interface
- `native/` — Kotlin and Swift engine source templates
- `tool/bootstrap_platforms.sh` — generated mobile scaffolding and native integration
- `test/` — local storage and UI smoke tests
- `.github/workflows/` — Android/iOS build checks

**Local checks:** Dart analysis reported no issues and all five Flutter tests passed. Both mobile runners were generated. Native builds are checked separately by GitHub Actions and require real device/simulator testing before launch, particularly complex PDFs, rotation, encrypted/corrupted documents, and bulky scans. The Android debug APK is for development, not Play Store distribution. Verify all dependencies and their license notices before distributing.

## Project status

The Android/iOS Flutter MVP has PDF import, reading, page operations, local annotation editing, image-to-PDF and target-size compression. The native annotation export check is currently failing on both simulator and emulator and is being debugged. Scanner/OCR, measured viewer optimization, localization/accessibility audit and signed production builds remain open. See [release preparation](docs/RELEASE_READINESS.md) and [loop progress](docs/LOOP_PROGRESS.md).

Store submission is not prepared or approved. The checked-in Android release signing configuration still uses a debug key; production signing credentials are not in the repository.
