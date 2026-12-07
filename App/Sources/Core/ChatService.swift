import Foundation
import JarvisKit

/// Core conversation: persistent memory, retrieval, offline tool commands and local generation.
@MainActor
final class ChatService: ObservableObject {
    @Published private(set) var isBusy = false

    static let helpText = """
    Commands (work offline, no model required):
    • /calc <expression> — exact offline calculation, e.g. /calc 2*G*Msun/c^2
    • remember <fact> — store a permanent memory
    • /memories — list stored memories
    • /skills — list installed skills
    • /skill <id> k=v … — run a skill, e.g. /skill ohms_law V=12 R=4
    • /search <query> — search the Research Library
    • /gaps <assignment> — capability-gap analysis
    • /help — this list
    Everything else is answered by the local language model (if one is loaded).
    """

    func send(_ text: String, app: AppState) async -> String {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return "" }
        app.appendMessage(role: "user", content: input)
        isBusy = true
        defer { isBusy = false; app.streamingReply = ""; app.activeDepartments = [] }

        if let offline = handleCommand(input, app: app) {
            app.appendMessage(role: "assistant", content: offline, meta: "offline tool")
            return offline
        }

        guard app.engine.isReady else {
            let reply: String
            if let v = try? ExpressionEvaluator.evaluate(input) {
                reply = "\(input) = \(ExpressionEvaluator.format(v, significant: 10)) (computed offline)"
            } else {
                reply = """
                No local language model is loaded, so I can't reason about that yet — I won't pretend otherwise.
                Load a GGUF model in System Settings → Models (e.g. Llama 3.2 3B Instruct). Offline tools still work: try /help.
                """
            }
            app.appendMessage(role: "assistant", content: reply, meta: "offline")
            return reply
        }

        // Specialist routing for the core chat
        let dep = CouncilSelector.select(for: input, limit: 1, includeCoordinator: false).first
        if let dep { app.activeDepartments = [dep.id] }

        // Memory + library retrieval
        var extra = ""
        let mems = relevantMemories(input, app: app)
        if !mems.isEmpty { extra += "\nKnown facts about the owner and projects:\n" + mems.map { "- \($0.text)" }.joined(separator: "\n") }
        if let dep, dep.id != 1 { extra += "\nPrimary specialist perspective: \(dep.name) — \(dep.focus)" }
        var sources: [RetrievedPassage] = []
        if app.useLibraryInChat {
            sources = app.library.search(input, limit: app.mode == .fast ? 2 : 3)
            if !sources.isEmpty { extra += "\n\n" + KnowledgeLibrary.contextBlock(sources) }
        }

        var turns = [ChatTurn(role: "system", content: PromptKit.systemPrompt(owner: app.ownerName, extra: extra))]
        let historyCount = app.mode == .fast ? 6 : 10
        for m in app.messages.suffix(historyCount + 1).dropLast() where m.role == "user" || m.role == "assistant" {
            turns.append(ChatTurn(role: m.role, content: String(m.content.prefix(1500))))
        }
        turns.append(ChatTurn(role: "user", content: input))

