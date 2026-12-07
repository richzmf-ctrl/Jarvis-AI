import XCTest
@testable import JarvisKit

final class ExpressionTests: XCTestCase {
    func testArithmeticAndPrecedence() throws {
        XCTAssertEqual(try ExpressionEvaluator.evaluate("1 + 2 * 3"), 7)
        XCTAssertEqual(try ExpressionEvaluator.evaluate("(1 + 2) * 3"), 9)
        XCTAssertEqual(try ExpressionEvaluator.evaluate("2^3^2"), 512)   // right associative
        XCTAssertEqual(try ExpressionEvaluator.evaluate("-2^2"), -4)
        XCTAssertEqual(try ExpressionEvaluator.evaluate("10 % 4"), 2)
        XCTAssertEqual(try ExpressionEvaluator.evaluate("6.02e23 / 1e23"), 6.02, accuracy: 1e-12)
    }

    func testFunctionsConstantsVariables() throws {
        XCTAssertEqual(try ExpressionEvaluator.evaluate("sqrt(16) + abs(-2)"), 6)
        XCTAssertEqual(try ExpressionEvaluator.evaluate("sin(pi/2)"), 1, accuracy: 1e-12)
        XCTAssertEqual(try ExpressionEvaluator.evaluate("max(1, 5, 3)"), 5)
        XCTAssertEqual(try ExpressionEvaluator.evaluate("x * y", variables: ["x": 3, "y": 4]), 12)
        XCTAssertEqual(try ExpressionEvaluator.evaluate("c"), 299_792_458)
        XCTAssertEqual(try ExpressionEvaluator.evaluate("2*G*Msun/c^2"), 2953.34, accuracy: 0.1)
    }

    func testErrors() {
        XCTAssertThrowsError(try ExpressionEvaluator.evaluate("1 +"))
        XCTAssertThrowsError(try ExpressionEvaluator.evaluate("foo(2)"))
        XCTAssertThrowsError(try ExpressionEvaluator.evaluate("unknownVar * 2"))
        XCTAssertThrowsError(try ExpressionEvaluator.evaluate("1/0"))
        XCTAssertThrowsError(try ExpressionEvaluator.evaluate("2 $ 3"))
    }

    func testCalculationVerifier() {
        let (text, results) = CalculationVerifier.verify("Energy is [[calc: 0.5*2*3^2]] J and bad [[calc: 2*3 = 7]].")
        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(results[0].value, 9)
        XCTAssertTrue(text.contains("verified offline"))
        XCTAssertTrue(text.contains("MISMATCH"))
    }
}

final class SkillTests: XCTestCase {
    func testBuiltInSkillsValidate() {
        for s in BuiltInSkills.all {
            let r = SkillEngine.validate(s)
            XCTAssertTrue(r.passed, "\(s.id): \(r.errors) \(r.tests.map(\.detail))")
        }
    }

    func testRejectsUnsafeOrInvalidSkills() {
        var s = BuiltInSkills.all[0]
        s.outputs[0].expression = "system(1)"
        XCTAssertFalse(SkillEngine.validate(s).passed)
        var n = BuiltInSkills.all[0]
        n.permissions = ["network"]
        XCTAssertTrue(SkillEngine.validate(n).errors.contains { $0.contains("not granted") })
        var t = BuiltInSkills.all[0]
        t.tests = [.init(inputs: ["V": 12, "R": 6], expected: ["I": 3])]
        XCTAssertFalse(SkillEngine.validate(t).passed)
    }

    func testManifestRoundTripAndExtraction() throws {
        let s = BuiltInSkills.all[2]
        let json = s.jsonString()
        XCTAssertEqual(try SkillManifest.decode(json), s)
        let wrapped = "Here is the skill:\n```json\n\(json)\n```\nDone."
        XCTAssertEqual(try SkillManifest.decode(XCTUnwrap(SkillEngine.extractJSONObject(from: wrapped))), s)
    }

    func testVersioning() {
        XCTAssertEqual(SkillEngine.compareVersions("1.2.0", "1.10.0"), -1)
        XCTAssertEqual(SkillEngine.bumpVersion("1.2.3"), "1.3.0")
    }
}

