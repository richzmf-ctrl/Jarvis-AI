import Foundation

/// Preinstalled research content for PROJECT GENESIS-001 and WHITE RABBIT MK-I.
/// All status labels reflect the state of mainstream physics; nothing here is claimed as achieved.
public enum GenesisSeeds {

    public static let projectCode = "GENESIS-001"

    public static func earthRebornProject() -> Project {
        var p = Project(code: projectCode, name: "Eternal Pocket Universe — Earth Reborn",
                        objective: "Investigate whether a physically accessible pocket universe could exist, containing an independent Earth-like environment called Earth Reborn. Physical reality research is the priority; a simulation or VR experience is not a substitute for the objective.")
        p.disclaimer = "The physical pocket universe is an UNVERIFIED research objective. No known technology can create or access one, and no breakthrough dates are predicted."
        p.subdivisions = ["WHITE RABBIT — MK-I"]

        let est = ScientificStatus.established, hyp = ScientificStatus.hypothesized, dis = ScientificStatus.disputed, uns = ScientificStatus.unsupported

        p.workspaces = [
            Workspace(title: "Pocket universe hypotheses", purpose: "Catalogue proposals for causally separate regions of spacetime and grade their evidence.", departments: [9, 3, 10, 79], directions: [
                ResearchDirection(title: "Eternal inflation & bubble universes", status: hyp,
                                  summary: "Some inflationary models predict that inflation ends in separate 'bubbles', each a pocket universe. Inflation itself is supported by CMB observations; the multiverse consequence is a model prediction, not an observation.",
                                  obstacles: "No confirmed observational signature (e.g. bubble-collision imprints in the CMB have been searched for without detection). No mechanism for access."),
                ResearchDirection(title: "Baby universes from false-vacuum bubbles (Farhi–Guth–Guven 1990)", status: hyp,
                                  summary: "Calculations in general relativity show a false-vacuum bubble could inflate into a separate spacetime that disconnects from ours, but creating one classically requires an initial singularity; quantum tunnelling routes are speculative.",
                                  obstacles: "Requires extreme energy densities (vacuum-energy scales far beyond any technology), quantum gravity effects are not understood, and the new region would be causally disconnected — inaccessible after formation."),
                ResearchDirection(title: "Landscape / string-theory multiverse", status: dis,
                                  summary: "String theory may admit an enormous number of vacua; whether this implies physically realised separate universes is actively debated.",
                                  obstacles: "Not experimentally testable at present; the existence of stable de Sitter vacua in string theory is itself disputed."),
                ResearchDirection(title: "Engineered, accessible pocket universe containing a habitable Earth", status: uns,
                                  summary: "No theory or experiment supports creating an accessible, stable universe with Earth-like conditions.",
                                  obstacles: "Every known formation route yields causal disconnection; habitability would require an entire stable cosmological environment.")
            ]),
            Workspace(title: "Space-time geometry", purpose: "Ground the project in general relativity and its tested predictions.", departments: [3, 10, 2, 8], directions: [
                ResearchDirection(title: "General relativity (curved spacetime)", status: est,
                                  summary: "Confirmed by perihelion precession, light deflection, gravitational redshift, GPS timing corrections, gravitational waves (LIGO 2015) and black-hole imaging (EHT 2019)."),
                ResearchDirection(title: "Metric engineering (warp/wormhole metrics)", status: hyp,
                                  summary: "Exact solutions such as Alcubierre and Morris–Thorne metrics exist mathematically.",
                                  obstacles: "They require stress-energy that violates classical energy conditions (negative energy density) in amounts with no known source.")
            ]),
            Workspace(title: "Portal mechanism research", purpose: "Evaluate any mechanism that could connect two regions of spacetime.", departments: [10, 5, 79, 3], directions: [
                ResearchDirection(title: "Traversable wormholes (Morris–Thorne 1988)", status: hyp,
                                  summary: "GR permits traversable wormhole geometries if 'exotic matter' with negative energy density holds the throat open.",
                                  obstacles: "Quantum inequalities (Ford–Roman) severely limit the magnitude and duration of negative energy; required amounts for human-scale throats are astronomically large."),
                ResearchDirection(title: "Casimir effect as negative-energy source", status: est,
                                  summary: "The Casimir effect (measured, e.g. Lamoreaux 1997) produces a small negative energy density between plates.",
                                  obstacles: "Magnitudes are tiny (microjoules per square metre at sub-micron gaps); no route to macroscopic wormhole support is known."),
                ResearchDirection(title: "Quantum-gravity wormholes (ER = EPR conjecture)", status: dis,
                                  summary: "Conjectured link between entanglement and wormhole geometry. 2022 'wormhole on a quantum processor' work simulated a toy model; it did not create a spacetime wormhole.",
                                  obstacles: "Conjectural; no physical traversable wormhole implied.")
            ]),
            Workspace(title: "White Rabbit device design", purpose: "Track the WHITE RABBIT MK-I capability breakdown and required breakthroughs.", departments: [77, 74, 31, 34, 80], directions: [
                ResearchDirection(title: "Handheld energy budget vs. spacetime-curvature requirements", status: uns,
                                  summary: "Any measurable spacetime curvature requires planetary-scale mass-energy; handheld devices store ~10^4–10^6 J.",
                                  obstacles: "Gap of many tens of orders of magnitude; see the Mass–Energy and Schwarzschild skills for scale calculations.")
            ]),
            Workspace(title: "Earth-scale environmental planning", purpose: "Specify what an Earth-like environment needs (gravity, star, orbit, magnetosphere).", departments: [51, 50, 8, 67], directions: [
                ResearchDirection(title: "Planetary habitability requirements", status: est,
                                  summary: "Liquid water range, stable energy source, atmosphere retention and radiation shielding are well studied for Earth and exoplanets.")
            ]),
            Workspace(title: "Atmosphere and climate systems", purpose: "Model breathable atmospheres and climate stability.", departments: [51, 11, 14], directions: [
                ResearchDirection(title: "Closed ecological life support (Biosphere 2, BIOS-3, MELiSSA)", status: est,
                                  summary: "Closed habitats have been operated; Biosphere 2 (1991–93) experienced O2 decline and CO2 management problems — real data for design lessons.")
            ]),
            Workspace(title: "Sustainable agriculture", purpose: "Food systems for a closed environment.", departments: [52, 49, 42], directions: [
                ResearchDirection(title: "Controlled-environment agriculture", status: est, summary: "Hydroponics, vertical farming and space-crop experiments (e.g. NASA Veggie on the ISS) are demonstrated.")
            ]),
            Workspace(title: "Water and ocean systems", purpose: "Hydrological cycle and water recycling.", departments: [51, 22], directions: [
                ResearchDirection(title: "Water recovery", status: est, summary: "ISS water recovery systems recycle ~98% of water (2023 milestone).")
            ]),
            Workspace(title: "Independent energy infrastructure", purpose: "Energy supply for a self-contained world.", departments: [31, 32, 33], directions: [
                ResearchDirection(title: "Stellar-equivalent energy source", status: uns,
                                  summary: "An Earth-like biosphere receives ~1.7×10^17 W of sunlight. No engineered source of that scale exists.",
                                  obstacles: "Fusion power plants are not yet commercially operational; scale gap is enormous.")
            ]),
            Workspace(title: "Architecture and cities", purpose: "Settlement design for Earth Reborn.", departments: [65, 66, 23], directions: []),
            Workspace(title: "Transportation", purpose: "Mobility within Earth Reborn.", departments: [75, 25, 24], directions: []),
            Workspace(title: "Communications", purpose: "Communication within and across a hypothetical boundary.", departments: [35, 5], directions: [
                ResearchDirection(title: "Signalling across a causally disconnected region", status: uns,
                                  summary: "By definition, causally disconnected regions cannot exchange signals in GR.")
            ]),
            Workspace(title: "Geographic databases", purpose: "Geography and mapping datasets for Earth Reborn planning.", departments: [67, 59], directions: []),
            Workspace(title: "Emergency return requirements", purpose: "Return and safety requirements that any access concept must satisfy before any testing.", departments: [43, 72, 70, 34], directions: [
                ResearchDirection(title: "Safety doctrine", status: est,
                                  summary: "No human may enter any experimental opening, chamber or apparatus. Any future testing begins with non-human, instrument-only experiments with independently verified evidence and reliable return verification.")
            ]),
            Workspace(title: "Scientific validation", purpose: "Independent checks of every claim, calculation and TRL assignment.", departments: [76, 16, 2], directions: [
                ResearchDirection(title: "Causality & chronology protection", status: hyp,
                                  summary: "Hawking's chronology protection conjecture suggests physics prevents closed timelike curves; it is unproven."),
                ResearchDirection(title: "Energy & information conservation", status: est,
                                  summary: "Local energy-momentum conservation holds in GR; information conservation (unitarity) is a foundational principle of quantum mechanics, with the black-hole information problem still debated."),
                ResearchDirection(title: "Independent time-flow in a separate region", status: hyp,
                                  summary: "Time dilation is established (gravitational and velocity); a region with an arbitrarily different time rate would require extreme gravitational potentials."),
                ResearchDirection(title: "Detecting space-time anomalies", status: est,
                                  summary: "Laser interferometers (LIGO/Virgo/KAGRA), atomic clocks and gravimeters are real instruments sensitive to spacetime perturbations; they set observational bounds.")
            ])
        ]

        p.roadmap = [
            Milestone(title: "R0 — Literature baseline", detail: "Import key papers (Morris–Thorne 1988, Farhi–Guth–Guven 1990, Ford–Roman quantum inequalities, Visser 'Lorentzian Wormholes') into the Research Library and grade them.", state: .active),
            Milestone(title: "R1 — Quantified requirement sheets", detail: "Calculate energy, curvature and stability requirements for each mechanism with verified calculations."),
            Milestone(title: "R2 — Breakthrough list", detail: "Maintain the list of required scientific breakthroughs and what experiment would demonstrate each."),
            Milestone(title: "R3 — Safe tabletop experiments", detail: "Only instrument-level experiments with established physics (e.g. Casimir-force measurements, clock comparisons) to build expertise. No human exposure.", state: .notStarted),
            Milestone(title: "R4 — Negative-energy source at useful scale", detail: "Requires new physics. No date can be predicted.", state: .blocked),
            Milestone(title: "R5 — Any controllable spacetime connection", detail: "Requires new physics. No date can be predicted.", state: .blocked)
        ]
        p.tasks = [ProjectTask(title: "Import Morris & Thorne (1988) into the library"),
                   ProjectTask(title: "Run the Schwarzschild-radius skill for a 1 kg device mass"),
                   ProjectTask(title: "Ask the Council for the obstacles of ten pocket-universe mechanisms")]
        return p
    }

