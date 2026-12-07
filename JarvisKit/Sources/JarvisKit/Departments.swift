import Foundation

public enum DepartmentDivision: String, CaseIterable, Codable, Sendable {
    case fundamental = "Fundamental Sciences"
    case engineering = "Engineering and Technology"
    case biological = "Biological and Environmental Sciences"
    case computing = "Artificial Intelligence and Computing"
    case civilization = "Human Civilization and Creative Intelligence"
    case discovery = "Advanced Discovery Departments"
}

/// A specialist configuration. Departments share one local inference engine and
/// differ by instructions, knowledge scope and tools.
public struct Department: Identifiable, Hashable, Codable, Sendable {
    public let id: Int
    public let name: String
    public let division: DepartmentDivision
    public let focus: String
    public let keywords: [String]
    public let tools: [String]

    public var code: String { String(format: "DEPT-%02ld", id) }

    /// The specialist system instructions given to the shared language model.
    public var instructions: String {
        """
        You are the \(name) department (\(code)) of J.A.R.V.I.S., a local research assistant.
        Specialty: \(focus)
        Rules: Separate established science, mathematical hypotheses, disputed claims and unsupported speculation, and label each.
        Never invent experimental results, citations, or completed inventions. If you are unsure, say so and state what evidence would settle it.
        Write any numerical calculation as [[calc: expression]] using plain math (e.g. [[calc: 2*G*5.97e24/c^2]]) so it can be verified offline.
        Available tools: \(tools.joined(separator: ", ")).
        End with a one-line confidence assessment (LOW / MEDIUM / HIGH) and why.
        """
    }

    public static func == (a: Department, b: Department) -> Bool { a.id == b.id }
    public func hash(into h: inout Hasher) { h.combine(id) }
}

public enum DepartmentCatalog {
    static let calc = "offline calculator"
    static let lib = "research library retrieval"
    static let sim = "numerical simulation (RK4)"
    static let skills = "engineering skills"
    static let geo = "parametric geometry"

