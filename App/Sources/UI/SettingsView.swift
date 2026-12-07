import SwiftUI
import Speech
import AVFoundation
import UniformTypeIdentifiers
import JarvisKit

struct SettingsView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var engine: LLMEngine
    @EnvironmentObject var security: SecurityService
    @State private var exportURL: URL?
    @State private var confirmErase = false
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    JHeader(title: "System Settings", subtitle: "J.A.R.V.I.S. AI — GENESIS v0.1.0 · all inference on-device")
                    if let e = app.startupError { Text(e).font(.caption).foregroundStyle(.red) }
                }
                Section("Owner") {
                    TextField("Owner name", text: $app.ownerName)
                    Toggle("Protect with \(security.biometryName)", isOn: $app.faceIDEnabled)
                    Toggle("Speak responses aloud", isOn: $app.speakResponses)
                }
                Section("Intelligence") {
                    NavigationLink { ModelsView() } label: {
                        HStack { Label("Models", systemImage: "cpu"); Spacer(); Text(engine.modelName).font(.caption).foregroundStyle(JTheme.dim) }
                    }
                    Picker("Performance mode", selection: $app.mode) { ForEach(PerformanceMode.allCases) { Text($0.rawValue).tag($0) } }
                    Text(app.mode.summary + " Context: \(app.mode.contextTokens) tokens (applies at next model load).").font(.caption2).foregroundStyle(JTheme.dim)
                    Toggle("Use Research Library in conversations", isOn: $app.useLibraryInChat)
                    NavigationLink { DepartmentsView() } label: { Label("80 Intelligence Departments", systemImage: "square.grid.3x3") }
                    NavigationLink { BenchmarkView() } label: { Label("Intelligence Benchmarks", systemImage: "gauge.with.dots.needle.67percent") }
                }
                Section("Memory & data") {
                    NavigationLink { MemoryView() } label: { Label("Persistent memory (\(app.memories.count))", systemImage: "brain") }
                    NavigationLink { AuditView(category: nil) } label: { Label("Audit trail", systemImage: "list.bullet.rectangle") }
                    Button { exportURL = app.exportAllData() } label: { Label("Export all data (JSON)", systemImage: "square.and.arrow.up") }
                    Button(role: .destructive) { confirmClear = true } label: { Label("Clear conversation history", systemImage: "trash") }
                    Button(role: .destructive) { confirmErase = true } label: { Label("Erase all stored information", systemImage: "trash.fill") }
                }
                Section("System") {
                    NavigationLink { PermissionsView() } label: { Label("Permissions", systemImage: "lock.shield") }
                    NavigationLink { DiagnosticsView() } label: { Label("Diagnostics", systemImage: "stethoscope") }
                    NavigationLink { CapabilityView() } label: { Label("Capabilities & limitations", systemImage: "info.circle") }
                }
            }
            .jList()
            .navigationTitle("System")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: Binding(get: { exportURL.map(IdentifiedURL.init) }, set: { exportURL = $0?.url })) { ShareSheetView(url: $0.url) }
            .confirmationDialog("Erase everything? Projects, inventions, designs, memories, library and history will be deleted. Built-in research content is reinstalled.", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Erase all", role: .destructive) { app.eraseAllData() }
            }
            .confirmationDialog("Clear the conversation history?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear", role: .destructive) { app.clearConversation() }
            }
        }
    }
}