    public static let whiteRabbitCapabilities: [(String, String)] = [
        ("1. Portable activation", "A handheld device the owner activates. Handheld electronics are established; the payload it would drive is not."),
        ("2. Circular opening in the air", "A visible, stable aperture to another region of spacetime. Requires a traversable wormhole mouth or equivalent — UNVERIFIED; needs macroscopic negative energy."),
        ("3. Connection to a separate space", "The aperture must connect to a distinct region (pocket universe). No known mechanism; pocket universes would be causally disconnected."),
        ("4. Alice-inspired transition", "Experience design is feasible as art/UX; physical transit safety is unknown. No human testing is permitted."),
        ("5. Doorway", "Architectural threshold inside the destination; depends on 3."),
        ("6. Opening into Earth Reborn", "Requires a habitable environment in the destination region; depends on GENESIS-001 objectives."),
        ("7. Return mechanism", "A verified return path must exist before any non-instrument use. Requires two-way traversability and control — UNVERIFIED.")
    ]

    public static let whiteRabbitBreakthroughs: [String] = [
        "A source of negative energy density at macroscopic scale exceeding quantum-inequality limits (or proof that the limits can be evaded).",
        "A controllable mechanism to create or stabilise a spacetime topology change.",
        "Energy storage/delivery many tens of orders of magnitude beyond portable technology.",
        "A theory of quantum gravity predicting a safe, traversable configuration.",
        "Instrumentation able to detect and characterise such an opening without human exposure.",
        "Demonstration of a reliable two-way connection using instruments only."
    ]

