import SwiftUI
import SceneKit
import Charts
import JarvisKit

struct StudioView: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        NavigationStack {
            List {
                Section {
                    JHeader(title: "Engineering Studio", subtitle: "Parameters, verified equations, component inventories, parametric geometry, simulations and versioned designs. Every export states its validation status.")
                    NavigationLink { SimulationView() } label: { Label("Numerical simulations (RK4)", systemImage: "waveform.path.ecg") }
                    NavigationLink { SkillListView() } label: { Label("Engineering calculators (skills)", systemImage: "function") }
                }
                Section("Designs") {
                    ForEach(app.designs) { d in
                        NavigationLink { DesignDetailView(designID: d.id) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(d.name)
                                HStack { Badge(text: d.status.rawValue.uppercased(), color: d.status == .validated ? JTheme.good : (d.status == .simulated ? JTheme.cyan : .orange))
                                    Badge(text: "v\(d.version)"); Text("\(d.components.count) parts · \(d.primitives.count) solids").font(.caption2).foregroundStyle(JTheme.dim) }
                            }
                        }
                    }
                    .onDelete { idx in idx.map { app.designs[$0] }.forEach { app.delete($0, from: "designs") } }
                    Button { app.save(EngineeringDesign(name: "Design \(app.designs.count + 1)")) } label: { Label("New design", systemImage: "plus") }
                }
            }
            .jList()
            .navigationTitle("Engineering Studio")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct DesignDetailView: View {
    let designID: UUID
    @EnvironmentObject var app: AppState
    @State private var tab = 0
    @State private var snapshotNote = ""
    @State private var compareWith: UUID?
    private var design: EngineeringDesign? { app.designs.first { $0.id == designID } }
    private func update(_ f: (inout EngineeringDesign) -> Void) { guard var d = design else { return }; f(&d); app.save(d) }

    var body: some View {
        if let d = design {
            List {
                Section {
                    TextField("Name", text: Binding(get: { d.name }, set: { v in update { $0.name = v } })).font(.headline)
                    Picker("Validation status", selection: Binding(get: { d.status }, set: { v in update { $0.status = v } })) {
                        ForEach(ValidationStatus.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    if d.status == .validated {
                        Text("Mark as experimentally validated only when real experimental observations support the design.").font(.caption2).foregroundStyle(.orange)
                    }
                    Picker("", selection: $tab) {
                        Text("Params").tag(0); Text("Parts").tag(1); Text("Geometry").tag(2); Text("Versions").tag(3)
                    }.pickerStyle(.segmented)
                }
                switch tab {
                case 0: parameters(d)
                case 1: components(d)
                case 2: geometry(d)
                default: versions(d)
                }
            }
            .jList()
            .navigationTitle("Design v\(d.version)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem { ExportMenu(items: exports(d)) } }
        }
    }

    @ViewBuilder private func parameters(_ d: EngineeringDesign) -> some View {
        Section("Parameters") {
            ForEach(d.parameters) { p in
                HStack {
                    TextField("name", text: Binding(get: { p.name }, set: { v in update { x in if let i = x.parameters.firstIndex(where: { $0.id == p.id }) { x.parameters[i].name = v } } }))
                    NumberField(label: "value", value: p.value) { n in
                        guard let n else { return }
                        update { x in if let i = x.parameters.firstIndex(where: { $0.id == p.id }) { x.parameters[i].value = n } }
                    }
                    TextField("unit", text: Binding(get: { p.unit }, set: { v in update { x in if let i = x.parameters.firstIndex(where: { $0.id == p.id }) { x.parameters[i].unit = v } } })).frame(width: 50)
                }.font(.callout)
            }
            .onDelete { idx in update { $0.parameters.remove(atOffsets: idx) } }
            Button("Add parameter") { update { $0.parameters.append(DesignParameter(name: "p\($0.parameters.count + 1)", value: 1)) } }
        }
        Section("Equations (evaluated offline, in order)") {
            ForEach(d.evaluateEquations(), id: \.0.id) { pair in
                let e = pair.0
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        TextField("label", text: Binding(get: { e.label }, set: { v in update { x in if let i = x.equations.firstIndex(where: { $0.id == e.id }) { x.equations[i].label = v } } }))
                            .font(.callout.bold())
                        Spacer()
                        switch pair.1 {
                        case .success(let v): Text("= \(ExpressionEvaluator.format(v, significant: 8)) \(e.unit)").font(.system(.callout, design: .monospaced)).foregroundStyle(JTheme.good)
                        case .failure(let err): Text("\(String(describing: err))").font(.caption2).foregroundStyle(.red)
                        }
                    }
                    TextField("expression", text: Binding(get: { e.expression }, set: { v in update { x in if let i = x.equations.firstIndex(where: { $0.id == e.id }) { x.equations[i].expression = v } } }))
                        .font(.system(.caption, design: .monospaced)).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
            }
            .onDelete { idx in update { $0.equations.remove(atOffsets: idx) } }
            Button("Add equation") { update { $0.equations.append(DesignEquation(label: "result\($0.equations.count + 1)", expression: "1 + 1")) } }
            Text("Variables: parameter names, earlier equation labels, total_cost, total_mass, total_power, and constants (c, G, h, g0 …).").font(.caption2).foregroundStyle(JTheme.dim)
        }
        Section("Engineering notes") {
            NotesEditor(text: Binding(get: { d.notes }, set: { v in update { $0.notes = v } }), placeholder: "Notes…", minHeight: 100)
        }
    }

    @ViewBuilder private func components(_ d: EngineeringDesign) -> some View {
        Section("Totals") {
            HStack { Text("Cost"); Spacer(); Text(String(format: "%.2f", d.totalCost)) }
            HStack { Text("Mass"); Spacer(); Text(String(format: "%.3f kg", d.totalMass)) }
            HStack { Text("Power"); Spacer(); Text(String(format: "%.2f W", d.totalPower)) }
        }
        Section("Component inventory") {
            ForEach(d.components) { c in
                DisclosureGroup(c.name.isEmpty ? "Component" : "\(ExpressionEvaluator.format(c.quantity))× \(c.name)") {
                    componentField("Name", c, \.name)
                    componentNumber("Quantity", c, \.quantity)
                    componentNumber("Unit cost", c, \.unitCost)
                    componentNumber("Mass (kg)", c, \.massKg)
                    componentNumber("Power (W)", c, \.powerW)
                    componentField("Notes", c, \.notes)
                }
            }
            .onDelete { idx in update { $0.components.remove(atOffsets: idx) } }
            Button("Add component") { update { $0.components.append(ComponentItem(name: "New part")) } }
        }
    }

    private func componentField(_ label: String, _ c: ComponentItem, _ kp: WritableKeyPath<ComponentItem, String>) -> some View {
        TextField(label, text: Binding(get: { c[keyPath: kp] }, set: { v in update { x in if let i = x.components.firstIndex(where: { $0.id == c.id }) { x.components[i][keyPath: kp] = v } } }))
    }
    private func componentNumber(_ label: String, _ c: ComponentItem, _ kp: WritableKeyPath<ComponentItem, Double>) -> some View {
        HStack {
            Text(label).font(.caption)
            NumberField(label: label, value: c[keyPath: kp]) { n in
                guard let n else { return }
                update { x in if let i = x.components.firstIndex(where: { $0.id == c.id }) { x.components[i][keyPath: kp] = n } }
            }
        }
    }

    @ViewBuilder private func geometry(_ d: EngineeringDesign) -> some View {
        Section("3D preview (mm)") {
            GeometryPreview(primitives: d.primitives).frame(height: 260).listRowInsets(EdgeInsets())
            Text("Total solid volume: \(ExpressionEvaluator.format(d.primitives.reduce(0) { $0 + $1.volume })) mm³ (overlaps not subtracted)").font(.caption2).foregroundStyle(JTheme.dim)
        }
        Section("Primitives") {
            ForEach(d.primitives) { p in
                DisclosureGroup("\(p.kind.rawValue): \(p.name)") {
                    TextField("Name", text: primBinding(p, \.name))
                    Picker("Kind", selection: primBinding(p, \.kind)) { ForEach(PrimitiveKind.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    ForEach(0..<3, id: \.self) { k in
                        let label = p.kind.dimensionLabels[k]
                        if label != "—" { primNumber(label, p, [\Primitive.a, \Primitive.b, \Primitive.c][k]) }
                    }
                    primNumber("Position X", p, \Primitive.position.x)
                    primNumber("Position Y", p, \Primitive.position.y)
                    primNumber("Position Z", p, \Primitive.position.z)
                }
            }
            .onDelete { idx in update { $0.primitives.remove(atOffsets: idx) } }
            Menu("Add primitive") {
                ForEach(PrimitiveKind.allCases, id: \.self) { k in
                    Button(k.rawValue) { update { $0.primitives.append(Primitive(name: k.rawValue, kind: k, a: 20, b: 20, c: 20)) } }
                }
            }
        }
        Section("Block diagram") {
            BlockDiagram(blocks: d.components.map(\.name)).frame(height: CGFloat(max(1, (d.components.count + 2) / 3)) * 70 + 20)
        }
    }

    private func primBinding<T>(_ p: Primitive, _ kp: WritableKeyPath<Primitive, T>) -> Binding<T> {
        Binding(get: { (design?.primitives.first { $0.id == p.id } ?? p)[keyPath: kp] },
                set: { v in update { x in if let i = x.primitives.firstIndex(where: { $0.id == p.id }) { x.primitives[i][keyPath: kp] = v } } })
    }
    private func primNumber(_ label: String, _ p: Primitive, _ kp: WritableKeyPath<Primitive, Double>) -> some View {
        HStack {
            Text(label).font(.caption)
            NumberField(label: label, value: p[keyPath: kp]) { n in
                guard let n else { return }
                update { x in if let i = x.primitives.firstIndex(where: { $0.id == p.id }) { x.primitives[i][keyPath: kp] = n } }
            }
        }
    }

    @ViewBuilder private func versions(_ d: EngineeringDesign) -> some View {
        Section("Save version") {
            TextField("What changed?", text: $snapshotNote)
            Button("Save v\(d.version) snapshot") { update { $0.snapshot(note: snapshotNote) }; snapshotNote = "" }
        }
        Section("History") {
            ForEach(d.snapshots.reversed()) { s in
                VStack(alignment: .leading, spacing: 3) {
                    HStack { Text("v\(s.version)").font(.callout.bold()); Badge(text: s.status.rawValue.uppercased()); Spacer(); Text(s.date.formatted(date: .abbreviated, time: .shortened)).font(.caption2) }
                    if !s.note.isEmpty { Text(s.note).font(.caption) }
                    Text(Self.compare(s, d)).font(.caption2).foregroundStyle(JTheme.dim)
                    Button("Restore this version") {
                        update { x in
                            x.snapshot(note: "Auto-backup before restoring v\(s.version)")
                            x.components = s.components; x.parameters = s.parameters; x.equations = s.equations; x.primitives = s.primitives; x.status = s.status
                        }
                    }.font(.caption)
                }
            }
        }
    }

    static func compare(_ s: DesignSnapshot, _ d: EngineeringDesign) -> String {
        var old = EngineeringDesign(name: "")
        old.components = s.components; old.parameters = s.parameters; old.equations = s.equations
        let dc = d.totalCost - old.totalCost, dm = d.totalMass - old.totalMass, dp = d.totalPower - old.totalPower
        return String(format: "vs current: cost %+.2f, mass %+.3f kg, power %+.2f W, parts %+ld, solids %+ld",
                      dc, dm, dp, d.components.count - s.components.count, d.primitives.count - s.primitives.count)
    }

    private func exports(_ d: EngineeringDesign) -> [(String, () -> URL?)] {
        let base = Exporter.safeName(d.name) + "_v\(d.version)"
        let stamp = "Status: \(d.status.rawValue.uppercased())"
        return [
            ("PDF report", { Exporter.pdf(title: "\(d.name) v\(d.version)", body: Self.markdown(d), footer: stamp) }),
            ("Markdown", { Exporter.write(Self.markdown(d), name: base + ".md") }),
            ("JSON", { (try? JSONEncoder().encode(d)).flatMap { Exporter.write($0, name: base + ".json") } }),
            ("CSV inventory", { Exporter.write("# \(stamp)\n" + CSVWriter.write(header: ["name", "quantity", "unit_cost", "mass_kg", "power_w", "notes"],
                                                                                 rows: d.components.map { [$0.name, "\($0.quantity)", "\($0.unitCost)", "\($0.massKg)", "\($0.powerW)", $0.notes] }), name: base + ".csv") }),
            ("SVG diagram", { Exporter.write(DiagramSVG.render(title: d.name, status: d.status.rawValue, blocks: d.components.map(\.name)), name: base + ".svg") }),
            ("STL geometry", { Exporter.write(MeshBuilder.stl(name: "\(d.name) \(stamp)", primitives: d.primitives), name: base + ".stl") }),
            ("OBJ geometry", { Exporter.write("# \(stamp)\n" + MeshBuilder.obj(name: d.name, primitives: d.primitives), name: base + ".obj") })
        ]
    }

    static func markdown(_ d: EngineeringDesign) -> String {
        var s = "# \(d.name) — v\(d.version)\n\n**Validation status: \(d.status.rawValue.uppercased())**\n\n\(d.notes)\n\n## Parameters\n\n"
        s += d.parameters.map { "- \($0.name) = \(ExpressionEvaluator.format($0.value, significant: 10)) \($0.unit)" }.joined(separator: "\n") + "\n\n## Equations\n\n"
        for (e, r) in d.evaluateEquations() {
            switch r {
            case .success(let v): s += "- \(e.label) = \(e.expression) = \(ExpressionEvaluator.format(v, significant: 8)) \(e.unit)\n"
            case .failure(let err): s += "- \(e.label) = \(e.expression) → error: \(err)\n"
            }
        }
        s += "\n## Components\n\n| Part | Qty | Unit cost | Mass (kg) | Power (W) |\n|---|---|---|---|---|\n"
        s += d.components.map { "| \($0.name) | \(ExpressionEvaluator.format($0.quantity)) | \($0.unitCost) | \($0.massKg) | \($0.powerW) |" }.joined(separator: "\n")
        s += String(format: "\n\nTotals: cost %.2f, mass %.3f kg, power %.2f W\n\n## Geometry\n\n", d.totalCost, d.totalMass, d.totalPower)
        s += d.primitives.map { "- \($0.kind.rawValue) ‘\($0.name)’: \($0.a)×\($0.b)×\($0.c) mm at (\($0.position.x), \($0.position.y), \($0.position.z))" }.joined(separator: "\n") + "\n"
        return s
    }
}

/// SceneKit preview built from the same mesh data used for STL/OBJ export.
struct GeometryPreview: UIViewRepresentable {
    let primitives: [Primitive]
    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.backgroundColor = UIColor(red: 0.01, green: 0.03, blue: 0.07, alpha: 1)
        v.allowsCameraControl = true
        v.autoenablesDefaultLighting = true
        v.antialiasingMode = .multisampling4X
        v.scene = scene()
        return v
    }
    func updateUIView(_ v: SCNView, context: Context) { v.scene = scene() }

    private func scene() -> SCNScene {
        let scene = SCNScene()
        for p in primitives {
            let tris = MeshBuilder.mesh(p, segments: 24)
            var verts: [SCNVector3] = []
            var normals: [SCNVector3] = []
            for t in tris {
                let n = (t.b - t.a).cross(t.c - t.a).normalized
                for v in [t.a, t.b, t.c] {
                    verts.append(SCNVector3(Float(v.x), Float(v.y), Float(v.z)))
                    normals.append(SCNVector3(Float(n.x), Float(n.y), Float(n.z)))
                }
            }
            let indices: [Int32] = (0..<Int32(verts.count)).map { $0 }
            let geo = SCNGeometry(sources: [SCNGeometrySource(vertices: verts), SCNGeometrySource(normals: normals)],
                                  elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
            let m = SCNMaterial()
            m.diffuse.contents = UIColor(red: 0.31, green: 0.85, blue: 1.0, alpha: 0.85)
            m.isDoubleSided = true
            m.lightingModel = .physicallyBased
            geo.materials = [m]
            scene.rootNode.addChildNode(SCNNode(geometry: geo))
        }
        let grid = SCNNode(geometry: SCNFloor())
        grid.position = SCNVector3(0, -80, 0)
        grid.geometry?.firstMaterial?.diffuse.contents = UIColor(white: 0.08, alpha: 1)
        scene.rootNode.addChildNode(grid)
        return scene
    }
}

struct BlockDiagram: View {
    let blocks: [String]
    var body: some View {
        GeometryReader { geo in
            let perRow = 3
            let w = (geo.size.width - 40) / CGFloat(perRow)
            ZStack(alignment: .topLeading) {
                Path { path in
                    for i in 0..<max(0, blocks.count - 1) {
                        path.move(to: center(i, w)); path.addLine(to: center(i + 1, w))
                    }
                }.stroke(JTheme.cyan.opacity(0.7), lineWidth: 1.5)
                ForEach(blocks.indices, id: \.self) { i in
                    Text(blocks[i]).font(.caption2).multilineTextAlignment(.center).lineLimit(2)
                        .frame(width: w - 10, height: 44)
                        .background(RoundedRectangle(cornerRadius: 8).fill(JTheme.panel))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(JTheme.cyan))
                        .position(center(i, w))
                }
            }
        }
    }
    private func center(_ i: Int, _ w: CGFloat) -> CGPoint {
        CGPoint(x: 20 + w * (CGFloat(i % 3) + 0.5), y: 35 + CGFloat(i / 3) * 70)
    }
}

struct SimulationView: View {
    @State private var model: SimulationModel = .springMassDamper
    @State private var values: [String: String] = [:]
    @State private var result: SimulationModel.Result?
    var body: some View {
        List {
            Section {
                Picker("Model", selection: $model) { ForEach(SimulationModel.allCases) { Text($0.rawValue).tag($0) } }
                    .onChange(of: model) { _, _ in values = [:]; result = nil }
                ForEach(model.parameters) { p in
                    HStack {
                        Text(p.label).font(.callout)
                        Spacer()
                        TextField(ExpressionEvaluator.format(p.defaultValue), text: Binding(get: { values[p.key] ?? "" }, set: { values[p.key] = $0 }))
                            .multilineTextAlignment(.trailing).keyboardType(.numbersAndPunctuation).frame(maxWidth: 110)
                        Text(p.unit).font(.caption2).foregroundStyle(JTheme.dim).frame(width: 50, alignment: .leading)
                    }
                }
                Button("Run simulation") {
                    var params: [String: Double] = [:]
                    for p in model.parameters { params[p.key] = (try? ExpressionEvaluator.evaluate(values[p.key] ?? "")) ?? p.defaultValue }
                    result = model.run(params)
                }.buttonStyle(.borderedProminent)
            }
            if let r = result {
                Section("Simulated result — numerical integration of the model equations (not experimental data)") {
                    Chart {
                        ForEach(Array(r.points.enumerated()).filter { $0.offset % max(1, r.points.count / 400) == 0 }, id: \.offset) { item in
                            LineMark(x: .value(r.xLabel, item.element.x), y: .value(r.yLabel, item.element.y))
                                .foregroundStyle(JTheme.cyan)
                        }
                    }
                    .chartXAxisLabel(r.xLabel).chartYAxisLabel(r.yLabel)
                    .frame(height: 240)
                    ForEach(r.summary, id: \.self) { Text($0).font(.caption) }
                }
            }
        }
        .jList()
        .navigationTitle("Simulations")
    }
}