struct ModelsView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var engine: LLMEngine
    @EnvironmentObject var models: ModelManager
    @State private var importing = false
    @State private var error: String?

    var body: some View {
        List {
            Section("Engine") {
                LabeledContent("Inference engine", value: llamaEngineLinked ? "llama.cpp (Metal)" : "NOT LINKED")
                switch engine.state {
                case .noModel: Text("No model loaded").foregroundStyle(.orange)
                case .loading(let n): ProgressView("Loading \(n)… (memory-mapping weights)")
                case .ready(let n): Label("Loaded: \(n)", systemImage: "checkmark.seal.fill").foregroundStyle(JTheme.good)
                case .failed(let e): Text(e).foregroundStyle(.red).font(.caption)
                }
                if let i = engine.modelInfo {
                    LabeledContent("Architecture", value: i.description)
                    LabeledContent("Parameters", value: String(format: "%.2f B", Double(i.parameters) / 1e9))
                    LabeledContent("Size", value: Diagnostics.bytes(Int64(i.sizeBytes)))
                    LabeledContent("Context", value: "\(i.contextLength) tokens")
                    LabeledContent("Chat template", value: i.hasChatTemplate ? "built-in" : "ChatML fallback")
                    Button("Unload model", role: .destructive) { engine.unload() }
                }
                if let s = engine.lastStats {
                    LabeledContent("Last generation", value: String(format: "%.1f tok/s · prompt %.0f tok/s", s.tokensPerSecond, s.promptTokensPerSecond))
                }
                Toggle("Load last model at launch", isOn: $app.autoLoadModel)
            }
            Section("Installed models (Files → On My iPhone → JARVIS → Models)") {
                if models.models.isEmpty { Text("No GGUF models installed.").foregroundStyle(JTheme.dim) }
                ForEach(models.models) { m in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(m.name).font(.callout)
                            Text(Diagnostics.bytes(m.size) + (m.isValidGGUF ? "" : " · not a valid GGUF")).font(.caption2).foregroundStyle(m.isValidGGUF ? JTheme.dim : .red)
                        }
                        Spacer()
                        Button(engine.loadedPath == m.url.path ? "Reload" : "Load") {
                            Task { await engine.load(url: m.url, contextTokens: app.mode.contextTokens); app.audit("models", "load", m.name) }
                        }
                        .buttonStyle(.bordered)
                        .disabled(engine.isGenerating || !m.isValidGGUF)
                    }
                    .swipeActions { Button("Delete", role: .destructive) { if engine.loadedPath == m.url.path { engine.unload() }; models.delete(m) } }
                }
                Button { importing = true } label: { Label("Import GGUF from Files", systemImage: "folder.badge.plus") }
                Button("Rescan folder") { models.refresh() }
            }
            Section("Download open-weight models (owner-initiated, from Hugging Face)") {
                ForEach(models.catalog) { c in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(c.title).font(.callout)
                        Text("\(String(format: "%.1f", c.approxGB)) GB · \(c.license) · \(c.note)").font(.caption2).foregroundStyle(JTheme.dim)
                        if let p = models.downloadProgress[c.fileName] {
                            ProgressView(value: p) { Text(String(format: "%.0f%%", p * 100)).font(.caption2) }
                        } else if models.models.contains(where: { $0.url.lastPathComponent == c.fileName }) {
                            Label("Installed", systemImage: "checkmark").font(.caption).foregroundStyle(JTheme.good)
                        } else {
                            Button("Download") { models.download(c); app.audit("network", "model download", c.fileName) }.font(.caption)
                        }
                    }
                }
                if !models.downloadProgress.isEmpty { Button("Cancel downloads", role: .destructive) { models.cancelDownloads() } }
                Text("Only the model file is downloaded. No conversation data is sent. Keep the app open during downloads.").font(.caption2).foregroundStyle(JTheme.dim)
            }
        }
        .jList()
        .navigationTitle("Models")
        .fileImporter(isPresented: $importing, allowedContentTypes: [UTType(filenameExtension: "gguf") ?? .data, .data]) { result in
            if case .success(let url) = result {
                do { try models.importModel(from: url); app.audit("models", "import", url.lastPathComponent) }
                catch { self.error = error.localizedDescription }
            }
        }
        .alert("Models", isPresented: Binding(get: { error != nil || models.lastError != nil }, set: { if !$0 { error = nil; models.lastError = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? models.lastError ?? "") }
        .onAppear { models.refresh() }
    }
}

struct MemoryView: View {
    @EnvironmentObject var app: AppState
    @State private var newText = ""
    @State private var category = "General"
    var body: some View {
        List {
            Section("Add memory") {
                TextField("Fact to remember", text: $newText, axis: .vertical)
                Picker("Category", selection: $category) { ForEach(["Owner", "Project", "General", "Preference"], id: \.self) { Text($0) } }
                Button("Store") { app.save(MemoryItem(text: newText, category: category)); app.audit("memory", "stored", newText); newText = "" }.disabled(newText.isEmpty)
            }
            Section("Stored memories — tap to edit, swipe to delete") {
                ForEach(app.memories) { m in
                    VStack(alignment: .leading) {
                        TextField("", text: Binding(get: { m.text }, set: { v in var x = m; x.text = v; app.save(x) }), axis: .vertical)
                        Text("\(m.category) · \(m.created.formatted(date: .abbreviated, time: .omitted))").font(.caption2).foregroundStyle(JTheme.dim)
                    }
                    .swipeActions { Button("Delete", role: .destructive) { app.delete(m, from: "memories") } }
                }
            }
        }
        .jList()
        .navigationTitle("Memory")
    }
}

