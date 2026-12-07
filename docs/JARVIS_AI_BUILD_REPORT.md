# J.A.R.V.I.S. AI — GENESIS v0.1.0 · Build Report

## Build environment
The development container is Linux and has no Xcode. The IPA is therefore compiled by the repository's GitHub Actions workflow on a hosted **macOS runner with Xcode** (`.github/workflows/build-ipa.yml`). Nothing is renamed or faked: the workflow fails if the `.app` is not produced, and it verifies the Mach-O architecture, the embedded `llama.framework`, the dynamic link to llama, and the Info.plist before publishing.

## Pipeline
1. `swift test` — JarvisKit unit tests (expression engine, skills, departments, database migrations, retrieval, ZIP/EPUB, CSV, RK4, meshes, readiness policy, prompt utilities).
2. `scripts/fetch_llama.sh` — official llama.cpp XCFramework for the pinned tag (fallback: build from source).
3. `xcodegen generate` — creates `JARVIS.xcodeproj` from `project.yml`.
4. `xcodebuild … -sdk iphoneos CODE_SIGNING_ALLOWED=NO build`.
5. Package `Payload/JARVIS.app` → `JARVIS_AI_GENESIS_V0.1.0.ipa`, verify, publish the release.

## Signing
The IPA is unsigned and intended for re-signing by Signulous (or any re-signing service/AltStore/Sideloadly). No code-signing protections are bypassed.

## Known limitations
See `JARVIS_AI_CAPABILITY_MATRIX.md`. The app has been compiled and packaged by CI; it has not been run on a physical iPhone by the developer of this build, so on-device behaviour (performance, memory limits for a given model) should be confirmed by the owner — the Benchmarks and Diagnostics screens report real measurements.
