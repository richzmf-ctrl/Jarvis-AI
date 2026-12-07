import Foundation

// MARK: - Technology readiness

public enum ReadinessLevel: String, Codable, CaseIterable, Identifiable, Sendable, Comparable {
    case unverified = "UNVERIFIED"
    case trl1 = "TRL 1", trl2 = "TRL 2", trl3 = "TRL 3", trl4 = "TRL 4", trl5 = "TRL 5"
    case trl6 = "TRL 6", trl7 = "TRL 7", trl8 = "TRL 8", trl9 = "TRL 9"

    public var id: String { rawValue }
    public var numeric: Int {
        switch self {
        case .unverified: return 0
        case .trl1: return 1; case .trl2: return 2; case .trl3: return 3; case .trl4: return 4; case .trl5: return 5
        case .trl6: return 6; case .trl7: return 7; case .trl8: return 8; case .trl9: return 9
        }
    }
    public var meaning: String {
        switch self {
        case .unverified: return "No demonstrated enabling scientific principle."
        case .trl1: return "Basic scientific principles observed."
        case .trl2: return "Technology concept formulated."
        case .trl3: return "Experimental proof of concept."
        case .trl4: return "Laboratory validation."
        case .trl5: return "Validation in a relevant environment."
        case .trl6: return "Prototype demonstration."
        case .trl7: return "Operational prototype."
        case .trl8: return "Completed and qualified system."
        case .trl9: return "Proven operational technology."
        }
    }
    public static func < (a: ReadinessLevel, b: ReadinessLevel) -> Bool { a.numeric < b.numeric }

    /// Evidence required before a level may be assigned. Levels above 2 require recorded
    /// experimental evidence; the app enforces this rule.
    public var requiredEvidence: String {
        switch numeric {
        case 0: return "None"
        case 1: return "At least one citation for the underlying scientific principle."
        case 2: return "Citation(s) plus a documented technology concept."
        case 3: return "A recorded experiment whose observation supports the concept."
        case 4: return "Supporting laboratory experiments (≥2 successful recorded experiments)."
        default: return "Recorded validation in increasingly realistic environments (≥\(numeric - 2) successful experiments)."
        }
    }
}

public enum EvidenceKind: String, Codable, CaseIterable, Sendable {
    case citation = "Citation"
    case assumption = "Assumption"
    case calculation = "Calculation"
    case failedExperiment = "Failed experiment"
    case successfulExperiment = "Successful experiment"
    case openQuestion = "Unresolved question"
}

public enum ScientificStatus: String, Codable, CaseIterable, Sendable {
    case established = "Experimentally established"
    case hypothesized = "Mathematically hypothesized"
    case disputed = "Disputed"
    case unsupported = "Currently unsupported"
}

public struct EvidenceEntry: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var kind: EvidenceKind
    public var text: String
    public var source: String = ""
    public var reliability: SourceReliability = .unverified
    public var date: Date = Date()
    public init(kind: EvidenceKind, text: String, source: String = "", reliability: SourceReliability = .unverified) {
        self.kind = kind; self.text = text; self.source = source; self.reliability = reliability
    }
}

/// Evaluates the highest readiness level the recorded evidence supports.
public enum ReadinessPolicy {
    public static func maximumSupported(evidence: [EvidenceEntry], experiments: [Experiment], hasConcept: Bool, principleEstablished: Bool) -> ReadinessLevel {
        let citations = evidence.filter { $0.kind == .citation && $0.reliability.rank >= 3 }.count
        let successes = experiments.filter { $0.outcome == .supportsPrediction }.count
            + evidence.filter { $0.kind == .successfulExperiment }.count
        guard principleEstablished, citations >= 1 else { return .unverified }
        if successes >= 7 { return .trl9 }
        if successes >= 2 { return ReadinessLevel.allCases.first { $0.numeric == min(9, successes + 2) } ?? .trl4 }
        if successes >= 1 { return .trl3 }
        return hasConcept ? .trl2 : .trl1
    }
}

// MARK: - Inventions

public enum InventionPhase: String, Codable, CaseIterable, Identifiable, Sendable {
    case a = "A", b = "B", c = "C", d = "D", e = "E", f = "F", g = "G", h = "H"
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .a: return "Concept Analysis"
        case .b: return "Scientific Investigation"
        case .c: return "Technology Combination"
        case .d: return "Original Invention Design"
        case .e: return "Simulation"
        case .f: return "Prototype Planning"
        case .g: return "Experimental Review"
        case .h: return "Evolution"
        }
    }
    public var brief: String {
        switch self {
        case .a: return "Determine intended function, physical requirements, operating environment, cost objectives and success conditions."
        case .b: return "Investigate known scientific principles, relevant literature, existing inventions, available materials and unresolved questions."
        case .c: return "Identify existing components that could be combined into an original technology; investigate alternative mechanisms and materials."
        case .d: return "Develop candidate designs: name, description, operating principles, components, specifications, calculations, energy, cost, limitations, safety and proposed experiments."
        case .e: return "Perform supported numerical simulations and calculations. Distinguish actual simulation results from predictions."
        case .f: return "Generate safe prototype plans, component inventories, assembly steps and test procedures — only for inventions that can realistically be built."
        case .g: return "Record actual experimental observations, compare them with predictions, record failures and recommend improvements."
        case .h: return "Generate improved invention versions based on validated results."
        }
    }
}