    public static func whiteRabbitInvention(projectID: UUID) -> Invention {
        var inv = Invention(name: "WHITE RABBIT — MK-I",
                            request: "A portable handheld device that opens a circular rabbit-hole-like aperture leading, through an Alice in Wonderland–inspired transition and a doorway, into Earth Reborn — with an intended return mechanism.")
        inv.projectID = projectID
        inv.readiness = .unverified
        inv.principleEstablished = false
        inv.phases[InventionPhase.a.rawValue] = whiteRabbitCapabilities.map { "\($0.0): \($0.1)" }.joined(separator: "\n\n")
        inv.phases[InventionPhase.b.rawValue] = """
        Established: general relativity; Casimir effect (tiny negative energy); time dilation.
        Mathematically hypothesized: Morris–Thorne traversable wormholes; false-vacuum baby universes.
        Disputed: ER = EPR as a route to traversable connections.
        Unsupported: any handheld device producing a spacetime aperture.
        """
        inv.phases[InventionPhase.f.rawValue] = "Prototype planning is not applicable: no enabling principle is demonstrated. Permitted work is limited to calculations, literature review, and safe instrument-only experiments on established physics."
        var d = CandidateDesign(name: "MK-I conceptual architecture")
        d.description = "Conceptual decomposition only. Subsystems: power core, field-shaping emitter, aperture sensor suite, safety interlock, return beacon."
        d.limitations = "Every core subsystem depends on unverified physics."
        d.safety = "No human may enter or approach any experimental opening or apparatus. Instruments only; independent verification required."
        d.readiness = .unverified
        inv.designs = [d]
        inv.evidence = [
            EvidenceEntry(kind: .citation, text: "Morris, M. S. & Thorne, K. S. (1988). Wormholes in spacetime and their use for interstellar travel. Am. J. Phys. 56, 395.", source: "American Journal of Physics", reliability: .peerReviewed),
            EvidenceEntry(kind: .citation, text: "Farhi, E., Guth, A. H. & Guven, J. (1990). Is it possible to create a universe in the laboratory by quantum tunneling? Nucl. Phys. B 339, 417.", source: "Nuclear Physics B", reliability: .peerReviewed),
            EvidenceEntry(kind: .assumption, text: "A pocket universe could be made accessible after formation (contradicts known GR results)."),
            EvidenceEntry(kind: .openQuestion, text: "Do quantum inequalities forbid macroscopic traversable wormholes in all physically realistic settings?")
        ] + whiteRabbitBreakthroughs.map { EvidenceEntry(kind: .openQuestion, text: "Required breakthrough: \($0)") }
        return inv
    }
}
