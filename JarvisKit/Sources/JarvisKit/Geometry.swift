import Foundation

public struct Vec3: Codable, Equatable, Sendable {
    public var x: Double, y: Double, z: Double
    public init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
    public static func + (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x + b.x, a.y + b.y, a.z + b.z) }
    public static func - (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x - b.x, a.y - b.y, a.z - b.z) }
    public func cross(_ o: Vec3) -> Vec3 { Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x) }
    public var length: Double { (x * x + y * y + z * z).squareRoot() }
    public var normalized: Vec3 { let l = length; return l > 0 ? Vec3(x / l, y / l, z / l) : self }
}

public enum PrimitiveKind: String, Codable, CaseIterable, Sendable {
    case box = "Box", cylinder = "Cylinder", sphere = "Sphere", torus = "Torus", cone = "Cone"

    /// Dimension labels: a, b, c meaning depends on the kind.
    public var dimensionLabels: [String] {
        switch self {
        case .box: return ["Width (X)", "Height (Y)", "Depth (Z)"]
        case .cylinder: return ["Radius", "Height", "—"]
        case .sphere: return ["Radius", "—", "—"]
        case .torus: return ["Major radius", "Minor radius", "—"]
        case .cone: return ["Base radius", "Height", "—"]
        }
    }
}

/// A parametric solid primitive placed in a design (units: millimetres).
public struct Primitive: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: PrimitiveKind
    public var a: Double
    public var b: Double
    public var c: Double
    public var position: Vec3

    public init(id: UUID = UUID(), name: String, kind: PrimitiveKind, a: Double, b: Double = 0, c: Double = 0, position: Vec3 = Vec3(0, 0, 0)) {
        self.id = id; self.name = name; self.kind = kind; self.a = a; self.b = b; self.c = c; self.position = position
    }

    public var volume: Double {
        switch kind {
        case .box: return a * b * c
        case .cylinder: return Double.pi * a * a * b
        case .sphere: return 4.0 / 3.0 * Double.pi * a * a * a
        case .torus: return 2 * Double.pi * Double.pi * a * b * b
        case .cone: return Double.pi * a * a * b / 3
        }
    }
}

public struct Triangle: Sendable { public var a: Vec3, b: Vec3, c: Vec3 }

public enum MeshBuilder {
    public static func mesh(_ p: Primitive, segments: Int = 32) -> [Triangle] {
        let o = p.position
        var tris: [Triangle] = []
        func quad(_ v0: Vec3, _ v1: Vec3, _ v2: Vec3, _ v3: Vec3) {
            tris.append(Triangle(a: v0, b: v1, c: v2)); tris.append(Triangle(a: v0, b: v2, c: v3))
        }
        let n = max(8, segments)
        switch p.kind {
        case .box:
            let hx = p.a / 2, hy = p.b / 2, hz = p.c / 2
            let v = [Vec3(-hx, -hy, -hz), Vec3(hx, -hy, -hz), Vec3(hx, hy, -hz), Vec3(-hx, hy, -hz),
                     Vec3(-hx, -hy, hz), Vec3(hx, -hy, hz), Vec3(hx, hy, hz), Vec3(-hx, hy, hz)].map { $0 + o }
            quad(v[0], v[3], v[2], v[1]); quad(v[4], v[5], v[6], v[7])
            quad(v[0], v[1], v[5], v[4]); quad(v[2], v[3], v[7], v[6])
            quad(v[1], v[2], v[6], v[5]); quad(v[0], v[4], v[7], v[3])
        case .cylinder, .cone:
            let r = p.a, h = p.b
            let topR = p.kind == .cone ? 0 : r
            let bottomC = Vec3(0, -h / 2, 0) + o, topC = Vec3(0, h / 2, 0) + o
            for i in 0..<n {
                let t0 = 2 * Double.pi * Double(i) / Double(n), t1 = 2 * Double.pi * Double(i + 1) / Double(n)
                let b0 = Vec3(r * cos(t0), -h / 2, r * sin(t0)) + o, b1 = Vec3(r * cos(t1), -h / 2, r * sin(t1)) + o
                let u0 = Vec3(topR * cos(t0), h / 2, topR * sin(t0)) + o, u1 = Vec3(topR * cos(t1), h / 2, topR * sin(t1)) + o
                tris.append(Triangle(a: bottomC, b: b0, c: b1))
                if topR > 0 {
                    tris.append(Triangle(a: topC, b: u1, c: u0))
                    quad(b0, u0, u1, b1)
                } else {
                    tris.append(Triangle(a: b0, b: topC, c: b1))
                }
            }
        case .sphere:
            let r = p.a, rings = n / 2
            for i in 0..<rings {
                let p0 = Double.pi * Double(i) / Double(rings), p1 = Double.pi * Double(i + 1) / Double(rings)
                for j in 0..<n {
                    let t0 = 2 * Double.pi * Double(j) / Double(n), t1 = 2 * Double.pi * Double(j + 1) / Double(n)
                    func pt(_ ph: Double, _ th: Double) -> Vec3 { Vec3(r * sin(ph) * cos(th), r * cos(ph), r * sin(ph) * sin(th)) + o }
                    quad(pt(p0, t0), pt(p0, t1), pt(p1, t1), pt(p1, t0))
                }
            }
        case .torus:
            let R = p.a, r = p.b
            for i in 0..<n {
                let u0 = 2 * Double.pi * Double(i) / Double(n), u1 = 2 * Double.pi * Double(i + 1) / Double(n)
                for j in 0..<(n / 2) {
                    let v0 = 2 * Double.pi * Double(j) / Double(n / 2), v1 = 2 * Double.pi * Double(j + 1) / Double(n / 2)
                    func pt(_ u: Double, _ v: Double) -> Vec3 { Vec3((R + r * cos(v)) * cos(u), r * sin(v), (R + r * cos(v)) * sin(u)) + o }
                    quad(pt(u0, v0), pt(u1, v0), pt(u1, v1), pt(u0, v1))
                }
            }
        }
        return tris
    }

