import SwiftUI
import JarvisKit

struct InventionLabView: View {
    @EnvironmentObject var app: AppState
    @State private var showNew = false
    @State private var name = ""
    @State private var request = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    JHeader(title: "GENESIS Invention Lab", subtitle: "Phases A–H from concept to evolution. Readiness levels can never exceed what recorded evidence supports.")
                }
                ForEach(app.inventions) { inv in
                    NavigationLink { InventionDetailView(inventionID: inv.id) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(inv.name).font(.headline)
                                Spacer()
                                Badge(text: inv.readiness.rawValue, color: JTheme.readinessColor(inv.readiness))
                            }
                            Text(inv.request).font(.caption).foregroundStyle(JTheme.dim).lineLimit(2)
                            HStack(spacing: 6) {
                                Badge(text: "v\(inv.version)")
                                Badge(text: "\(inv.phases.values.filter { !$0.isEmpty }.count)/8 PHASES")
                                Badge(text: "\(inv.evidence.count) EVIDENCE")
                                Badge(text: "\(inv.experiments.count) EXPERIMENTS")
                            }
                        }
                    }
                }
                .onDelete { idx in idx.map { app.inventions[$0] }.forEach { app.delete($0, from: "inventions") } }
            }
            .jList()
            .navigationTitle("Invention Lab")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem { Button { showNew = true } label: { Image(systemName: "plus") } } }
            .sheet(isPresented: $showNew) {
                NavigationStack {
                    Form {
                        TextField("Invention name", text: $name)
                        Section("Describe the desired invention") { NotesEditor(text: $request, placeholder: "What should it do? Where will it operate? What would success look like?", minHeight: 160) }
                    }
                    .navigationTitle("New invention")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showNew = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Create") {
                                app.save(Invention(name: name.isEmpty ? "Untitled invention" : name, request: request))
                                app.audit("lab", "created", name)
                                name = ""; request = ""; showNew = false
                            }.disabled(request.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                }
            }
        }
    }
}

struct InventionDetailView: View {
    let inventionID: UUID
    @EnvironmentObject var app: AppState
    @EnvironmentObject var engine: LLMEngine
    @State private var phase: InventionPhase = .a
    @State private var working = false
    @State private var partial = ""
    @State private var section = 0
    @State private var newEvidence = EvidenceEntry(kind: .citation, text: "")

    private var inv: Invention? { app.inventions.first { $0.id == inventionID } }

    private func binding<T>(_ kp: WritableKeyPath<Invention, T>, default d: T) -> Binding<T> {
        Binding(get: { inv?[keyPath: kp] ?? d }, set: { v in guard var i = inv else { return }; i[keyPath: kp] = v; app.save(i) })
    }

