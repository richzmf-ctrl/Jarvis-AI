import Foundation

/// Splits text into overlapping passages suitable for retrieval.
public enum TextChunker {
    public static func chunk(_ text: String, targetChars: Int = 900, overlapChars: Int = 150) -> [String] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let paragraphs = normalized.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var chunks: [String] = []
        var current = ""
        func flush() {
            let t = current.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { chunks.append(t) }
            current = t.count > overlapChars ? String(t.suffix(overlapChars)) : ""
        }
        for p in paragraphs {
            if p.count > targetChars {
                // split long paragraphs on sentence boundaries
                var sentence = ""
                for ch in p {
                    sentence.append(ch)
                    if ".!?".contains(ch) && sentence.count > 40 {
                        if current.count + sentence.count > targetChars { flush() }
                        current += sentence
                        sentence = ""
                    } else if sentence.count >= targetChars {
                        if !current.isEmpty { flush() }
                        current += sentence
                        flush()
                        sentence = ""
                    }
                }
                if !sentence.isEmpty {
                    if current.count + sentence.count > targetChars { flush() }
                    current += sentence
                }
            } else {
                if current.count + p.count + 2 > targetChars { flush() }
                current += (current.isEmpty ? "" : "\n\n") + p
            }
        }
        let t = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty && (chunks.isEmpty || !chunks.last!.hasSuffix(t)) { chunks.append(t) }
        return chunks
    }
}

/// Okapi BM25 lexical ranking over a set of passages.
public struct BM25Index: Sendable {
    public struct Hit: Sendable { public let index: Int; public let score: Double }
    private let docs: [[String: Int]]
    private let lengths: [Int]
    private let avgLength: Double
    private let df: [String: Int]
    private let k1 = 1.4, b = 0.75

    static let stopwords: Set<String> = ["the", "and", "for", "are", "with", "that", "this", "from", "was", "were", "has", "have",
                                          "not", "but", "can", "into", "its", "our", "you", "your", "what", "which", "how", "why", "a", "an", "of", "to", "in", "is", "on", "it", "be", "as", "by", "or", "at"]

    public static func terms(_ text: String) -> [String] {
        CouncilSelector.tokenize(text).filter { !stopwords.contains($0) }
    }

    public init(passages: [String]) {
        var docs: [[String: Int]] = []
        var df: [String: Int] = [:]
        var lengths: [Int] = []
        for p in passages {
            let t = Self.terms(p)
            var tf: [String: Int] = [:]
            for w in t { tf[w, default: 0] += 1 }
            for w in tf.keys { df[w, default: 0] += 1 }
            docs.append(tf)
            lengths.append(t.count)
        }
        self.docs = docs
        self.df = df
        self.lengths = lengths
        self.avgLength = lengths.isEmpty ? 1 : Double(lengths.reduce(0, +)) / Double(lengths.count)
    }

    public func search(_ query: String, limit: Int = 5) -> [Hit] {
        let q = Set(Self.terms(query))
        let n = Double(docs.count)
        var hits: [Hit] = []
        for (i, tf) in docs.enumerated() {
            var s = 0.0
            for w in q {
                guard let f = tf[w] else { continue }
                let d = Double(df[w] ?? 0)
                let idf = log(1 + (n - d + 0.5) / (d + 0.5))
                let freq = Double(f)
                s += idf * (freq * (k1 + 1)) / (freq + k1 * (1 - b + b * Double(lengths[i]) / max(avgLength, 1)))
            }
            if s > 0 { hits.append(Hit(index: i, score: s)) }
        }
        return Array(hits.sorted { $0.score > $1.score }.prefix(limit))
    }
}

public enum VectorMath {
    public static func cosine(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count, !a.isEmpty else { return 0 }
        var dot: Float = 0, na: Float = 0, nb: Float = 0
        for i in 0..<a.count { dot += a[i] * b[i]; na += a[i] * a[i]; nb += b[i] * b[i] }
        let d = (na.squareRoot() * nb.squareRoot())
        return d > 0 ? dot / d : 0
    }

    public static func encode(_ v: [Float]) -> Data { v.withUnsafeBufferPointer { Data(buffer: $0) } }

    public static func decode(_ d: Data) -> [Float] {
        let n = d.count / MemoryLayout<Float>.size
        var out = [Float](repeating: 0, count: n)
        _ = out.withUnsafeMutableBytes { d.copyBytes(to: $0) }
        return out
    }

    /// Reciprocal-rank fusion of several ranked lists of item indices.
    public static func fuse(_ lists: [[Int]], k: Double = 60) -> [Int] {
        var scores: [Int: Double] = [:]
        for list in lists {
            for (rank, item) in list.enumerated() { scores[item, default: 0] += 1 / (k + Double(rank + 1)) }
        }
        return scores.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.map(\.key)
    }
}

/// Source reliability classes for library documents.
public enum SourceReliability: String, CaseIterable, Codable, Sendable {
    case peerReviewed = "Peer-reviewed"
    case textbook = "Textbook / reference"
    case official = "Official / standards body"
    case preprint = "Preprint (not peer-reviewed)"
    case tertiary = "Encyclopedia / tertiary"
    case ownerNotes = "Owner research notes"
    case unverified = "Unverified online claim"

    public var rank: Int {
        switch self {
        case .peerReviewed: return 6
        case .official: return 5
        case .textbook: return 5
        case .preprint: return 3
        case .tertiary: return 3
        case .ownerNotes: return 2
        case .unverified: return 1
        }
    }
}

/// Minimal HTML → text conversion (for EPUB chapters and fetched pages).
public enum HTMLText {
    public static func strip(_ html: String) -> String {
        var s = html
        for tag in ["script", "style", "head", "nav", "footer"] {
            while let r = s.range(of: "<\(tag)[\\s\\S]*?</\(tag)>", options: [.regularExpression, .caseInsensitive]) {
                s.removeSubrange(r)
            }
        }
        s = s.replacingOccurrences(of: "<(br|/p|/div|/h[1-6]|/li|/tr)[^>]*>", with: "\n\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let entities = ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&mdash;": "—", "&ndash;": "–"]
        for (k, v) in entities { s = s.replacingOccurrences(of: k, with: v) }
        s = s.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\n\\s*\\n(\\s*\\n)+", with: "\n\n", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