final class DepartmentTests: XCTestCase {
    func testEightyDepartments() {
        XCTAssertEqual(DepartmentCatalog.all.count, 80)
        XCTAssertEqual(Set(DepartmentCatalog.all.map(\.id)), Set(1...80))
        XCTAssertEqual(DepartmentCatalog.department(80)?.name.hasPrefix("GENESIS"), true)
    }

    func testCouncilSelection() {
        let picked = CouncilSelector.select(for: "Invent a new technology that could allow access to an Eternal Pocket Universe through a wormhole in spacetime", limit: 6, includeCoordinator: true)
        let ids = Set(picked.map(\.id))
        XCTAssertTrue(ids.contains(10), "Space-Time Research should be selected: \(ids)")
        XCTAssertTrue(ids.contains(9) || ids.contains(79))
        XCTAssertEqual(picked.last?.id, 80)
        let battery = CouncilSelector.select(for: "How long will my lithium battery last?", limit: 2, includeCoordinator: false)
        XCTAssertEqual(battery.first?.id, 33)
    }
}

final class StorageAndRetrievalTests: XCTestCase {
    func testDatabaseMigrationsAndRecords() throws {
        let path = NSTemporaryDirectory() + "jarvis-test-\(UUID().uuidString).sqlite"
        let db = try Database(path: path)
        XCTAssertEqual(db.schemaVersion, Database.migrations.count)
        let mem = MemoryItem(text: "Owner prefers metric units")
        try db.put("memories", id: mem.id.uuidString, mem)
        XCTAssertEqual(db.get("memories", id: mem.id.uuidString, as: MemoryItem.self)?.text, mem.text)
        XCTAssertEqual(db.count("memories"), 1)
        db.audit("test", "insert", "memory")
        XCTAssertEqual(db.auditEntries().first?.action, "insert")
        try db.delete("memories", id: mem.id.uuidString)
        XCTAssertEqual(db.count("memories"), 0)
        // reopen: migrations are idempotent
        let db2 = try Database(path: path)
        XCTAssertEqual(db2.schemaVersion, Database.migrations.count)
    }

    func testChunkingAndBM25() {
        let text = (1...30).map { "Paragraph \($0) talks about topic \($0 % 3 == 0 ? "wormholes and negative energy" : "batteries and lithium cells")." }.joined(separator: "\n\n")
        let chunks = TextChunker.chunk(text, targetChars: 200, overlapChars: 20)
        XCTAssertGreaterThan(chunks.count, 3)
        let idx = BM25Index(passages: ["The Casimir effect yields negative energy density.", "Lithium batteries store chemical energy.", "Bananas are yellow."])
        XCTAssertEqual(idx.search("negative energy casimir").first?.index, 0)
        XCTAssertEqual(VectorMath.cosine([1, 0], [1, 0]), 1, accuracy: 1e-6)
        XCTAssertEqual(VectorMath.decode(VectorMath.encode([1.5, -2])), [1.5, -2])
    }

    func testHTMLStripAndCSV() {
        XCTAssertEqual(HTMLText.strip("<html><head><title>x</title></head><body><p>Hello &amp; welcome</p><script>bad()</script></body></html>"), "Hello & welcome")
        let rows = CSVWriter.parse("a,b\n\"x, y\",\"say \"\"hi\"\"\"\n")
        XCTAssertEqual(rows, [["a", "b"], ["x, y", "say \"hi\""]])
    }

    func testZipStoredEntry() throws {
        // Build a minimal ZIP with one stored entry by hand.
        let name = Array("a.txt".utf8), content = Array("hello".utf8)
        func le16(_ v: Int) -> [UInt8] { [UInt8(v & 0xff), UInt8((v >> 8) & 0xff)] }
        func le32(_ v: Int) -> [UInt8] { le16(v & 0xffff) + le16((v >> 16) & 0xffff) }
        var d: [UInt8] = []
        d += le32(0x04034b50) + le16(10) + le16(0) + le16(0) + le16(0) + le16(0) + le32(0) + le32(content.count) + le32(content.count) + le16(name.count) + le16(0) + name + content
        let cdOffset = d.count
        d += le32(0x02014b50) + le16(20) + le16(10) + le16(0) + le16(0) + le16(0) + le16(0) + le32(0) + le32(content.count) + le32(content.count)
        d += le16(name.count) + le16(0) + le16(0) + le16(0) + le16(0) + le32(0) + le32(0) + name
        let cdSize = d.count - cdOffset
        d += le32(0x06054b50) + le16(0) + le16(0) + le16(1) + le16(1) + le32(cdSize) + le32(cdOffset) + le16(0)
        let zip = try ZipReader(data: Data(d))
        XCTAssertEqual(zip.entries.count, 1)
        XCTAssertEqual(String(data: try zip.extract(zip.entries[0]), encoding: .utf8), "hello")
    }
}

