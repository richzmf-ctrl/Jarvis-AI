# J.A.R.V.I.S. AI — GENESIS v0.1.0 · Capability Matrix

Legend: ✅ implemented and working · 🟡 implemented with stated limits · ❌ not implemented (reason given)

| Requirement | Status | Implementation / limits |
|---|---|---|
| Native Swift/SwiftUI app, ARM64 | ✅ | `App/Sources`, iOS 17+, built with Xcode on macOS CI |
| Local inference, no AI APIs | ✅ | llama.cpp XCFramework (pinned tag in `Vendor/LLAMA_TAG`), Metal GPU offload, GGUF models |
| Model manager | ✅ | Import from Files, in-app download (owner-initiated), switch, delete, GGUF header validation |
| FAST / INTELLIGENCE / GENESIS modes | ✅ | Context size, response length, council size, critic, coordinator |
| Core ML integration | ❌ | Not needed for v0.1.0: embeddings use Apple NaturalLanguage (on-device); LLM runs on Metal |
| SQLite database + migrations | ✅ | `JarvisKit/Database.swift`, `PRAGMA user_version` migrations |
| Local RAG + on-device embeddings | ✅ | Chunking, BM25 + NLEmbedding cosine, reciprocal-rank fusion, source citations |
| Persistent conversation memory | ✅ | Messages + memories in SQLite; relevant memories injected into prompts |
| Offline mathematics | ✅ | Safe expression parser, physical constants, verification of `[[calc: …]]` in model output |
| 80 specialist departments | ✅ | `Departments.swift`; instructions, tools, assignments, history, confidence, limitations, upgrades |
| Master Intelligence Council + critic | ✅ | Sequential per-department generation, critic, synthesis, checkpoint per step, export |
| Evolution Engine (skill forger) | ✅ | 12-step pipeline, JSON manifests, permission checks, validated expressions, tests, approval, versions, rollback, audit |
| Native capability upgrades | 🟡 | Exported as capability requests/source patches → rebuilt IPA (iOS forbids runtime code loading) |
| GENESIS Invention Lab (A–H) | ✅ | Phase workspace + model runs, candidate designs, simulations link, experiments with deviation, evolution versions |
| TRL classification + UNVERIFIED | ✅ | Levels capped by recorded evidence (`ReadinessPolicy`) |
| Evidence ledger | ✅ | Citations, assumptions, calculations, failed/successful experiments, open questions |
| PROJECT GENESIS-001 Earth Reborn | ✅ | Preinstalled: 15 workspaces, graded research directions, roadmap without dates |
| WHITE RABBIT — MK-I | ✅ | 7 capabilities, required breakthroughs, safety doctrine, invention record, conceptual enclosure |
| Knowledge library imports | ✅ | PDF, EPUB, TXT, MD, CSV, JSON, HTML, images (Vision OCR) |
| Source reliability classes | ✅ | Peer-reviewed / textbook / official / preprint / tertiary / owner notes / unverified |
| Optional internet research | ✅ | arXiv + Wikipedia search, URL fetch & index; off by default |
| Voice (STT/TTS) | ✅ | SFSpeechRecognizer (on-device when supported), AVSpeechSynthesizer, live mic waveform |
| Face ID | ✅ | LocalAuthentication lock on launch/return |
| Planner & reminders | ✅ | Local notifications |
| Project management | ✅ | Projects, tasks, milestones, workspaces |
| Engineering Studio | 🟡 | Parameters, equations, inventories, primitives (box/cylinder/sphere/torus/cone), SceneKit preview, block diagrams, versions. No boolean CAD |
| Exports | ✅ | PDF, SVG, CSV, JSON, Markdown, STL, OBJ — each stamped with validation status |
| Simulations | ✅ | RK4: spring–mass–damper, projectile with drag, RC circuit, cooling, pendulum |
| Independent Research Mode | ✅ | Task decomposition, checkpoints, pause/resume/cancel, retries with re-assignment, consolidated report |
| Background processing | 🟡 | iOS forbids background GPU work; app requests time to checkpoint and resumes on return |
| Benchmarks | ✅ | Math (offline + LLM), logic, science, code, hallucination, retrieval, skills, tok/s, memory, thermal, battery |
| Diagnostics | ✅ | Device, memory footprint, storage, GPU, llama.cpp system info, DB schema |
| Data review/edit/export/delete | ✅ | Memory editor, JSON export, erase |
| Automated tests | ✅ | `JarvisKit/Tests` run in CI on every build |
| Physical pocket universe / portal | ❌ | No known physics enables it; tracked as UNVERIFIED research |
| Autonomous self-retraining of the LLM | ❌ | Not possible on-device at useful scale; learning = retrieval, memory and skills |
