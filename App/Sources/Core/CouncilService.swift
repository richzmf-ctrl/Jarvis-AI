import Foundation
import JarvisKit

/// Master Intelligence Council: department selection, sequential investigation on the shared engine,
/// scientific critique and consolidated synthesis. Every contribution is checkpointed to the database.
@MainActor
final class CouncilService: ObservableObject {
    @Published private(set) var running: CouncilSession?
    @Published private(set) var currentDepartment: Int?
    @Published private(set) var partial: String = ""
    private var stopRequested = false

    func stop(engine: LLMEngine) { stopRequested = true; engine.cancel() }

    func selectDepartments(for assignment: String, mode: PerformanceMode) -> [Department] {
        CouncilSelector.select(for: assignment, limit: mode.councilSize, includeCoordinator: mode == .genesis)
    }

    func convene(_ assignment: String, departments: [Department], mode: PerformanceMode, app: AppState) async {
        stopRequested = false
        var session = CouncilSession(assignment: assignment, mode: mode.rawValue, departmentIDs: departments.map(\.id))
        session.status = .running
        app.save(session)
        running = session
        app.audit("council", "convened", "\(departments.count) departments: \(assignment.prefix(80))")
        defer {
            running = nil; currentDepartment = nil; partial = ""
            app.activeDepartments = []
        }
        guard app.engine.isReady else {
            var c = CouncilContribution(departmentID: -1, text: """
            No local language model is loaded, so the council cannot generate analyses. Selected departments: \(departments.map(\.name).joined(separator: ", ")).
            Load a GGUF model in System Settings → Models, then convene again. Offline tools (calculator, skills, simulations, library search) remain available.
            """)
            c.seconds = 0
            session.contributions = [c]
            session.status = .failed
            app.save(session)
            return
        }

        let passages = app.library.search(assignment, limit: 3)
        let context = KnowledgeLibrary.contextBlock(passages)
        let perDeptTokens = mode.maxResponseTokens

        for dep in departments {
            if stopRequested { break }
            currentDepartment = dep.id
            app.activeDepartments = [dep.id]
            partial = ""
            let turns = [
                ChatTurn(role: "system", content: dep.instructions + "\nOwner: \(app.ownerName)." + (context.isEmpty ? "" : "\n\n" + context)),
                ChatTurn(role: "user", content: "Council assignment: \(assignment)\nInvestigate this independently from the perspective of \(dep.name). Be concrete and concise.")
            ]
            let t0 = Date()
            do {
                let (text, stats) = try await app.engine.generate(turns, maxTokens: perDeptTokens, temperature: mode.temperature,
                                                                  label: "\(dep.code) \(dep.name)") { [weak self] p in self?.partial = p }
                let (verified, results) = CalculationVerifier.verify(PromptKit.stripThinking(text))
                var c = CouncilContribution(departmentID: dep.id, text: verified)
                c.verifiedCalculations = results.filter { $0.value != nil }.count
                c.failedCalculations = results.filter { $0.value == nil }.count
                c.seconds = Date().timeIntervalSince(t0)
                c.tokens = stats.generatedTokens
                session.contributions.append(c)
                app.updateDepartment(dep.id) { r in
                    r.assignments.append(assignment)
                    r.history.append("\(Date().formatted(date: .abbreviated, time: .shortened)) — council contribution (\(stats.generatedTokens) tokens)")
                    if let conf = text.range(of: "(LOW|MEDIUM|HIGH)", options: .regularExpression) {
                        r.confidenceNotes.append("\(text[conf]) — \(assignment.prefix(60))")
                    }
                }
            } catch {
                session.contributions.append(CouncilContribution(departmentID: dep.id, text: "⚠️ Generation failed: \(error.localizedDescription)"))
            }
            app.save(session)   // checkpoint after every department
        }

        let findings = session.contributions.map { c -> String in
            let name = DepartmentCatalog.department(c.departmentID)?.name ?? "Unknown"
            return "## \(name)\n\(c.text.prefix(1800))"
        }.joined(separator: "\n\n")

        if mode.usesCritic && !stopRequested && !session.contributions.isEmpty {
            currentDepartment = 0
            app.activeDepartments = [0]
            partial = ""
            let t0 = Date()
            do {
                let (text, stats) = try await app.engine.generate([
                    ChatTurn(role: "system", content: DepartmentCatalog.criticInstructions),
                    ChatTurn(role: "user", content: "Assignment: \(assignment)\n\nDepartment findings:\n\(findings)\n\nChallenge these findings.")
                ], maxTokens: 500, temperature: 0.3, label: "Scientific Critic") { [weak self] p in self?.partial = p }
                var c = CouncilContribution(departmentID: 0, text: CalculationVerifier.verify(PromptKit.stripThinking(text)).annotated)
                c.seconds = Date().timeIntervalSince(t0); c.tokens = stats.generatedTokens
                session.contributions.append(c)
                app.save(session)
            } catch {
                session.contributions.append(CouncilContribution(departmentID: 0, text: "⚠️ Critic failed: \(error.localizedDescription)"))
            }
        }

        if !stopRequested && session.contributions.count > 1 {
            currentDepartment = -1
            app.activeDepartments = [-1]
            partial = ""
            let critique = session.contributions.first { $0.departmentID == 0 }?.text ?? "(no critic in this mode)"
            let t0 = Date()
            do {
                let (text, stats) = try await app.engine.generate([
                    ChatTurn(role: "system", content: PromptKit.systemPrompt(owner: app.ownerName)),
                    ChatTurn(role: "user", content: """
                    Produce the consolidated Master Intelligence Council report for: \(assignment)
                    Sections: Summary; Key findings by department; Contradictions and critic objections; Evidence status (established / hypothesized / disputed / unsupported); Open questions; Recommended next research steps.
                    Department findings:
                    \(findings.prefix(6000))
                    Critic:
                    \(critique.prefix(1500))
                    """)
                ], maxTokens: 800, temperature: 0.3, label: "Council synthesis") { [weak self] p in self?.partial = p }
                var c = CouncilContribution(departmentID: -1, text: CalculationVerifier.verify(PromptKit.stripThinking(text)).annotated)
                c.seconds = Date().timeIntervalSince(t0); c.tokens = stats.generatedTokens
                session.contributions.append(c)
            } catch {
                session.contributions.append(CouncilContribution(departmentID: -1, text: "⚠️ Synthesis failed: \(error.localizedDescription)"))
            }
        }
        session.status = stopRequested ? .cancelled : .completed
        app.save(session)
        app.audit("council", session.status.rawValue.lowercased(), assignment.prefix(80).description)
    }

    static func markdown(_ s: CouncilSession) -> String {
        var out = "# Master Intelligence Council Report\n\n**Assignment:** \(s.assignment)\n\n**Mode:** \(s.mode) · **Status:** \(s.status.rawValue) · \(s.created.formatted())\n\n"
        out += "_Departments are specialist configurations of one local language model. Their output is unverified analysis, not scientific authority. Calculations marked [verified offline] were re-computed by the app._\n\n"
        for c in s.contributions {
            let title: String
            switch c.departmentID {
            case 0: title = "Scientific Critic"
            case -1: title = "Consolidated Synthesis"
            default: title = DepartmentCatalog.department(c.departmentID).map { "\($0.code) \($0.name)" } ?? "Department"
            }
            out += "## \(title)\n\n\(c.text)\n\n"
            if c.tokens > 0 { out += "_\(c.tokens) tokens in \(String(format: "%.1f", c.seconds)) s; calculations verified: \(c.verifiedCalculations), unverifiable: \(c.failedCalculations)_\n\n" }
        }
        return out
    }
}