    var body: some View {
        if let inv {
            List {
                Section {
                    Text(inv.request).font(.callout)
                    readinessRow(inv)
                    Picker("", selection: $section) {
                        Text("Phases").tag(0); Text("Evidence").tag(1); Text("Experiments").tag(2)
                    }.pickerStyle(.segmented)
                }
                switch section {
                case 0: phaseSection(inv)
                case 1: evidenceSection(inv)
                default: experimentsSection(inv)
                }
            }
            .jList()
            .navigationTitle("\(inv.name) v\(inv.version)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem {
                    ExportMenu(items: [
                        ("Markdown", { Exporter.write(Self.markdown(inv), name: "\(inv.name)_v\(inv.version).md") }),
                        ("PDF", { Exporter.pdf(title: "\(inv.name) v\(inv.version)", body: Self.markdown(inv), footer: "Readiness: \(inv.readiness.rawValue) — conceptual unless evidence states otherwise") }),
                        ("JSON", { (try? JSONEncoder().encode(inv)).flatMap { Exporter.write($0, name: "\(inv.name)_v\(inv.version).json") } })
                    ])
                }
            }
        } else {
            Text("Invention not found")
        }
    }

    @ViewBuilder private func readinessRow(_ inv: Invention) -> some View {
        let maxLevel = inv.maxSupportedReadiness
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Enabling scientific principle is experimentally established", isOn: binding(\.principleEstablished, default: false))
                .font(.caption)
            Picker("Readiness", selection: binding(\.readiness, default: .unverified)) {
                ForEach(ReadinessLevel.allCases.filter { $0 <= maxLevel }) { Text($0.rawValue).tag($0) }
            }
            Text("\(inv.readiness.meaning) Evidence supports at most \(maxLevel.rawValue). Next level requires: \(ReadinessLevel.allCases.first { $0.numeric == maxLevel.numeric + 1 }?.requiredEvidence ?? "—")")
                .font(.caption2).foregroundStyle(JTheme.dim)
        }
        .onAppear {
            if inv.readiness > maxLevel { var i = inv; i.readiness = maxLevel; app.save(i) }
        }
    }

    @ViewBuilder private func phaseSection(_ inv: Invention) -> some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(InventionPhase.allCases) { p in
                        Button { phase = p } label: {
                            VStack(spacing: 2) {
                                Text(p.rawValue).font(.system(.headline, design: .monospaced))
                                Circle().fill(inv.phaseText(p).isEmpty ? Color.clear : JTheme.cyan).frame(width: 5, height: 5)
                            }
                            .frame(width: 34, height: 40)
                            .background(RoundedRectangle(cornerRadius: 8).fill(phase == p ? JTheme.cyan.opacity(0.25) : JTheme.panel))
                        }.buttonStyle(.plain)
                    }
                }
            }
            Text("Phase \(phase.rawValue) — \(phase.title)").font(.headline).foregroundStyle(JTheme.cyan)
            Text(phase.brief).font(.caption).foregroundStyle(JTheme.dim)
            NotesEditor(text: Binding(get: { inv.phaseText(phase) }, set: { v in var i = inv; i.phases[phase.rawValue] = v; app.save(i) }),
                        placeholder: "Notes for this phase…", minHeight: 160)
            if working {
                Text(partial.isEmpty ? "Processing…" : PromptKit.stripThinking(partial)).font(.caption)
                Button("Stop", role: .destructive) { engine.cancel() }
            } else {
                Button { Task { await runPhase(inv) } } label: { Label("Run phase \(phase.rawValue) with J.A.R.V.I.S.", systemImage: "sparkles") }
                    .disabled(!engine.isReady)
                if !engine.isReady { Text("Load a model in System → Models to generate phase analyses.").font(.caption2).foregroundStyle(.orange) }
            }
        }
        if phase == .d { designsSection(inv) }
        if phase == .e {
            Section("Simulation & calculation tools") {
                NavigationLink("Open simulations (Engineering Studio)") { SimulationView() }
                NavigationLink("Run an engineering skill") { SkillListView() }
                Text("Record any simulation or calculation result in the Evidence tab as a ‘Calculation’. Simulated results are model outputs, not experimental validation.")
                    .font(.caption2).foregroundStyle(JTheme.dim)
            }
        }
        if phase == .h {
            Section("Evolution") {
                Button { evolve(inv) } label: { Label("Create version \(inv.version + 1) from validated results", systemImage: "arrow.up.forward.circle") }
                Text("The new version keeps the evidence ledger and experiments; readiness is re-evaluated against evidence.").font(.caption2).foregroundStyle(JTheme.dim)
            }
        }
    }

    @ViewBuilder private func designsSection(_ inv: Invention) -> some View {
        Section("Candidate designs") {
            ForEach(inv.designs) { d in
                NavigationLink { CandidateDesignEditor(inventionID: inv.id, designID: d.id) } label: {
                    HStack { Text(d.name); Spacer(); Badge(text: d.readiness.rawValue, color: JTheme.readinessColor(d.readiness)) }
                }
            }
            .onDelete { idx in var i = inv; i.designs.remove(atOffsets: idx); app.save(i) }
            Button("Add candidate design") { var i = inv; i.designs.append(CandidateDesign(name: "Candidate \(inv.designs.count + 1)")); app.save(i) }
        }
    }

    @ViewBuilder private func evidenceSection(_ inv: Invention) -> some View {
        Section("Add to evidence ledger") {
            Picker("Type", selection: $newEvidence.kind) { ForEach(EvidenceKind.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
            TextField("Statement / citation / calculation", text: $newEvidence.text, axis: .vertical)
            TextField("Source (journal, URL, notebook)", text: $newEvidence.source)
            Picker("Reliability", selection: $newEvidence.reliability) { ForEach(SourceReliability.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
            Button("Add entry") {
                var i = inv; i.evidence.append(newEvidence); app.save(i)
                app.audit("lab", "evidence", "\(inv.name): \(newEvidence.kind.rawValue)")
                newEvidence = EvidenceEntry(kind: newEvidence.kind, text: "")
            }.disabled(newEvidence.text.isEmpty)
        }
        ForEach(EvidenceKind.allCases, id: \.self) { kind in
            let items = inv.evidence.filter { $0.kind == kind }
            if !items.isEmpty {
                Section("\(kind.rawValue) (\(items.count))") {
                    ForEach(items) { e in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.text).font(.callout)
                            if !e.source.isEmpty || kind == .citation {
                                Text("\(e.source) · \(e.reliability.rawValue)").font(.caption2).foregroundStyle(JTheme.dim)
                            }
                        }
                        .swipeActions { Button("Delete", role: .destructive) { var i = inv; i.evidence.removeAll { $0.id == e.id }; app.save(i) } }
                    }
                }
            }
        }
    }

    @ViewBuilder private func experimentsSection(_ inv: Invention) -> some View {
        Section {
            Text("Record only real observations. J.A.R.V.I.S. never performs physical experiments, and no human may be exposed to hazardous or unproven apparatus.")
                .font(.caption).foregroundStyle(.orange)
            Button("Add experiment") { var i = inv; i.experiments.append(Experiment(title: "Experiment \(inv.experiments.count + 1)")); app.save(i) }
        }
        ForEach(inv.experiments) { e in
            Section(e.title) { ExperimentEditor(inventionID: inv.id, experimentID: e.id) }
        }
    }

    private func runPhase(_ inv: Invention) async {
        working = true; partial = ""
        defer { working = false; app.activeDepartments = [] }
        let deps = CouncilSelector.select(for: inv.request + " " + phase.title, limit: app.mode == .fast ? 1 : 2, includeCoordinator: true)
        app.activeDepartments = deps.map(\.id)
        let context = KnowledgeLibrary.contextBlock(app.library.search(inv.request, limit: 2))
        let prior = InventionPhase.allCases.filter { $0 != phase && !inv.phaseText($0).isEmpty }
            .map { "Phase \($0.rawValue) \($0.title): \(inv.phaseText($0).prefix(500))" }.joined(separator: "\n")
        let experiments = inv.experiments.map { "\($0.title): predicted \($0.prediction); observed \($0.observation); outcome \($0.outcome.rawValue)" }.joined(separator: "\n")
        let sys = PromptKit.systemPrompt(owner: app.ownerName, extra: "Acting as: " + deps.map(\.name).joined(separator: ", ") + ".\nInvention readiness: \(inv.readiness.rawValue). Never claim the invention works unless experiments show it." + (context.isEmpty ? "" : "\n\n" + context))
        let user = """
        Invention: \(inv.name)
        Owner's description: \(inv.request)
        Phase \(phase.rawValue) — \(phase.title): \(phase.brief)
        \(prior.isEmpty ? "" : "Earlier phases:\n\(prior)")
        \(experiments.isEmpty ? "" : "Recorded experiments:\n\(experiments)")
        Produce the Phase \(phase.rawValue) analysis. Label established science vs hypotheses vs speculation.
        """
        do {
            let (text, _) = try await engine.generate([ChatTurn(role: "system", content: sys), ChatTurn(role: "user", content: user)],
                                                      maxTokens: app.mode.maxResponseTokens + 200, temperature: app.mode.temperature,
                                                      label: "Lab phase \(phase.rawValue)") { p in partial = p }
            let (annotated, calcs) = CalculationVerifier.verify(PromptKit.stripThinking(text))
            guard var i = app.inventions.first(where: { $0.id == inv.id }) else { return }
            let existing = i.phaseText(phase)
            i.phases[phase.rawValue] = (existing.isEmpty ? "" : existing + "\n\n— J.A.R.V.I.S. analysis (\(Date().formatted(date: .abbreviated, time: .shortened))) —\n") + annotated
            for c in calcs where c.value != nil {
                i.evidence.append(EvidenceEntry(kind: .calculation, text: "\(c.expression) = \(ExpressionEvaluator.format(c.value!)) (verified offline, phase \(phase.rawValue))", source: "Offline calculator", reliability: .ownerNotes))
            }
            app.save(i)
        } catch {
            partial = error.localizedDescription
        }
    }

    private func evolve(_ inv: Invention) {
        var next = inv
        next.id = UUID()
        next.version = inv.version + 1
        next.parentID = inv.id
        next.created = Date()
        let lessons = inv.experiments.filter { $0.outcome != .pending }.map { "• \($0.title): \($0.outcome.rawValue) — \($0.observation)" }.joined(separator: "\n")
        next.phases[InventionPhase.h.rawValue] = "Evolved from v\(inv.version).\nValidated results carried forward:\n" + (lessons.isEmpty ? "(no completed experiments — evolution is conceptual only)" : lessons)
        next.readiness = min(inv.readiness, next.maxSupportedReadiness)
        app.save(next)
        app.audit("lab", "evolved", "\(inv.name) v\(inv.version) → v\(next.version)")
    }

    static func markdown(_ inv: Invention) -> String {
        var s = "# \(inv.name) — version \(inv.version)\n\n**Readiness:** \(inv.readiness.rawValue) — \(inv.readiness.meaning)\n\n**Request:** \(inv.request)\n\n"
        for p in InventionPhase.allCases where !inv.phaseText(p).isEmpty {
            s += "## Phase \(p.rawValue) — \(p.title)\n\n\(inv.phaseText(p))\n\n"
        }
        if !inv.designs.isEmpty {
            s += "## Candidate designs\n\n"
            for d in inv.designs {
                s += "### \(d.name) (\(d.readiness.rawValue))\n\n"
                for (k, v) in [("Description", d.description), ("Operating principles", d.operatingPrinciples), ("Components", d.components), ("Specifications", d.specifications),
                               ("Calculations", d.calculations), ("Energy", d.energy), ("Cost", d.cost), ("Limitations", d.limitations), ("Safety", d.safety), ("Proposed experiments", d.experiments)] where !v.isEmpty {
                    s += "**\(k):** \(v)\n\n"
                }
            }
        }
        s += "## Evidence ledger\n\n" + inv.evidence.map { "- [\($0.kind.rawValue)] \($0.text)\($0.source.isEmpty ? "" : " — \($0.source) (\($0.reliability.rawValue))")" }.joined(separator: "\n") + "\n\n"
        if !inv.experiments.isEmpty {
            s += "## Experiments\n\n"
            for e in inv.experiments {
                s += "### \(e.title) — \(e.outcome.rawValue)\nPrediction: \(e.prediction)\nProcedure: \(e.procedure)\nObservation: \(e.observation)\n"
                if let d = e.deviation { s += "Deviation from prediction: \(String(format: "%.1f", d * 100))%\n" }
                s += "\n"
            }
        }
        return s
    }
}

struct CandidateDesignEditor: View {
    static let fields: [(String, WritableKeyPath<CandidateDesign, String>)] = [
        ("Technical description", \CandidateDesign.description), ("Operating principles", \CandidateDesign.operatingPrinciples),
        ("Required components", \CandidateDesign.components), ("Engineering specifications", \CandidateDesign.specifications),
        ("Mathematical calculations", \CandidateDesign.calculations), ("Estimated energy requirements", \CandidateDesign.energy),
        ("Estimated manufacturing cost", \CandidateDesign.cost), ("Physical limitations", \CandidateDesign.limitations),
        ("Safety requirements", \CandidateDesign.safety), ("Proposed prototype experiments", \CandidateDesign.experiments)
    ]
    let inventionID: UUID
    let designID: UUID
    @EnvironmentObject var app: AppState

    private func field(_ kp: WritableKeyPath<CandidateDesign, String>) -> Binding<String> {
        Binding(get: { design?[keyPath: kp] ?? "" }, set: { v in update { $0[keyPath: kp] = v } })
    }
    private var design: CandidateDesign? { app.inventions.first { $0.id == inventionID }?.designs.first { $0.id == designID } }
    private func update(_ f: (inout CandidateDesign) -> Void) {
        guard var inv = app.inventions.first(where: { $0.id == inventionID }), let i = inv.designs.firstIndex(where: { $0.id == designID }) else { return }
        f(&inv.designs[i]); app.save(inv)
    }

    var body: some View {
        let maxLevel = app.inventions.first { $0.id == inventionID }?.maxSupportedReadiness ?? .unverified
        Form {
            TextField("Name", text: field(\.name))
            Picker("Readiness", selection: Binding(get: { design?.readiness ?? .unverified }, set: { v in update { $0.readiness = v } })) {
                ForEach(ReadinessLevel.allCases.filter { $0 <= maxLevel }) { Text($0.rawValue).tag($0) }
            }
            ForEach(Self.fields.indices, id: \.self) { i in
                Section(Self.fields[i].0) { NotesEditor(text: field(Self.fields[i].1), placeholder: Self.fields[i].0, minHeight: 70) }
            }
        }
        .scrollContentBackground(.hidden).background(JTheme.background)
        .navigationTitle(design?.name ?? "Design")
    }
}

struct ExperimentEditor: View {
    let inventionID: UUID
    let experimentID: UUID
    @EnvironmentObject var app: AppState
    private var exp: Experiment? { app.inventions.first { $0.id == inventionID }?.experiments.first { $0.id == experimentID } }
    private func update(_ f: (inout Experiment) -> Void) {
        guard var inv = app.inventions.first(where: { $0.id == inventionID }), let i = inv.experiments.firstIndex(where: { $0.id == experimentID }) else { return }
        f(&inv.experiments[i]); app.save(inv)
    }
    private func text(_ kp: WritableKeyPath<Experiment, String>) -> Binding<String> {
        Binding(get: { exp?[keyPath: kp] ?? "" }, set: { v in update { $0[keyPath: kp] = v } })
    }
    private func number(_ label: String, _ kp: WritableKeyPath<Experiment, Double?>) -> some View {
        NumberField(label: label, value: exp?[keyPath: kp]) { n in update { $0[keyPath: kp] = n } }
    }

    var body: some View {
        TextField("Title", text: text(\.title))
        TextField("Prediction", text: text(\.prediction), axis: .vertical)
        TextField("Safe procedure (instruments only)", text: text(\.procedure), axis: .vertical)
        TextField("Actual observation", text: text(\.observation), axis: .vertical)
        HStack {
            Text("Predicted").font(.caption)
            number("Predicted value", \.predictedValue)
            Text("Observed").font(.caption)
            number("Observed value", \.observedValue)
        }
        if let d = exp?.deviation {
            Text("Deviation from prediction: \(String(format: "%+.1f", d * 100))%").font(.caption).foregroundStyle(abs(d) < 0.1 ? JTheme.good : .orange)
        }
        Picker("Outcome", selection: Binding(get: { exp?.outcome ?? .pending }, set: { v in update { $0.outcome = v } })) {
            ForEach(ExperimentOutcome.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        Button("Delete experiment", role: .destructive) {
            guard var inv = app.inventions.first(where: { $0.id == inventionID }) else { return }
            inv.experiments.removeAll { $0.id == experimentID }; app.save(inv)
        }
    }
}
