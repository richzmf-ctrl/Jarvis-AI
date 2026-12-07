import Foundation
import JarvisKit

struct SkillVersion: Identifiable, Hashable {
    var id: String { manifest.id + "@" + manifest.version }
    let manifest: SkillManifest
    let status: String   // installed | archived | pending | rejected
    let created: Date
    static func == (a: SkillVersion, b: SkillVersion) -> Bool { a.id == b.id && a.status == b.status }
    func hash(into h: inout Hasher) { h.combine(id); h.combine(status) }
}

/// Proposal produced by the forging pipeline, awaiting owner approval.
struct SkillProposal: Identifiable {
    let id = UUID()
    var assignment: String
    var gaps: [CapabilityAnalyzer.Gap]
    var manifest: SkillManifest?
    var rawModelOutput: String
    var report: SkillValidationReport?
    var previous: SkillManifest?
    var steps: [String]
}

/// J.A.R.V.I.S. EVOLUTION ENGINE — constrained skill creation with validation, approval, versioning and rollback.
@MainActor
final class EvolutionEngine: ObservableObject {
    let db: Database
    @Published private(set) var installed: [SkillManifest] = []
    @Published private(set) var pending: [SkillVersion] = []

    init(db: Database) {
        self.db = db
        reload()
    }

    func reload() {
        installed = allVersions().filter { $0.status == "installed" }.map(\.manifest).sorted { $0.name < $1.name }
        pending = allVersions().filter { $0.status == "pending" }
    }

    func allVersions() -> [SkillVersion] {
        ((try? db.query("SELECT * FROM skills ORDER BY created DESC;")) ?? []).compactMap { row in
            guard let json = row["json"]?.string, let m = try? SkillManifest.decode(json) else { return nil }
            return SkillVersion(manifest: m, status: row["status"]?.string ?? "archived",
                                created: Date(timeIntervalSince1970: row["created"]?.double ?? 0))
        }
    }

    func versions(of id: String) -> [SkillVersion] { allVersions().filter { $0.manifest.id == id } }

    func installBuiltInsIfNeeded() {
        for s in BuiltInSkills.all where versions(of: s.id).isEmpty {
            _ = try? db.run("INSERT INTO skills (id, version, json, status, created) VALUES (?, ?, ?, 'installed', ?);",
                            [.text(s.id), .text(s.version), .text(s.jsonString(pretty: false)), .double(Date().timeIntervalSince1970)])
        }
        reload()
    }

    // MARK: Pipeline

    /// Steps 1–4: analyse the objective, identify gaps, search libraries/skills.
    func analyze(_ assignment: String, library: KnowledgeLibrary) -> SkillProposal {
        var steps: [String] = []
        steps.append("1. Objective analysed: \(assignment.prefix(140))")
        let gaps = CapabilityAnalyzer.analyze(assignment, installedSkills: installed)
        let missing = gaps.filter { !$0.available }
        steps.append("2. Capabilities required: \(gaps.count) (\(missing.count) unavailable)")
        let hits = library.search(assignment, limit: 3)
        steps.append("3. Library search: \(hits.count) relevant passage(s)" + (hits.isEmpty ? "" : " — " + hits.map(\.documentTitle).joined(separator: ", ")))
        let existing = gaps.filter { $0.capability.hasPrefix("Skill:") }
        steps.append("4. Existing tools: " + (existing.isEmpty ? "no installed skill matches" : existing.map(\.capability).joined(separator: "; ")))
        return SkillProposal(assignment: assignment, gaps: gaps, manifest: nil, rawModelOutput: "", report: nil, previous: nil, steps: steps)
    }

    /// Steps 5–7: design a skill specification with the local model.
    func forge(_ proposal: SkillProposal, engine: LLMEngine) async -> SkillProposal {
        var p = proposal
        guard engine.isReady else {
            p.steps.append("5. Skill design skipped: no local language model is loaded. You can author a manifest manually.")
            return p
        }
        let example = BuiltInSkills.all[0].jsonString(pretty: false)
        let prompt = """
        Design ONE calculation skill for this objective: \(proposal.assignment)
        Output ONLY a JSON object in exactly this schema (example): \(example)
        Rules: id lowercase_with_underscores; inputs have key,label,unit,default; outputs have key,label,unit,expression;
        expressions use + - * / ^, parentheses, functions sqrt sin cos tan exp ln log10 abs min max pow, constants pi c G h hbar kB NA R qe me mp g0 eps0 mu0 sigma;
        outputs may reference inputs and earlier outputs; include 1-3 tests with correct expected values; permissions ["compute"].
        """
        p.steps.append("5. Designing skill specification with the local model…")
        do {
            let (text, _) = try await engine.generate([ChatTurn(role: "system", content: "You output strict JSON only."),
                                                       ChatTurn(role: "user", content: prompt)],
                                                      maxTokens: 700, temperature: 0.2, label: "Evolution Engine: forging skill")
            p.rawModelOutput = text
            guard let json = SkillEngine.extractJSONObject(from: PromptKit.stripThinking(text)) else {
                p.steps.append("6. The model did not return a JSON object. The proposal cannot be validated.")
                return p
            }
            var m = try SkillManifest.decode(json)
            if let prev = installed.first(where: { $0.id == m.id }) {
                p.previous = prev
                if SkillEngine.compareVersions(m.version, prev.version) <= 0 { m.version = SkillEngine.bumpVersion(prev.version) }
            }
            p.manifest = m
            p.steps.append("6. Specification generated: \(m.name) v\(m.version)")
        } catch {
            p.steps.append("6. Specification failed: \(error.localizedDescription)")
        }
        return p
    }

