# Loop engineering progress

## A. Android emulator integration

**Acceptance:** `flutter analyze`, all Flutter tests, Android debug APK build, Android native integration test, and iOS simulator build/integration test pass.

**Baseline (CI run 14, commit `84608d9`):** analysis, Flutter tests, Android APK build and upload passed. iOS simulator build and native integration test passed. Android emulator booted, but its integration-test Gradle build began installing NDK 26.3 after CI disk cleanup removed the existing NDK. Flutter's Android plugins require NDK 27.0.12077973. The Android runner then received a shutdown signal during the Gradle build.

**Change (commit `0c62a58`):** pin the Android project to NDK 27.0.12077973, preserve the NDK during cleanup, and reduce emulator RAM to 2048 MB with a 512 MB heap.

**Checks:** CI run for this change is pending. No pass is claimed yet.

**Second diagnosis:** The NDK fix installed the correct NDK and the APK build passed, but the emulator step still ended with a runner shutdown while Gradle was assembling the integration-test APK. No native-test diagnostic marker appeared. The Android Gradle template allowed an 8 GB heap alongside an emulator that reserves 2.5 GB, creating a credible memory-pressure cause.

**Second change:** Reduce the Gradle heap to 2 GB, metaspace to 1 GB, and code cache to 256 MB so Gradle and the emulator can coexist.

**Checks:** New CI run pending.

**Second result (CI run 17, commit `5a13b6e`):** Lowering Gradle heap exposed a deterministic failure before emulator startup: Jetifier ran out of Java heap while transforming Flutter's x86 debug runtime. This confirms the 8 GB setting had been masking an unnecessary/expensive transform rather than proving emulator memory pressure alone.

**Third change:** Disable Jetifier while retaining AndroidX. The app's Flutter plugins use AndroidX, and the bundled PDFBox Android release uses AndroidX AppCompat. Keep the 2 GB Gradle heap and rerun all checks.

**Checks:** New CI run pending.

**Third result (CI run 18):** With Jetifier disabled, Flutter analysis, all unit/widget tests, and the Android APK build pass. The full API 35 Google APIs emulator still does not become usable in the runner.

**Fourth change:** Move the integration test to the Android Test Device image (API 34, x86_64, `google_atd`) with the existing reduced RAM settings.

**Checks:** CI run pending.

**Remaining risks:** If the test device boots but the native test fails, investigate the emitted native-test stage marker before changing engine code.

**Fifth diagnosis (CI run 19):** The API 34 `google_atd` emulator did not fail inside the test. Its process exited before boot because AVD creation needed 7372.80 MB for userdata while the runner had 3196.49 MB free. The existing cleanup only removed dotnet, Boost, and CodeQL.

**Fifth change:** Expand the pre-emulator cleanup to remove unused hosted runner payloads (`/opt/ghc`, Chromium, and PowerShell), while preserving the Android SDK/NDK required by the app build. This should leave enough space for emulator userdata without hiding emulator failures.

**Checks:** CI run pending; A remains blocked until Android integration succeeds.

**Sixth result (CI run 21, commit `f7cabd8`, attempts 1–3):** The added cleanup has not been exercised. Each Android job was marked failed before a runner was assigned (`runner_id: 0`), with no steps or downloadable logs; iOS also failed before runner assignment on attempts 1–2 and remains queued on attempt 3. GitHub's public status page reports Actions operational. This is a runner provisioning/account-level blocker, not an application test failure. No claim is made that the disk fix passed.

**Next check:** Trigger one new push workflow run after recording this result. If it also fails with `runner_id: 0`, collect the job URL and ask the repository owner to check GitHub Actions billing/usage limits and repository Actions policy; the available repo integration exposes no runner error details to distinguish those causes.

**Seventh result (CI run 22, commit `fa1673b`):** Both jobs failed within seconds before runner assignment (`runner_id: 0`); neither has steps or logs. GitHub's public status page reported Actions operational at the time. This makes an account/repository Actions policy or billing budget restriction a plausible cause, but the available GitHub connection cannot read billing settings or a runner rejection annotation. No code or emulator change can be justified from this evidence.

**Verification needed outside repository access:** Check the owner's GitHub Actions usage/budget and repository Actions policy for a block, then rerun CI. The Android emulator disk-space fix remains unverified until a runner starts.