    public static func stl(name: String, primitives: [Primitive]) -> String {
        var s = "solid \(name.replacingOccurrences(of: " ", with: "_"))\n"
        for p in primitives {
            for t in mesh(p) {
                let nrm = (t.b - t.a).cross(t.c - t.a).normalized
                s += "  facet normal \(f(nrm.x)) \(f(nrm.y)) \(f(nrm.z))\n    outer loop\n"
                for v in [t.a, t.b, t.c] { s += "      vertex \(f(v.x)) \(f(v.y)) \(f(v.z))\n" }
                s += "    endloop\n  endfacet\n"
            }
        }
        return s + "endsolid \(name.replacingOccurrences(of: " ", with: "_"))\n"
    }

    public static func obj(name: String, primitives: [Primitive]) -> String {
        var s = "# J.A.R.V.I.S. Engineering Studio export: \(name)\n# units: millimetres\n"
        var index = 1
        for p in primitives {
            s += "o \(p.name.replacingOccurrences(of: " ", with: "_"))\n"
            for t in mesh(p) {
                for v in [t.a, t.b, t.c] { s += "v \(f(v.x)) \(f(v.y)) \(f(v.z))\n" }
                s += "f \(index) \(index + 1) \(index + 2)\n"
                index += 3
            }
        }
        return s
    }

    static func f(_ v: Double) -> String { String(format: "%.5f", v) }
}

/// SVG block diagram of components (left-to-right flow in rows).
public enum DiagramSVG {
    public static func render(title: String, status: String, blocks: [String], width: Int = 900) -> String {
        let perRow = 4
        let bw = 180, bh = 70, gx = 40, gy = 50, top = 90
        let rows = max(1, (blocks.count + perRow - 1) / perRow)
        let height = top + rows * (bh + gy) + 40
        var s = """
        <svg xmlns="http://www.w3.org/2000/svg" width="\(width)" height="\(height)" viewBox="0 0 \(width) \(height)">
        <rect width="100%" height="100%" fill="#03070d"/>
        <text x="20" y="36" fill="#4fd8ff" font-family="Helvetica" font-size="22" font-weight="bold">\(esc(title))</text>
        <text x="20" y="62" fill="#9fb7c9" font-family="Helvetica" font-size="13">Status: \(esc(status)) — generated by J.A.R.V.I.S. Engineering Studio</text>
        <defs><marker id="arr" markerWidth="10" markerHeight="10" refX="9" refY="3" orient="auto"><path d="M0,0 L9,3 L0,6 z" fill="#4fd8ff"/></marker></defs>

        """
        var centers: [(Int, Int)] = []
        for (i, b) in blocks.enumerated() {
            let r = i / perRow, c = i % perRow
            let x = 20 + c * (bw + gx), y = top + r * (bh + gy)
            centers.append((x, y))
            s += "<rect x=\"\(x)\" y=\"\(y)\" width=\"\(bw)\" height=\"\(bh)\" rx=\"10\" fill=\"#071a2b\" stroke=\"#4fd8ff\" stroke-width=\"2\"/>\n"
            s += "<text x=\"\(x + bw / 2)\" y=\"\(y + bh / 2 + 5)\" fill=\"#e6f7ff\" font-family=\"Helvetica\" font-size=\"14\" text-anchor=\"middle\">\(esc(String(b.prefix(24))))</text>\n"
        }
        for i in 0..<max(0, centers.count - 1) {
            let (x0, y0) = centers[i], (x1, y1) = centers[i + 1]
            if y0 == y1 {
                s += "<line x1=\"\(x0 + bw)\" y1=\"\(y0 + bh / 2)\" x2=\"\(x1 - 2)\" y2=\"\(y1 + bh / 2)\" stroke=\"#4fd8ff\" stroke-width=\"2\" marker-end=\"url(#arr)\"/>\n"
            } else {
                s += "<path d=\"M\(x0 + bw / 2),\(y0 + bh) L\(x0 + bw / 2),\(y0 + bh + gy / 2) L\(x1 + bw / 2),\(y0 + bh + gy / 2) L\(x1 + bw / 2),\(y1 - 2)\" fill=\"none\" stroke=\"#4fd8ff\" stroke-width=\"2\" marker-end=\"url(#arr)\"/>\n"
            }
        }
        return s + "</svg>\n"
    }

    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
}

public enum CSVWriter {
    public static func write(header: [String], rows: [[String]]) -> String {
        ([header] + rows).map { $0.map(escape).joined(separator: ",") }.joined(separator: "\n") + "\n"
    }
    static func escape(_ s: String) -> String {
        s.contains(",") || s.contains("\"") || s.contains("\n") ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
    }

    /// Simple CSV parser (RFC 4180 quoting).
    public static func parse(_ text: String) -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field = ""
        var inQuotes = false
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" { field.append("\""); i += 1 }
                    else { inQuotes = false }
                } else { field.append(c) }
            } else {
                switch c {
                case "\"": inQuotes = true
                case ",": row.append(field); field = ""
                case "\n", "\r\n": row.append(field); field = ""; rows.append(row); row = []
                case "\r": break
                default: field.append(c)
                }
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows
    }
}