        do {
            let (raw, stats) = try await app.engine.generate(turns, maxTokens: app.mode.maxResponseTokens, temperature: app.mode.temperature,
                                                             label: dep.map { "\($0.code) \($0.name)" } ?? "Core") { p in
                app.streamingReply = PromptKit.stripThinking(p)
            }
            var (reply, calcs) = CalculationVerifier.verify(PromptKit.stripThinking(raw))
            if !sources.isEmpty {
                reply += "\n\nSources: " + sources.enumerated().map { "[S\($0.offset + 1)] \($0.element.documentTitle) (\($0.element.reliability.rawValue))" }.joined(separator: "; ")
            }
            if stats.stoppedByUser { reply += "\n\n(stopped)" }
            let meta = String(format: "%@ · %ld tok · %.1f tok/s%@%@", app.engine.modelName, stats.generatedTokens, stats.tokensPerSecond,
                              calcs.isEmpty ? "" : " · \(calcs.filter { $0.value != nil }.count) calc verified",
                              stats.truncatedHistory ? " · history truncated" : "")
            app.appendMessage(role: "assistant", content: reply, meta: meta)
            return reply
        } catch {
            let msg = "⚠️ \(error.localizedDescription)"
            app.appendMessage(role: "assistant", content: msg, meta: "error")
            return msg
        }
    }

    private func relevantMemories(_ query: String, app: AppState) -> [MemoryItem] {
        guard !app.memories.isEmpty else { return [] }
        let idx = BM25Index(passages: app.memories.map(\.text))
        var picked = idx.search(query, limit: 4).map { app.memories[$0.index] }
        if let q = Embedder.shared.embed(query) {
            let sem = app.memories.compactMap { m -> (MemoryItem, Float)? in
                guard let v = Embedder.shared.embed(m.text) else { return nil }
                return (m, VectorMath.cosine(q, v))
            }.filter { $0.1 > 0.45 }.sorted { $0.1 > $1.1 }.prefix(3).map(\.0)
            for m in sem where !picked.contains(m) { picked.append(m) }
        }
        // Always include a few owner-profile memories.
        for m in app.memories where m.category == "Owner" && !picked.contains(m) && picked.count < 6 { picked.append(m) }
        return Array(picked.prefix(6))
    }

    private func handleCommand(_ input: String, app: AppState) -> String? {
        let lower = input.lowercased()
        if lower == "/help" || lower == "help" { return Self.helpText }
        if lower.hasPrefix("/calc ") {
            let expr = String(input.dropFirst(6))
            do { return "\(expr) = \(ExpressionEvaluator.format(try ExpressionEvaluator.evaluate(expr), significant: 12))" }
            catch { return "Could not evaluate: \(error)" }
        }
        if lower.hasPrefix("remember ") || lower.hasPrefix("remember:") {
            let fact = String(input.dropFirst(9)).trimmingCharacters(in: CharacterSet(charactersIn: ": ").union(.whitespaces))
            guard !fact.isEmpty else { return "Nothing to remember." }
            app.save(MemoryItem(text: fact, category: lower.contains(" i ") || lower.contains(" my ") ? "Owner" : "General"))
            app.audit("memory", "stored", String(fact.prefix(80)))
            return "Stored in permanent memory: “\(fact)”. You can review, edit, export or delete memories in System Settings → Memory."
        }
        if lower == "/memories" {
            return app.memories.isEmpty ? "No memories stored yet." : app.memories.map { "• \($0.text)" }.joined(separator: "\n")
        }
        if lower == "/skills" {
            return app.evolution.installed.map { "• \($0.id) v\($0.version) — \($0.name): inputs \($0.inputs.map(\.key).joined(separator: ", "))" }.joined(separator: "\n")
        }
        if lower.hasPrefix("/skill ") {
            let parts = input.dropFirst(7).split(separator: " ").map(String.init)
            guard let id = parts.first, let skill = app.evolution.installed.first(where: { $0.id == id }) else { return "Unknown skill. Use /skills to list installed skills." }
            var inputs: [String: Double] = [:]
            for p in parts.dropFirst() {
                let kv = p.split(separator: "=", maxSplits: 1).map(String.init)
                if kv.count == 2, let v = try? ExpressionEvaluator.evaluate(kv[1]) { inputs[kv[0]] = v }
            }
            do {
                let out = try SkillEngine.run(skill, inputs: inputs)
                let used = skill.inputs.map { "\($0.key)=\(ExpressionEvaluator.format(inputs[$0.key] ?? $0.defaultValue)) \($0.unit)" }.joined(separator: ", ")
                return "\(skill.name) v\(skill.version)\nInputs: \(used)\n" + skill.outputs.map { "• \($0.label) = \(ExpressionEvaluator.format(out[$0.key] ?? .nan)) \($0.unit)" }.joined(separator: "\n")
            } catch { return "Skill error: \(error)" }
        }
        if lower.hasPrefix("/search ") {
            let hits = app.library.search(String(input.dropFirst(8)), limit: 5)
            return hits.isEmpty ? "No matching passages in the Research Library." :
                hits.map { "• \($0.documentTitle) [\($0.reliability.rawValue)]: \($0.text.prefix(240))…" }.joined(separator: "\n\n")
        }
        if lower.hasPrefix("/gaps ") {
            let gaps = CapabilityAnalyzer.analyze(String(input.dropFirst(6)), installedSkills: app.evolution.installed)
            return gaps.map { "\($0.available ? "✅" : "❌") \($0.capability) — \($0.note)" }.joined(separator: "\n")
        }
        return nil
    }
}
