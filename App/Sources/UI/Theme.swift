import SwiftUI
import JarvisKit

enum JTheme {
    static let cyan = Color(red: 0.31, green: 0.85, blue: 1.0)
    static let blue = Color(red: 0.10, green: 0.45, blue: 1.0)
    static let deep = Color(red: 0.01, green: 0.03, blue: 0.07)
    static let panel = Color(red: 0.03, green: 0.09, blue: 0.16)
    static let text = Color(red: 0.88, green: 0.96, blue: 1.0)
    static let dim = Color(red: 0.55, green: 0.68, blue: 0.78)
    static let warn = Color.orange
    static let good = Color(red: 0.3, green: 0.95, blue: 0.6)

    static var background: some View {
        ZStack {
            deep
            RadialGradient(colors: [blue.opacity(0.22), .clear], center: .top, startRadius: 10, endRadius: 520)
        }.ignoresSafeArea()
    }

    static func readinessColor(_ r: ReadinessLevel) -> Color {
        switch r.numeric {
        case 0: return .gray
        case 1...3: return .orange
        case 4...6: return cyan
        default: return good
        }
    }

    static func statusColor(_ s: ScientificStatus) -> Color {
        switch s {
        case .established: return good
        case .hypothesized: return cyan
        case .disputed: return .orange
        case .unsupported: return .red
        }
    }
}

struct JCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14).fill(JTheme.panel.opacity(0.85)))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(JTheme.cyan.opacity(0.25), lineWidth: 1))
    }
}

extension View {
    func jCard() -> some View { modifier(JCard()) }

    /// Standard dark list styling.
    func jList() -> some View {
        self.scrollContentBackground(.hidden).background(JTheme.background)
    }
}

struct JHeader: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased()).font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundStyle(JTheme.cyan).tracking(2)
            Text(subtitle).font(.caption).foregroundStyle(JTheme.dim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Badge: View {
    let text: String
    var color: Color = JTheme.cyan
    var body: some View {
        Text(text).font(.system(size: 10, weight: .bold, design: .monospaced))
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.18)))
            .overlay(Capsule().stroke(color.opacity(0.6), lineWidth: 0.8))
            .foregroundStyle(color)
    }
}

struct ExportMenu: View {
    let items: [(String, () -> URL?)]
    @State private var url: URL?
    var body: some View {
        Menu {
            ForEach(items.indices, id: \.self) { i in
                Button(items[i].0) { url = items[i].1() }
            }
        } label: { Label("Export", systemImage: "square.and.arrow.up") }
        .sheet(item: Binding(get: { url.map(IdentifiedURL.init) }, set: { url = $0?.url })) { item in
            ShareSheetView(url: item.url)
        }
    }
}

struct IdentifiedURL: Identifiable { let url: URL; var id: String { url.absoluteString } }

struct ShareSheetView: View {
    let url: URL
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "doc.fill").font(.largeTitle).foregroundStyle(JTheme.cyan)
            Text(url.lastPathComponent).font(.headline)
            Text("Saved to Files → On My iPhone → JARVIS → Exports").font(.caption).foregroundStyle(.secondary)
            ShareLink(item: url) { Label("Share / Save…", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
        }
        .padding(30)
        .presentationDetents([.height(260)])
    }
}

/// Multiline editor with a placeholder.
struct NotesEditor: View {
    @Binding var text: String
    var placeholder: String
    var minHeight: CGFloat = 100
    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder).foregroundStyle(JTheme.dim.opacity(0.7)).padding(.top, 8).padding(.leading, 5)
            }
            TextEditor(text: $text).scrollContentBackground(.hidden).frame(minHeight: minHeight)
        }
        .font(.callout)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.35)))
    }
}

func departmentLabel(_ id: Int) -> String {
    switch id {
    case 0: return "Scientific Critic"
    case -1: return "Council Synthesis"
    default: return DepartmentCatalog.department(id).map { "\($0.code) · \($0.name)" } ?? "Department \(id)"
    }
}

/// Numeric entry that accepts expressions (e.g. "2*pi") and commits on submit / focus loss,
/// so partially typed values like "0." are not reformatted mid-edit.
struct NumberField: View {
    let label: String
    let value: Double?
    let onCommit: (Double?) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(label, text: $text)
            .focused($focused)
            .keyboardType(.numbersAndPunctuation)
            .multilineTextAlignment(.trailing)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .onAppear { text = value.map { ExpressionEvaluator.format($0, significant: 10) } ?? "" }
            .onChange(of: focused) { _, f in if !f { commit() } }
            .onSubmit { commit() }
    }

    private func commit() {
        let t = text.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { onCommit(nil); return }
        if let n = try? ExpressionEvaluator.evaluate(t) {
            onCommit(n)
            text = ExpressionEvaluator.format(n, significant: 10)
        } else {
            text = value.map { ExpressionEvaluator.format($0, significant: 10) } ?? ""
        }
    }
}
