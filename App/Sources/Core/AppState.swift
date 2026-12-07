import Foundation
import SwiftUI
import JarvisKit

struct ChatMessage: Identifiable, Equatable {
    let id: Int64
    let role: String
    var content: String
    let created: Date
    var meta: String
}

@MainActor
final class AppState: ObservableObject {
    let db: Database
    let engine = LLMEngine()
    let models = ModelManager()
    lazy var library = KnowledgeLibrary(db: db)
    lazy var evolution = EvolutionEngine(db: db)

    // Settings
    @Published var ownerName: String { didSet { defaults.set(ownerName, forKey: "ownerName") } }
    @Published var mode: PerformanceMode { didSet { defaults.set(mode.rawValue, forKey: "mode") } }
    @Published var networkResearchEnabled: Bool { didSet { defaults.set(networkResearchEnabled, forKey: "network"); audit("permissions", "network", "\(networkResearchEnabled)") } }
    @Published var faceIDEnabled: Bool { didSet { defaults.set(faceIDEnabled, forKey: "faceID") } }
    @Published var speakResponses: Bool { didSet { defaults.set(speakResponses, forKey: "speak") } }
    @Published var useLibraryInChat: Bool { didSet { defaults.set(useLibraryInChat, forKey: "ragChat") } }
    @Published var autoLoadModel: Bool { didSet { defaults.set(autoLoadModel, forKey: "autoLoad") } }

    // Data
    @Published var messages: [ChatMessage] = []
    @Published var projects: [Project] = []
    @Published var inventions: [Invention] = []
    @Published var designs: [EngineeringDesign] = []
    @Published var memories: [MemoryItem] = []
    @Published var plans: [PlanItem] = []
    @Published var councils: [CouncilSession] = []
    @Published var jobs: [ResearchJob] = []
    @Published var benchmarks: [BenchmarkResult] = []

    // Live activity (only reflects real work in progress)
    @Published var activeDepartments: [Int] = []
    @Published var statusLine: String = ""
    @Published var streamingReply: String = ""
    @Published var startupError: String?

    private let defaults = UserDefaults.standard

