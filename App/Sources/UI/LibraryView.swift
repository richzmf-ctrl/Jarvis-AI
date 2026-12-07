import SwiftUI
import UniformTypeIdentifiers
import JarvisKit

struct LibraryView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var library: KnowledgeLibrary
    @State private var importing = false
    @State private var reliability: SourceReliability = .ownerNotes
    @State private var query = ""
    @State private var results: [RetrievedPassage] = []
    @State private var error: String?
    @State private var webQuery = ""
    @State private var webResults: [KnowledgeLibrary.WebResult] = []
    @State private var webBusy = false
    @State private var urlString = ""

    static let types: [UTType] = [.pdf, .plainText, .text, .json, .commaSeparatedText, .image, .html,
                                  UTType(filenameExtension: "epub") ?? .data, UTType(filenameExtension: "md") ?? .plainText, .data]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    JHeader(title: "Research Library", subtitle: "Offline index of your documents. Retrieval adds sources to answers; it does not retrain the model.")
                    Picker("Reliability of next import", selection: $reliability) {
                        ForEach(SourceReliability.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Button { importing = true } label: { Label("Import documents (PDF, EPUB, TXT, MD, CSV, JSON, images)", systemImage: "tray.and.arrow.down") }
                        .disabled(library.isImporting)
                    if library.isImporting { ProgressView(library.importStatus) }
                    else if !library.importStatus.isEmpty { Text(library.importStatus).font(.caption).foregroundStyle(JTheme.dim) }
                    Text("\(library.documents.count) documents · \(library.totalChunks) passages · embeddings: \(Embedder.shared.isAvailable ? "on-device (\(Embedder.shared.dimension)-d)" : "unavailable, keyword search only")")
                        .font(.caption2).foregroundStyle(JTheme.dim)
                }
                Section("Search") {
                    TextField("Find passages…", text: $query).onSubmit { results = library.search(query, limit: 8) }
                    ForEach(results) { r in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack { Text(r.documentTitle).font(.caption.bold()); Spacer(); Badge(text: r.reliability.rawValue, color: r.reliability.rank >= 5 ? JTheme.good : .orange) }
                            Text(r.text.prefix(400)).font(.caption)
                        }
                    }
                }
                Section("Public internet research") {
                    if app.networkResearchEnabled {
                        TextField("Search arXiv & Wikipedia…", text: $webQuery).onSubmit { Task { await webSearch() } }
                        if webBusy { ProgressView() }
                        ForEach(webResults) { w in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack { Text(w.title).font(.caption.bold()); Spacer(); Badge(text: w.reliability.rawValue, color: .orange) }
                                Text(w.summary.prefix(300)).font(.caption2).foregroundStyle(JTheme.dim)
                                Button("Add to library") { Task { await fetch(w.url, w.reliability) } }.font(.caption)
                            }
                        }
                        TextField("Or paste a public URL", text: $urlString).keyboardType(.URL).textInputAutocapitalization(.never)
                        Button("Fetch & index URL") { Task { await fetch(urlString, .unverified) } }.disabled(urlString.isEmpty)
                        Text("Only your search terms and URLs are sent. Conversations never leave the device.").font(.caption2).foregroundStyle(JTheme.dim)
                    } else {
                        Text("Network research is off. Enable it in System → Permissions.").font(.caption).foregroundStyle(JTheme.dim)
                    }
                }
                Section("Documents") {
                    ForEach(library.documents) { d in
                        NavigationLink { DocumentView(doc: d) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.title).lineLimit(2)
                                HStack { Badge(text: d.kind.uppercased()); Badge(text: d.reliability.rawValue, color: d.reliability.rank >= 5 ? JTheme.good : .orange)
                                    Text("\(d.chars / 1000)k chars").font(.caption2).foregroundStyle(JTheme.dim) }
                            }
                        }
                    }
                    .onDelete { idx in idx.map { library.documents[$0] }.forEach(library.delete) }
                }
            }
            .jList()
            .navigationTitle("Research Library")
            .navigationBarTitleDisplayMode(.inline)
            .fileImporter(isPresented: $importing, allowedContentTypes: Self.types, allowsMultipleSelection: true) { result in
                guard case .success(let urls) = result else { return }
                Task {
                    for u in urls {
                        do { try await library.importFile(u, reliability: reliability) }
                        catch { self.error = "\(u.lastPathComponent): \(error.localizedDescription)" }
                    }
                }
            }
            .alert("Import", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") {} } message: { Text(error ?? "") }
        }
    }

    private func webSearch() async {
        webBusy = true; defer { webBusy = false }
        let q = webQuery
        async let a: [KnowledgeLibrary.WebResult] = (try? await KnowledgeLibrary.searchArXiv(q)) ?? []
        async let w: [KnowledgeLibrary.WebResult] = (try? await KnowledgeLibrary.searchWikipedia(q)) ?? []
        webResults = await w + a
        app.audit("network", "search", webQuery)
    }

    private func fetch(_ url: String, _ rel: SourceReliability) async {
        do { try await library.fetchAndIndex(urlString: url, reliability: rel); app.audit("network", "fetch", url) }
        catch { self.error = error.localizedDescription }
    }
}

struct DocumentView: View {
    let doc: LibraryDocument
    @EnvironmentObject var library: KnowledgeLibrary
    var body: some View {
        List {
            Section {
                Text(doc.title).font(.headline)
                Text("\(doc.kind) · \(doc.reliability.rawValue) · source: \(doc.source)").font(.caption).foregroundStyle(JTheme.dim)
            }
            ForEach(Array(library.passages(of: doc).enumerated()), id: \.offset) { i, p in
                Section("Passage \(i + 1)") { Text(p).font(.caption).textSelection(.enabled) }
            }
        }
        .jList()
        .navigationTitle("Document")
    }
}
