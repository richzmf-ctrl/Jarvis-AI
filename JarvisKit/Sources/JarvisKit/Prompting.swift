import Foundation

public enum PerformanceMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case fast = "FAST"
    case intelligence = "INTELLIGENCE"
    case genesis = "GENESIS"

    public var id: String { rawValue }
    public var contextTokens: Int32 { switch self { case .fast: return 2048; case .intelligence: return 4096; case .genesis: return 4096 } }
    public var maxResponseTokens: Int { switch self { case .fast: return 400; case .intelligence: return 700; case .genesis: return 900 } }
    public var councilSize: Int { switch self { case .fast: return 1; case .intelligence: return 3; case .genesis: return 6 } }
    public var usesCritic: Bool { self != .fast }
    public var temperature: Float { switch self { case .fast: return 0.6; case .intelligence: return 0.5; case .genesis: return 0.7 } }
    public var summary: String {
        switch self {
        case .fast: return "Everyday conversation and simple assignments. One department, short answers."
        case .intelligence: return "Multidisciplinary reasoning: 3 departments + scientific critic + synthesis."
        case .genesis: return "Invention planning: up to 6 departments + GENESIS coordination + critic + synthesis. Slowest."
        }
    }
}

public struct ChatTurn: Codable, Equatable, Sendable {
    public var role: String   // system | user | assistant
    public var content: String
    public init(role: String, content: String) { self.role = role; self.content = content }
}

public enum PromptKit {
    /// ChatML fallback when the model has no usable built-in template.
    public static func chatML(_ turns: [ChatTurn]) -> String {
        turns.map { "<|im_start|>\($0.role)\n\($0.content)<|im_end|>\n" }.joined() + "<|im_start|>assistant\n"
    }

    public static func systemPrompt(owner: String, extra: String = "") -> String {
        """
        You are J.A.R.V.I.S., a local research and invention assistant running entirely on \(owner)'s iPhone. Your configured owner is \(owner).
        Be direct, rigorous and helpful. Distinguish established science, hypotheses, disputed claims and speculation.
        Never fabricate discoveries, citations, experimental results or completed inventions. If you cannot do something, say what capability is missing.
        Write numerical calculations as [[calc: expression]] so they can be verified offline.
        Never instruct anyone to enter an opening, jump from a height, or expose themselves to hazardous experimental equipment.
        \(extra)
        """
    }

    /// Removes reasoning blocks such as <think>…</think> emitted by some models.
    public static func stripThinking(_ s: String) -> String {
        var out = s
        while let start = out.range(of: "<think>") {
            if let end = out.range(of: "</think>", range: start.upperBound..<out.endIndex) {
                out.removeSubrange(start.lowerBound..<end.upperBound)
            } else {
                out.removeSubrange(start.lowerBound..<out.endIndex)
            }
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Parses a numbered or bulleted list into items.
    public static func parseList(_ text: String, limit: Int = 10) -> [String] {
        var items: [String] = []
        for raw in text.components(separatedBy: .newlines) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            if let r = line.range(of: "^(\\d+[.)]|[-*•])\\s+", options: .regularExpression) {
                line.removeSubrange(r)
                line = line.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespaces)
                if line.count > 3 { items.append(line) }
            }
            if items.count >= limit { break }
        }
        return items
    }

    /// Heuristic task decomposition used when no language model is loaded or the model output is unusable.
    public static func heuristicTasks(for assignment: String, count: Int) -> [String] {
        let n = max(2, min(count, 10))
        if let r = assignment.range(of: "\\b(\\d{1,2})\\b", options: .regularExpression), let k = Int(assignment[r]), k >= 2, k <= 10 {
            return (1...k).map { "Approach \($0) of \(k): identify one distinct candidate for — \(assignment) — and list its scientific obstacles." }
        }
        let base = [
            "Define the objective, scope and success criteria of: \(assignment)",
            "Summarise established science relevant to: \(assignment)",
            "Identify hypotheses and disputed theories relevant to: \(assignment)",
            "Quantify key requirements (energy, scale, materials) with verifiable calculations for: \(assignment)",
            "List the main obstacles and unknowns for: \(assignment)",
            "Propose safe next experiments or research steps for: \(assignment)"
        ]
        return Array(base.prefix(n))
    }
}

/// Capability-gap analysis used by the Evolution Engine before forging skills.
public enum CapabilityAnalyzer {
    public struct Gap: Identifiable, Equatable, Sendable {
        public var id: String { capability }
        public let capability: String
        public let available: Bool
        public let note: String
    }

    static let capabilityRules: [(keywords: [String], capability: String, available: Bool, note: String)] = [
        (["calculate", "compute", "how much", "how many", "energy", "force", "speed", "radius", "equation"], "Numerical calculation", true, "Offline expression evaluator + engineering skills."),
        (["simulate", "simulation", "model the", "trajectory", "oscillat"], "Numerical simulation", true, "RK4 simulations in the Engineering Studio (5 models). Custom models need new skills or source patches."),
        (["cad", "3d", "geometry", "stl", "model of", "blueprint", "schematic", "diagram"], "Geometry & diagrams", true, "Parametric primitives with STL/OBJ/SVG export. Full CAD (booleans, constraints) is not implemented."),
        (["paper", "literature", "research", "source", "cite", "citation"], "Literature retrieval", true, "Local library RAG over imported documents; optional arXiv/Wikipedia search when the owner enables network access."),
        (["fluid", "cfd", "aerodynamic", "turbulence"], "Computational fluid dynamics", false, "No CFD solver on-device. Would require a new native module (source patch) or external tools."),
        (["finite element", "fea", "stress distribution"], "Finite element analysis", false, "No FEA solver on-device; closed-form beam formulas only."),
        (["quantum circuit", "qubit simulation"], "Quantum circuit simulation", false, "Not implemented; could be added as a native module for small qubit counts."),
        (["molecule", "molecular dynamics", "protein folding", "dft"], "Molecular / quantum-chemistry simulation", false, "Not feasible on-device at useful scale in v0.1.0."),
        (["build", "manufacture", "order", "buy", "fabricate"], "Physical fabrication or purchasing", false, "J.A.R.V.I.S. never orders equipment or performs physical actions; it can produce plans and inventories for owner review."),
        (["experiment", "test it", "lab"], "Laboratory experimentation", false, "J.A.R.V.I.S. cannot run physical experiments; the owner records real observations in Phase G."),
        (["image", "photo", "picture", "scan"], "Image text extraction", true, "On-device OCR (Vision) during library import."),
        (["portal", "wormhole", "pocket universe", "teleport", "time travel"], "Spacetime engineering", false, "No known physics enables this; handled as UNVERIFIED research with required-breakthrough lists.")
    ]

    public static func analyze(_ assignment: String, installedSkills: [SkillManifest]) -> [Gap] {
        let lower = assignment.lowercased()
        var gaps: [Gap] = []
        for rule in capabilityRules where rule.keywords.contains(where: { lower.contains($0) }) {
            gaps.append(Gap(capability: rule.capability, available: rule.available, note: rule.note))
        }
        let words = Set(BM25Index.terms(assignment))
        let matched = installedSkills.filter { s in
            let sw = Set(BM25Index.terms(s.name + " " + s.summary + " " + s.category))
            return !sw.intersection(words).isEmpty
        }
        for s in matched {
            gaps.append(Gap(capability: "Skill: \(s.name) v\(s.version)", available: true, note: s.summary))
        }
        if gaps.isEmpty {
            gaps.append(Gap(capability: "General reasoning", available: true, note: "Handled by the local language model and the General AI department."))
        }
        return gaps
    }
}
