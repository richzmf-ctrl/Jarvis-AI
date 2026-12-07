import SwiftUI
import JarvisKit

struct ProjectsView: View {
    @State private var segment = 0
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $segment) {
                    Text("Projects").tag(0); Text("Research").tag(1); Text("Planner").tag(2)
                }
                .pickerStyle(.segmented).padding(.horizontal).padding(.vertical, 6)
                switch segment {
                case 0: ProjectListView()
                case 1: ResearchListView()
                default: PlannerView()
                }
            }
            .background(JTheme.background)
            .navigationTitle("Projects")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct ProjectListView: View {
    @EnvironmentObject var app: AppState
    @State private var showNew = false
    @State private var name = ""
    @State private var objective = ""
    var body: some View {
        List {
            ForEach(app.projects) { p in
                NavigationLink { ProjectDetailView(projectID: p.id) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack { Badge(text: p.code); Text(p.name).font(.headline) }
                        Text(p.objective).font(.caption).foregroundStyle(JTheme.dim).lineLimit(2)
                    }
                }
            }
            .onDelete { idx in idx.map { app.projects[$0] }.forEach { app.delete($0, from: "projects") } }
            Button { showNew = true } label: { Label("New project", systemImage: "plus") }
        }
        .jList()
        .alert("New project", isPresented: $showNew) {
            TextField("Name", text: $name)
            TextField("Objective", text: $objective)
            Button("Create") {
                app.save(Project(code: "P-\(app.projects.count + 1)", name: name.isEmpty ? "Untitled" : name, objective: objective))
                name = ""; objective = ""
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct ProjectDetailView: View {
    let projectID: UUID
    @EnvironmentObject var app: AppState
    @State private var newTask = ""
    private var project: Project? { app.projects.first { $0.id == projectID } }
    private func update(_ f: (inout Project) -> Void) { guard var p = project else { return }; f(&p); app.save(p) }

    var body: some View {
        if let p = project {
            List {
                Section {
                    Text(p.objective).font(.callout)
                    if !p.disclaimer.isEmpty { Label(p.disclaimer, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
                }
                if !p.subdivisions.isEmpty {
                    Section("Subdivisions") {
                        ForEach(p.subdivisions, id: \.self) { s in
                            if let inv = app.inventions.first(where: { $0.name == s }) {
                                NavigationLink { WhiteRabbitView(inventionID: inv.id) } label: { Label(s, systemImage: "hare") }
                            } else { Text(s) }
                        }
                    }
                }
                Section("Research workspaces (\(p.workspaces.count))") {
                    ForEach(p.workspaces) { w in
                        NavigationLink { WorkspaceView(projectID: p.id, workspaceID: w.id) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(w.title)
                                HStack(spacing: 4) {
                                    ForEach(ScientificStatus.allCases, id: \.self) { st in
                                        let n = w.directions.filter { $0.status == st }.count
                                        if n > 0 { Badge(text: "\(n) \(st.rawValue.components(separatedBy: " ").last ?? "")", color: JTheme.statusColor(st)) }
                                    }
                                }
                            }
                        }
                    }
                }
                Section("Roadmap (no breakthrough dates are predicted)") {
                    ForEach(p.roadmap) { m in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(m.title).font(.callout.bold())
                            Text(m.detail).font(.caption).foregroundStyle(JTheme.dim)
                            Picker("State", selection: Binding(get: { m.state }, set: { v in update { pr in if let i = pr.roadmap.firstIndex(where: { $0.id == m.id }) { pr.roadmap[i].state = v } } })) {
                                ForEach(MilestoneState.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }.font(.caption)
                        }
                    }
                }
                Section("Tasks") {
                    ForEach(p.tasks) { t in
                        Button { update { pr in if let i = pr.tasks.firstIndex(where: { $0.id == t.id }) { pr.tasks[i].done.toggle() } } } label: {
                            Label(t.title, systemImage: t.done ? "checkmark.circle.fill" : "circle").foregroundStyle(t.done ? JTheme.dim : JTheme.text)
                        }
                    }
                    .onDelete { idx in update { $0.tasks.remove(atOffsets: idx) } }
                    HStack {
                        TextField("New task", text: $newTask)
                        Button("Add") { update { $0.tasks.append(ProjectTask(title: newTask)) }; newTask = "" }.disabled(newTask.isEmpty)
                    }
                }
            }
            .jList()
            .navigationTitle(p.code)
            .toolbar {
                ToolbarItem {
                    ExportMenu(items: [("Markdown", { Exporter.write(Self.markdown(p), name: "\(p.code).md") }),
                                       ("PDF", { Exporter.pdf(title: "\(p.code) \(p.name)", body: Self.markdown(p), footer: "Research objective — unverified") })])
                }
            }
        }
    }

    static func markdown(_ p: Project) -> String {
        var s = "# \(p.code) — \(p.name)\n\n\(p.objective)\n\n> \(p.disclaimer)\n\n"
        for w in p.workspaces {
            s += "## \(w.title)\n\n\(w.purpose)\n\n"
            for d in w.directions { s += "- **\(d.title)** [\(d.status.rawValue)]: \(d.summary)\(d.obstacles.isEmpty ? "" : " Obstacles: \(d.obstacles)")\n" }
            if !w.notes.isEmpty { s += "\nNotes: \(w.notes)\n" }
            s += "\n"
        }
        s += "## Roadmap\n\n" + p.roadmap.map { "- \($0.title) — \($0.state.rawValue): \($0.detail)" }.joined(separator: "\n") + "\n"
        return s
    }
}

struct WorkspaceView: View {
    let projectID: UUID
    let workspaceID: UUID
    @EnvironmentObject var app: AppState
    @State private var newTitle = ""
    @State private var newStatus: ScientificStatus = .hypothesized
    @State private var newSummary = ""
    private var ws: Workspace? { app.projects.first { $0.id == projectID }?.workspaces.first { $0.id == workspaceID } }
    private func update(_ f: (inout Workspace) -> Void) {
        guard var p = app.projects.first(where: { $0.id == projectID }), let i = p.workspaces.firstIndex(where: { $0.id == workspaceID }) else { return }
        f(&p.workspaces[i]); app.save(p)
    }
    var body: some View {
        if let w = ws {
            List {
                Section {
                    Text(w.purpose).font(.callout)
                    Text("Departments: " + w.departments.compactMap { DepartmentCatalog.department($0)?.name }.joined(separator: ", ")).font(.caption).foregroundStyle(JTheme.dim)
                }
                ForEach(ScientificStatus.allCases, id: \.self) { st in
                    let items = w.directions.filter { $0.status == st }
                    if !items.isEmpty {
                        Section(st.rawValue) {
                            ForEach(items) { d in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(d.title).font(.callout.bold()).foregroundStyle(JTheme.statusColor(st))
                                    Text(d.summary).font(.caption)
                                    if !d.obstacles.isEmpty { Text("Obstacles: \(d.obstacles)").font(.caption2).foregroundStyle(.orange) }
                                }
                                .swipeActions { Button("Delete", role: .destructive) { update { $0.directions.removeAll { $0.id == d.id } } } }
                            }
                        }
                    }
                }
                Section("Add research direction") {
                    TextField("Title", text: $newTitle)
                    Picker("Status", selection: $newStatus) { ForEach(ScientificStatus.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    TextField("Summary & evidence", text: $newSummary, axis: .vertical)
                    Button("Add") {
                        update { $0.directions.append(ResearchDirection(title: newTitle, status: newStatus, summary: newSummary)) }
                        newTitle = ""; newSummary = ""
                    }.disabled(newTitle.isEmpty)
                }
                Section("Notes") {
                    NotesEditor(text: Binding(get: { w.notes }, set: { v in update { $0.notes = v } }), placeholder: "Workspace notebook…", minHeight: 140)
                }
            }
            .jList()
            .navigationTitle(w.title)
        }
    }
}

struct WhiteRabbitView: View {
    let inventionID: UUID
    @EnvironmentObject var app: AppState
    var body: some View {
        List {
            Section {
                Text("WHITE RABBIT — MK-I").font(.system(.title3, design: .monospaced).bold()).foregroundStyle(JTheme.cyan)
                Text("Desired capabilities are research targets, not demonstrated physics. Status: UNVERIFIED.").font(.caption).foregroundStyle(.orange)
                Label("Safety doctrine: no person may enter any opening, jump from a height, enter a hazardous chamber, or be exposed to experimental equipment. Testing begins with non-human, instrument-only experiments and independently established evidence.", systemImage: "hand.raised.fill")
                    .font(.caption).foregroundStyle(.red)
            }
            Section("Capability breakdown") {
                ForEach(GenesisSeeds.whiteRabbitCapabilities, id: \.0) { c in
                    VStack(alignment: .leading, spacing: 2) { Text(c.0).font(.callout.bold()); Text(c.1).font(.caption) }
                }
            }
            Section("Required scientific breakthroughs") {
                ForEach(GenesisSeeds.whiteRabbitBreakthroughs, id: \.self) { Label($0, systemImage: "questionmark.diamond").font(.caption) }
            }
            Section("Research notebook & schematics") {
                NavigationLink("Open invention record (phases A–H, evidence)") { InventionDetailView(inventionID: inventionID) }
                if let d = app.designs.first(where: { $0.name.hasPrefix("White Rabbit") }) {
                    NavigationLink("Conceptual enclosure schematic (Studio)") { DesignDetailView(designID: d.id) }
                }
                NavigationLink("Scale calculations (skills)") { SkillListView() }
            }
        }
        .jList()
        .navigationTitle("White Rabbit")
    }
}

struct ResearchListView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var research: ResearchService
    @State private var assignment = ""
    @State private var creating = false
    var body: some View {
        List {
            Section {
                JHeader(title: "Independent Research Mode", subtitle: "Long assignments are split into tasks and checkpointed after each step. Work pauses when the app is suspended — iOS does not permit GPU inference in the background.")
                NotesEditor(text: $assignment, placeholder: "e.g. Investigate ten possible mechanisms for a physical pocket universe and identify the scientific obstacles for each.", minHeight: 80)
                Button {
                    creating = true
                    let a = assignment
                    Task {
                        let job = await research.create(a, mode: app.mode, app: app)
                        creating = false
                        assignment = ""
                        await research.run(job.id, app: app)
                    }
                } label: { Label(creating ? "Planning…" : "Start research (\(app.mode.rawValue))", systemImage: "play.fill") }
                .disabled(assignment.isEmpty || creating || research.runningJobID != nil)
            }
            Section("Jobs") {
                ForEach(app.jobs) { j in
                    NavigationLink { ResearchJobView(jobID: j.id) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(j.assignment).lineLimit(2)
                            HStack {
                                Badge(text: j.status.rawValue.uppercased(), color: j.status == .completed ? JTheme.good : (j.status == .running ? JTheme.cyan : .orange))
                                Text("\(j.completedCount)/\(j.tasks.count) tasks").font(.caption2).foregroundStyle(JTheme.dim)
                            }
                        }
                    }
                }
                .onDelete { idx in idx.map { app.jobs[$0] }.forEach { app.delete($0, from: "jobs") } }
            }
        }
        .jList()
    }
}

struct ResearchJobView: View {
    let jobID: UUID
    @EnvironmentObject var app: AppState
    @EnvironmentObject var research: ResearchService
    private var job: ResearchJob? { app.jobs.first { $0.id == jobID } }
    var body: some View {
        if let j = job {
            List {
                Section {
                    Text(j.assignment).font(.callout)
                    ProgressView(value: Double(j.completedCount), total: Double(max(j.tasks.count, 1))) {
                        Text("\(j.completedCount) of \(j.tasks.count) tasks completed").font(.caption)
                    }
                    HStack {
                        if research.runningJobID == j.id {
                            Button("Pause") { research.pause(); app.engine.cancel() }
                        } else if j.status != .completed && j.status != .cancelled {
                            Button("Resume") { Task { await research.run(j.id, app: app) } }.disabled(research.runningJobID != nil)
                        }
                        Spacer()
                        if j.status != .completed && j.status != .cancelled {
                            Button("Cancel", role: .destructive) { research.cancel(j, app: app) }
                        }
                    }
                    if research.runningJobID == j.id && !research.partial.isEmpty {
                        Text(PromptKit.stripThinking(research.partial)).font(.caption2).foregroundStyle(JTheme.dim).lineLimit(8)
                    }
                }
                if !j.report.isEmpty { Section("Consolidated report") { Text(LocalizedStringKey(j.report)).font(.callout).textSelection(.enabled) } }
                Section("Tasks") {
                    ForEach(Array(j.tasks.enumerated()), id: \.element.id) { i, t in
                        DisclosureGroup {
                            Text(t.result.isEmpty ? "No result yet." : t.result).font(.caption).textSelection(.enabled)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(i + 1). \(t.title)").font(.callout)
                                Text("\(departmentLabel(t.departmentID)) · \(t.status.rawValue) · attempts \(t.attempts)").font(.caption2).foregroundStyle(JTheme.dim)
                            }
                        }
                    }
                }
                Section("Log") { ForEach(j.log.reversed(), id: \.self) { Text($0).font(.caption2) } }
            }
            .jList()
            .navigationTitle("Research job")
            .toolbar {
                ToolbarItem {
                    ExportMenu(items: [("Markdown", { Exporter.write(ResearchService.markdown(j), name: "Research_\(j.id.uuidString.prefix(8)).md") }),
                                       ("PDF", { Exporter.pdf(title: "Research Report \(j.id.uuidString.prefix(8))", body: ResearchService.markdown(j), footer: "J.A.R.V.I.S. — unverified analysis") })])
                }
            }
        }
    }
}

struct PlannerView: View {
    @EnvironmentObject var app: AppState
    @State private var day = Date()
    @State private var title = ""
    @State private var remind = false
    @State private var remindAt = Date().addingTimeInterval(3600)
    @State private var note: String?
    var body: some View {
        List {
            Section {
                DatePicker("Day", selection: $day, displayedComponents: .date)
                TextField("Plan item", text: $title)
                Toggle("Reminder", isOn: $remind)
                if remind { DatePicker("Remind at", selection: $remindAt) }
                Button("Add to plan") {
                    let item = PlanItem(title: title, day: Calendar.current.startOfDay(for: day), remindAt: remind ? remindAt : nil)
                    app.save(item)
                    title = ""
                    if remind {
                        Task {
                            let ok = await ReminderService.schedule(item)
                            note = ok ? "Reminder scheduled." : "Reminder could not be scheduled (notifications not permitted or time in the past)."
                        }
                    }
                }.disabled(title.isEmpty)
                if let note { Text(note).font(.caption).foregroundStyle(JTheme.dim) }
            }
            Section(day.formatted(date: .complete, time: .omitted)) {
                let items = app.plans.filter { Calendar.current.isDate($0.day, inSameDayAs: day) }
                if items.isEmpty { Text("Nothing planned.").foregroundStyle(JTheme.dim) }
                ForEach(items) { p in
                    Button { var x = p; x.done.toggle(); app.save(x) } label: {
                        HStack {
                            Image(systemName: p.done ? "checkmark.circle.fill" : "circle")
                            Text(p.title).strikethrough(p.done)
                            Spacer()
                            if let r = p.remindAt { Label(r.formatted(date: .omitted, time: .shortened), systemImage: "bell").font(.caption2) }
                        }.foregroundStyle(JTheme.text)
                    }
                    .swipeActions { Button("Delete", role: .destructive) { ReminderService.cancel(p); app.delete(p, from: "plans") } }
                }
            }
            Section("Upcoming") {
                ForEach(app.plans.filter { !$0.done && $0.day > Calendar.current.startOfDay(for: Date()) }.prefix(10)) { p in
                    HStack { Text(p.title); Spacer(); Text(p.day.formatted(date: .abbreviated, time: .omitted)).font(.caption2).foregroundStyle(JTheme.dim) }
                }
            }
        }
        .jList()
    }
}
