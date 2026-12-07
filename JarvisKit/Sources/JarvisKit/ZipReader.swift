import Foundation
import Compression

/// Minimal read-only ZIP archive reader (stored + deflate), used for EPUB import.
public struct ZipReader {
    public struct Entry: Sendable {
        public let name: String
        public let method: UInt16
        public let compressedSize: Int
        public let uncompressedSize: Int
        public let localHeaderOffset: Int
    }

    public enum ZipError: Error { case notZip, corrupt, unsupportedMethod(UInt16), decompressionFailed }

    public let data: Data
    public let entries: [Entry]

    public init(data: Data) throws {
        self.data = data
        self.entries = try Self.readCentralDirectory(data)
    }

    private static func u16(_ d: Data, _ o: Int) -> UInt16 {
        guard o + 2 <= d.count else { return 0 }
        return UInt16(d[d.startIndex + o]) | (UInt16(d[d.startIndex + o + 1]) << 8)
    }
    private static func u32(_ d: Data, _ o: Int) -> UInt32 {
        guard o + 4 <= d.count else { return 0 }
        return (0..<4).reduce(UInt32(0)) { $0 | (UInt32(d[d.startIndex + o + $1]) << (8 * UInt32($1))) }
    }

    private static func readCentralDirectory(_ d: Data) throws -> [Entry] {
        guard d.count >= 22 else { throw ZipError.notZip }
        // locate End Of Central Directory record
        var eocd = -1
        var i = d.count - 22
        let lowest = max(0, d.count - 22 - 65_535)
        while i >= lowest {
            if u32(d, i) == 0x06054b50 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { throw ZipError.notZip }
        let count = Int(u16(d, eocd + 10))
        var offset = Int(u32(d, eocd + 16))
        var entries: [Entry] = []
        for _ in 0..<count {
            guard u32(d, offset) == 0x02014b50 else { throw ZipError.corrupt }
            let method = u16(d, offset + 10)
            let csize = Int(u32(d, offset + 20))
            let usize = Int(u32(d, offset + 24))
            let nlen = Int(u16(d, offset + 28))
            let xlen = Int(u16(d, offset + 30))
            let clen = Int(u16(d, offset + 32))
            let local = Int(u32(d, offset + 42))
            guard offset + 46 + nlen <= d.count else { throw ZipError.corrupt }
            let nameData = d.subdata(in: (d.startIndex + offset + 46)..<(d.startIndex + offset + 46 + nlen))
            let name = String(data: nameData, encoding: .utf8) ?? String(decoding: nameData, as: UTF8.self)
            entries.append(Entry(name: name, method: method, compressedSize: csize, uncompressedSize: usize, localHeaderOffset: local))
            offset += 46 + nlen + xlen + clen
        }
        return entries
    }

    public func entry(named name: String) -> Entry? { entries.first { $0.name == name } }

    public func extract(_ e: Entry) throws -> Data {
        let o = e.localHeaderOffset
        guard Self.u32(data, o) == 0x04034b50 else { throw ZipError.corrupt }
        let nlen = Int(Self.u16(data, o + 26))
        let xlen = Int(Self.u16(data, o + 28))
        let start = o + 30 + nlen + xlen
        guard start + e.compressedSize <= data.count else { throw ZipError.corrupt }
        let raw = data.subdata(in: (data.startIndex + start)..<(data.startIndex + start + e.compressedSize))
        switch e.method {
        case 0: return raw
        case 8: return try Self.inflate(raw, expectedSize: e.uncompressedSize)
        default: throw ZipError.unsupportedMethod(e.method)
        }
    }

    /// Raw DEFLATE (RFC 1951) decompression via Apple's Compression framework.
    static func inflate(_ input: Data, expectedSize: Int) throws -> Data {
        if expectedSize == 0 { return Data() }
        let capacity = max(expectedSize, 64)
        var out = Data(count: capacity)
        let written = out.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) -> Int in
            input.withUnsafeBytes { (src: UnsafeRawBufferPointer) -> Int in
                guard let d = dst.bindMemory(to: UInt8.self).baseAddress,
                      let s = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(d, capacity, s, input.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written > 0 else { throw ZipError.decompressionFailed }
        return out.prefix(written)
    }
}

/// Extracts readable text from an EPUB book (spine order when available).
public enum EPUBText {
    public static func extract(from data: Data) throws -> (title: String?, text: String) {
        let zip = try ZipReader(data: data)
        var order: [String] = []
        var title: String? = nil
        if let container = zip.entry(named: "META-INF/container.xml"),
           let cxml = String(data: try zip.extract(container), encoding: .utf8),
           let r = cxml.range(of: "full-path=\"([^\"]+)\"", options: .regularExpression) {
            let opfPath = String(cxml[r]).replacingOccurrences(of: "full-path=", with: "").replacingOccurrences(of: "\"", with: "")
            let base = (opfPath as NSString).deletingLastPathComponent
            if let opfEntry = zip.entry(named: opfPath), let opf = String(data: try zip.extract(opfEntry), encoding: .utf8) {
                if let tr = opf.range(of: "<dc:title[^>]*>([^<]*)</dc:title>", options: .regularExpression) {
                    title = HTMLText.strip(String(opf[tr]))
                }
                var manifest: [String: String] = [:]
                let itemRegex = try NSRegularExpression(pattern: "<item\\s[^>]*>", options: [])
                for m in itemRegex.matches(in: opf, range: NSRange(opf.startIndex..., in: opf)) {
                    guard let rr = Range(m.range, in: opf) else { continue }
                    let tag = String(opf[rr])
                    if let id = attr("id", tag), let href = attr("href", tag) { manifest[id] = href }
                }
                let refRegex = try NSRegularExpression(pattern: "<itemref\\s[^>]*idref=\"([^\"]+)\"", options: [])
                for m in refRegex.matches(in: opf, range: NSRange(opf.startIndex..., in: opf)) {
                    guard let rr = Range(m.range(at: 1), in: opf), let href = manifest[String(opf[rr])] else { continue }
                    let decoded = href.removingPercentEncoding ?? href
                    order.append(base.isEmpty ? decoded : base + "/" + decoded)
                }
            }
        }
        if order.isEmpty {
            order = zip.entries.map(\.name).filter { $0.hasSuffix(".xhtml") || $0.hasSuffix(".html") || $0.hasSuffix(".htm") }.sorted()
        }
        var parts: [String] = []
        for name in order {
            guard let e = zip.entry(named: name), let html = String(data: try zip.extract(e), encoding: .utf8) else { continue }
            let t = HTMLText.strip(html)
            if !t.isEmpty { parts.append(t) }
        }
        return (title, parts.joined(separator: "\n\n"))
    }

    static func attr(_ name: String, _ tag: String) -> String? {
        guard let r = tag.range(of: "\(name)=\"[^\"]*\"", options: .regularExpression) else { return nil }
        let s = String(tag[r])
        return String(s.dropFirst(name.count + 2).dropLast())
    }
}
