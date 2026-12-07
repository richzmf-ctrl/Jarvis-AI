import Foundation

/// Fixed-step 4th-order Runge–Kutta integrator for systems of ODEs.
public enum RK4 {
    public static func integrate(y0: [Double], t0: Double, t1: Double, steps: Int,
                                 f: ([Double], Double) -> [Double]) -> [(t: Double, y: [Double])] {
        let n = max(1, steps)
        let h = (t1 - t0) / Double(n)
        var y = y0
        var t = t0
        var out: [(t: Double, y: [Double])] = [(t: t, y: y)]
        out.reserveCapacity(n + 1)
        func add(_ a: [Double], _ b: [Double], _ s: Double) -> [Double] { zip(a, b).map { (x: Double, d: Double) -> Double in x + s * d } }
        for _ in 0..<n {
            let k1 = f(y, t)
            let k2 = f(add(y, k1, h / 2), t + h / 2)
            let k3 = f(add(y, k2, h / 2), t + h / 2)
            let k4 = f(add(y, k3, h), t + h)
            var next = y
            for j in 0..<y.count {
                let slope: Double = k1[j] + 2.0 * k2[j] + 2.0 * k3[j] + k4[j]
                next[j] = y[j] + (h / 6.0) * slope
            }
            y = next
            t += h
            out.append((t: t, y: y))
        }
        return out
    }
}

/// Built-in simulation models. Results are genuine numerical integrations of the stated model
/// equations — they are only as valid as the model's assumptions.
public enum SimulationModel: String, CaseIterable, Codable, Identifiable, Sendable {
    case springMassDamper = "Spring–mass–damper"
    case projectileDrag = "Projectile with quadratic drag"
    case rcCircuit = "RC circuit charging"
    case thermalCooling = "Newtonian cooling"
    case pendulum = "Nonlinear pendulum"

    public var id: String { rawValue }

    public struct Parameter: Identifiable, Sendable {
        public let key: String
        public let label: String
        public let unit: String
        public let defaultValue: Double
        public var id: String { key }
    }

    public var parameters: [Parameter] {
        switch self {
        case .springMassDamper:
            return [.init(key: "m", label: "Mass", unit: "kg", defaultValue: 1), .init(key: "k", label: "Stiffness", unit: "N/m", defaultValue: 20),
                    .init(key: "c", label: "Damping", unit: "N·s/m", defaultValue: 0.8), .init(key: "x0", label: "Initial displacement", unit: "m", defaultValue: 0.1),
                    .init(key: "T", label: "Duration", unit: "s", defaultValue: 10)]
        case .projectileDrag:
            return [.init(key: "v0", label: "Launch speed", unit: "m/s", defaultValue: 50), .init(key: "angle", label: "Angle", unit: "deg", defaultValue: 45),
                    .init(key: "m", label: "Mass", unit: "kg", defaultValue: 0.5), .init(key: "Cd", label: "Drag coefficient", unit: "", defaultValue: 0.47),
                    .init(key: "A", label: "Frontal area", unit: "m^2", defaultValue: 0.01), .init(key: "rho", label: "Air density", unit: "kg/m^3", defaultValue: 1.225)]
        case .rcCircuit:
            return [.init(key: "V", label: "Supply voltage", unit: "V", defaultValue: 5), .init(key: "R", label: "Resistance", unit: "Ω", defaultValue: 1000),
                    .init(key: "C", label: "Capacitance", unit: "F", defaultValue: 0.001), .init(key: "T", label: "Duration", unit: "s", defaultValue: 5)]
        case .thermalCooling:
            return [.init(key: "T0", label: "Initial temperature", unit: "°C", defaultValue: 90), .init(key: "Tenv", label: "Ambient", unit: "°C", defaultValue: 20),
                    .init(key: "k", label: "Cooling constant", unit: "1/s", defaultValue: 0.002), .init(key: "T", label: "Duration", unit: "s", defaultValue: 1800)]
        case .pendulum:
            return [.init(key: "L", label: "Length", unit: "m", defaultValue: 1), .init(key: "theta0", label: "Initial angle", unit: "deg", defaultValue: 60),
                    .init(key: "b", label: "Damping", unit: "1/s", defaultValue: 0.05), .init(key: "T", label: "Duration", unit: "s", defaultValue: 20)]
        }
    }

    public struct Result: Sendable {
        public let xLabel: String
        public let yLabel: String
        public let points: [(x: Double, y: Double)]
        public let summary: [String]
    }