final class SimulationAndGeometryTests: XCTestCase {
    func testRK4MatchesAnalyticRC() {
        let r = SimulationModel.rcCircuit.run(["V": 5, "R": 1000, "C": 0.001, "T": 1])
        XCTAssertEqual(r.points.last!.y, 5 * (1 - exp(-1)), accuracy: 1e-6)
    }

    func testProjectileVacuumLimit() {
        let r = SimulationModel.projectileDrag.run(["v0": 20, "angle": 45, "m": 1, "Cd": 0, "A": 0, "rho": 0], steps: 4000)
        let range = r.points.last!.x
        XCTAssertEqual(range, 400 / 9.80665, accuracy: 0.05)
    }

    func testMeshesAndExports() {
        let box = Primitive(name: "Box", kind: .box, a: 10, b: 20, c: 30)
        XCTAssertEqual(MeshBuilder.mesh(box).count, 12)
        XCTAssertEqual(box.volume, 6000)
        let stl = MeshBuilder.stl(name: "Test", primitives: [box])
        XCTAssertTrue(stl.hasPrefix("solid Test"))
        XCTAssertEqual(stl.components(separatedBy: "facet normal").count - 1, 12)
        let obj = MeshBuilder.obj(name: "Test", primitives: [box, Primitive(name: "S", kind: .sphere, a: 5)])
        XCTAssertTrue(obj.contains("o S"))
        let svg = DiagramSVG.render(title: "T", status: "Conceptual", blocks: ["A", "B", "C", "D", "E"])
        XCTAssertTrue(svg.contains("<svg") && svg.contains("Conceptual"))
    }

    func testDesignEquations() {
        var d = EngineeringDesign(name: "D")
        d.parameters = [DesignParameter(name: "mass", value: 2), DesignParameter(name: "speed", value: 3)]
        d.equations = [DesignEquation(label: "KE", expression: "0.5*mass*speed^2"), DesignEquation(label: "double", expression: "2*KE")]
        let r = d.evaluateEquations()
        XCTAssertEqual(try r[1].1.get(), 18)
    }
}

final class ResearchModelTests: XCTestCase {
    func testReadinessPolicyNeverOverclaims() {
        var inv = Invention(name: "X", request: "Y")
        XCTAssertEqual(inv.maxSupportedReadiness, .unverified)
        inv.principleEstablished = true
        inv.evidence = [EvidenceEntry(kind: .citation, text: "paper", reliability: .peerReviewed)]
        XCTAssertEqual(inv.maxSupportedReadiness, .trl1)
        var e = Experiment(title: "t"); e.outcome = .supportsPrediction
        inv.experiments = [e]
        XCTAssertEqual(inv.maxSupportedReadiness, .trl3)
    }

    func testSeeds() {
        let p = GenesisSeeds.earthRebornProject()
        XCTAssertEqual(p.workspaces.count, 15)
        let wr = GenesisSeeds.whiteRabbitInvention(projectID: p.id)
        XCTAssertEqual(wr.readiness, .unverified)
        XCTAssertEqual(wr.maxSupportedReadiness, .unverified)
    }

    func testPromptUtilities() {
        XCTAssertEqual(PromptKit.stripThinking("<think>hmm</think>Answer"), "Answer")
        XCTAssertEqual(PromptKit.parseList("Plan:\n1. First thing\n2) Second thing\n- Third thing"), ["First thing", "Second thing", "Third thing"])
        XCTAssertEqual(PromptKit.heuristicTasks(for: "Investigate ten mechanisms", count: 4).count, 4)
        XCTAssertEqual(PromptKit.heuristicTasks(for: "Investigate 5 mechanisms", count: 4).count, 5)
        let gaps = CapabilityAnalyzer.analyze("Simulate CFD airflow and calculate drag", installedSkills: BuiltInSkills.all)
        XCTAssertTrue(gaps.contains { $0.capability == "Computational fluid dynamics" && !$0.available })
    }
}
