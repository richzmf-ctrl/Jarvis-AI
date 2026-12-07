import Foundation
import JarvisKit
#if canImport(llama)
import llama
#endif

/// Thread-safe cancellation flag shared between UI and the inference actor.
final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var _value = false
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return _value }
    func cancel() { lock.lock(); _value = true; lock.unlock() }
    func reset() { lock.lock(); _value = false; lock.unlock() }
}

struct GenerationStats: Sendable, Codable, Equatable {
    var promptTokens: Int = 0
    var generatedTokens: Int = 0
    var promptSeconds: Double = 0
    var generationSeconds: Double = 0
    var stoppedByUser = false
    var truncatedHistory = false
    var tokensPerSecond: Double { generationSeconds > 0 ? Double(generatedTokens) / generationSeconds : 0 }
    var promptTokensPerSecond: Double { promptSeconds > 0 ? Double(promptTokens) / promptSeconds : 0 }
}

struct ModelInfo: Sendable, Equatable {
    var description: String
    var sizeBytes: UInt64
    var parameters: UInt64
    var contextLength: Int
    var embeddingSize: Int
    var hasChatTemplate: Bool
}

enum LlamaError: LocalizedError {
    case engineNotLinked
    case modelLoadFailed(String)
    case contextFailed
    case decodeFailed(Int32)
    case promptTooLong

    var errorDescription: String? {
        switch self {
        case .engineNotLinked: return "The llama.cpp inference engine is not linked into this build."
        case .modelLoadFailed(let p): return "Could not load the GGUF model at \(p). The file may be corrupt, incomplete, or an unsupported architecture."
        case .contextFailed: return "Could not create an inference context (likely insufficient memory). Try a smaller model or FAST mode."
        case .decodeFailed(let c): return "Inference failed during decoding (code \(c))."
        case .promptTooLong: return "The prompt does not fit in the context window."
        }
    }
}

#if canImport(llama)

