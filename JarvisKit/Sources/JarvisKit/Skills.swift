import Foundation

/// Constrained declarative skill format used by the J.A.R.V.I.S. Evolution Engine.
/// A skill is a JSON manifest of validated mathematical expressions and declared
/// permissions. Skills cannot execute arbitrary code.
public struct SkillManifest: Codable, Equatable, Identifiable, Sendable {
    public struct Input: Codable, Equatable, Sendable {
        public var key: String
        public var label: String
        public var unit: String
        public var defaultValue: Double
        public init(key: String, label: String, unit: String = "", defaultValue: Double = 0) {
            self.key = key; self.label = label; self.unit = unit; self.defaultValue = defaultValue
        }
        enum CodingKeys: String, CodingKey { case key, label, unit, defaultValue = "default" }
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            key = try c.decode(String.self, forKey: .key)
            label = try c.decodeIfPresent(String.self, forKey: .label) ?? key
            unit = try c.decodeIfPresent(String.self, forKey: .unit) ?? ""
            defaultValue = try c.decodeIfPresent(Double.self, forKey: .defaultValue) ?? 0
        }
    }
    public struct Output: Codable, Equatable, Sendable {
        public var key: String
        public var label: String
        public var unit: String
        public var expression: String
        public init(key: String, label: String, unit: String = "", expression: String) {
            self.key = key; self.label = label; self.unit = unit; self.expression = expression
        }
        enum CodingKeys: String, CodingKey { case key, label, unit, expression }
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            key = try c.decode(String.self, forKey: .key)
            label = try c.decodeIfPresent(String.self, forKey: .label) ?? key
            unit = try c.decodeIfPresent(String.self, forKey: .unit) ?? ""
            expression = try c.decode(String.self, forKey: .expression)
        }
    }
    public struct TestCase: Codable, Equatable, Sendable {
        public var inputs: [String: Double]
        public var expected: [String: Double]
        public var tolerance: Double
        public init(inputs: [String: Double], expected: [String: Double], tolerance: Double = 1e-6) {
            self.inputs = inputs; self.expected = expected; self.tolerance = tolerance
        }
        enum CodingKeys: String, CodingKey { case inputs, expected, tolerance }
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            inputs = try c.decode([String: Double].self, forKey: .inputs)
            expected = try c.decode([String: Double].self, forKey: .expected)
            tolerance = try c.decodeIfPresent(Double.self, forKey: .tolerance) ?? 1e-6
        }
    }

    public var id: String
    public var name: String
    public var version: String
    public var category: String
    public var summary: String
    public var departments: [Int]
    public var permissions: [String]
    public var inputs: [Input]
    public var outputs: [Output]
    public var tests: [TestCase]

    public init(id: String, name: String, version: String = "1.0.0", category: String, summary: String,
                departments: [Int] = [], permissions: [String] = ["compute"], inputs: [Input],
                outputs: [Output], tests: [TestCase]) {
        self.id = id; self.name = name; self.version = version; self.category = category
        self.summary = summary; self.departments = departments; self.permissions = permissions
        self.inputs = inputs; self.outputs = outputs; self.tests = tests
    }

    enum CodingKeys: String, CodingKey { case id, name, version, category, summary, departments, permissions, inputs, outputs, tests }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        version = try c.decodeIfPresent(String.self, forKey: .version) ?? "1.0.0"
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? "General"
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        departments = try c.decodeIfPresent([Int].self, forKey: .departments) ?? []
        permissions = try c.decodeIfPresent([String].self, forKey: .permissions) ?? ["compute"]
        inputs = try c.decode([Input].self, forKey: .inputs)
        outputs = try c.decode([Output].self, forKey: .outputs)
        tests = try c.decodeIfPresent([TestCase].self, forKey: .tests) ?? []
    }

    public func jsonString(pretty: Bool = true) -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        return (try? String(data: enc.encode(self), encoding: .utf8)) ?? "{}"
    }

    public static func decode(_ json: String) throws -> SkillManifest {
        try JSONDecoder().decode(SkillManifest.self, from: Data(json.utf8))
    }
}

public enum SkillPermission: String, CaseIterable, Sendable {
    case compute          // pure numerical evaluation
    case readLibrary = "read_library"
    case readMemory = "read_memory"
    case network          // requires explicit owner grant; skills cannot self-grant