struct PermissionsView: View {
    @EnvironmentObject var app: AppState
    @State private var notif = "…"
    var body: some View {
        List {
            Section("Network (owner-controlled)") {
                Toggle("Allow public internet research", isOn: $app.networkResearchEnabled)
                Text("When on: arXiv / Wikipedia search, URL fetching and model downloads you start. Conversations and private data are never sent to remote AI providers.").font(.caption2).foregroundStyle(JTheme.dim)
            }
            Section("iOS permissions") {
                LabeledContent("Microphone", value: micStatus)
                LabeledContent("Speech recognition", value: speechStatus)
                LabeledContent("On-device speech", value: SFSpeechRecognizer(locale: Locale(identifier: "en-US"))?.supportsOnDeviceRecognition == true ? "Supported" : "Not supported (may use Apple servers)")
                LabeledContent("Notifications", value: notif)
                Button("Open iOS Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
            }
            Section("Skill permissions") {
                ForEach(SkillPermission.allCases, id: \.self) { p in
                    LabeledContent(p.rawValue, value: p == .network ? (app.networkResearchEnabled ? "Owner-granted" : "Denied") : "Granted")
                }
                Text("Skills declare permissions in their manifest; a skill requesting an ungranted permission fails validation and cannot be installed.").font(.caption2).foregroundStyle(JTheme.dim)
            }
        }
        .jList()
        .navigationTitle("Permissions")
        .task {
            switch await ReminderService.status() {
            case .authorized, .provisional, .ephemeral: notif = "Allowed"
            case .denied: notif = "Denied"
            default: notif = "Not requested"
            }
        }
    }
    var micStatus: String {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return "Allowed"
        case .denied: return "Denied"
        default: return "Not requested"
        }
    }
    var speechStatus: String {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: return "Allowed"
        case .denied, .restricted: return "Denied"
        default: return "Not requested"
        }
    }
}

struct DepartmentsView: View {
    @State private var query = ""
    var body: some View {
        List {
            ForEach(DepartmentDivision.allCases, id: \.self) { div in
                Section(div.rawValue) {
                    ForEach(DepartmentCatalog.all.filter { $0.division == div && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)) }) { d in
                        NavigationLink { DepartmentDetailView(department: d) } label: { Text("\(d.id). \(d.name)") }
                    }
                }
            }
        }
        .searchable(text: $query)
        .jList()
        .navigationTitle("Departments")
    }
}

struct DepartmentDetailView: View {
    let department: Department
    @EnvironmentObject var app: AppState
    @EnvironmentObject var evolution: EvolutionEngine
    var body: some View {
        let r = app.departmentRecord(department.id)
        let skills = evolution.installed.filter { $0.departments.contains(department.id) }
        let docs = app.library.search(department.keywords.prefix(6).joined(separator: " "), limit: 5)
        List {
            Section("Identification") {
                LabeledContent("Code", value: department.code)
                LabeledContent("Division", value: department.division.rawValue)
                Text(department.focus).font(.caption)
            }
            Section("Specialist instructions") { Text(department.instructions).font(.system(size: 11, design: .monospaced)) }
            Section("Available tools") { ForEach(department.tools, id: \.self) { Text($0) }; ForEach(skills) { Text("Skill: \($0.name) v\($0.version)") } }
            Section("Knowledge library (top matches)") {
                if docs.isEmpty { Text("No matching passages in the library yet.").foregroundStyle(JTheme.dim) }
                ForEach(docs) { Text("\($0.documentTitle): \($0.text.prefix(120))…").font(.caption) }
            }
            Section("Current & past assignments (\(r.assignments.count))") { ForEach(Array(r.assignments.suffix(10).enumerated()), id: \.offset) { Text($0.element).font(.caption) } }
            Section("Research history") { ForEach(Array(r.history.suffix(10).enumerated()), id: \.offset) { Text($0.element).font(.caption) } }
            Section("Confidence assessments") { ForEach(Array(r.confidenceNotes.suffix(10).enumerated()), id: \.offset) { Text($0.element).font(.caption) } }
            Section("Completed experiments") {
                if r.experiments.isEmpty { Text("None recorded. Departments cannot run physical experiments.").font(.caption).foregroundStyle(JTheme.dim) }
                ForEach(r.experiments, id: \.self) { Text($0) }
            }
            Section("Known limitations") {
                Text("Shares one local language model with all departments; knowledge is limited to that model's training data plus the local library. Output requires verification.").font(.caption)
                ForEach(r.limitations, id: \.self) { Text($0).font(.caption) }
            }
            Section("Upgrade history") {
                Text("v0.1.0 — initial configuration").font(.caption)
                ForEach(r.upgrades, id: \.self) { Text($0).font(.caption) }
            }
        }
        .jList()
        .navigationTitle(department.name)
    }
}