    private static func d(_ id: Int, _ name: String, _ div: DepartmentDivision, _ focus: String, _ kw: String, _ tools: [String]? = nil) -> Department {
        Department(id: id, name: name, division: div, focus: focus,
                   keywords: kw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() },
                   tools: tools ?? [calc, lib])
    }

    public static let all: [Department] = [
        // Fundamental Sciences
        d(1, "General Artificial Intelligence", .fundamental, "general reasoning, planning, task decomposition and cross-domain synthesis.", "plan, general, explain, help, idea, summarize, think, reason, question"),
        d(2, "Mathematics", .fundamental, "pure and applied mathematics, proofs, algebra, calculus, statistics and numerical methods.", "math, equation, proof, calculus, algebra, integral, derivative, statistics, probability, geometry, topology, number", [calc, lib, sim]),
        d(3, "Theoretical Physics", .fundamental, "theoretical frameworks, general relativity, field theory and first-principles modelling.", "physics, relativity, einstein, field, theory, gravity, spacetime, lagrangian, symmetry, universe", [calc, lib, skills]),
        d(4, "Applied Physics", .fundamental, "translating physical principles into devices, measurement and practical systems.", "applied physics, device, measurement, force, motion, energy, momentum, mechanics, wave", [calc, lib, sim, skills]),
        d(5, "Quantum Physics", .fundamental, "quantum mechanics, entanglement, tunnelling, decoherence and quantum field effects.", "quantum, entanglement, superposition, tunneling, tunnelling, wavefunction, decoherence, casimir, vacuum"),
        d(6, "Quantum Computing", .fundamental, "qubits, quantum algorithms, error correction and quantum hardware platforms.", "qubit, quantum computer, quantum computing, quantum algorithm, error correction, shor, grover"),
        d(7, "Particle Physics", .fundamental, "the Standard Model, colliders, particle detection and beyond-Standard-Model searches.", "particle, quark, boson, collider, lhc, neutrino, standard model, dark matter, antimatter"),
        d(8, "Astrophysics", .fundamental, "stars, black holes, compact objects, orbital mechanics and observational astronomy.", "star, black hole, galaxy, orbit, planet, neutron star, astrophysics, telescope, solar", [calc, lib, skills]),
        d(9, "Cosmology", .fundamental, "the origin, structure and evolution of the universe, inflation and multiverse hypotheses.", "cosmology, big bang, inflation, multiverse, universe, dark energy, expansion, pocket universe, baby universe"),
        d(10, "Space-Time Research", .fundamental, "spacetime geometry, wormholes, metric engineering, causality and time dilation.", "spacetime, space-time, wormhole, portal, warp, metric, causality, time, dimension, geometry, pocket universe, closed timelike", [calc, lib, skills]),
        d(11, "Thermodynamics", .fundamental, "energy, entropy, heat transfer and the limits they impose on machines and processes.", "heat, entropy, thermodynamics, temperature, efficiency, engine, cooling, thermal", [calc, lib, skills, sim]),
        d(12, "Electromagnetism", .fundamental, "electric and magnetic fields, Maxwell's equations, induction and radiation.", "electromagnetic, magnetic, electric field, maxwell, induction, coil, antenna, field"),
        d(13, "Optics and Photonics", .fundamental, "light, lasers, optical materials, holography and photonic devices.", "light, laser, optics, photon, lens, hologram, holographic, photonics, display, mirror", [calc, lib, skills]),
        d(14, "General Chemistry", .fundamental, "chemical reactions, bonding, stoichiometry and chemical safety.", "chemistry, chemical, reaction, molecule, compound, acid, bond, element, catalyst"),
        d(15, "Materials Chemistry", .fundamental, "chemical design of materials, polymers, ceramics and composites.", "polymer, ceramic, composite, material chemistry, synthesis, crystal, alloy"),
        d(16, "Computational Science", .fundamental, "numerical modelling, simulation methods, uncertainty and verification of computations.", "simulation, numerical, model, compute, computational, finite element, solver, monte carlo", [calc, lib, sim]),
        // Engineering and Technology
        d(17, "Mechanical Engineering", .engineering, "machines, mechanisms, stress analysis, fluid systems and mechanical design.", "mechanical, machine, gear, stress, beam, pressure, fluid, mechanism, hydraulic, motor", [calc, lib, skills, sim, geo]),
        d(18, "Electrical Engineering", .engineering, "power systems, circuits, motors and electrical safety.", "electrical, circuit, voltage, current, power, motor, grid, resistor, wire", [calc, lib, skills, sim]),
        d(19, "Electronic Engineering", .engineering, "analog and digital electronics, PCBs, microcontrollers and signal processing.", "electronic, pcb, microcontroller, transistor, signal, chip, arduino, sensor circuit", [calc, lib, skills]),
        d(20, "Computer Engineering", .engineering, "computer architecture, embedded systems and hardware/software co-design.", "computer, processor, embedded, hardware, fpga, architecture, memory"),
        d(21, "Software Engineering", .engineering, "software design, programming, testing and maintainable code.", "code, software, program, app, swift, python, bug, api, function, write code", [calc, lib]),
        d(22, "Civil Engineering", .engineering, "infrastructure, foundations, water systems and construction.", "civil, bridge, road, foundation, concrete, construction, infrastructure, dam", [calc, lib, skills]),
        d(23, "Structural Engineering", .engineering, "load paths, structural analysis and safety factors.", "structure, structural, load, beam, column, truss, frame, building", [calc, lib, skills, geo]),
        d(24, "Aerospace Engineering", .engineering, "aircraft, spacecraft, propulsion, orbital mechanics and flight dynamics.", "aerospace, rocket, aircraft, spacecraft, propulsion, orbit, thrust, flight, satellite", [calc, lib, skills, sim]),
        d(25, "Automotive Engineering", .engineering, "vehicles, powertrains, EV systems and vehicle dynamics.", "car, vehicle, automotive, ev, engine, drivetrain, tire"),
        d(26, "Robotics Engineering", .engineering, "robot kinematics, control, actuation and autonomy.", "robot, robotics, actuator, kinematics, servo, manipulator, drone, autonomous"),
        d(27, "Mechatronics", .engineering, "integration of mechanics, electronics and control software.", "mechatronics, control system, feedback, pid, servo, embedded control", [calc, lib, sim]),
        d(28, "Materials Engineering", .engineering, "material selection, properties, failure analysis and processing.", "material, strength, alloy, metamaterial, graphene, carbon, fatigue, steel, exotic matter", [calc, lib, skills]),
        d(29, "Nanotechnology Research", .engineering, "nanoscale materials, fabrication and devices.", "nano, nanotechnology, nanoscale, nanotube, molecular machine"),
        d(30, "Industrial Manufacturing", .engineering, "manufacturing processes, cost estimation, tolerances and production.", "manufacture, manufacturing, factory, production, 3d print, cnc, cost, fabrication"),
        d(31, "Energy Engineering", .engineering, "energy generation, conversion, storage and energy budgets.", "energy, power plant, generator, fusion, fission, joule, watt, energy requirement", [calc, lib, skills]),
        d(32, "Renewable Energy", .engineering, "solar, wind, hydro, geothermal and sustainable energy systems.", "solar, wind, renewable, hydro, geothermal, sustainable energy", [calc, lib, skills]),
        d(33, "Battery Technology", .engineering, "electrochemical storage, battery chemistry, capacity and safety.", "battery, lithium, cell, charge, capacitor, supercapacitor, storage", [calc, lib, skills]),
        d(34, "Sensor Engineering", .engineering, "sensing principles, detectors, calibration and measurement uncertainty.", "sensor, detector, measure, detect, calibration, anomaly detection, gravimeter, interferometer"),
        d(35, "Telecommunications", .engineering, "radio, networks, signal propagation and communication links.", "radio, network, communication, wireless, 5g, signal, antenna, telecom"),
        d(36, "Human-Computer Interaction", .engineering, "interfaces, usability, accessibility and human factors.", "interface, ui, ux, usability, user, interaction, accessibility, handheld"),
        // Biological and Environmental Sciences
        d(37, "General Biology", .biological, "living systems, physiology and evolution.", "biology, organism, life, evolution, living, species"),
        d(38, "Genetics Research", .biological, "genes, heredity, genomics and gene editing.", "gene, genetic, dna, genome, crispr, heredity, mutation"),
        d(39, "Molecular Biology", .biological, "molecular mechanisms of life, proteins and nucleic acids.", "protein, molecular, rna, enzyme, molecular biology"),
        d(40, "Cellular Biology", .biological, "cells, organelles and cellular processes.", "cell, cellular, mitochondria, membrane, stem cell"),
        d(41, "Developmental Biology", .biological, "embryonic development, growth and morphogenesis.", "development, embryo, growth, morphogenesis"),
        d(42, "Biotechnology", .biological, "engineered biological systems and bioprocesses.", "biotech, biotechnology, bioreactor, synthetic biology, fermentation"),
        d(43, "Biomedical Engineering", .biological, "medical devices, implants and biomechanics.", "medical device, implant, prosthetic, biomedical, health device"),
        d(44, "Anatomy", .biological, "human and animal body structure.", "anatomy, body, organ, skeleton, muscle"),
        d(45, "Neuroscience", .biological, "the brain, nervous system and cognition.", "brain, neuron, neuroscience, consciousness, cognition, nervous"),
        d(46, "Regenerative Medicine Research", .biological, "tissue repair, stem cells and regeneration research.", "regenerative, tissue, regeneration, stem cell, repair"),
        d(47, "Aging and Longevity Research", .biological, "biology of aging and evidence on lifespan interventions.", "aging, ageing, longevity, lifespan, senescence"),
        d(48, "Zoology", .biological, "animal biology, behaviour and ecology.", "animal, zoology, wildlife, fauna"),
        d(49, "Botany", .biological, "plant biology and plant systems.", "plant, botany, photosynthesis, tree, flora"),
        d(50, "Ecology", .biological, "ecosystems, biodiversity and population dynamics.", "ecosystem, ecology, biodiversity, habitat, food web, biosphere"),
        d(51, "Environmental Science", .biological, "atmosphere, climate, water cycles and environmental impact.", "environment, climate, atmosphere, pollution, water cycle, ocean, weather, earth-like"),
        d(52, "Agriculture and Food Science", .biological, "crop production, soils, food systems and nutrition.", "agriculture, farm, crop, food, soil, nutrition, hydroponic"),
        // AI and Computing
        d(53, "Machine Learning", .computing, "learning algorithms, training, evaluation and data requirements.", "machine learning, ml, training, model, classifier, dataset, regression"),
        d(54, "Deep Learning", .computing, "neural networks, architectures and optimisation.", "neural network, deep learning, transformer, cnn, llm"),
        d(55, "Natural Language Processing", .computing, "language models, text understanding and generation.", "language, nlp, text, translation, chatbot, speech"),
        d(56, "Computer Vision", .computing, "image understanding, recognition and 3D perception.", "vision, image, camera, recognition, detection, 3d scan"),
        d(57, "Autonomous Agents", .computing, "agent architectures, planning and tool use.", "agent, autonomous, planning, multi-agent, orchestration"),
        d(58, "Knowledge Engineering", .computing, "knowledge representation, ontologies and retrieval.", "knowledge, ontology, database, retrieval, rag, knowledge graph"),
        d(59, "Data Science", .computing, "data analysis, statistics and visualisation.", "data, analysis, csv, statistics, chart, dataset, visualization"),
        d(60, "Cybersecurity", .computing, "defensive security, privacy and threat modelling.", "security, privacy, encryption, cyber, threat, password"),
        d(61, "Operating Systems", .computing, "OS design, scheduling, memory and platform constraints.", "operating system, ios, kernel, memory management, scheduler, background"),
        d(62, "AI Model Optimization", .computing, "quantisation, inference performance and on-device AI.", "quantization, gguf, inference, optimize, llama, on-device, performance"),
        d(63, "Simulation Development", .computing, "building and validating simulations.", "simulation, simulate, physics engine, model, digital twin", [calc, lib, sim]),
        d(64, "Algorithm Discovery", .computing, "designing and analysing algorithms and complexity.", "algorithm, complexity, optimization, search, sort, graph"),
        // Human Civilization
        d(65, "Architecture", .civilization, "building design, spaces and habitability.", "architecture, building, house, habitat, design space", [calc, lib, skills, geo]),
        d(66, "Urban Planning", .civilization, "cities, zoning, infrastructure layout and liveability.", "city, urban, town, zoning, settlement, infrastructure planning"),
        d(67, "Geography", .civilization, "physical and human geography, terrain and mapping.", "geography, map, terrain, continent, land, geographic"),
        d(68, "History", .civilization, "historical context and the history of science and technology.", "history, historical, ancient, past, era"),
        d(69, "Archaeology", .civilization, "material evidence of past societies.", "archaeology, artifact, excavation, ruins"),
        d(70, "Psychology", .civilization, "human behaviour, perception and wellbeing.", "psychology, behavior, behaviour, mind, perception, emotion, experience"),
        d(71, "Economics", .civilization, "costs, markets, resource allocation and feasibility economics.", "economics, cost, price, market, budget, funding, economy"),
        d(72, "Law and Regulatory Research", .civilization, "regulation, safety law, patents and compliance.", "law, legal, regulation, patent, compliance, license, liability"),
        d(73, "Film and Television Production", .civilization, "visual storytelling, effects and production.", "film, movie, television, video, vfx, production, scene"),
        d(74, "Product Design", .civilization, "industrial design, ergonomics and product requirements.", "product, design, ergonomic, prototype, handheld, device design", [calc, lib, geo]),
        d(75, "Logistics and Transportation", .civilization, "supply chains, transport and logistics planning.", "logistics, transport, shipping, supply chain, transportation"),
        d(76, "Scientific Literature Research", .civilization, "finding, reading and grading scientific sources.", "literature, paper, citation, research, study, journal, source, evidence"),
        // Advanced Discovery
        d(77, "Experimental Technology Integration", .discovery, "combining existing technologies into new systems and designing safe experiments.", "combine, integrate, experimental, prototype, invention, technology, novel device", [calc, lib, sim, skills, geo]),
        d(78, "Novel Materials Discovery", .discovery, "candidate materials with unusual properties and how to test them.", "novel material, metamaterial, exotic matter, negative energy, superconductor, new material"),
        d(79, "Speculative Physics and Reality Research", .discovery, "rigorous evaluation of speculative physics, clearly separating hypothesis from established theory.", "speculative, hypothetical, reality, portal, pocket universe, dimension, teleport, wormhole, rabbit hole, parallel"),
        d(80, "GENESIS — Autonomous Invention Coordination", .discovery, "coordinating departments, integrating findings into invention plans and next experiments.", "invent, invention, genesis, design, create, build, new technology, coordinate", [calc, lib, sim, skills, geo])
    ]

    public static func department(_ id: Int) -> Department? { all.first { $0.id == id } }

    public static let criticInstructions = """
    You are the Scientific Critic of the J.A.R.V.I.S. Master Intelligence Council.
    Challenge unsupported assumptions, identify contradictions between departments, flag any claim presented as fact without evidence,
    check that speculative ideas are labelled as speculative, and point out calculation or unit errors.
    Do not add new speculative ideas. Be concise and specific. List issues as bullet points.
    """
}

