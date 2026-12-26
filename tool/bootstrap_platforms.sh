#!/usr/bin/env bash
# Creates the standard Flutter runners and installs the two Your PDF native engines.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
if [[ -d android || -d ios ]]; then
  echo "Android or iOS runner already exists; refusing to overwrite it."
  echo "To regenerate, move the existing runners out of the project first."
  exit 1
fi
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
flutter create --no-pub --platforms=android,ios --project-name your_pdf --org com.yourpdf "$temp/your_pdf"
cp -R "$temp/your_pdf/android" "$root/android"
cp -R "$temp/your_pdf/ios" "$root/ios"
cp native/android/MainActivity.kt android/app/src/main/kotlin/com/yourpdf/your_pdf/MainActivity.kt
cp native/ios/AppDelegate.swift ios/Runner/AppDelegate.swift
python3 - <<'PY'
from pathlib import Path
gradle = Path('android/app/build.gradle.kts')
if not gradle.exists():
    raise SystemExit('Expected a Kotlin Gradle Flutter template. Use Flutter 3.32.8.')
s = gradle.read_text()
s += '\n\ndependencies {\n    implementation("com.tom-roush:pdfbox-android:2.0.27.0")\n    implementation("com.google.mlkit:text-recognition:16.0.1")\n    implementation("com.google.mlkit:text-recognition-devanagari:16.0.1")\n}\n'
# The bundled ML Kit models require Android API 24 or newer.\ns = s.replace('minSdk = flutter.minSdkVersion', 'minSdk = 24')
gradle.write_text(s)
manifest = Path('android/app/src/main/AndroidManifest.xml')
s = manifest.read_text().replace('android:label="your_pdf"', 'android:label="Your PDF"')
manifest.write_text(s)
plist = Path('ios/Runner/Info.plist')
s = plist.read_text().replace('<string>Your Pdf</string>', '<string>Your PDF</string>').replace('<string>your_pdf</string>', '<string>Your PDF</string>')
s = s.replace('</dict>', '<key>NSCameraUsageDescription</key><string>Capture document pages to create a PDF on your device.</string><key>NSPhotoLibraryUsageDescription</key><string>Choose photos to create a PDF or recognize their text on your device.</string></dict>')
plist.write_text(s)
project = Path('ios/Runner.xcodeproj/project.pbxproj')
project.write_text(project.read_text().replace('IPHONEOS_DEPLOYMENT_TARGET = 12.0;', 'IPHONEOS_DEPLOYMENT_TARGET = 13.0;'))
PY
python3 tool/brand_icons.py
# Keep generated project configuration, but never add local SDK paths or keys.
echo 'Native runners are ready. Run flutter pub get, then flutter run.'