    public var explanation: String {
        switch self {
        case .compute: return "Evaluate validated mathematical expressions offline."
        case .readLibrary: return "Read passages from the local Research Library."
        case .readMemory: return "Read stored owner memories."
        case .network: return "Access public internet sources (requires owner network permission)."
        }
    }
}

public struct SkillValidationReport: Sendable, Equatable {
    public struct TestOutcome: Sendable, Equatable {
        public let index: Int
        public let passed: Bool
        public let detail: String
    }
    public var errors: [String] = []
    public var warnings: [String] = []
    public var tests: [TestOutcome] = []
    public var passed: Bool { errors.isEmpty && tests.allSatisfy(\.passed) && !tests.isEmpty }
    public var testPassCount: Int { tests.filter(\.passed).count }
}

public enum SkillEngine {

    /// Run a skill with the given inputs. Outputs may reference earlier outputs.
    public static func run(_ skill: SkillManifest, inputs: [String: Double]) throws -> [String: Double] {
        var vars: [String: Double] = [:]
        for i in skill.inputs { vars[i.key] = inputs[i.key] ?? i.defaultValue }
        var results: [String: Double] = [:]
        for o in skill.outputs {
            let v = try ExpressionEvaluator.evaluate(o.expression, variables: vars)
            vars[o.key] = v
            results[o.key] = v
        }
        return results
    }

    public static func compareVersions(_ a: String, _ b: String) -> Int {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }

    public static func bumpVersion(_ v: String) -> String {
        var p = v.split(separator: ".").map { Int($0) ?? 0 }
        while p.count < 3 { p.append(0) }
        p[1] += 1; p[2] = 0
        return p.map(String.init).joined(separator: ".")
    }

    /// Full validation: structure, identifiers, permissions, expression safety and tests.
    public static func validate(_ skill: SkillManifest, grantedPermissions: Set<String> = ["compute", "read_library", "read_memory"]) -> SkillValidationReport {
        var r = SkillValidationReport()
        let idPattern = skill.id.range(of: "^[a-z][a-z0-9_]{1,47}$", options: .regularExpression) != nil
        if !idPattern { r.errors.append("Skill id must be lowercase letters, digits or underscores (2–48 chars), starting with a letter.") }
        if skill.name.trimmingCharacters(in: .whitespaces).isEmpty { r.errors.append("Skill name is empty.") }
        if skill.version.range(of: "^\\d+\\.\\d+\\.\\d+$", options: .regularExpression) == nil {
            r.errors.append("Version must be semantic (MAJOR.MINOR.PATCH).")
        }
        if skill.outputs.isEmpty { r.errors.append("A skill must declare at least one output.") }
        let known = Set(SkillPermission.allCases.map(\.rawValue))
        for p in skill.permissions {
            if !known.contains(p) { r.errors.append("Unknown permission '\(p)'.") }
            else if !grantedPermissions.contains(p) { r.errors.append("Permission '\(p)' is not granted by the owner.") }
        }
        var seen = Set<String>()
        var allowed = Set<String>()
        for i in skill.inputs {
            if !isIdentifier(i.key) { r.errors.append("Input key '\(i.key)' is not a valid identifier.") }
            if !seen.insert(i.key).inserted { r.errors.append("Duplicate key '\(i.key)'.") }
            if ExpressionEvaluator.constants[i.key] != nil { r.warnings.append("Input '\(i.key)' shadows a built-in constant.") }
            allowed.insert(i.key)
        }
        for o in skill.outputs {
            if !isIdentifier(o.key) { r.errors.append("Output key '\(o.key)' is not a valid identifier.") }
            if !seen.insert(o.key).inserted { r.errors.append("Duplicate key '\(o.key)'.") }
            do { try ExpressionEvaluator.validate(o.expression, allowedVariables: allowed) }
            catch { r.errors.append("Output '\(o.key)': \(error)") }
            allowed.insert(o.key)
        }
        if skill.tests.isEmpty { r.errors.append("At least one validation test is required.") }
        guard r.errors.isEmpty else { return r }
        for (idx, t) in skill.tests.enumerated() {
            do {
                let out = try run(skill, inputs: t.inputs)
                var failures: [String] = []
                for (k, exp) in t.expected.sorted(by: { $0.key < $1.key }) {
                    guard let got = out[k] else { failures.append("\(k): missing"); continue }
                    let tol = exp == 0 ? t.tolerance : abs(exp) * t.tolerance  // relative tolerance
                    if abs(got - exp) > tol { failures.append("\(k): expected \(exp), got \(ExpressionEvaluator.format(got, significant: 9))") }
                }
                r.tests.append(.init(index: idx, passed: failures.isEmpty,
                                     detail: failures.isEmpty ? "All \(t.expected.count) expected value(s) matched" : failures.joined(separator: "; ")))
            } catch {
                r.tests.append(.init(index: idx, passed: false, detail: "\(error)"))
            }
        }
        return r
    }