    public func run(_ p: [String: Double], steps: Int = 2000) -> Result {
        func v(_ k: String) -> Double { p[k] ?? parameters.first { $0.key == k }?.defaultValue ?? 0 }
        switch self {
        case .springMassDamper:
            let m = v("m"), k = v("k"), c = v("c")
            let r = RK4.integrate(y0: [v("x0"), 0], t0: 0, t1: v("T"), steps: steps) { y, _ in [y[1], (-k * y[0] - c * y[1]) / m] }
            let zeta = c / (2 * (k * m).squareRoot())
            let wn = (k / m).squareRoot()
            return Result(xLabel: "t (s)", yLabel: "x (m)", points: r.map { (x: $0.t, y: $0.y[0]) },
                          summary: ["Natural frequency ωn = \(ExpressionEvaluator.format(wn)) rad/s",
                                    "Damping ratio ζ = \(ExpressionEvaluator.format(zeta)) (\(zeta < 1 ? "underdamped" : zeta == 1 ? "critically damped" : "overdamped"))",
                                    "Final displacement = \(ExpressionEvaluator.format(r.last?.y[0] ?? 0)) m"])
        case .projectileDrag:
            let m = v("m"), kd = 0.5 * v("rho") * v("Cd") * v("A"), g = ExpressionEvaluator.constants["g0"]!
            let a = v("angle") * Double.pi / 180
            let v0 = v("v0")
            let tMax = 2 * v0 * sin(a) / g + 1
            let r = RK4.integrate(y0: [0, 0, v0 * cos(a), v0 * sin(a)], t0: 0, t1: tMax, steps: steps) { y, _ in
                let speed = (y[2] * y[2] + y[3] * y[3]).squareRoot()
                return [y[2], y[3], -kd / m * speed * y[2], -g - kd / m * speed * y[3]]
            }
            var pts: [(x: Double, y: Double)] = []
            var range = 0.0, apex = 0.0, flight = 0.0
            for (i, s) in r.enumerated() {
                if i > 0 && s.y[1] < 0 {
                    let prev = r[i - 1]
                    let f = prev.y[1] / (prev.y[1] - s.y[1])
                    range = prev.y[0] + f * (s.y[0] - prev.y[0])
                    flight = prev.t + f * (s.t - prev.t)
                    pts.append((x: range, y: 0))
                    break
                }
                pts.append((x: s.y[0], y: s.y[1]))
                apex = max(apex, s.y[1])
            }
            let vacuumRange = v0 * v0 * sin(2 * a) / g
            return Result(xLabel: "x (m)", yLabel: "height (m)", points: pts,
                          summary: ["Range with drag = \(ExpressionEvaluator.format(range)) m",
                                    "Vacuum range (no drag) = \(ExpressionEvaluator.format(vacuumRange)) m",
                                    "Apex = \(ExpressionEvaluator.format(apex)) m, flight time = \(ExpressionEvaluator.format(flight)) s"])
        case .rcCircuit:
            let V = v("V"), R = v("R"), C = v("C")
            let r = RK4.integrate(y0: [0], t0: 0, t1: v("T"), steps: steps) { y, _ in [(V - y[0]) / (R * C)] }
            let tau = R * C
            return Result(xLabel: "t (s)", yLabel: "Vc (V)", points: r.map { (x: $0.t, y: $0.y[0]) },
                          summary: ["Time constant τ = RC = \(ExpressionEvaluator.format(tau)) s",
                                    "Vc at end = \(ExpressionEvaluator.format(r.last?.y[0] ?? 0)) V (analytic: \(ExpressionEvaluator.format(V * (1 - exp(-v("T") / tau)))) V)"])
        case .thermalCooling:
            let k = v("k"), env = v("Tenv")
            let r = RK4.integrate(y0: [v("T0")], t0: 0, t1: v("T"), steps: steps) { y, _ in [-k * (y[0] - env)] }
            return Result(xLabel: "t (s)", yLabel: "T (°C)", points: r.map { (x: $0.t, y: $0.y[0]) },
                          summary: ["Final temperature = \(ExpressionEvaluator.format(r.last?.y[0] ?? 0)) °C",
                                    "Half-life of temperature difference = \(ExpressionEvaluator.format(log(2) / max(k, 1e-12))) s"])
        case .pendulum:
            let g = ExpressionEvaluator.constants["g0"]!, L = v("L"), b = v("b")
            let r = RK4.integrate(y0: [v("theta0") * Double.pi / 180, 0], t0: 0, t1: v("T"), steps: steps) { y, _ in
                [y[1], -g / L * sin(y[0]) - b * y[1]]
            }
            let smallAngle = 2 * Double.pi * (L / g).squareRoot()
            return Result(xLabel: "t (s)", yLabel: "θ (deg)", points: r.map { (x: $0.t, y: $0.y[0] * 180 / Double.pi) },
                          summary: ["Small-angle period = \(ExpressionEvaluator.format(smallAngle)) s (large amplitudes are slower; captured by the nonlinear model)",
                                    "Final angle = \(ExpressionEvaluator.format((r.last?.y[0] ?? 0) * 180 / Double.pi))°"])
        }
    }
}
