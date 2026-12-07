# J.A.R.V.I.S. AI — GENESIS v0.1.0

The Autonomous Intelligence, Scientific Discovery and Invention Operating System — a native iOS (SwiftUI) app that runs its AI **entirely on the iPhone** with llama.cpp + Metal.

**Download the IPA:** [Releases → v0.1.0-genesis](https://github.com/richzmf-ctrl/Jarvis-AI/releases/tag/v0.1.0-genesis) → `JARVIS_AI_GENESIS_V0.1.0.ipa` (unsigned, for Signulous).

- Install guide: [docs/JARVIS_AI_INSTALLATION_GUIDE.md](docs/JARVIS_AI_INSTALLATION_GUIDE.md)
- Capability matrix: [docs/JARVIS_AI_CAPABILITY_MATRIX.md](docs/JARVIS_AI_CAPABILITY_MATRIX.md)
- Build report: [docs/JARVIS_AI_BUILD_REPORT.md](docs/JARVIS_AI_BUILD_REPORT.md)

## Layout
| Path | Contents |
|---|---|
| `JarvisKit/` | Swift package with the testable core: expression engine & calculation verifier, skill manifests/validation, 80 departments & council selection, SQLite + migrations, chunking/BM25/vector retrieval, ZIP/EPUB reader, RK4 simulations, meshes + STL/OBJ/SVG/CSV, domain models, GENESIS-001 seed content, unit tests |
| `App/Sources/AI` | llama.cpp runner, engine façade, model manager, on-device embeddings |
| `App/Sources/Core` | App state, library, Evolution Engine, Council, Independent Research, chat, voice, benchmarks, Face ID, reminders, diagnostics, exporters |
| `App/Sources/UI` | 8 tabs: Core, Council, Lab, Library, Evolve, Projects, Studio, System |
| `project.yml` | XcodeGen project spec |
| `scripts/fetch_llama.sh` | Fetches the pinned llama.cpp XCFramework |
| `.github/workflows/build-ipa.yml` | macOS CI: tests → build → package IPA → publish release |

## Build locally (Mac)
```sh
./scripts/fetch_llama.sh
brew install xcodegen && xcodegen generate
open JARVIS.xcodeproj
(cd JarvisKit && swift test)
```

## Development checklist (v0.1.0)
- [x] Local inference (llama.cpp/Metal, GGUF) + model manager + 3 performance modes
- [x] 80 departments, Master Intelligence Council, scientific critic
- [x] Persistent memory, SQLite migrations, local RAG with on-device embeddings
- [x] Evolution Engine with validation, approval, versioning, rollback, audit trail
- [x] GENESIS Invention Lab (phases A–H), TRL + UNVERIFIED, evidence ledger, experiments
- [x] PROJECT GENESIS-001 Earth Reborn (15 workspaces) + WHITE RABBIT MK-I
- [x] Engineering Studio, simulations, exports (PDF/SVG/CSV/JSON/MD/STL/OBJ)
- [x] Independent Research Mode with checkpoints, pause/resume/cancel
- [x] Voice in/out, Face ID, planner & reminders, permissions, diagnostics, benchmarks
- [x] CI-built IPA with verification
- [ ] Core ML acceleration paths (not required for v0.1.0)
- [ ] Boolean CAD, CFD/FEA solvers (need native modules)