    /// Step 8–9: validate and compare against the previous version.
    func validate(_ proposal: SkillProposal) -> SkillProposal {
        var p = proposal
        guard let m = p.manifest else { return p }
        let r = SkillEngine.validate(m)
        p.report = r
        p.steps.append("8. Validation: \(r.errors.isEmpty ? "structure OK" : "\(r.errors.count) error(s)"), tests \(r.testPassCount)/\(r.tests.count) passed")
        if let prev = p.previous {
            let prevReport = SkillEngine.validate(prev)
            let newKeys = Set(m.outputs.map(\.key)).subtracting(prev.outputs.map(\.key))
            p.steps.append("9. Compared with v\(prev.version): previous tests \(prevReport.testPassCount)/\(prevReport.tests.count); new outputs: \(newKeys.isEmpty ? "none" : newKeys.sorted().joined(separator: ", "))")
        } else {
            p.steps.append("9. No previous version — this is a new capability.")
        }
        return p
    }

    /// Step 10: queue for owner approval.
    func submitForApproval(_ m: SkillManifest) throws {
        try db.run("INSERT OR REPLACE INTO skills (id, version, json, status, created) VALUES (?, ?, ?, 'pending', ?);",
                   [.text(m.id), .text(m.version), .text(m.jsonString(pretty: false)), .double(Date().timeIntervalSince1970)])
        db.audit("evolution", "proposed", "\(m.id) v\(m.version)")
        reload()
    }

    /// Step 11: install an approved, validated skill. The previously installed version is archived (backup).
    func approve(_ v: SkillVersion) throws {
        let report = SkillEngine.validate(v.manifest)
        guard report.passed else {
            throw NSError(domain: "JARVIS", code: 2, userInfo: [NSLocalizedDescriptionKey: "Validation failed; the skill cannot be installed."])
        }
        try db.transaction {
            try db.run("UPDATE skills SET status = 'archived' WHERE id = ? AND status = 'installed';", [.text(v.manifest.id)])
            try db.run("UPDATE skills SET status = 'installed' WHERE id = ? AND version = ?;", [.text(v.manifest.id), .text(v.manifest.version)])
        }
        db.audit("evolution", "installed", "\(v.manifest.id) v\(v.manifest.version) (tests \(report.testPassCount)/\(report.tests.count))")
        reload()
    }

    func reject(_ v: SkillVersion) {
        _ = try? db.run("UPDATE skills SET status = 'rejected' WHERE id = ? AND version = ?;", [.text(v.manifest.id), .text(v.manifest.version)])
        db.audit("evolution", "rejected", "\(v.manifest.id) v\(v.manifest.version)")
        reload()
    }

    /// Rollback: reinstall an archived version.
    func rollback(to v: SkillVersion) throws {
        try db.transaction {
            try db.run("UPDATE skills SET status = 'archived' WHERE id = ? AND status = 'installed';", [.text(v.manifest.id)])
            try db.run("UPDATE skills SET status = 'installed' WHERE id = ? AND version = ?;", [.text(v.manifest.id), .text(v.manifest.version)])
        }
        db.audit("evolution", "rollback", "\(v.manifest.id) → v\(v.manifest.version)")
        reload()
    }

    func uninstall(_ id: String) {
        _ = try? db.run("UPDATE skills SET status = 'archived' WHERE id = ? AND status = 'installed';", [.text(id)])
        db.audit("evolution", "uninstalled", id)
        reload()
    }

    /// Source patch export for capabilities that require native code (cannot be installed at runtime on iOS).
    func nativePatchRequest(for gap: CapabilityAnalyzer.Gap, assignment: String) -> String {
        """
        # J.A.R.V.I.S. Native Capability Request
        Capability: \(gap.capability)
        Requested by assignment: \(assignment)
        Why a native patch: \(gap.note)

        iOS does not allow apps to download or compile executable code at runtime. To add this capability:
        1. Implement it as Swift source in `App/Sources/` (or `JarvisKit/Sources/JarvisKit/` for pure logic) with unit tests.
        2. Push to the repository; the GitHub Actions workflow builds a new unsigned IPA.
        3. Re-sign and install the new IPA through Signulous. Data in the app container is preserved when the bundle ID is unchanged.

        Generated: \(ISO8601DateFormatter().string(from: Date()))
        """
    }
}