**Eighth result (CI run 23, attempt 2):** Android and iOS runners were assigned successfully. Android `flutter analyze`, all 6 Flutter tests, debug APK build and artifact upload passed; the API 34 emulator integration test completed with 1 test passed and all native PDF stage markers (create, count, render, assemble, compress). iOS simulator debug build and native integration completed with 1 test passed and the same native stages. This closes A's acceptance criteria on CI. The repository is now public; the earlier no-runner/zero-dollar Actions block is no longer preventing jobs from starting. Physical-device testing remains outstanding.


## B1. Target-size compression

**Acceptance:** User can enter an output size target. The app tries progressively smaller on-device raster settings, saves the smallest successful copy, reports the actual result and whether the target was met, preserves the source, and cleans temporary candidates. The rasterization warning remains visible.

**Implementation:** Added a tested compression service and a target-size option to the existing compression dialog. Invalid targets are rejected before processing. If no candidate reaches the target, the smallest generated copy is retained and the result clearly says the target was not met.

**Focused tests:** target met/stops early, target unattainable/keeps smallest candidate, invalid target/no candidate. All three passed in CI run 29.

**Checks:** CI run 29 passed Flutter analysis, all Flutter tests, Android debug APK build, Android emulator integration and iOS simulator build. CI run 29 iOS native integration remains marked in progress; the same iOS integration test passed in CI run 23. Physical-device rendering quality and target-size behavior remain for Ramish to verify.

**Risks:** Compression rasterizes pages, so the output loses selectable text, links, and forms.


**Loop correction:** CI run 25/26 exposed two analyzer issues before tests ran: unsupported digit separators in the new test and a malformed filename expression introduced while patching the UI. Both are corrected in commit `f316aa9`; slice remains unaccepted until CI passes.


**Second loop correction:** CI run 27 identified a malformed splice at the end of the target-compression handler after the earlier filename and test fixes. The handler and dialog are now rebuilt from the verified base app source in commit 0bfba81. The slice is still pending until analysis, tests, Android and iOS checks pass.


**Third loop correction:** Run 28 found one remaining unsupported digit separator in the test's expected byte count. It is removed in this commit. Run 28's iOS job was still queued when Android analysis failed; the corrected run will provide a new full platform result.


## B2. Annotation storage and editor tools

**Acceptance:** Users can add text notes, draw ink, create/place a drawn signature, reopen marks, edit text notes, and delete the most recent mark. Marks are stored locally per source PDF page in a sidecar under app-private storage; originals remain unchanged.

**Implementation:** Added typed mark data and JSON persistence, wired persistence into the editor, and added text/ink/signature overlay tools with page navigation.

**Focused checks:** Store round-trip, edit, delete and page isolation tests passed in CI run 31; Flutter analysis and all Flutter tests passed.

**Checks:** Android debug APK and emulator integration passed; iOS simulator build passed. CI run 31 passed both Android and iOS native integration.

**Known gap:** Current marks display and persist in Your PDF; they are not yet flattened into the exported PDF copy. That export integration is a separate required slice before this feature is complete.


## B3. Export saved marks into PDF copies

**Acceptance:** Text notes, ink and signatures saved in the app sidecar are also written into exported PDF copies as page content/annotations on both mobile engines. Originals remain unchanged. Native integration tests render a saved signature and verify its color in the exported copy.

**Implementation:** Added mark payloads to the page assembly channel. Android appends text and vector strokes using PDFBox; iOS creates FreeText and Ink annotations with PDFKit. The Dart editor loads all page marks before export.

**Focused verification:** Added a cross-platform native round-trip integration test for a visible signature. CI pending.

**Known limits:** Android visible text uses PDFBox Helvetica and may not render every Unicode script; verify Hindi text handling before claiming it. Annotations remain editable in the app sidecar; PDF exports carry visible page marks.


**B3 loop diagnosis:** CI run 33 passed analysis, Flutter tests, both simulator builds, but Android native export did not show red ink at a single sampled point. The test is being widened to scan the rendered page for red pixels so it distinguishes a point-placement mismatch from missing exported marks. B3 remains pending.


## B3 export loop update (2026-12-26)