/// Owns one llama.cpp model + context. All calls are serialised by the actor;
/// departments share this single engine (sequential agent execution).
actor LlamaRunner {
    private let model: OpaquePointer
    private let context: OpaquePointer
    private let vocab: OpaquePointer
    private let batch: OpaquePointer
    private let nCtx: Int32
    private let nBatch: Int32
    let info: ModelInfo

    private static var backendInitialised = false

    init(path: String, contextTokens: Int32, gpuLayers: Int32) throws {
        if !LlamaRunner.backendInitialised {
            llama_backend_init()
            LlamaRunner.backendInitialised = true
        }
        var mparams = llama_model_default_params()
        #if targetEnvironment(simulator)
        mparams.n_gpu_layers = 0
        #else
        mparams.n_gpu_layers = gpuLayers
        #endif
        guard let m = llama_model_load_from_file(path, mparams) else { throw LlamaError.modelLoadFailed(path) }

        let threads = Int32(max(1, min(6, ProcessInfo.processInfo.activeProcessorCount - 2)))
        var cparams = llama_context_default_params()
        cparams.n_ctx = UInt32(contextTokens)
        cparams.n_batch = 512
        cparams.n_ubatch = 512
        cparams.n_threads = threads
        cparams.n_threads_batch = threads
        guard let c = llama_init_from_model(m, cparams) else {
            llama_model_free(m)
            throw LlamaError.contextFailed
        }
        model = m
        context = c
        vocab = llama_model_get_vocab(m)
        batch = llama_batch_ext_init(c)
        nCtx = Int32(llama_n_ctx(c))
        nBatch = 512

        var descBuf = [CChar](repeating: 0, count: 256)
        let n = llama_model_desc(m, &descBuf, 256)
        let desc = n > 0 ? String(decoding: descBuf.prefix(Int(n)).map { UInt8(bitPattern: $0) }, as: UTF8.self) : "unknown"
        info = ModelInfo(description: desc,
                         sizeBytes: llama_model_size(m),
                         parameters: llama_model_n_params(m),
                         contextLength: Int(llama_n_ctx(c)),
                         embeddingSize: Int(llama_model_n_embd(m)),
                         hasChatTemplate: llama_model_chat_template(m, nil) != nil)
    }

    deinit {
        llama_batch_ext_free(batch)
        llama_free(context)
        llama_model_free(model)
    }

    static func systemInfo() -> String {
        guard let p = llama_print_system_info() else { return "" }
        return String(cString: p)
    }

    // MARK: Prompt formatting

    func format(_ turns: [ChatTurn]) -> String {
        let tmpl = llama_model_chat_template(model, nil)
        var owned: [UnsafeMutablePointer<CChar>] = []
        defer { owned.forEach { free($0) } }
        var msgs: [llama_chat_message] = []
        var total = 0
        for t in turns {
            guard let r = strdup(t.role), let c = strdup(t.content) else { continue }
            owned.append(r); owned.append(c)
            msgs.append(llama_chat_message(role: UnsafePointer(r), content: UnsafePointer(c)))
            total += t.content.utf8.count + t.role.utf8.count
        }
        var buf = [CChar](repeating: 0, count: total * 2 + 1024)
        var n = llama_chat_apply_template(tmpl, &msgs, msgs.count, true, &buf, Int32(buf.count))
        if n > Int32(buf.count) {
            buf = [CChar](repeating: 0, count: Int(n) + 1)
            n = llama_chat_apply_template(tmpl, &msgs, msgs.count, true, &buf, Int32(buf.count))
        }
        guard n > 0 else { return PromptKit.chatML(turns) }
        return String(decoding: buf.prefix(Int(n)).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    func tokenize(_ text: String, addSpecial: Bool) -> [llama_token] {
        let utf8Count = text.utf8.count
        var capacity = Int32(utf8Count + 8)
        var tokens = [llama_token](repeating: 0, count: Int(capacity))
        var n = llama_tokenize(vocab, text, Int32(utf8Count), &tokens, capacity, addSpecial, true)
        if n < 0 {
            capacity = -n
            tokens = [llama_token](repeating: 0, count: Int(capacity))
            n = llama_tokenize(vocab, text, Int32(utf8Count), &tokens, capacity, addSpecial, true)
        }
        return n > 0 ? Array(tokens.prefix(Int(n))) : []
    }

    private func piece(_ token: llama_token) -> [UInt8] {
        var buf = [CChar](repeating: 0, count: 32)
        var n = llama_token_to_piece(vocab, token, &buf, 32, 0, false)
        if n < 0 {
            buf = [CChar](repeating: 0, count: Int(-n))
            n = llama_token_to_piece(vocab, token, &buf, -n, 0, false)
        }
        return n > 0 ? buf.prefix(Int(n)).map { UInt8(bitPattern: $0) } : []
    }

    // MARK: Generation

    /// Runs a complete generation. Older turns are dropped if the prompt would overflow the context.
    func generate(turns: [ChatTurn], maxTokens: Int, temperature: Float, cancel: CancelFlag,
                  onPiece: @escaping @Sendable (String) -> Void) throws -> (String, GenerationStats) {
        var stats = GenerationStats()
        var working = turns
        let budget = Int(nCtx) - maxTokens - 8
        var tokens = tokenize(format(working), addSpecial: true)
        while tokens.count > budget {
            if working.count > 2, let idx = working.indices.first(where: { working[$0].role != "system" }), idx < working.count - 1 {
                working.remove(at: idx)  // drop the oldest conversational turn
            } else {
                // shorten the longest remaining turn (usually retrieved context)
                guard let longest = working.indices.max(by: { working[$0].content.count < working[$1].content.count }),
                      working[longest].content.count > 200 else { throw LlamaError.promptTooLong }
                let ratio = Double(budget) / Double(tokens.count)
                let keep = max(200, Int(Double(working[longest].content.count) * ratio * 0.9))
                working[longest].content = working[longest].role == "system"
                    ? String(working[longest].content.prefix(keep))
                    : String(working[longest].content.suffix(keep))
            }
            stats.truncatedHistory = true
            tokens = tokenize(format(working), addSpecial: true)
        }
        stats.promptTokens = tokens.count

        llama_memory_clear(llama_get_memory(context), true)

        let sampler = llama_sampler_chain_init(llama_sampler_chain_default_params())!
        defer { llama_sampler_free(sampler) }
        llama_sampler_chain_add(sampler, llama_sampler_init_penalties(llama_vocab_n_tokens(vocab), 64, 1.1, 0.0, 0.0))
        llama_sampler_chain_add(sampler, llama_sampler_init_top_k(40))
        llama_sampler_chain_add(sampler, llama_sampler_init_top_p(0.95, 1))
        llama_sampler_chain_add(sampler, llama_sampler_init_temp(temperature))
        llama_sampler_chain_add(sampler, llama_sampler_init_dist(UInt32.random(in: 1...UInt32.max - 1)))

        // Prompt processing in n_batch chunks
        let t0 = Date()
        var pos: Int32 = 0
        var start = 0
        while start < tokens.count {
            if cancel.isCancelled { stats.stoppedByUser = true; return ("", stats) }
            let end = min(start + Int(nBatch), tokens.count)
            llama_batch_ext_clear(batch)
            for i in start..<end {
                let idx = llama_batch_ext_add_token(batch, 0, tokens[i])
                var p = pos
                llama_batch_ext_set_pos(batch, idx, &p)
                llama_batch_ext_set_output_logits(batch, idx, i == tokens.count - 1)
                pos += 1
            }
            let rc = llama_process(context, LLAMA_PROCESS_TYPE_DECODE, batch)
            if rc != 0 { throw LlamaError.decodeFailed(rc) }
            start = end
        }
        stats.promptSeconds = Date().timeIntervalSince(t0)

        // Token generation
        let t1 = Date()
        var output = ""
        var pending: [UInt8] = []
        for _ in 0..<maxTokens {
            if cancel.isCancelled { stats.stoppedByUser = true; break }
            if pos >= nCtx - 1 { break }
            let tok = llama_sampler_sample(sampler, context, -1)
            if llama_vocab_is_eog(vocab, tok) { break }
            stats.generatedTokens += 1
            pending.append(contentsOf: piece(tok))
            if let s = String(validatingUTF8CString: pending) {
                output += s
                onPiece(s)
                pending.removeAll()
            }
            llama_batch_ext_clear(batch)
            let idx = llama_batch_ext_add_token(batch, 0, tok)
            var p = pos
            llama_batch_ext_set_pos(batch, idx, &p)
            llama_batch_ext_set_output_logits(batch, idx, true)
            pos += 1
            let rc = llama_process(context, LLAMA_PROCESS_TYPE_DECODE, batch)
            if rc != 0 { throw LlamaError.decodeFailed(rc) }
        }
        if !pending.isEmpty {
            let s = String(decoding: pending, as: UTF8.self)
            output += s
            onPiece(s)
        }
        stats.generationSeconds = Date().timeIntervalSince(t1)
        return (output, stats)
    }

    /// Raw prompt-processing / generation throughput benchmark.
    func throughput(promptTokens: Int, genTokens: Int) throws -> (pp: Double, tg: Double) {
        llama_memory_clear(llama_get_memory(context), true)
        let tok = tokenize(" the", addSpecial: false).first ?? 0
        let n = min(promptTokens, Int(nBatch))
        llama_batch_ext_clear(batch)
        for i in 0..<n {
            let idx = llama_batch_ext_add_token(batch, 0, tok)
            var p = Int32(i)
            llama_batch_ext_set_pos(batch, idx, &p)
            llama_batch_ext_set_output_logits(batch, idx, i == n - 1)
        }
        let t0 = Date()
        var rc = llama_process(context, LLAMA_PROCESS_TYPE_DECODE, batch)
        llama_synchronize(context)
        let pp = Double(n) / max(Date().timeIntervalSince(t0), 1e-6)
        if rc != 0 { throw LlamaError.decodeFailed(rc) }
        let t1 = Date()
        for i in 0..<genTokens {
            llama_batch_ext_clear(batch)
            let idx = llama_batch_ext_add_token(batch, 0, tok)
            var p = Int32(n + i)
            llama_batch_ext_set_pos(batch, idx, &p)
            llama_batch_ext_set_output_logits(batch, idx, true)
            rc = llama_process(context, LLAMA_PROCESS_TYPE_DECODE, batch)
            llama_synchronize(context)
            if rc != 0 { throw LlamaError.decodeFailed(rc) }
        }
        let tg = Double(genTokens) / max(Date().timeIntervalSince(t1), 1e-6)
        llama_memory_clear(llama_get_memory(context), true)
        return (pp, tg)
    }
}

let llamaEngineLinked = true

#else

actor LlamaRunner {
    let info = ModelInfo(description: "", sizeBytes: 0, parameters: 0, contextLength: 0, embeddingSize: 0, hasChatTemplate: false)
    init(path: String, contextTokens: Int32, gpuLayers: Int32) throws { throw LlamaError.engineNotLinked }
    static func systemInfo() -> String { "llama.cpp not linked" }
    func generate(turns: [ChatTurn], maxTokens: Int, temperature: Float, cancel: CancelFlag,
                  onPiece: @escaping @Sendable (String) -> Void) throws -> (String, GenerationStats) { throw LlamaError.engineNotLinked }
    func throughput(promptTokens: Int, genTokens: Int) throws -> (pp: Double, tg: Double) { throw LlamaError.engineNotLinked }
}

let llamaEngineLinked = false

#endif

private extension String {
    /// Returns a string only when the bytes form complete, valid UTF-8.
    init?(validatingUTF8CString bytes: [UInt8]) {
        guard let s = String(bytes: bytes, encoding: .utf8) else { return nil }
        self = s
    }
}
