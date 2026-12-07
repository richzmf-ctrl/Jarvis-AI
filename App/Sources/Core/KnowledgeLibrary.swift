import Foundation
import PDFKit
import Vision
import UIKit
import JarvisKit

struct LibraryDocument: Identifiable, Hashable {
    let id: String
    let title: String
    let kind: String
    let source: String
    let reliability: SourceReliability
    let created: Date
    let chars: Int
}

struct RetrievedPassage: Identifiable, Hashable {
    var id: Int64
    let documentID: String
    let documentTitle: String
    let reliability: SourceReliability
    let text: String
    let score: Double
}

/// Local document index: import → extract text → chunk → embed → hybrid (BM25 + vector) retrieval.
@MainActor
final class KnowledgeLibrary: ObservableObject {
    let db: Database
    @Published private(set) var documents: [LibraryDocument] = []
    @Published private(set) var importStatus: String = ""
    @Published private(set) var isImporting = false

    private var cache: (ids: [Int64], docIDs: [String], texts: [String], vectors: [[Float]], bm25: BM25Index)?

    init(db: Database) {
        self.db = db
        reload()
    }

    func reload() {
        let rows = (try? db.query("SELECT * FROM documents ORDER BY created DESC;")) ?? []
        documents = rows.map {
            LibraryDocument(id: $0["id"]?.string ?? "", title: $0["title"]?.string ?? "", kind: $0["kind"]?.string ?? "",
                            source: $0["source"]?.string ?? "", reliability: SourceReliability(rawValue: $0["reliability"]?.string ?? "") ?? .unverified,
                            created: Date(timeIntervalSince1970: $0["created"]?.double ?? 0), chars: Int($0["chars"]?.int ?? 0))
        }
        cache = nil
    }

    var totalChunks: Int {
        Int((try? db.query("SELECT COUNT(*) AS n FROM chunks;"))?.first?["n"]?.int ?? 0)
    }

    // MARK: Import

    enum ImportError: LocalizedError {
        case unreadable(String), empty
        var errorDescription: String? {
            switch self {
            case .unreadable(let m): return "Could not read the file: \(m)"
            case .empty: return "No text could be extracted from this file."
            }
        }
    }

