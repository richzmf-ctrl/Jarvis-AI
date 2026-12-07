import Foundation
import SwiftUI
import JarvisKit

/// Main-actor façade over the shared local inference engine.
@MainActor
final class LLMEngine: ObservableObject {
    enum State: Equatable {
        case noModel
        case loading(String)
        case ready(String)
        case failed(String)
    }

    @Published private(set) var state: State = .noModel
    @Published private(set) var isGenerating = false
    @Published private(set) var liveTokensPerSecond: Double = 0
    @Published private(set) var lastStats: GenerationStats?
    @Published private(set) var modelInfo: ModelInfo?
    @Published private(set) var activeTask: String = ""
    @Published private(set) var loadedContext: Int32 = 0

    private var runner: LlamaRunner?
    private(set) var loadedPath: String?
    private let cancelFlag = CancelFlag()

    var isReady: Bool { if case .ready = state { return true }; return false }
    var modelName: String {
        if case .ready(let n) = state { return n }
        return "No model"
    }

    func load(url: URL, contextTokens: Int32, gpuLayers: Int32 = 99) async {
        guard llamaEngineLinked else { state = .failed(LlamaError.engineNotLinked.localizedDescription); return }
        let name = url.deletingPathExtension().lastPathComponent
        state = .loading(name)
        runner = nil
        modelInfo = nil
        let path = url.path
        do {
            let r = try await Task.detached(priority: .userInitiated) {
                try LlamaRunner(path: path, contextTokens: contextTokens, gpuLayers: gpuLayers)
            }.value
            runner = r
            modelInfo = await r.info
            loadedPath = path
            loadedContext = contextTokens
            state = .ready(name)
            UserDefaults.standard.set(url.lastPathComponent, forKey: "activeModelFile")
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func unload() {
        runner = nil
        modelInfo = nil
        loadedPath = nil
        state = .noModel
    }

    func cancel() { cancelFlag.cancel() }

    /// Generates a response. `onPartial` receives the accumulated text as it streams.
    func generate(_ turns: [ChatTurn], maxTokens: Int, temperature: Float, label: String,
                  onPartial: (@MainActor (String) -> Void)? = nil) async throws -> (String, GenerationStats) {
        guard let runner else { throw LlamaError.modelLoadFailed("(no model loaded)") }
        cancelFlag.reset()
        isGenerating = true
        activeTask = label
        liveTokensPerSecond = 0
        defer { isGenerating = false; activeTask = "" }
        let start = Date()
        let counter = TokenCounter()
        let flag = cancelFlag
        let (text, stats) = try await runner.generate(turns: turns, maxTokens: maxTokens, temperature: temperature, cancel: flag) { piece in
            let total = counter.append(piece)
            Task { @MainActor [weak self] in
                guard let self else { return }
                onPartial?(total.text)
                let elapsed = Date().timeIntervalSince(start)
                if elapsed > 0.2 { self.liveTokensPerSecond = Double(total.count) / elapsed }
            }
        }
        lastStats = stats
        liveTokensPerSecond = stats.tokensPerSecond
        return (text, stats)
    }

    func throughputBenchmark() async throws -> (pp: Double, tg: Double) {
        guard let runner else { throw LlamaError.modelLoadFailed("(no model loaded)") }
        isGenerating = true
        activeTask = "Throughput benchmark"
        defer { isGenerating = false; activeTask = "" }
        return try await runner.throughput(promptTokens: 256, genTokens: 64)
    }

    var wasCancelled: Bool { cancelFlag.isCancelled }
}

/// Accumulates streamed pieces across threads.
final class TokenCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var text = ""
    private var count = 0
    func append(_ s: String) -> (text: String, count: Int) {
        lock.lock(); defer { lock.unlock() }
        text += s; count += 1
        return (text, count)
    }
}
