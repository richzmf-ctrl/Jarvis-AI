import SwiftUI
import JarvisKit

struct EvolutionView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var evolution: EvolutionEngine
    @EnvironmentObject var engine: LLMEngine
    @EnvironmentObject var library: KnowledgeLibrary
    @State private var assignment = ""
    @State private var proposal: SkillProposal?
    @State private var working = false
    @State private var manualJSON = ""
    @State private var message: String?
    @State private var patchURL: URL?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    JHeader(title: "J.A.R.V.I.S. Evolution Engine", subtitle: "Analyse → find gaps → design a skill → validate → compare → owner approval → install. Skills are declarative and sandboxed; native code arrives only via a new signed IPA.")
                }
                Section("1 · Assignment beyond current capabilities") {
                    NotesEditor(text: $assignment, placeholder: "e.g. Calculate the Casimir pressure between two plates separated by 100 nm", minHeight: 70)
                    Button {
                        proposal = evolution.analyze(assignment, library: library)
                    } label: { Label("Analyse capabilities", systemImage: "magnifyingglass") }
                        .disabled(assignment.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if let p = proposal {
                    Section("Pipeline") {
                        ForEach(p.steps, id: \.self) { Text($0).font(.caption) }
                    }
                    Section("Capability analysis") {
                        ForEach(p.gaps) { g in
                            VStack(alignment: .leading, spacing: 2) {
                                Label(g.capability, systemImage: g.available ? "checkmark.circle.fill" : "xmark.octagon.fill")
                                    .foregroundStyle(g.available ? JTheme.good : .orange).font(.callout)
                                Text(g.note).font(.caption2).foregroundStyle(JTheme.dim)
                                if !g.available {
                                    Button("Export native capability request") {
                                        patchURL = Exporter.write(evolution.nativePatchRequest(for: g, assignment: p.assignment), name: "Capability_Request_\(g.capability).md")
                                    }.font(.caption)
                                }
                            }
                        }
                    }
                    Section("2 · Forge skill") {
                        if working { ProgressView("Designing with the local model…") }
                        Button { Task { await forge() } } label: { Label("Design skill with local model", systemImage: "hammer") }
                            .disabled(working || !engine.isReady)
                        if !engine.isReady { Text("No model loaded — author a manifest manually below.").font(.caption2).foregroundStyle(.orange) }
                    }
                    if let m = p.manifest { proposalSection(p, m) }
                    else if !p.rawModelOutput.isEmpty {
                        Section("Model output (not a valid manifest)") { Text(p.rawModelOutput).font(.caption2) }
                    }
                }
                Section("Manual skill manifest (JSON)") {
                    NotesEditor(text: $manualJSON, placeholder: "Paste a JSON skill manifest…", minHeight: 90)
                    HStack {
                        Button("Template") { manualJSON = BuiltInSkills.all[0].jsonString() }
                        Spacer()
                        Button("Validate") { validateManual() }.disabled(manualJSON.isEmpty)
                    }
                }
                if !evolution.pending.isEmpty {
                    Section("Awaiting owner approval") {
                        ForEach(evolution.pending) { v in
                            let r = SkillEngine.validate(v.manifest)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(v.manifest.name) v\(v.manifest.version)").font(.headline)
                                Text("Permissions: \(v.manifest.permissions.joined(separator: ", ")) · tests \(r.testPassCount)/\(r.tests.count)").font(.caption)
                                HStack {
                                    Button("Approve & install") {
                                        do { try evolution.approve(v); message = "Installed \(v.manifest.name) v\(v.manifest.version)." }
                                        catch { message = error.localizedDescription }
                                    }.buttonStyle(.borderedProminent).disabled(!r.passed)
                                    Button("Reject", role: .destructive) { evolution.reject(v) }
                                }
                            }
                        }
                    }
                }
                Section("Installed skills (\(evolution.installed.count))") {
                    NavigationLink("Browse & run skills") { SkillListView() }
                    NavigationLink("Audit trail") { AuditView(category: nil) }
                }
            }
            .jList()
            .navigationTitle("Evolution Engine")
            .navigationBarTitleDisplayMode(.inline)
            .alert("Evolution Engine", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") {} } message: { Text(message ?? "") }
            .sheet(item: Binding(get: { patchURL.map(IdentifiedURL.init) }, set: { patchURL = $0?.url })) { ShareSheetView(url: $0.url) }
        }
    }

    @ViewBuilder private func proposalSection(_ p: SkillProposal, _ m: SkillManifest) -> some View {
        Section("3 · Proposed: \(m.name) v\(m.version)") {
            Text(m.summary).font(.caption)
            Text("Inputs: " + m.inputs.map { "\($0.key) [\($0.unit)]" }.joined(separator: ", ")).font(.caption2)
            ForEach(m.outputs, id: \.key) { o in Text("\(o.key) = \(o.expression)").font(.system(.caption2, design: .monospaced)) }
            if let r = p.report {
                ForEach(r.errors, id: \.self) { Label($0, systemImage: "xmark").foregroundStyle(.red).font(.caption2) }
                ForEach(r.warnings, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.caption2) }
                ForEach(r.tests, id: \.index) { t in Label("Test \(t.index + 1): \(t.detail)", systemImage: t.passed ? "checkmark" : "xmark").foregroundStyle(t.passed ? JTheme.good : .red).font(.caption2) }
                Button("Submit for owner approval") {
                    do { try evolution.submitForApproval(m); message = "Queued for approval."; proposal = nil }
                    catch { message = error.localizedDescription }
                }.disabled(!r.passed)
                if !r.passed { Text("Only skills that pass validation can be submitted. Edit the JSON manually to fix it.").font(.caption2).foregroundStyle(.orange) }
            } else {
                Button("Run validation tests") { proposal = evolution.validate(p) }
            }
            Button("Edit as JSON") { manualJSON = m.jsonString() }.font(.caption)
        }
    }

    private func forge() async {
        guard let p = proposal else { return }
        working = true; defer { working = false }
        let forged = await evolution.forge(p, engine: engine)
        proposal = forged.manifest != nil ? evolution.validate(forged) : forged
    }

    private func validateManual() {
        do {
            let m = try SkillManifest.decode(manualJSON)
            var p = proposal ?? SkillProposal(assignment: "Manual manifest", gaps: [], manifest: nil, rawModelOutput: "", report: nil, previous: nil, steps: ["Manual manifest supplied by owner"])
            p.manifest = m
            p.previous = evolution.installed.first { $0.id == m.id }
            p.report = nil
            proposal = evolution.validate(p)
        } catch {
            message = "Invalid JSON manifest: \(error.localizedDescription)"
        }
    }
}

