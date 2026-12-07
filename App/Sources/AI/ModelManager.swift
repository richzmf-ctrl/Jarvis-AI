import Foundation
import SwiftUI

struct LocalModelFile: Identifiable, Hashable {
    var id: String { url.lastPathComponent }
    let url: URL
    let size: Int64
    var name: String { url.deletingPathExtension().lastPathComponent }
    var isValidGGUF: Bool {
        guard let h = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? h.close() }
        let magic = (try? h.read(upToCount: 4)) ?? Data()
        return magic == Data("GGUF".utf8)
    }
}

struct CatalogModel: Identifiable, Hashable {
    var id: String { fileName }
    let title: String
    let fileName: String
    let url: URL
    let approxGB: Double
    let license: String
    let note: String
}

/// Manages GGUF model files in Documents/Models (visible in the Files app).
@MainActor
final class ModelManager: NSObject, ObservableObject, URLSessionDownloadDelegate {
    @Published private(set) var models: [LocalModelFile] = []
    @Published private(set) var downloadProgress: [String: Double] = [:]
    @Published var lastError: String?

    private var session: URLSession!
    private var taskFile: [Int: String] = [:]

    /// Public open-weight GGUF builds that fit an iPhone 16 Pro (8 GB RAM). Downloads only start when the owner taps Download.
    let catalog: [CatalogModel] = [
        CatalogModel(title: "Llama 3.2 1B Instruct (Q4_K_M)", fileName: "Llama-3.2-1B-Instruct-Q4_K_M.gguf",
                     url: URL(string: "https://huggingface.co/bartowski/Llama-3.2-1B-Instruct-GGUF/resolve/main/Llama-3.2-1B-Instruct-Q4_K_M.gguf")!,
                     approxGB: 0.81, license: "Llama 3.2 Community License", note: "Fastest. Good for FAST mode."),
        CatalogModel(title: "Qwen2.5 1.5B Instruct (Q4_K_M)", fileName: "qwen2.5-1.5b-instruct-q4_k_m.gguf",
                     url: URL(string: "https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf")!,
                     approxGB: 1.1, license: "Apache-2.0", note: "Small, strong at math and code."),
        CatalogModel(title: "Llama 3.2 3B Instruct (Q4_K_M)", fileName: "Llama-3.2-3B-Instruct-Q4_K_M.gguf",
                     url: URL(string: "https://huggingface.co/bartowski/Llama-3.2-3B-Instruct-GGUF/resolve/main/Llama-3.2-3B-Instruct-Q4_K_M.gguf")!,
                     approxGB: 2.0, license: "Llama 3.2 Community License", note: "Recommended balance for INTELLIGENCE mode."),
        CatalogModel(title: "Qwen2.5 3B Instruct (Q4_K_M)", fileName: "qwen2.5-3b-instruct-q4_k_m.gguf",
                     url: URL(string: "https://huggingface.co/Qwen/Qwen2.5-3B-Instruct-GGUF/resolve/main/qwen2.5-3b-instruct-q4_k_m.gguf")!,
                     approxGB: 2.1, license: "Qwen Research License", note: "Stronger reasoning; slower.")
    ]

    static var directory: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    override init() {
        super.init()
        session = URLSession(configuration: .default, delegate: self, delegateQueue: .main)
        refresh()
    }

    func refresh() {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(at: Self.directory, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        // Also accept GGUF files dropped at the top of Documents via the Files app.
        let docs = (try? fm.contentsOfDirectory(at: Self.directory.deletingLastPathComponent(), includingPropertiesForKeys: [.fileSizeKey])) ?? []
        for u in docs where u.pathExtension.lowercased() == "gguf" {
            try? fm.moveItem(at: u, to: Self.directory.appendingPathComponent(u.lastPathComponent))
        }
        let all = urls + ((try? fm.contentsOfDirectory(at: Self.directory, includingPropertiesForKeys: [.fileSizeKey])) ?? [])
        var seen = Set<String>()
        models = all.filter { $0.pathExtension.lowercased() == "gguf" && seen.insert($0.lastPathComponent).inserted }
            .map { LocalModelFile(url: $0, size: Int64((try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)) }
            .sorted { $0.name < $1.name }
    }

    func importModel(from url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let dest = Self.directory.appendingPathComponent(url.lastPathComponent)
        if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.removeItem(at: dest) }
        try FileManager.default.copyItem(at: url, to: dest)
        refresh()
        guard models.first(where: { $0.url == dest })?.isValidGGUF == true else {
            try? FileManager.default.removeItem(at: dest)
            refresh()
            throw NSError(domain: "JARVIS", code: 1, userInfo: [NSLocalizedDescriptionKey: "The file is not a GGUF model (missing GGUF header)."])
        }
    }

    func delete(_ m: LocalModelFile) {
        try? FileManager.default.removeItem(at: m.url)
        refresh()
    }

    func download(_ m: CatalogModel) {
        let task = session.downloadTask(with: m.url)
        taskFile[task.taskIdentifier] = m.fileName
        downloadProgress[m.fileName] = 0
        task.resume()
    }

    func cancelDownloads() {
        session.getAllTasks { tasks in tasks.forEach { $0.cancel() } }
        downloadProgress = [:]
    }

    // MARK: URLSessionDownloadDelegate (delegate queue = main)

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                                totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let id = downloadTask.taskIdentifier
        let progress = totalBytesExpectedToWrite > 0 ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) : 0
        MainActor.assumeIsolated {
            if let f = self.taskFile[id] { self.downloadProgress[f] = progress }
        }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let id = downloadTask.taskIdentifier
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 200
        // The temporary file must be moved before this method returns.
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".gguf")
        try? FileManager.default.moveItem(at: location, to: tmp)
        MainActor.assumeIsolated {
            guard let f = self.taskFile[id] else { return }
            let dest = Self.directory.appendingPathComponent(f)
            if status >= 400 {
                self.lastError = "Download of \(f) failed with HTTP \(status)."
                try? FileManager.default.removeItem(at: tmp)
            } else {
                try? FileManager.default.removeItem(at: dest)
                do { try FileManager.default.moveItem(at: tmp, to: dest) }
                catch { self.lastError = error.localizedDescription }
            }
            self.downloadProgress[f] = nil
            self.taskFile[id] = nil
            self.refresh()
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        let id = task.taskIdentifier
        MainActor.assumeIsolated {
            if let f = self.taskFile[id] {
                if (error as NSError).code != NSURLErrorCancelled { self.lastError = "Download of \(f) failed: \(error.localizedDescription)" }
                self.downloadProgress[f] = nil
                self.taskFile[id] = nil
            }
        }
    }
}
