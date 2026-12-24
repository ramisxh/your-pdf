# Loop engineering progress

## A. Android emulator integration

**Acceptance:** `flutter analyze`, all Flutter tests, Android debug APK build, Android native integration test, and iOS simulator build/integration test pass.

**Baseline (CI run 14, commit `84608d9`):** analysis, Flutter tests, Android APK build and upload passed. iOS simulator build and native integration test passed. Android emulator booted, but its integration-test Gradle build began installing NDK 26.3 after CI disk cleanup removed the existing NDK. Flutter's Android plugins require NDK 27.0.12077973. The Android runner then received a shutdown signal during the Gradle build.

**Change (commit `0c62a58`):** pin the Android project to NDK 27.0.12077973, preserve the NDK during cleanup, and reduce emulator RAM to 2048 MB with a 512 MB heap.

**Checks:** CI run for this change is pending. No pass is claimed yet.

**Second diagnosis:** The NDK fix installed the correct NDK and the APK build passed, but the emulator step still ended with a runner shutdown while Gradle was assembling the integration-test APK. No native-test diagnostic marker appeared. The Android Gradle template allowed an 8 GB heap alongside an emulator that reserves 2.5 GB, creating a credible memory-pressure cause.

**Second change:** Reduce the Gradle heap to 2 GB, metaspace to 1 GB, and code cache to 256 MB so Gradle and the emulator can coexist.

**Checks:** New CI run pending.

**Remaining risks:** CI may still shut down for another infrastructure or emulator reason; inspect the next full log.
