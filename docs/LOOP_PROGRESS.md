# Loop engineering progress

## A. Android emulator integration

**Acceptance:** `flutter analyze`, all Flutter tests, Android debug APK build, Android native integration test, and iOS simulator build/integration test pass.

**Baseline (CI run 14, commit `84608d9`):** analysis, Flutter tests, Android APK build and upload passed. iOS simulator build and native integration test passed. Android emulator booted, but its integration-test Gradle build began installing NDK 26.3 after CI disk cleanup removed the existing NDK. Flutter's Android plugins require NDK 27.0.12077973. The Android runner then received a shutdown signal during the Gradle build.

**Change (commit `0c62a58`):** pin the Android project to NDK 27.0.12077973, preserve the NDK during cleanup, and reduce emulator RAM to 2048 MB with a 512 MB heap.

**Checks:** CI run for this change is pending. No pass is claimed yet.

**Remaining risks:** The Android emulator may still be stopped by CI runner resource limits. If it fails again, inspect the new full job log and distinguish emulator startup, Gradle build, and PDF test failures.