struct BenchmarkView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var bench: BenchmarkService
    var body: some View {
        List {
            Section {
                Text("Fixed, reproducible test suites. Scores are pass counts — no IQ figures or comparisons with other AI systems.").font(.caption)
                if bench.isRunning {
                    ProgressView(bench.progress)
                    Button("Stop", role: .destructive) { bench.cancel(engine: app.engine) }
                } else {
                    Button { Task { await bench.run(app: app) } } label: { Label("Run all benchmarks", systemImage: "play.fill") }
                }
            }
            let suites = Dictionary(grouping: app.benchmarks, by: \.suite)
            ForEach(suites.keys.sorted(), id: \.self) { name in
                let runs = (suites[name] ?? []).sorted { $0.date > $1.date }
                if let latest = runs.first {
                    Section(name) {
                        HStack {
                            if latest.total > 0 { Text("\(latest.passed)/\(latest.total)").font(.system(.title3, design: .monospaced).bold()) }
                            Spacer()
                            if runs.count > 1, runs[1].total > 0, latest.total > 0 {
                                let delta = latest.score - runs[1].score
                                Text(String(format: "%+.0f%% vs previous", delta * 100)).font(.caption).foregroundStyle(delta >= 0 ? JTheme.good : .orange)
                            }
                        }
                        Text("\(latest.modelName) · \(latest.date.formatted(date: .abbreviated, time: .shortened))").font(.caption2).foregroundStyle(JTheme.dim)
                        ForEach(latest.metrics.keys.sorted(), id: \.self) { k in
                            LabeledContent(k.replacingOccurrences(of: "_", with: " "), value: String(format: "%.2f", latest.metrics[k] ?? 0)).font(.caption)
                        }
                        DisclosureGroup("Details") { ForEach(latest.notes, id: \.self) { Text($0).font(.caption2) } }
                    }
                }
            }
        }
        .jList()
        .navigationTitle("Benchmarks")
    }
}