public struct CandidateDesign: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var name: String
    public var description: String = ""
    public var operatingPrinciples: String = ""
    public var components: String = ""
    public var specifications: String = ""
    public var calculations: String = ""
    public var energy: String = ""
    public var cost: String = ""
    public var limitations: String = ""
    public var safety: String = ""
    public var experiments: String = ""
    public var readiness: ReadinessLevel = .unverified
    public init(name: String) { self.name = name }
}

public enum ExperimentOutcome: String, Codable, CaseIterable, Sendable {
    case pending = "Pending"
    case supportsPrediction = "Supports prediction"
    case contradictsPrediction = "Contradicts prediction"
    case inconclusive = "Inconclusive"
}

public struct Experiment: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var title: String
    public var prediction: String = ""
    public var procedure: String = ""
    public var observation: String = ""
    public var predictedValue: Double? = nil
    public var observedValue: Double? = nil
    public var outcome: ExperimentOutcome = .pending
    public var date: Date = Date()
    public init(title: String) { self.title = title }

    public var deviation: Double? {
        guard let p = predictedValue, let o = observedValue, p != 0 else { return nil }
        return (o - p) / abs(p)
    }
}

public struct Invention: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var name: String
    public var request: String
    public var version: Int = 1
    public var parentID: UUID? = nil
    public var projectID: UUID? = nil
    public var readiness: ReadinessLevel = .unverified
    public var principleEstablished: Bool = false
    public var phases: [String: String] = [:]
    public var designs: [CandidateDesign] = []
    public var evidence: [EvidenceEntry] = []
    public var experiments: [Experiment] = []
    public var created: Date = Date()
    public var updated: Date = Date()
    public init(name: String, request: String) { self.name = name; self.request = request }

    public func phaseText(_ p: InventionPhase) -> String { phases[p.rawValue] ?? "" }
    public var maxSupportedReadiness: ReadinessLevel {
        ReadinessPolicy.maximumSupported(evidence: evidence, experiments: experiments,
                                         hasConcept: !designs.isEmpty || !phaseText(.d).isEmpty,
                                         principleEstablished: principleEstablished)
    }
}

// MARK: - Projects & research

public struct ResearchDirection: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var title: String
    public var status: ScientificStatus
    public var summary: String
    public var obstacles: String = ""
    public init(title: String, status: ScientificStatus, summary: String, obstacles: String = "") {
        self.title = title; self.status = status; self.summary = summary; self.obstacles = obstacles
    }
}

public struct Workspace: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var title: String
    public var purpose: String
    public var departments: [Int]
    public var directions: [ResearchDirection] = []
    public var notes: String = ""
    public init(title: String, purpose: String, departments: [Int], directions: [ResearchDirection] = []) {
        self.title = title; self.purpose = purpose; self.departments = departments; self.directions = directions
    }
}

public enum MilestoneState: String, Codable, CaseIterable, Sendable {
    case notStarted = "Not started", active = "Active", blocked = "Blocked by open science", done = "Done"
}

public struct Milestone: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var title: String
    public var detail: String
    public var state: MilestoneState = .notStarted
    public init(title: String, detail: String, state: MilestoneState = .notStarted) {
        self.title = title; self.detail = detail; self.state = state
    }
}

public struct ProjectTask: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var title: String
    public var done: Bool = false
    public init(title: String) { self.title = title }
}

public struct Project: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var code: String
    public var name: String
    public var objective: String
    public var disclaimer: String = ""
    public var workspaces: [Workspace] = []
    public var roadmap: [Milestone] = []
    public var tasks: [ProjectTask] = []
    public var subdivisions: [String] = []
    public var created: Date = Date()
    public init(code: String, name: String, objective: String) { self.code = code; self.name = name; self.objective = objective }
}

public enum JobStatus: String, Codable, Sendable {
    case queued = "Queued", running = "Running", paused = "Paused", completed = "Completed", cancelled = "Cancelled", failed = "Failed"
}

public struct ResearchTask: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var title: String
    public var departmentID: Int
    public var status: JobStatus = .queued
    public var result: String = ""
    public var attempts: Int = 0
    public init(title: String, departmentID: Int) { self.title = title; self.departmentID = departmentID }
}

public struct ResearchJob: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var assignment: String
    public var mode: String
    public var status: JobStatus = .queued
    public var tasks: [ResearchTask] = []
    public var report: String = ""
    public var log: [String] = []
    public var created: Date = Date()
    public var updated: Date = Date()
    public init(assignment: String, mode: String) { self.assignment = assignment; self.mode = mode }
    public var completedCount: Int { tasks.filter { $0.status == .completed }.count }
}

// MARK: - Council