    static var databaseURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("jarvis.sqlite")
    }

    init() {
        let d = UserDefaults.standard
        ownerName = d.string(forKey: "ownerName") ?? "Zachary Froelicher"
        mode = PerformanceMode(rawValue: d.string(forKey: "mode") ?? "") ?? .fast
        networkResearchEnabled = d.bool(forKey: "network")
        faceIDEnabled = d.bool(forKey: "faceID")
        speakResponses = d.bool(forKey: "speak")
        useLibraryInChat = d.object(forKey: "ragChat") as? Bool ?? true
        autoLoadModel = d.object(forKey: "autoLoad") as? Bool ?? true
        do {
            db = try Database(path: Self.databaseURL.path)
        } catch {
            // Fall back to an in-memory database so the app can still report the problem.
            db = try! Database(path: ":memory:")
            startupError = "Database could not be opened: \(error). Running with temporary storage."
        }
        seedIfNeeded()
        reloadAll()
        evolution.installBuiltInsIfNeeded()
    }

    // MARK: Seeding & loading

    private func seedIfNeeded() {
        guard !defaults.bool(forKey: "seeded.v1") else { return }
        let project = GenesisSeeds.earthRebornProject()
        try? db.put("projects", id: project.id.uuidString, project)
        let wr = GenesisSeeds.whiteRabbitInvention(projectID: project.id)
        try? db.put("inventions", id: wr.id.uuidString, wr)
        var design = EngineeringDesign(name: "White Rabbit MK-I — enclosure concept")
        design.notes = "Conceptual handheld enclosure only. No functional aperture mechanism exists; the enclosure geometry is for ergonomic study."
        design.primitives = [Primitive(name: "Grip", kind: .cylinder, a: 18, b: 120),
                             Primitive(name: "Emitter ring", kind: .torus, a: 30, b: 6, position: Vec3(0, 75, 0)),
                             Primitive(name: "Core housing", kind: .sphere, a: 16, position: Vec3(0, 75, 0))]
        design.components = [ComponentItem(name: "Li-ion cell 18650"), ComponentItem(name: "Microcontroller"), ComponentItem(name: "Status LEDs")]
        design.components[0].unitCost = 6; design.components[0].massKg = 0.047
        design.components[1].unitCost = 8; design.components[1].massKg = 0.005; design.components[1].powerW = 0.3
        design.components[2].quantity = 12; design.components[2].unitCost = 0.1; design.components[2].powerW = 0.06
        design.parameters = [DesignParameter(name: "cell_Wh", value: 12.6, unit: "Wh")]
        design.equations = [DesignEquation(label: "stored_energy_J", expression: "cell_Wh * 3600", unit: "J"),
                            DesignEquation(label: "mass_energy_ratio", expression: "stored_energy_J / (Mearth * c^2)", unit: "")]
        try? db.put("designs", id: design.id.uuidString, design)
        db.audit("system", "seed", "Installed GENESIS-001, WHITE RABBIT MK-I and starter design")
        defaults.set(true, forKey: "seeded.v1")
    }

    func reloadAll() {
        projects = db.all("projects", as: Project.self).sorted { $0.created < $1.created }
        inventions = db.all("inventions", as: Invention.self)
        designs = db.all("designs", as: EngineeringDesign.self)
        memories = db.all("memories", as: MemoryItem.self)
        plans = db.all("plans", as: PlanItem.self).sorted { ($0.remindAt ?? $0.day) < ($1.remindAt ?? $1.day) }
        councils = db.all("councils", as: CouncilSession.self)
        jobs = db.all("jobs", as: ResearchJob.self)
        benchmarks = db.all("benchmarks", as: BenchmarkResult.self).sorted { $0.date > $1.date }
        loadMessages()
    }

    func loadMessages() {
        let rows = (try? db.query("SELECT * FROM messages WHERE conversation = 'main' ORDER BY id DESC LIMIT 300;")) ?? []
        messages = rows.reversed().map {
            ChatMessage(id: $0["id"]?.int ?? 0, role: $0["role"]?.string ?? "user", content: $0["content"]?.string ?? "",
                        created: Date(timeIntervalSince1970: $0["created"]?.double ?? 0), meta: $0["meta"]?.string ?? "")
        }
    }

    // MARK: Persistence helpers

    func save(_ p: Project) { upsert(&projects, p, "projects", p.id) }
    func save(_ i: Invention) { var x = i; x.updated = Date(); upsert(&inventions, x, "inventions", x.id) }
    func save(_ d: EngineeringDesign) { var x = d; x.updated = Date(); upsert(&designs, x, "designs", x.id) }
    func save(_ m: MemoryItem) { upsert(&memories, m, "memories", m.id) }
    func save(_ p: PlanItem) { upsert(&plans, p, "plans", p.id) }
    func save(_ c: CouncilSession) { upsert(&councils, c, "councils", c.id) }
    func save(_ j: ResearchJob) { var x = j; x.updated = Date(); upsert(&jobs, x, "jobs", x.id) }
    func save(_ b: BenchmarkResult) { upsert(&benchmarks, b, "benchmarks", b.id) }

    private func upsert<T: Codable & Identifiable>(_ list: inout [T], _ item: T, _ collection: String, _ id: UUID) where T.ID == UUID {
        do { try db.put(collection, id: id.uuidString, item) } catch { statusLine = "Save failed: \(error)" }
        if let i = list.firstIndex(where: { $0.id == item.id }) { list[i] = item } else { list.insert(item, at: 0) }
    }

    func delete<T: Identifiable>(_ item: T, from collection: String) where T.ID == UUID {
        try? db.delete(collection, id: item.id.uuidString)
        audit("data", "delete", "\(collection)/\(item.id.uuidString)")
        reloadAll()
    }

    func audit(_ category: String, _ action: String, _ detail: String) { db.audit(category, action, detail) }

    func departmentRecord(_ id: Int) -> DepartmentRecord {
        db.get("departments", id: String(id), as: DepartmentRecord.self) ?? DepartmentRecord(departmentID: id)
    }

    func updateDepartment(_ id: Int, _ change: (inout DepartmentRecord) -> Void) {
        var r = departmentRecord(id)
        change(&r)
        try? db.put("departments", id: String(id), r)
    }

    // MARK: Messages

    @discardableResult
    func appendMessage(role: String, content: String, meta: String = "") -> ChatMessage {
        let now = Date()
        let id = (try? db.run("INSERT INTO messages (conversation, role, content, created, meta) VALUES ('main', ?, ?, ?, ?);",
                              [.text(role), .text(content), .double(now.timeIntervalSince1970), .text(meta)])) ?? Int64(Date().timeIntervalSince1970 * 1000)
        let m = ChatMessage(id: id, role: role, content: content, created: now, meta: meta)
        messages.append(m)
        return m
    }

    func clearConversation() {
        _ = try? db.run("DELETE FROM messages WHERE conversation = 'main';")
        audit("data", "delete", "conversation history")
        messages = []
    }

    // MARK: Export / delete everything

    func exportAllData() -> URL? {
        var payload: [String: Any] = [:]
        let collections = ["projects", "inventions", "designs", "memories", "plans", "councils", "jobs", "benchmarks", "departments"]
        for c in collections {
            let rows = (try? db.query("SELECT json FROM records WHERE collection = ?;", [.text(c)])) ?? []
            payload[c] = rows.compactMap { $0["json"]?.string }.compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) }
        }
        payload["messages"] = messages.map { ["role": $0.role, "content": $0.content, "created": $0.created.timeIntervalSince1970] }
        payload["skills"] = evolution.allVersions().map { ["id": $0.manifest.id, "version": $0.manifest.version, "status": $0.status, "json": $0.manifest.jsonString(pretty: false)] }
        payload["library"] = library.documents.map { ["title": $0.title, "kind": $0.kind, "reliability": $0.reliability.rawValue, "source": $0.source] }
        payload["exported"] = ISO8601DateFormatter().string(from: Date())
        payload["owner"] = ownerName
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]) else { return nil }
        return Exporter.write(data, name: "JARVIS_Data_Export.json")
    }

    func eraseAllData() {
        for c in ["projects", "inventions", "designs", "memories", "plans", "councils", "jobs", "benchmarks", "departments"] {
            try? db.deleteCollection(c)
        }
        _ = try? db.run("DELETE FROM messages;")
        library.deleteAll()
        audit("data", "erase", "Owner erased all stored information")
        defaults.set(false, forKey: "seeded.v1")
        seedIfNeeded()
        reloadAll()
    }
}
