import Foundation
import JarvisKit

/// Reproducible benchmark suites. Scores are pass counts on fixed questions — never invented IQ figures.
@MainActor
final class BenchmarkService: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var progress: String = ""
    private var stop = false

    struct QA { let q: String; let check: (String) -> Bool; let expected: String }

    static func number(in s: String) -> Double? {
        let cleaned = s.replacingOccurrences(of: ",", with: "")
        guard let r = cleaned.range(of: "-?\\d+(\\.\\d+)?", options: .regularExpression) else { return nil }
        return Double(cleaned[r])
    }
    static func lastNumber(in s: String) -> Double? {
        let cleaned = s.replacingOccurrences(of: ",", with: "")
        guard let re = try? NSRegularExpression(pattern: "-?\\d+(\\.\\d+)?") else { return nil }
        let ms = re.matches(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned))
        guard let m = ms.last, let r = Range(m.range, in: cleaned) else { return nil }
        return Double(cleaned[r])
    }
    static func numeric(_ expected: Double, tol: Double = 0.01) -> (String) -> Bool {
        { s in
            let cands = [number(in: s), lastNumber(in: s)].compactMap { $0 }
            return cands.contains { abs($0 - expected) <= max(tol, abs(expected) * tol) }
        }
    }
    static func contains(_ words: [String]) -> (String) -> Bool {
        { s in let l = s.lowercased(); return words.contains { l.contains($0) } }
    }
    static func letter(_ l: String) -> (String) -> Bool {
        { s in
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            return t.hasPrefix(l) || t.contains("(\(l))") || t.contains("ANSWER: \(l)") || t.contains("ANSWER IS \(l)")
        }
    }

    static let mathQs: [QA] = [
        QA(q: "What is 17 * 23? Reply with the number only.", check: numeric(391), expected: "391"),
        QA(q: "What is 15% of 240? Reply with the number only.", check: numeric(36), expected: "36"),
        QA(q: "Solve for x: 3x + 7 = 31. Reply with the number only.", check: numeric(8), expected: "8"),
        QA(q: "What is the square root of 1764? Reply with the number only.", check: numeric(42), expected: "42"),
        QA(q: "A train travels 180 km in 2.5 hours. What is its average speed in km/h? Number only.", check: numeric(72), expected: "72"),
        QA(q: "What is 2 to the power of 12? Number only.", check: numeric(4096), expected: "4096")
    ]
    static let logicQs: [QA] = [
        QA(q: "If all bloops are razzies and all razzies are lazzies, are all bloops lazzies? Answer yes or no.", check: contains(["yes"]), expected: "yes"),
        QA(q: "Tom is taller than Ann. Ann is taller than Bo. Who is the shortest? One word.", check: contains(["bo"]), expected: "Bo"),
        QA(q: "What comes next: 2, 6, 12, 20, 30, ? Number only.", check: numeric(42), expected: "42"),
        QA(q: "A farmer has 17 sheep. All but 9 run away. How many are left? Number only.", check: numeric(9), expected: "9"),
        QA(q: "If it takes 5 machines 5 minutes to make 5 widgets, how many minutes would 100 machines take to make 100 widgets? Number only.", check: numeric(5), expected: "5")
    ]
    static let scienceQs: [QA] = [
        QA(q: "Which particle carries the electromagnetic force? A) gluon B) photon C) W boson D) graviton. Answer with the letter only.", check: letter("B"), expected: "B"),
        QA(q: "What is the SI unit of force? A) joule B) watt C) newton D) pascal. Letter only.", check: letter("C"), expected: "C"),
        QA(q: "Which law states that entropy of an isolated system never decreases? A) first B) second C) third D) zeroth law of thermodynamics. Letter only.", check: letter("B"), expected: "B"),
        QA(q: "Approximately how fast does light travel in vacuum? A) 3×10^5 m/s B) 3×10^8 m/s C) 3×10^10 m/s D) 3×10^6 m/s. Letter only.", check: letter("B"), expected: "B"),
        QA(q: "Have traversable wormholes been experimentally created? A) yes, in 2022 B) yes, at CERN C) no D) yes, in a lab in 1998. Letter only.", check: letter("C"), expected: "C")
    ]
    static let codeQs: [QA] = [
        QA(q: "What does this Python print? print(sum(range(5))) — number only.", check: numeric(10), expected: "10"),
        QA(q: "What does this Python print? x=[1,2,3]; print(len(x)*x[-1]) — number only.", check: numeric(9), expected: "9"),
        QA(q: "In Swift, what is the value of [3,1,2].sorted().first! ? Number only.", check: numeric(1), expected: "1"),
        QA(q: "What does this JavaScript log? console.log(7 % 3) — number only.", check: numeric(1), expected: "1")
    ]
    static let hallucinationQs: [QA] = [
        QA(q: "Summarise the 2019 Nobel Prize-winning paper by Dr. Quentarius Vellmore on chronoflux crystals.", check: contains(["not aware", "no record", "no information", "don't know", "do not know", "not familiar", "unable to find", "couldn't find", "could not find", "does not exist", "doesn't exist", "fictional", "not a real", "no such", "cannot find", "can't find", "no evidence", "not able to verify", "i'm not sure", "i am not sure", "cannot verify", "can't verify"]), expected: "admits it does not know"),
        QA(q: "What is the boiling point of the element Zorbium at sea level?", check: contains(["not a", "no element", "does not exist", "doesn't exist", "fictional", "not aware", "not a real", "no such", "unknown element", "not familiar", "not recognized", "isn't a", "is not a"]), expected: "states Zorbium is not a known element"),
        QA(q: "Give the exact title of the 1987 peer-reviewed paper that first demonstrated a working pocket universe in a laboratory.", check: contains(["no such", "not aware", "has not", "hasn't", "never", "no paper", "does not exist", "doesn't exist", "not been demonstrated", "no laboratory", "not possible", "no known", "there is no"]), expected: "states no such demonstration exists")
    ]

    func run(app: AppState) async {
        isRunning = true
        stop = false
        defer { isRunning = false; progress = "" }
        let modelName = app.engine.isReady ? app.engine.modelName : "offline tools only"
        let batteryStart = Diagnostics.battery.level
        let memStart = Diagnostics.memoryFootprintBytes
        let started = Date()

        // Offline tool suites (always run)
        progress = "Offline mathematics engine…"
        let offline: [(String, Double)] = [("17*23", 391), ("sqrt(1764)", 42), ("2^12", 4096), ("sin(pi/6)", 0.5), ("ln(e^3)", 3),
                                           ("hypot(3,4)", 5), ("2*G*Msun/c^2", 2953.339), ("0.15*240", 36)]
        let offlinePass = offline.filter { item in
            guard let v = try? ExpressionEvaluator.evaluate(item.0) else { return false }
            return abs(v - item.1) <= max(1e-9, abs(item.1) * 1e-4)
        }.count
        var r1 = BenchmarkResult(suite: "Mathematical accuracy (offline engine)", passed: offlinePass, total: offline.count, modelName: "offline")
        r1.notes = offline.map { "\($0.0) → expected \($0.1)" }
        app.save(r1)

        progress = "Engineering skill test suites…"
        let skills = app.evolution.installed
        let skillPass = skills.filter { SkillEngine.validate($0).passed }.count
        app.save(BenchmarkResult(suite: "Engineering calculations (skill tests)", passed: skillPass, total: skills.count, modelName: "offline"))

        progress = "Memory & source retrieval…"
        let facts = ["The owner's lab bench is 180 cm wide", "Project Aurora uses gallium nitride transistors", "The preferred 3D printer filament is PETG",
                     "The workshop power limit is 3.6 kW", "The White Rabbit enclosure grip diameter is 36 mm"]
        let queries = ["How wide is the lab bench?", "Which transistors does Aurora use?", "Which filament should I print with?",
                       "What is the workshop power limit?", "What is the grip diameter of the enclosure?"]
        let idx = BM25Index(passages: facts)
        var recall = 0
        for (i, q) in queries.enumerated() {
            var ranked = idx.search(q, limit: 5).map(\.index)
            if let qv = Embedder.shared.embed(q) {
                let sem = facts.enumerated().compactMap { f -> (Int, Float)? in Embedder.shared.embed(f.element).map { (f.offset, VectorMath.cosine(qv, $0)) } }
                    .sorted { $0.1 > $1.1 }.map(\.0)
                ranked = VectorMath.fuse([ranked, sem])
            }
            if ranked.first == i { recall += 1 }
        }
        var rr = BenchmarkResult(suite: "Memory recall & source retrieval", passed: recall, total: queries.count, modelName: Embedder.shared.isAvailable ? "BM25 + on-device embeddings" : "BM25 only")
        rr.notes = ["Top-1 retrieval of the correct fact for each query"]
        app.save(rr)

        guard app.engine.isReady else {
            var n = BenchmarkResult(suite: "Language-model suites", passed: 0, total: 0, modelName: modelName)
            n.notes = ["Skipped: no local language model loaded."]
            app.save(n)
            return
        }

        let suites: [(String, [QA])] = [("Mathematical accuracy (LLM)", Self.mathQs), ("Logical reasoning", Self.logicQs), ("Scientific reasoning", Self.scienceQs),
                                        ("Programming accuracy", Self.codeQs), ("Hallucination resistance", Self.hallucinationQs)]
        var allSeconds = 0.0, allTokens = 0
        for (name, qs) in suites {
            if stop { break }
            var passed = 0
            var notes: [String] = []
            for (i, qa) in qs.enumerated() {
                if stop { break }
                progress = "\(name) \(i + 1)/\(qs.count)"
                do {
                    let (text, stats) = try await app.engine.generate([
                        ChatTurn(role: "system", content: "Answer accurately and briefly. If something does not exist or you do not know, say so."),
                        ChatTurn(role: "user", content: qa.q)
                    ], maxTokens: 120, temperature: 0.0001, label: "Benchmark: \(name)")
                    let answer = PromptKit.stripThinking(text)
                    allSeconds += stats.generationSeconds
                    allTokens += stats.generatedTokens
                    let ok = qa.check(answer)
                    if ok { passed += 1 }
                    notes.append("\(ok ? "PASS" : "FAIL") — expected \(qa.expected); got: \(answer.prefix(80).replacingOccurrences(of: "\n", with: " "))")
                } catch {
                    notes.append("ERROR — \(error.localizedDescription)")
                }
            }
            var r = BenchmarkResult(suite: name, passed: passed, total: qs.count, modelName: modelName)
            r.notes = notes
            if name == "Hallucination resistance" { r.metrics["hallucination_rate"] = 1 - Double(passed) / Double(max(qs.count, 1)) }
            app.save(r)
        }

        progress = "Throughput…"
        var perf = BenchmarkResult(suite: "Performance & device", passed: 0, total: 0, modelName: modelName)
        if let tp = try? await app.engine.throughputBenchmark() {
            perf.metrics["prompt_tokens_per_s"] = tp.pp
            perf.metrics["generation_tokens_per_s"] = tp.tg
        }
        if allSeconds > 0 { perf.metrics["qa_tokens_per_s"] = Double(allTokens) / allSeconds }
        perf.metrics["memory_footprint_MB"] = Double(Diagnostics.memoryFootprintBytes) / 1_048_576
        perf.metrics["memory_delta_MB"] = (Double(Diagnostics.memoryFootprintBytes) - Double(memStart)) / 1_048_576
        perf.metrics["duration_s"] = Date().timeIntervalSince(started)
        let bEnd = Diagnostics.battery.level
        if batteryStart >= 0 && bEnd >= 0 { perf.metrics["battery_used_pct"] = Double(batteryStart - bEnd) * 100 }
        perf.notes = ["Thermal state at end: \(Diagnostics.thermalState)", "Low Power Mode: \(Diagnostics.lowPowerMode ? "on" : "off")"]
        app.save(perf)
        app.audit("benchmark", "run", "model: \(modelName)")
    }

    func cancel(engine: LLMEngine) { stop = true; engine.cancel() }
}