struct SkillListView: View {
    @EnvironmentObject var evolution: EvolutionEngine
    var body: some View {
        List {
            ForEach(evolution.installed, id: \.id) { s in
                NavigationLink { SkillRunView(skill: s) } label: {
                    VStack(alignment: .leading) {
                        Text(s.name)
                        Text("\(s.id) v\(s.version) · \(s.category)").font(.caption2).foregroundStyle(JTheme.dim)
                    }
                }
            }
        }
        .jList()
        .navigationTitle("Skills")
    }
}

struct SkillRunView: View {
    let skill: SkillManifest
    @EnvironmentObject var evolution: EvolutionEngine
    @State private var values: [String: String] = [:]
    @State private var outputs: [String: Double] = [:]
    @State private var error: String?
    @State private var message: String?

    var body: some View {
        Form {
            Section { Text(skill.summary).font(.caption); Text("Permissions: " + skill.permissions.joined(separator: ", ")).font(.caption2) }
            Section("Inputs") {
                ForEach(skill.inputs, id: \.key) { i in
                    HStack {
                        Text(i.label)
                        Spacer()
                        TextField(ExpressionEvaluator.format(i.defaultValue), text: Binding(get: { values[i.key] ?? "" }, set: { values[i.key] = $0 }))
                            .multilineTextAlignment(.trailing).keyboardType(.numbersAndPunctuation).frame(maxWidth: 140)
                        Text(i.unit).font(.caption).foregroundStyle(JTheme.dim)
                    }
                }
                Button("Run") { run() }.buttonStyle(.borderedProminent)
            }
            if let error { Text(error).foregroundStyle(.red) }
            if !outputs.isEmpty {
                Section("Results (computed offline)") {
                    ForEach(skill.outputs, id: \.key) { o in
                        HStack { Text(o.label); Spacer(); Text("\(ExpressionEvaluator.format(outputs[o.key] ?? .nan, significant: 8)) \(o.unit)").font(.system(.body, design: .monospaced)) }
                    }
                }
            }
            Section("Versions") {
                ForEach(evolution.versions(of: skill.id)) { v in
                    HStack {
                        Text("v\(v.manifest.version)"); Badge(text: v.status.uppercased(), color: v.status == "installed" ? JTheme.good : JTheme.dim)
                        Spacer()
                        if v.status == "archived" {
                            Button("Roll back") {
                                do { try evolution.rollback(to: v); message = "Rolled back to v\(v.manifest.version)." } catch { message = error.localizedDescription }
                            }
                        }
                    }
                }
            }
            Section("Manifest") { Text(skill.jsonString()).font(.system(size: 10, design: .monospaced)).textSelection(.enabled) }
        }
        .scrollContentBackground(.hidden).background(JTheme.background)
        .navigationTitle(skill.name)
        .alert("Skill", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") {} } message: { Text(message ?? "") }
    }

    private func run() {
        var inputs: [String: Double] = [:]
        for i in skill.inputs {
            let raw = values[i.key] ?? ""
            if raw.isEmpty { inputs[i.key] = i.defaultValue; continue }
            guard let v = try? ExpressionEvaluator.evaluate(raw) else { error = "Input \(i.label) is not a valid number or expression"; return }
            inputs[i.key] = v
        }
        do { outputs = try SkillEngine.run(skill, inputs: inputs); error = nil }
        catch { self.error = "\(error)" }
    }
}

struct AuditView: View {
    let category: String?
    @EnvironmentObject var app: AppState
    var body: some View {
        List(app.db.auditEntries(limit: 500, category: category)) { e in
            VStack(alignment: .leading, spacing: 2) {
                HStack { Badge(text: e.category.uppercased()); Text(e.action).font(.caption.bold()); Spacer(); Text(e.date.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(JTheme.dim) }
                Text(e.detail).font(.caption)
            }
        }
        .jList()
        .navigationTitle("Audit trail")
    }
}
