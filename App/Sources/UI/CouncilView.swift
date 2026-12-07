import SwiftUI
import JarvisKit

struct CouncilView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var council: CouncilService
    @EnvironmentObject var engine: LLMEngine
    @State private var assignment = ""
    @State private var selected: [Department] = []
    @State private var showPicker = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    JHeader(title: "Master Intelligence Council", subtitle: "Departments investigate independently on the shared local model, a scientific critic challenges them, then a synthesis is produced.")
                    NotesEditor(text: $assignment, placeholder: "e.g. Invent a new technology that could allow access to an Eternal Pocket Universe.", minHeight: 90)
                    Picker("Mode", selection: $app.mode) { ForEach(PerformanceMode.allCases) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented)
                    Text(app.mode.summary).font(.caption).foregroundStyle(JTheme.dim)
                    HStack {
                        Button("Assemble council") { selected = council.selectDepartments(for: assignment, mode: app.mode) }
                            .disabled(assignment.trimmingCharacters(in: .whitespaces).isEmpty)
                        Spacer()
                        Button { showPicker = true } label: { Label("Edit", systemImage: "slider.horizontal.3") }
                    }
                }
                if !selected.isEmpty {
                    Section("Council members (\(selected.count))") {
                        ForEach(selected) { d in
                            HStack {
                                Image(systemName: council.currentDepartment == d.id ? "bolt.circle.fill" : "circle")
                                    .foregroundStyle(council.currentDepartment == d.id ? JTheme.cyan : JTheme.dim)
                                VStack(alignment: .leading) {
                                    Text(d.name).font(.callout)
                                    Text(d.code + " · " + d.division.rawValue).font(.caption2).foregroundStyle(JTheme.dim)
                                }
                            }
                        }
                        .onDelete { selected.remove(atOffsets: $0) }
                        if app.mode.usesCritic { Label("Scientific Critic", systemImage: "exclamationmark.shield").font(.callout) }
                        if council.running == nil {
                            Button {
                                let a = assignment, deps = selected, mode = app.mode
                                Task { await council.convene(a, departments: deps, mode: mode, app: app) }
                            } label: { Label("Convene council", systemImage: "play.circle.fill").frame(maxWidth: .infinity) }
                            .buttonStyle(.borderedProminent)
                            if !engine.isReady { Text("No model loaded — the council will report that it cannot generate analyses.").font(.caption).foregroundStyle(.orange) }
                        } else {
                            Button(role: .destructive) { council.stop(engine: engine) } label: { Label("Stop", systemImage: "stop.circle") }
                        }
                    }
                }
                if let running = council.running {
                    Section("Live — \(departmentLabel(council.currentDepartment ?? 1))") {
                        Text("Step \(min(running.departmentIDs.count, (app.councils.first { $0.id == running.id }?.contributions.count ?? 0) + 1)) of \(running.departmentIDs.count + (app.mode.usesCritic ? 2 : 1))")
                            .font(.caption).foregroundStyle(JTheme.dim)
                        Text(council.partial.isEmpty ? "Processing prompt…" : PromptKit.stripThinking(council.partial)).font(.callout)
                        if engine.liveTokensPerSecond > 0 { Text(String(format: "%.1f tokens/s", engine.liveTokensPerSecond)).font(.caption2).foregroundStyle(JTheme.dim) }
                    }
                }
                Section("Sessions") {
                    if app.councils.isEmpty { Text("No council sessions yet.").foregroundStyle(JTheme.dim) }
                    ForEach(app.councils) { s in
                        NavigationLink { CouncilSessionView(session: s) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(s.assignment).lineLimit(2)
                                HStack { Badge(text: s.mode); Badge(text: s.status.rawValue.uppercased(), color: s.status == .completed ? JTheme.good : .orange)
                                    Text(s.created.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(JTheme.dim) }
                            }
                        }
                    }
                    .onDelete { idx in idx.map { app.councils[$0] }.forEach { app.delete($0, from: "councils") } }
                }
            }
            .jList()
            .navigationTitle("Intelligence Council")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showPicker) { DepartmentPicker(selected: $selected) }
        }
    }
}

struct DepartmentPicker: View {
    @Binding var selected: [Department]
    @Environment(\.dismiss) var dismiss
    @State private var query = ""
    var body: some View {
        NavigationStack {
            List {
                ForEach(DepartmentDivision.allCases, id: \.self) { div in
                    Section(div.rawValue) {
                        ForEach(DepartmentCatalog.all.filter { $0.division == div && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)) }) { d in
                            Button {
                                if let i = selected.firstIndex(of: d) { selected.remove(at: i) } else { selected.append(d) }
                            } label: {
                                HStack {
                                    Text("\(d.id). \(d.name)").foregroundStyle(JTheme.text)
                                    Spacer()
                                    if selected.contains(d) { Image(systemName: "checkmark").foregroundStyle(JTheme.cyan) }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query)
            .navigationTitle("Departments (\(selected.count))")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct CouncilSessionView: View {
    let session: CouncilSession
    var body: some View {
        List {
            Section {
                Text(session.assignment).font(.headline)
                Text("Departments are configurations of one local model; their output is unverified analysis. Values marked [verified offline] were recomputed by the calculator.")
                    .font(.caption).foregroundStyle(JTheme.dim)
            }
            ForEach(session.contributions) { c in
                Section(departmentLabel(c.departmentID)) {
                    Text(LocalizedStringKey(c.text)).font(.callout).textSelection(.enabled)
                    if c.tokens > 0 {
                        Text("\(c.tokens) tokens · \(String(format: "%.1f", c.seconds)) s · calcs verified \(c.verifiedCalculations), unverifiable \(c.failedCalculations)")
                            .font(.caption2).foregroundStyle(JTheme.dim)
                    }
                }
            }
        }
        .jList()
        .navigationTitle("Council report")
        .toolbar {
            ToolbarItem {
                ExportMenu(items: [
                    ("Markdown", { Exporter.write(CouncilService.markdown(session), name: "Council_\(session.id.uuidString.prefix(8)).md") }),
                    ("PDF", { Exporter.pdf(title: "Council Report \(session.id.uuidString.prefix(8))", body: CouncilService.markdown(session), footer: "J.A.R.V.I.S. — unverified analysis") })
                ])
            }
        }
    }
}