public struct CouncilContribution: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var departmentID: Int   // 0 = critic, -1 = synthesis
    public var text: String
    public var verifiedCalculations: Int = 0
    public var failedCalculations: Int = 0
    public var seconds: Double = 0
    public var tokens: Int = 0
    public init(departmentID: Int, text: String) { self.departmentID = departmentID; self.text = text }
}

public struct CouncilSession: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var assignment: String
    public var mode: String
    public var departmentIDs: [Int]
    public var contributions: [CouncilContribution] = []
    public var status: JobStatus = .queued
    public var created: Date = Date()
    public init(assignment: String, mode: String, departmentIDs: [Int]) {
        self.assignment = assignment; self.mode = mode; self.departmentIDs = departmentIDs
    }
}

// MARK: - Personal OS

public struct MemoryItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var text: String
    public var category: String = "General"
    public var created: Date = Date()
    public init(text: String, category: String = "General") { self.text = text; self.category = category }
}

public struct PlanItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var title: String
    public var day: Date
    public var remindAt: Date? = nil
    public var done: Bool = false
    public init(title: String, day: Date, remindAt: Date? = nil) { self.title = title; self.day = day; self.remindAt = remindAt }
}

public struct DepartmentRecord: Codable, Equatable, Sendable {
    public var departmentID: Int
    public var assignments: [String] = []
    public var history: [String] = []
    public var experiments: [String] = []
    public var limitations: [String] = []
    public var upgrades: [String] = []
    public var confidenceNotes: [String] = []
    public init(departmentID: Int) { self.departmentID = departmentID }
}

public struct BenchmarkResult: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var suite: String
    public var passed: Int
    public var total: Int
    public var metrics: [String: Double] = [:]
    public var notes: [String] = []
    public var modelName: String
    public var date: Date = Date()
    public init(suite: String, passed: Int, total: Int, modelName: String) {
        self.suite = suite; self.passed = passed; self.total = total; self.modelName = modelName
    }
    public var score: Double { total == 0 ? 0 : Double(passed) / Double(total) }
}

// MARK: - Engineering studio

public enum ValidationStatus: String, Codable, CaseIterable, Sendable {
    case conceptual = "Conceptual", simulated = "Simulated", validated = "Experimentally validated"
}

public struct ComponentItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var name: String
    public var quantity: Double = 1
    public var unitCost: Double = 0
    public var massKg: Double = 0
    public var powerW: Double = 0
    public var notes: String = ""
    public init(name: String) { self.name = name }
}

public struct DesignParameter: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var name: String
    public var value: Double
    public var unit: String = ""
    public init(name: String, value: Double, unit: String = "") { self.name = name; self.value = value; self.unit = unit }
}

public struct DesignEquation: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var label: String
    public var expression: String
    public var unit: String = ""
    public init(label: String, expression: String, unit: String = "") { self.label = label; self.expression = expression; self.unit = unit }
}

public struct DesignSnapshot: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var version: Int
    public var note: String
    public var date: Date = Date()
    public var components: [ComponentItem]
    public var parameters: [DesignParameter]
    public var equations: [DesignEquation]
    public var primitives: [Primitive]
    public var status: ValidationStatus
}

public struct EngineeringDesign: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var name: String
    public var status: ValidationStatus = .conceptual
    public var notes: String = ""
    public var components: [ComponentItem] = []
    public var parameters: [DesignParameter] = []
    public var equations: [DesignEquation] = []
    public var primitives: [Primitive] = []
    public var snapshots: [DesignSnapshot] = []
    public var version: Int = 1
    public var updated: Date = Date()
    public init(name: String) { self.name = name }

    public var totalCost: Double { components.reduce(0) { $0 + $1.quantity * $1.unitCost } }
    public var totalMass: Double { components.reduce(0) { $0 + $1.quantity * $1.massKg } }
    public var totalPower: Double { components.reduce(0) { $0 + $1.quantity * $1.powerW } }

    /// Evaluates equations in order; each equation's label (sanitised) becomes a variable for later ones.
    public func evaluateEquations() -> [(DesignEquation, Result<Double, Error>)] {
        var vars: [String: Double] = [:]
        for p in parameters { vars[Self.sanitize(p.name)] = p.value }
        vars["total_cost"] = totalCost; vars["total_mass"] = totalMass; vars["total_power"] = totalPower
        var out: [(DesignEquation, Result<Double, Error>)] = []
        for e in equations {
            do {
                let v = try ExpressionEvaluator.evaluate(e.expression, variables: vars)
                vars[Self.sanitize(e.label)] = v
                out.append((e, .success(v)))
            } catch { out.append((e, .failure(error))) }
        }
        return out
    }

    public static func sanitize(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "[^A-Za-z0-9_]", with: "_", options: .regularExpression)
        if let f = t.first, f.isNumber { return "_" + t }
        return t.isEmpty ? "_" : t
    }

    public mutating func snapshot(note: String) {
        snapshots.append(DesignSnapshot(version: version, note: note, components: components, parameters: parameters,
                                        equations: equations, primitives: primitives, status: status))
        version += 1
    }
}