    static func isIdentifier(_ s: String) -> Bool {
        s.range(of: "^[A-Za-z_][A-Za-z0-9_]*$", options: .regularExpression) != nil
            && !ExpressionEvaluator.functionNames.contains(s)
    }

    /// Extracts the first JSON object from free-form model output.
    public static func extractJSONObject(from text: String) -> String? {
        guard let start = text.firstIndex(of: "{") else { return nil }
        var depth = 0
        var inString = false
        var escape = false
        var idx = start
        while idx < text.endIndex {
            let c = text[idx]
            if inString {
                if escape { escape = false }
                else if c == "\\" { escape = true }
                else if c == "\"" { inString = false }
            } else {
                if c == "\"" { inString = true }
                else if c == "{" { depth += 1 }
                else if c == "}" {
                    depth -= 1
                    if depth == 0 { return String(text[start...idx]) }
                }
            }
            idx = text.index(after: idx)
        }
        return nil
    }
}

/// Built-in, pre-validated engineering skills shipped with v0.1.0.
public enum BuiltInSkills {
    public static let all: [SkillManifest] = [
        SkillManifest(id: "ohms_law", name: "Ohm's Law & Power", category: "Electrical",
                      summary: "Current and dissipated power for a resistive load.", departments: [18, 19],
                      inputs: [.init(key: "V", label: "Voltage", unit: "V", defaultValue: 12), .init(key: "R", label: "Resistance", unit: "Ω", defaultValue: 6)],
                      outputs: [.init(key: "I", label: "Current", unit: "A", expression: "V / R"), .init(key: "P", label: "Power", unit: "W", expression: "V * I")],
                      tests: [.init(inputs: ["V": 12, "R": 6], expected: ["I": 2, "P": 24])]),
        SkillManifest(id: "kinetic_energy", name: "Kinetic Energy (relativistic check)", category: "Physics",
                      summary: "Classical and relativistic kinetic energy for a moving mass.", departments: [3, 4],
                      inputs: [.init(key: "m", label: "Mass", unit: "kg", defaultValue: 1), .init(key: "v", label: "Speed", unit: "m/s", defaultValue: 1000)],
                      outputs: [.init(key: "KE_classical", label: "Classical KE", unit: "J", expression: "0.5 * m * v^2"),
                                .init(key: "gamma", label: "Lorentz factor", unit: "", expression: "1 / sqrt(1 - (v/c)^2)"),
                                .init(key: "KE_rel", label: "Relativistic KE", unit: "J", expression: "(gamma - 1) * m * c^2")],
                      tests: [.init(inputs: ["m": 2, "v": 3], expected: ["KE_classical": 9], tolerance: 1e-9)]),
        SkillManifest(id: "beam_deflection", name: "Cantilever Beam Deflection", category: "Structural",
                      summary: "Tip deflection and max bending stress of a rectangular cantilever with an end load.", departments: [22, 23, 17],
                      inputs: [.init(key: "F", label: "End load", unit: "N", defaultValue: 1000), .init(key: "L", label: "Length", unit: "m", defaultValue: 2),
                               .init(key: "E", label: "Young's modulus", unit: "Pa", defaultValue: 200e9), .init(key: "b", label: "Width", unit: "m", defaultValue: 0.05),
                               .init(key: "hgt", label: "Height", unit: "m", defaultValue: 0.1)],
                      outputs: [.init(key: "I", label: "Second moment of area", unit: "m^4", expression: "b * hgt^3 / 12"),
                                .init(key: "delta", label: "Tip deflection", unit: "m", expression: "F * L^3 / (3 * E * I)"),
                                .init(key: "stress", label: "Max bending stress", unit: "Pa", expression: "F * L * (hgt/2) / I")],
                      tests: [.init(inputs: ["F": 1000, "L": 2, "E": 200e9, "b": 0.05, "hgt": 0.1], expected: ["I": 4.1666666667e-6, "delta": 0.0032], tolerance: 1e-6)]),
        SkillManifest(id: "orbital_velocity", name: "Circular Orbit & Escape Velocity", category: "Aerospace",
                      summary: "Circular orbital speed, period and escape velocity around a central mass.", departments: [24, 8],
                      inputs: [.init(key: "M", label: "Central mass", unit: "kg", defaultValue: 5.9722e24), .init(key: "r", label: "Orbit radius", unit: "m", defaultValue: 6.771e6)],
                      outputs: [.init(key: "v_orb", label: "Orbital speed", unit: "m/s", expression: "sqrt(G * M / r)"),
                                .init(key: "T", label: "Period", unit: "s", expression: "2 * pi * r / v_orb"),
                                .init(key: "v_esc", label: "Escape velocity", unit: "m/s", expression: "sqrt(2 * G * M / r)")],
                      tests: [.init(inputs: ["M": 5.9722e24, "r": 6.771e6], expected: ["v_orb": 7672.6], tolerance: 1e-3)]),
        SkillManifest(id: "schwarzschild_radius", name: "Schwarzschild Radius", category: "Space-Time",
                      summary: "Event-horizon radius of a non-rotating mass (general relativity).", departments: [3, 10, 9],
                      inputs: [.init(key: "M", label: "Mass", unit: "kg", defaultValue: 1.98847e30)],
                      outputs: [.init(key: "rs", label: "Schwarzschild radius", unit: "m", expression: "2 * G * M / c^2")],
                      tests: [.init(inputs: ["M": 1.98847e30], expected: ["rs": 2953.3], tolerance: 1e-3)]),
        SkillManifest(id: "mass_energy", name: "Mass–Energy Equivalence", category: "Energy",
                      summary: "Energy equivalent of a mass, in joules, TNT-equivalent and household-years.", departments: [3, 31, 11],
                      inputs: [.init(key: "m", label: "Mass", unit: "kg", defaultValue: 0.001)],
                      outputs: [.init(key: "E", label: "Energy", unit: "J", expression: "m * c^2"),
                                .init(key: "tnt_tons", label: "TNT equivalent", unit: "t", expression: "E / 4.184e9"),
                                .init(key: "home_years", label: "US household-years (≈10.5 MWh/yr)", unit: "yr", expression: "E / (10500 * 3.6e6)")],
                      tests: [.init(inputs: ["m": 1], expected: ["E": 8.987551787368176e16], tolerance: 1e-9)]),
        SkillManifest(id: "battery_runtime", name: "Battery Runtime", category: "Energy Storage",
                      summary: "Runtime estimate from capacity, voltage, load power and usable depth of discharge.", departments: [33, 31, 18],
                      inputs: [.init(key: "Ah", label: "Capacity", unit: "Ah", defaultValue: 100), .init(key: "V", label: "Nominal voltage", unit: "V", defaultValue: 12),
                               .init(key: "P", label: "Load power", unit: "W", defaultValue: 120), .init(key: "dod", label: "Usable depth of discharge", unit: "0–1", defaultValue: 0.8)],
                      outputs: [.init(key: "Wh", label: "Usable energy", unit: "Wh", expression: "Ah * V * dod"),
                                .init(key: "hours", label: "Runtime", unit: "h", expression: "Wh / P")],
                      tests: [.init(inputs: ["Ah": 100, "V": 12, "P": 120, "dod": 0.8], expected: ["Wh": 960, "hours": 8])]),
        SkillManifest(id: "ideal_gas", name: "Ideal Gas Law", category: "Thermodynamics",
                      summary: "Pressure of an ideal gas from amount, temperature and volume.", departments: [11, 14],
                      inputs: [.init(key: "n", label: "Amount", unit: "mol", defaultValue: 1), .init(key: "T", label: "Temperature", unit: "K", defaultValue: 273.15),
                               .init(key: "Vol", label: "Volume", unit: "m^3", defaultValue: 0.0224)],
                      outputs: [.init(key: "P", label: "Pressure", unit: "Pa", expression: "n * R * T / Vol"),
                                .init(key: "P_atm", label: "Pressure", unit: "atm", expression: "P / atm")],
                      tests: [.init(inputs: ["n": 1, "T": 273.15, "Vol": 0.0224], expected: ["P_atm": 1.0006], tolerance: 1e-3)]),
        SkillManifest(id: "photon_energy", name: "Photon Energy", category: "Photonics",
                      summary: "Photon energy and frequency from wavelength.", departments: [13, 5],
                      inputs: [.init(key: "lambda", label: "Wavelength", unit: "m", defaultValue: 550e-9)],
                      outputs: [.init(key: "f", label: "Frequency", unit: "Hz", expression: "c / lambda"),
                                .init(key: "E_J", label: "Energy", unit: "J", expression: "h * f"),
                                .init(key: "E_eV", label: "Energy", unit: "eV", expression: "E_J / qe")],
                      tests: [.init(inputs: ["lambda": 550e-9], expected: ["E_eV": 2.2543], tolerance: 1e-3)]),
        SkillManifest(id: "solar_array", name: "Solar Array Output", category: "Renewable Energy",
                      summary: "Daily energy from a photovoltaic array.", departments: [32, 31],
                      inputs: [.init(key: "area", label: "Panel area", unit: "m^2", defaultValue: 10), .init(key: "eff", label: "Efficiency", unit: "0–1", defaultValue: 0.21),
                               .init(key: "psh", label: "Peak sun hours", unit: "h/day", defaultValue: 5), .init(key: "loss", label: "System losses", unit: "0–1", defaultValue: 0.14)],
                      outputs: [.init(key: "peak_W", label: "Peak power", unit: "W", expression: "area * 1000 * eff"),
                                .init(key: "daily_kWh", label: "Daily energy", unit: "kWh", expression: "peak_W * psh * (1 - loss) / 1000")],
                      tests: [.init(inputs: ["area": 10, "eff": 0.2, "psh": 5, "loss": 0], expected: ["peak_W": 2000, "daily_kWh": 10])]),
        SkillManifest(id: "time_dilation", name: "Time Dilation (velocity & gravity)", category: "Space-Time",
                      summary: "Special-relativistic and gravitational time dilation factors.", departments: [10, 3],
                      inputs: [.init(key: "v", label: "Relative speed", unit: "m/s", defaultValue: 0), .init(key: "M", label: "Mass", unit: "kg", defaultValue: 5.9722e24),
                               .init(key: "r", label: "Distance from center", unit: "m", defaultValue: 6.371e6)],
                      outputs: [.init(key: "gamma", label: "Lorentz factor", unit: "", expression: "1 / sqrt(1 - (v/c)^2)"),
                                .init(key: "grav", label: "Gravitational rate (dτ/dt)", unit: "", expression: "sqrt(1 - 2*G*M/(r*c^2))")],
                      tests: [.init(inputs: ["v": 0, "M": 0, "r": 1], expected: ["gamma": 1, "grav": 1])]),
        SkillManifest(id: "heat_conduction", name: "Steady Heat Conduction", category: "Thermodynamics",
                      summary: "Heat flow through a flat wall (Fourier's law).", departments: [11, 17, 65],
                      inputs: [.init(key: "k", label: "Conductivity", unit: "W/(m·K)", defaultValue: 0.04), .init(key: "A", label: "Area", unit: "m^2", defaultValue: 10),
                               .init(key: "dT", label: "Temperature difference", unit: "K", defaultValue: 20), .init(key: "t", label: "Thickness", unit: "m", defaultValue: 0.1)],
                      outputs: [.init(key: "Q", label: "Heat flow", unit: "W", expression: "k * A * dT / t"),
                                .init(key: "Rth", label: "Thermal resistance", unit: "K/W", expression: "t / (k * A)")],
                      tests: [.init(inputs: ["k": 0.04, "A": 10, "dT": 20, "t": 0.1], expected: ["Q": 80, "Rth": 0.25])])
    ]
}