/// Selects relevant departments for an assignment by keyword relevance.
public enum CouncilSelector {
    public static func tokenize(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-")).inverted)
            .filter { $0.count > 1 }
    }

    public static func scores(for assignment: String) -> [(Department, Double)] {
        let lower = " " + assignment.lowercased() + " "
        let words = Set(tokenize(assignment))
        var out: [(Department, Double)] = []
        for dep in DepartmentCatalog.all {
            var s = 0.0
            for kw in dep.keywords where !kw.isEmpty {
                if kw.contains(" ") || kw.contains("-") {
                    if lower.contains(kw) { s += 2.0 }
                } else if words.contains(kw) {
                    s += 1.5
                } else if kw.count >= 5, words.contains(where: { $0.hasPrefix(kw) || ($0.count >= 5 && kw.hasPrefix($0)) }) {
                    s += 0.75
                }
            }
            if lower.contains(dep.name.lowercased()) { s += 3 }
            if s > 0 { out.append((dep, s)) }
        }
        return out.sorted { $0.1 == $1.1 ? $0.0.id < $1.0.id : $0.1 > $1.1 }
    }

    /// Returns `limit` departments. GENESIS coordination (80) is appended for invention-type assignments.
    public static func select(for assignment: String, limit: Int, includeCoordinator: Bool) -> [Department] {
        var picked = scores(for: assignment).map(\.0).filter { $0.id != 80 && $0.id != 1 }
        picked = Array(picked.prefix(max(1, limit)))
        if picked.isEmpty, let general = DepartmentCatalog.department(1) { picked = [general] }
        if includeCoordinator, let g = DepartmentCatalog.department(80) { picked.append(g) }
        return picked
    }
}
