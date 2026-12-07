import Foundation
import NaturalLanguage
import JarvisKit

/// On-device sentence embeddings via Apple's NaturalLanguage framework (no network).
final class Embedder: @unchecked Sendable {
    static let shared = Embedder()
    private let lock = NSLock()
    private lazy var model: NLEmbedding? = NLEmbedding.sentenceEmbedding(for: .english)

    var isAvailable: Bool { lock.lock(); defer { lock.unlock() }; return model != nil }
    var dimension: Int { lock.lock(); defer { lock.unlock() }; return model?.dimension ?? 0 }

    func embed(_ text: String) -> [Float]? {
        lock.lock(); defer { lock.unlock() }
        guard let model else { return nil }
        let t = String(text.prefix(2000))
        guard let v = model.vector(for: t) else { return nil }
        return v.map { Float($0) }
    }
}
