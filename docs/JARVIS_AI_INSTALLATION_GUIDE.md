# J.A.R.V.I.S. AI — GENESIS v0.1.0 · Installation Guide

Target: iPhone 16 Pro (works on any arm64 iPhone with iOS 17+). No Mac required.

## 1. Download the IPA
Download **`JARVIS_AI_GENESIS_V0.1.0.ipa`** from the GitHub release:
https://github.com/richzmf-ctrl/Jarvis-AI/releases/tag/v0.1.0-genesis

The IPA is built by GitHub Actions on a macOS runner with Xcode. It is **unsigned** on purpose:
Signulous signs it with your own certificate.

## 2. Sign and install with Signulous
1. Open the Signulous dashboard on your iPhone (Safari).
2. Go to the app-upload / "Upload IPA" section and choose the downloaded `.ipa` file.
3. Keep the bundle ID `com.zfroelicher.jarvisai` (or let Signulous change it — note that changing it later creates a separate app with separate data).
4. Sign and install. When iOS asks, trust the profile in **Settings → General → VPN & Device Management**.
5. Open **J.A.R.V.I.S.**

> Updates: install a newer IPA with the **same bundle ID** to keep your data (database, library, models).

## 3. Install a local AI model (required for reasoning)
J.A.R.V.I.S. never uses cloud AI. It needs one GGUF language model on the phone:

- **In-app download:** System → Models → *Download* (Llama 3.2 3B Instruct Q4_K_M ≈ 2.0 GB is recommended; 1B for speed). Keep the app open while it downloads. Then tap **Load**.
- **Or import:** put any `.gguf` file in Files → On My iPhone → JARVIS → Models (or use *Import GGUF from Files*), then tap **Load**.

Recommended limits on iPhone 16 Pro (8 GB RAM): models up to ~4B parameters at Q4. Larger models may be refused by iOS for memory.

## 4. First steps
- **Core:** type or tap the mic. Offline commands work without a model — type `/help`.
- **Council:** enter an assignment → *Assemble council* → *Convene*.
- **Lab:** GENESIS Invention Lab, including WHITE RABBIT — MK-I.
- **Projects:** PROJECT GENESIS-001 (Earth Reborn) with 15 research workspaces, Independent Research jobs, Planner.
- **Library:** import PDFs/EPUBs/text/CSV/JSON/images for retrieval.
- **System:** models, Face ID, permissions, memory, benchmarks, diagnostics, export/erase data.

## 5. Permissions
Microphone + Speech (voice input), Notifications (reminders), Face ID (optional lock). Network access is only used for things you start: model downloads, arXiv/Wikipedia search and URL fetches (toggle in System → Permissions).

## 6. Building it yourself (optional)
Any push to the repository triggers `.github/workflows/build-ipa.yml`, which:
1. runs the JarvisKit unit tests,
2. downloads the pinned llama.cpp XCFramework (Metal),
3. generates the Xcode project with XcodeGen (`project.yml`),
4. builds for `iphoneos` without signing, packages `Payload/JARVIS.app` into the IPA, verifies it, and publishes the release.

On a Mac: `./scripts/fetch_llama.sh && brew install xcodegen && xcodegen generate && open JARVIS.xcodeproj`.
