# Release build foundation — 7–8 November 2026

## Required-reason API resources

The app and widget had no first-party privacy manifest. Added `PrivacyInfo.xcprivacy` to
both synchronized target folders, so each executable receives a resource at its bundle root.
The reasons cover the existing native implementation:

| Target | Category / reason | Actual purpose |
| --- | --- | --- |
| App | UserDefaults / `CA92.1` | Own profile/preferences, recovery and per-account local state |
| App and widget | UserDefaults / `1C8F.1` | Reading snapshots in their shared App Group |
| App | SystemBootTime / `35F9.1` | Orba/Sound elapsed-time calculations while their screens are active |

Apple documents the [API categories and approved reasons](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype)
and [resource placement](https://developer.apple.com/documentation/bundleresources/adding-a-privacy-manifest-to-your-app-or-third-party-sdk).
The uptime values in Orba/Sound are used as differences
between in-app events; no absolute boot time is forwarded by those screens.

The initial Debug archive's imports included generic file-metadata functions. Read-only `nm`
inspection of the optimized simulator archive succeeded (229 import lines, no diagnostics)
and found none of those functions. Native source uses `fileSizeKey`, not the listed required
file-timestamp APIs. The final first-party manifests therefore omit the speculative
FileTimestamp category. SDKs retain their own separate declarations. This import scan is
supporting evidence alongside source inspection, not a proof of every possible runtime call.

These manifests currently declare required-reason API use only. They intentionally do not
assert that the app collects no data, and do not substitute for the separate collection,
tracking, SDK-report and App Store privacy-label review. Account/profile data, user content,
palm photos, purchases, optional reporting and platform speech processing still need that
complete source/service review before distribution. Existing SDK manifests are preserved.

## Release launch switches

`check-release-launch.sh` compiles the actual `DebugLaunch.swift` twice, with and without
`DEBUG`, using a hostile in-memory preference spy. Production switches all remain nil/false,
including sample profile, onboarding skip, seeded Ask/Tarot, selected tab/page and appearance;
the release branch does not read preferences. The debug positive control responds to those
same switches. No app or emulator is launched and real UserDefaults is shadowed in the host
executable. This does not bypass the separate signed/verified administrator gate.

## Shared-core build configuration

The existing device and simulator binaries were byte-identical to Gradle's Debug outputs.
The first local Release SDK build therefore verified optimized Swift app compilation and
privacy packaging, but was not proof of an optimized Kotlin engine.

`build-core.sh` now stages the complete named Gradle output, records its configuration and
source revision with SHA-256 hashes of both binaries, validates that staged package, and
only then replaces the previous generated framework. Xcode's app and widget targets run
`check-core-build.py` before their source phases. Release rejects a Debug, unstamped, stale
or modified core. Debug may reuse a valid Release core. The record is build provenance from
the build script, not a security attestation or a replacement for engine/runtime tests.

README now explains `bash scripts/build-core.sh release` before Release/TestFlight/App Store
archives. The existing source revision check still rejects shared-source changes while the
Gradle build runs; no shared Kotlin source or backend code is modified by this pass.

## Evidence

- Both new manifests and the edited project pass `plutil -lint`.
- `bash scripts/check-release-launch.sh` passed release and debug control executables.
  Log: `/tmp/orbitara-release-launch-checks.log`.
- `python3 Tests/CoreBuildChecks.py` passed the production CLI against disposable frameworks:
  missing metadata, Debug rejection for Release, optimized reuse for Debug, stale revision,
  future/oversized records and modified/missing binaries.
  Log: `/tmp/orbitara-core-build-checks.log`.
- The first generic Release app/widget build passed (`BUILD SUCCEEDED`, exit 0):
  `/tmp/orbitara-release-privacy-sdk-build.log`. It used the old Debug Kotlin binary, as noted
  above; it must not be cited as optimized-core acceptance.
- Read-only bundle inspection confirmed byte-equivalent first-party privacy resources in
  `Orbitara.app` and `OrbitaraWidgetsExtension.appex`. `check-privacy-resources.py` also passed
  local structure checks for all 38 bundled manifests, including 36 SDK manifests.
  Log: `/tmp/orbitara-release-privacy-resources.log`. This is not Apple server validation.
- Optimized device/simulator core build passed (`BUILD SUCCESSFUL`, 4m 36s):
  `/tmp/orbitara-optimized-core-build.log`. The staged and installed build records pass the
  production checker. Source revision remains
  `63530b233013fe0fc862f9e781ecc181c9648ba5e4e2cfb92aebcb17dec24942`; both libraries are recorded
  as Release with exact binary digests. No shared source changed during preparation.
- Final Release SDK build with the optimized core/build guard:
  the first integration attempt (`/tmp/orbitara-optimized-release-sdk-build.log`) failed
  because declaring the framework directory as an input did not permit reading its child
  files under Xcode's user-script sandbox. The follow-up declares the checker, revision,
  build record, framework metadata and both binaries explicitly in
  `Config/SharedCoreInputs.xcfilelist`, used by both target phases. Script sandboxing remains
  enabled; neither target requests broader filesystem access.
  The exact-input follow-up passed (`BUILD SUCCEEDED`, exit 0) with both restricted phases
  verifying successfully: `/tmp/orbitara-optimized-release-inputs-sdk-build.log`.
- Final manifest-refinement Release build passed (`BUILD SUCCEEDED`, exit 0), with two
  successful core checks and no errors: `/tmp/orbitara-optimized-release-final-sdk-build.log`.
  Final bundle resources match source and all 38 bundled manifests pass the local structure
  checks: `/tmp/orbitara-optimized-release-final-privacy-resources.log`.
  Read-only inspection also confirmed the Release products' processed framework is byte-
  identical to the stamped optimized simulator core. The app compiler invocation in the
  exact-input build used `-O` without `DEBUG`; the final refinement changed resources only.

## Remaining acceptance

A generic simulator-target Release build is not a distribution-signed archive or device
run. Team/provisioning, APNs/App Attest/Sign in with Apple on device, App Store products,
privacy data-use declarations/labels, native runtime behavior and store approval remain
separate. The owner still handles the domain/reset-email sender and store-offer configuration
manually. No emulator, real credential/account operation, transaction, symbol/report upload,
signing-account change, deployment or publication was performed by verification tools.