    func importFile(_ url: URL, reliability: SourceReliability) async throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        isImporting = true
        importStatus = "Reading \(url.lastPathComponent)…"
        defer { isImporting = false }
        let ext = url.pathExtension.lowercased()
        let data: Data
        do { data = try Data(contentsOf: url) } catch { throw ImportError.unreadable(error.localizedDescription) }
        let title = url.deletingPathExtension().lastPathComponent
        let (text, kind, finalTitle) = try await Task.detached(priority: .userInitiated) { () throws -> (String, String, String) in
            switch ext {
            case "pdf":
                guard let doc = PDFDocument(data: data) else { throw ImportError.unreadable("invalid PDF") }
                var pages: [String] = []
                for i in 0..<doc.pageCount { if let s = doc.page(at: i)?.string { pages.append(s) } }
                let t = (doc.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? title
                return (pages.joined(separator: "\n\n"), "PDF", t)
            case "epub":
                let r = try EPUBText.extract(from: data)
                return (r.text, "EPUB", r.title ?? title)
            case "json":
                if let obj = try? JSONSerialization.jsonObject(with: data),
                   let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]) {
                    return (String(decoding: pretty, as: UTF8.self), "JSON", title)
                }
                return (String(decoding: data, as: UTF8.self), "JSON", title)
            case "csv":
                let rows = CSVWriter.parse(String(decoding: data, as: UTF8.self))
                guard let header = rows.first else { return ("", "CSV", title) }
                let lines = rows.dropFirst().map { row in
                    zip(header, row).map { "\($0): \($1)" }.joined(separator: "; ")
                }
                return ("Columns: " + header.joined(separator: ", ") + "\n\n" + lines.joined(separator: "\n\n"), "CSV", title)
            case "html", "htm":
                return (HTMLText.strip(String(decoding: data, as: UTF8.self)), "HTML", title)
            case "png", "jpg", "jpeg", "heic", "tiff", "gif":
                return (try Self.ocr(data), "Image (OCR)", title)
            default:
                return (String(decoding: data, as: UTF8.self), ext == "md" || ext == "markdown" ? "Markdown" : "Text", title)
            }
        }.value
        try await index(text: text, title: finalTitle, kind: kind, source: url.lastPathComponent, reliability: reliability)
    }

    nonisolated static func ocr(_ data: Data) throws -> String {
        guard let image = UIImage(data: data)?.cgImage else { throw ImportError.unreadable("invalid image") }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    func index(text: String, title: String, kind: String, source: String, reliability: SourceReliability) async throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 20 else { throw ImportError.empty }
        importStatus = "Chunking \(title)…"
        let chunks = TextChunker.chunk(trimmed)
        let docID = UUID().uuidString
        let total = chunks.count
        importStatus = "Embedding \(total) passages on-device…"
        let vectors: [Data?] = await Task.detached(priority: .userInitiated) {
            chunks.map { c in Embedder.shared.embed(c).map(VectorMath.encode) }
        }.value
        try db.transaction {
            try db.run("INSERT INTO documents (id, title, kind, source, reliability, created, chars) VALUES (?, ?, ?, ?, ?, ?, ?);",
                       [.text(docID), .text(title), .text(kind), .text(source), .text(reliability.rawValue),
                        .double(Date().timeIntervalSince1970), .int(Int64(trimmed.count))])
            for (i, c) in chunks.enumerated() {
                try db.run("INSERT INTO chunks (doc_id, idx, text, embedding) VALUES (?, ?, ?, ?);",
                           [.text(docID), .int(Int64(i)), .text(c), vectors[i].map { SQLValue.blob($0) } ?? .null])
            }
        }
        db.audit("library", "import", "\(title) (\(kind), \(total) passages, \(reliability.rawValue))")
        importStatus = "Indexed \(title): \(total) passages."
        reload()
    }

    func delete(_ doc: LibraryDocument) {
        _ = try? db.run("DELETE FROM chunks WHERE doc_id = ?;", [.text(doc.id)])
        _ = try? db.run("DELETE FROM documents WHERE id = ?;", [.text(doc.id)])
        db.audit("library", "delete", doc.title)
        reload()
    }

    func deleteAll() {
        _ = try? db.run("DELETE FROM chunks;")
        _ = try? db.run("DELETE FROM documents;")
        reload()
    }

    func passages(of doc: LibraryDocument) -> [String] {
        ((try? db.query("SELECT text FROM chunks WHERE doc_id = ? ORDER BY idx;", [.text(doc.id)])) ?? []).compactMap { $0["text"]?.string }
    }

    // MARK: Retrieval

    private func loadCache() {
        guard cache == nil else { return }
        let rows = (try? db.query("SELECT id, doc_id, text, embedding FROM chunks;")) ?? []
        let texts = rows.map { $0["text"]?.string ?? "" }
        let ids: [Int64] = rows.map { $0["id"]?.int ?? 0 }
        let docIDs: [String] = rows.map { $0["doc_id"]?.string ?? "" }
        let vectors: [[Float]] = rows.map { row in
            if let d = row["embedding"]?.data { return VectorMath.decode(d) }
            return []
        }
        cache = (ids: ids, docIDs: docIDs, texts: texts, vectors: vectors, bm25: BM25Index(passages: texts))
    }

    func search(_ query: String, limit: Int = 4) -> [RetrievedPassage] {
        loadCache()
        guard let c = cache, !c.texts.isEmpty else { return [] }
        let lexical = c.bm25.search(query, limit: 20).map(\.index)
        var semantic: [Int] = []
        if let q = Embedder.shared.embed(query) {
            semantic = c.vectors.enumerated()
                .map { ($0.offset, VectorMath.cosine(q, $0.element)) }
                .filter { $0.1 > 0.25 }
                .sorted { $0.1 > $1.1 }.prefix(20).map(\.0)
        }
        let fused = VectorMath.fuse([lexical, semantic])
        let titles = Dictionary(uniqueKeysWithValues: documents.map { ($0.id, $0) })
        return fused.prefix(limit).compactMap { i in
            guard let d = titles[c.docIDs[i]] else { return nil }
            return RetrievedPassage(id: c.ids[i], documentID: d.id, documentTitle: d.title, reliability: d.reliability,
                                    text: c.texts[i], score: Double(lexical.contains(i) ? 1 : 0) + Double(semantic.contains(i) ? 1 : 0))
        }
    }

    /// Formats passages as a context block with numbered source references.
    static func contextBlock(_ passages: [RetrievedPassage]) -> String {
        guard !passages.isEmpty else { return "" }
        return "Relevant passages from the owner's local Research Library (cite as [S1], [S2]…):\n" +
            passages.enumerated().map { "[S\($0.offset + 1)] \($0.element.documentTitle) — \($0.element.reliability.rawValue):\n\($0.element.text.prefix(900))" }
                .joined(separator: "\n\n")
    }

    // MARK: Optional public internet research (owner-enabled)

    struct WebResult: Identifiable, Hashable {
        var id: String { url }
        let title: String
        let summary: String
        let url: String
        let reliability: SourceReliability
    }

    nonisolated static func searchArXiv(_ query: String) async throws -> [WebResult] {
        var comps = URLComponents(string: "https://export.arxiv.org/api/query")!
        comps.queryItems = [URLQueryItem(name: "search_query", value: "all:\(query)"), URLQueryItem(name: "max_results", value: "8")]
        let (data, _) = try await URLSession.shared.data(from: comps.url!)
        let xml = String(decoding: data, as: UTF8.self)
        var results: [WebResult] = []
        for entry in xml.components(separatedBy: "<entry>").dropFirst() {
            func tag(_ t: String) -> String {
                guard let r = entry.range(of: "<\(t)[^>]*>([\\s\\S]*?)</\(t)>", options: .regularExpression) else { return "" }
                return HTMLText.strip(String(entry[r])).replacingOccurrences(of: "\n", with: " ")
            }
            let id = tag("id")
            results.append(WebResult(title: tag("title"), summary: tag("summary"), url: id, reliability: .preprint))
        }
        return results
    }

    nonisolated static func searchWikipedia(_ query: String) async throws -> [WebResult] {
        var comps = URLComponents(string: "https://en.wikipedia.org/w/api.php")!
        comps.queryItems = [URLQueryItem(name: "action", value: "query"), URLQueryItem(name: "list", value: "search"),
                            URLQueryItem(name: "srsearch", value: query), URLQueryItem(name: "format", value: "json"),
                            URLQueryItem(name: "srlimit", value: "6")]
        var req = URLRequest(url: comps.url!)
        req.setValue("JARVIS-AI-iOS/0.1 (personal research app)", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: req)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let q = obj["query"] as? [String: Any], let items = q["search"] as? [[String: Any]] else { return [] }
        return items.compactMap { i in
            guard let title = i["title"] as? String else { return nil }
            let snippet = HTMLText.strip(i["snippet"] as? String ?? "")
            let url = "https://en.wikipedia.org/wiki/" + (title.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? title)
            return WebResult(title: title, summary: snippet, url: url, reliability: .tertiary)
        }
    }

    /// Fetches a public page and indexes its text.
    func fetchAndIndex(urlString: String, reliability: SourceReliability) async throws {
        guard let url = URL(string: urlString), url.scheme == "https" || url.scheme == "http" else { throw ImportError.unreadable("invalid URL") }
        importStatus = "Fetching \(url.host ?? urlString)…"
        var finalURL = url
        // Use plain-text endpoints where available.
        if url.host?.hasSuffix("wikipedia.org") == true, let title = url.pathComponents.last {
            finalURL = URL(string: "https://en.wikipedia.org/w/index.php?title=\(title)&action=raw") ?? url
        } else if url.host?.contains("arxiv.org") == true, url.path.contains("/abs/") {
            finalURL = URL(string: urlString.replacingOccurrences(of: "/abs/", with: "/pdf/")) ?? url
        }
        let (data, response) = try await URLSession.shared.data(from: finalURL)
        let type = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type") ?? ""
        let text: String
        var title = url.lastPathComponent.removingPercentEncoding ?? url.absoluteString
        if type.contains("pdf") || finalURL.path.contains("/pdf/"), let pdf = PDFDocument(data: data) {
            text = (0..<pdf.pageCount).compactMap { pdf.page(at: $0)?.string }.joined(separator: "\n\n")
        } else if type.contains("html") {
            let html = String(decoding: data, as: UTF8.self)
            if let r = html.range(of: "<title[^>]*>([^<]*)</title>", options: .regularExpression) { title = HTMLText.strip(String(html[r])) }
            text = HTMLText.strip(html)
        } else {
            text = String(decoding: data, as: UTF8.self)
        }
        try await index(text: text, title: title, kind: "Web", source: url.absoluteString, reliability: reliability)
    }
}