**Failure confirmed:** CI run 46 (commit `32da936`) passed Android analysis, unit/widget tests and debug APK build, but Android emulator and iOS simulator both completed the native round-trip through assembly and reported **0 red pixels** for the exported signature. The widened pixel scan failed on both platforms, so the earlier export implementation is not accepted.

**Diagnostic change:** Native Android/iOS assembly now returns the number of marks received and processed. Dart compares that with the serialized page mark count and throws a specific `PDF_MARK_EXPORT` error when they differ. This will separate a missing channel payload from a rendering/embedding issue. CI run 51 caught one Dart interpolation lint in this check; the lint was corrected in the next commit.

**Current verification:** CI run 57 has passed Flutter analysis and all Flutter tests, including four thumbnail cache tests. Android debug APK build is in progress; Android emulator and iOS simulator results are still pending. The mark-count diagnostic has not yet been verified by a complete native run.

## C1. Bounded thumbnail cache

**Acceptance:** Avoid repeated native renders for the same source revision/page/width, invalidate when the source file changes, and keep retained image bytes under a fixed memory budget.

**Implementation:** Added an LRU cache keyed by path, file size, modification time, page and render width; wired page previews through it. Images larger than the total budget are returned but not retained.

**Focused tests:** Cache hit, least-recently-used eviction, oversize image rejection, and explicit invalidation. CI run 57 analysis and all Flutter tests passed with these tests. Mobile build/integration results remain pending.

## D. Release material preparation

**Completed:** Added a store listing draft and Android/iOS signing instructions with explicit credential boundaries in `docs/RELEASE_READINESS.md`. Corrected README status to mark annotation export as unverified and production signing as unavailable. No store assets were fabricated and no build was signed or uploaded.

**Still open:** Actual screenshots need successful physical-device flows; accessibility/localization audit and implementation are not complete; production release configuration still needs private owner signing credentials and must not be distributed before explicit approval.


## B3 latest loop result (CI run 88)

**Android acceptance:** Passed. The native response reported 1 mark and 1 vector; the emulator rendered 68 red signature pixels and the native PDF round-trip integration test completed successfully. Flutter analysis, all Dart tests, and the Android debug APK build also passed on this commit.

**iOS:** The simulator job remains queued and has not started, so cross-platform export is not closed yet. A matching iOS pass is still required.

## B4. Camera scan and on-device OCR

**Implementation:** Added multi-page camera capture and gallery photo selection to create a local image-based PDF. Added separate image text extraction with copy-to-clipboard. Android uses bundled ML Kit Latin and Devanagari models; iOS uses Vision. Processing stays on-device. No OCR text layer is embedded into the scanned PDF yet, and scan capture does not auto-crop or deskew.

**Checks:** Flutter analysis and all Dart tests passed on CI run 81, and Android debug APK build passed. The OCR method-channel contract tests passed. Android emulator/iOS simulator integration results for this version remain pending; there is no native OCR content-recognition test yet.

**Dependency correction:** The first scan build used image_picker 1.2.4, which requires Dart 3.9 while the repository pins Flutter 3.32.8 / Dart 3.8.1. Downgraded to compatible image_picker 1.2.1; CI pub resolution, analysis and tests then passed.

**Current iOS runner constraint:** The iOS job for run 88 is still queued with no runner assigned. Its iOS simulator build and integration have not been evaluated.


## B4 verification update (2026-12-26, CI run 98)

**Android acceptance:** Passed on commit `775537a`. CI completed Flutter analysis, all 16 Dart tests, Android debug APK build, and Android emulator integration. The emulator ran the native on-device OCR test and recognized `YOUR PDF TEST 12345`; it also completed page assembly, verified exported signature pixels (68 red pixels), and completed compression. This confirms the current Android native scan/OCR path exercised by the test.

**iOS:** The iOS job is still queued without a runner. iOS compilation and Vision OCR have not been verified in this run. No cross-platform completion claim is made.

**Remaining project work:** iOS CI availability; accessibility audit/fixes; Hindi localization; before/after viewer performance measurements; real-device Android/iPhone testing and store screenshots; release signing with owner-provided credentials. OCR text is not embedded into the scanned PDF and scanner auto-crop/deskew is not implemented.