struct DiagnosticsView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var engine: LLMEngine
    @State private var appSize: Int64 = 0
    @State private var modelsSize: Int64 = 0
    var body: some View {
        TimelineView(.periodic(from: .now, by: 2)) { _ in
            List {
                Section("Device") {
                    LabeledContent("Model identifier", value: Diagnostics.deviceModel)
                    LabeledContent("iOS", value: UIDevice.current.systemVersion)
                    LabeledContent("GPU", value: Diagnostics.gpuName)
                    LabeledContent("CPU cores", value: "\(ProcessInfo.processInfo.activeProcessorCount)")
                    LabeledContent("Physical memory", value: Diagnostics.bytes(Diagnostics.physicalMemoryBytes))
                    LabeledContent("Thermal state", value: Diagnostics.thermalState)
                    LabeledContent("Low Power Mode", value: Diagnostics.lowPowerMode ? "On" : "Off")
                    let b = Diagnostics.battery
                    LabeledContent("Battery", value: b.level < 0 ? "Unknown" : String(format: "%.0f%% · %@", b.level * 100, b.state))
                }
                Section("Process") {
                    LabeledContent("Memory footprint", value: Diagnostics.bytes(Diagnostics.memoryFootprintBytes))
                    LabeledContent("Memory available to app", value: Diagnostics.bytes(Diagnostics.availableMemoryBytes))
                    LabeledContent("Generating", value: engine.isGenerating ? "Yes — \(engine.activeTask)" : "No")
                    if engine.isGenerating { LabeledContent("Live speed", value: String(format: "%.1f tok/s", engine.liveTokensPerSecond)) }
                }
                Section("Storage") {
                    let s = Diagnostics.storage
                    LabeledContent("Free on device", value: Diagnostics.bytes(s.free))
                    LabeledContent("Device capacity", value: Diagnostics.bytes(s.total))
                    LabeledContent("Models", value: Diagnostics.bytes(modelsSize))
                    LabeledContent("Database", value: Diagnostics.bytes(app.db.fileSize))
                    LabeledContent("App documents", value: Diagnostics.bytes(appSize))
                    LabeledContent("Schema version", value: "\(app.db.schemaVersion)")
                }
                Section("Inference backend") {
                    LabeledContent("llama.cpp linked", value: llamaEngineLinked ? "Yes" : "No")
                    Text(LlamaRunner.systemInfo()).font(.system(size: 10, design: .monospaced))
                    LabeledContent("Embeddings", value: Embedder.shared.isAvailable ? "NLEmbedding \(Embedder.shared.dimension)-d" : "Unavailable")
                }
                Section("Records") {
                    LabeledContent("Messages", value: "\(app.messages.count)")
                    LabeledContent("Library passages", value: "\(app.library.totalChunks)")
                    LabeledContent("Installed skills", value: "\(app.evolution.installed.count)")
                    LabeledContent("Council sessions", value: "\(app.councils.count)")
                    LabeledContent("Research jobs", value: "\(app.jobs.count)")
                }
            }
            .jList()
        }
        .navigationTitle("Diagnostics")
        .task {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let (a, m) = await Task.detached { (Diagnostics.directorySize(docs), Diagnostics.directorySize(ModelManagerPaths.models)) }.value
            appSize = a; modelsSize = m
        }
    }
}

enum ModelManagerPaths {
    static var models: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Models", isDirectory: true) }
}

struct CapabilityView: View {
    var body: some View {
        List {
            Section("Implemented in v0.1.0") {
                ForEach(Self.implemented, id: \.self) { Label($0, systemImage: "checkmark.circle").font(.caption) }
            }
            Section("Not implemented / limitations") {
                ForEach(Self.limitations, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
            }
        }
        .jList()
        .navigationTitle("Capabilities")
    }
    static let implemented = [
        "Local llama.cpp inference with Metal on GGUF models; import, download and switch models",
        "FAST / INTELLIGENCE / GENESIS modes with sequential department execution",
        "80 specialist departments with instructions, tools, histories and confidence notes",
        "Master Intelligence Council with scientific critic and synthesis",
        "Offline calculator with verification of model-written calculations",
        "Evolution Engine: gap analysis, JSON skill forging, validation tests, approval, versioning, rollback, audit trail",
        "GENESIS Invention Lab with phases A–H, TRL classification bound to evidence, evidence ledger, experiments",
        "Research Library: PDF, EPUB, TXT, Markdown, CSV, JSON, HTML, image OCR; hybrid BM25 + on-device embedding retrieval",
        "Independent Research Mode with checkpoints, pause, resume, cancel",
        "Engineering Studio: parameters, equations, inventories, parametric solids, SceneKit preview, RK4 simulations, versions; PDF/SVG/CSV/JSON/MD/STL/OBJ export",
        "Voice input (on-device speech recognition where supported) and text-to-speech",
        "Persistent memory, daily planner with local reminders, Face ID lock, data export and erase",
        "Benchmarks with reproducible suites and real device metrics"
    ]
    static let limitations = [
        "Intelligence is bounded by the imported open-weight model; adding documents does not retrain it",
        "Large models (>4B parameters) may exceed iOS memory limits on iPhone",
        "GPU inference stops when the app is in the background (iOS restriction); research resumes from checkpoints",
        "New native code (e.g. CFD, FEA) requires a source patch and a new signed IPA",
        "Geometry is primitive-based; no boolean CAD operations",
        "No physical experiments, purchasing or manufacturing are ever performed",
        "Pocket universes, portals and WHITE RABBIT capabilities are UNVERIFIED research objectives"
    ]
}
