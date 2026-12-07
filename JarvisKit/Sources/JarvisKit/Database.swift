import Foundation
import SQLite3

public enum DatabaseError: Error, CustomStringConvertible {
    case open(String)
    case prepare(String, String)
    case step(String)
    public var description: String {
        switch self {
        case .open(let m): return "open: \(m)"
        case .prepare(let sql, let m): return "prepare failed (\(m)) for: \(sql)"
        case .step(let m): return "step: \(m)"
        }
    }
}

public enum SQLValue: Equatable, Sendable {
    case null
    case int(Int64)
    case double(Double)
    case text(String)
    case blob(Data)

    public var string: String? { if case .text(let s) = self { return s }; return nil }
    public var double: Double? {
        switch self { case .double(let d): return d; case .int(let i): return Double(i); default: return nil }
    }
    public var int: Int64? {
        switch self { case .int(let i): return i; case .double(let d): return Int64(d); default: return nil }
    }
    public var data: Data? { if case .blob(let d) = self { return d }; return nil }
}

public typealias Row = [String: SQLValue]

private let SQLITE_TRANSIENT_PTR = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// Thread-safe SQLite wrapper with versioned migrations.
public final class Database: @unchecked Sendable {
    private var handle: OpaquePointer?
    private let lock = NSRecursiveLock()
    public let path: String

    public static let migrations: [String] = [
        // v1
        """
        CREATE TABLE IF NOT EXISTS records (
            collection TEXT NOT NULL, id TEXT NOT NULL, created REAL NOT NULL, updated REAL NOT NULL, json TEXT NOT NULL,
            PRIMARY KEY (collection, id));
        CREATE TABLE IF NOT EXISTS messages (
            id INTEGER PRIMARY KEY AUTOINCREMENT, conversation TEXT NOT NULL, role TEXT NOT NULL,
            content TEXT NOT NULL, created REAL NOT NULL, meta TEXT);
        CREATE INDEX IF NOT EXISTS idx_messages_conv ON messages(conversation, id);
        CREATE TABLE IF NOT EXISTS documents (
            id TEXT PRIMARY KEY, title TEXT NOT NULL, kind TEXT NOT NULL, source TEXT, reliability TEXT NOT NULL,
            created REAL NOT NULL, chars INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS chunks (
            id INTEGER PRIMARY KEY AUTOINCREMENT, doc_id TEXT NOT NULL, idx INTEGER NOT NULL, text TEXT NOT NULL, embedding BLOB);
        CREATE INDEX IF NOT EXISTS idx_chunks_doc ON chunks(doc_id);
        CREATE TABLE IF NOT EXISTS skills (
            id TEXT NOT NULL, version TEXT NOT NULL, json TEXT NOT NULL, status TEXT NOT NULL, created REAL NOT NULL,
            PRIMARY KEY (id, version));
        CREATE TABLE IF NOT EXISTS audit (
            id INTEGER PRIMARY KEY AUTOINCREMENT, ts REAL NOT NULL, category TEXT NOT NULL, action TEXT NOT NULL, detail TEXT NOT NULL);
        """,
        // v2
        """
        CREATE INDEX IF NOT EXISTS idx_records_updated ON records(collection, updated);
        CREATE INDEX IF NOT EXISTS idx_audit_ts ON audit(ts);
        """
    ]

    public init(path: String) throws {
        self.path = path
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(path, &db, flags, nil) == SQLITE_OK, let db else {
            let msg = db.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            throw DatabaseError.open(msg)
        }
        handle = db
        try execute("PRAGMA journal_mode=WAL;")
        try execute("PRAGMA foreign_keys=ON;")
        try migrate()
    }

    deinit { sqlite3_close(handle) }

    public var schemaVersion: Int {
        let v = (try? query("PRAGMA user_version;"))?.first?["user_version"]?.int ?? 0
        return Int(v)
    }

    private func migrate() throws {
        let current = schemaVersion
        guard current < Self.migrations.count else { return }
        for v in current..<Self.migrations.count {
            try transaction {
                try execute(Self.migrations[v])
                try execute("PRAGMA user_version = \(v + 1);")
            }
        }
    }

    public func execute(_ sql: String) throws {
        lock.lock(); defer { lock.unlock() }
        var err: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(handle, sql, nil, nil, &err) != SQLITE_OK {
            let msg = err.map { String(cString: $0) } ?? "unknown"
            sqlite3_free(err)
            throw DatabaseError.step(msg)
        }
    }

    public func transaction(_ body: () throws -> Void) throws {
        lock.lock(); defer { lock.unlock() }
        try execute("BEGIN IMMEDIATE;")
        do { try body(); try execute("COMMIT;") }
        catch { try? execute("ROLLBACK;"); throw error }
    }

    @discardableResult
    public func run(_ sql: String, _ params: [SQLValue] = []) throws -> Int64 {
        lock.lock(); defer { lock.unlock() }
        let stmt = try prepare(sql, params)
        defer { sqlite3_finalize(stmt) }
        let rc = sqlite3_step(stmt)
        guard rc == SQLITE_DONE || rc == SQLITE_ROW else { throw DatabaseError.step(String(cString: sqlite3_errmsg(handle))) }
        return sqlite3_last_insert_rowid(handle)
    }

    public func query(_ sql: String, _ params: [SQLValue] = []) throws -> [Row] {
        lock.lock(); defer { lock.unlock() }
        let stmt = try prepare(sql, params)
        defer { sqlite3_finalize(stmt) }
        var rows: [Row] = []
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_DONE { break }
            guard rc == SQLITE_ROW else { throw DatabaseError.step(String(cString: sqlite3_errmsg(handle))) }
            var row: Row = [:]
            for i in 0..<sqlite3_column_count(stmt) {
                let name = String(cString: sqlite3_column_name(stmt, i))
                switch sqlite3_column_type(stmt, i) {
                case SQLITE_INTEGER: row[name] = .int(sqlite3_column_int64(stmt, i))
                case SQLITE_FLOAT: row[name] = .double(sqlite3_column_double(stmt, i))
                case SQLITE_TEXT:
                    if let p = sqlite3_column_text(stmt, i) { row[name] = .text(String(cString: p)) } else { row[name] = .text("") }
                case SQLITE_BLOB:
                    let n = Int(sqlite3_column_bytes(stmt, i))
                    if n > 0, let p = sqlite3_column_blob(stmt, i) { row[name] = .blob(Data(bytes: p, count: n)) }
                    else { row[name] = .blob(Data()) }
                default: row[name] = .null
                }
            }
            rows.append(row)
        }
        return rows
    }

    private func prepare(_ sql: String, _ params: [SQLValue]) throws -> OpaquePointer? {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw DatabaseError.prepare(sql, String(cString: sqlite3_errmsg(handle)))
        }
        for (i, p) in params.enumerated() {
            let idx = Int32(i + 1)
            switch p {
            case .null: sqlite3_bind_null(stmt, idx)
            case .int(let v): sqlite3_bind_int64(stmt, idx, v)
            case .double(let v): sqlite3_bind_double(stmt, idx, v)
            case .text(let v): sqlite3_bind_text(stmt, idx, v, -1, SQLITE_TRANSIENT_PTR)
            case .blob(let d):
                _ = d.withUnsafeBytes { buf in
                    sqlite3_bind_blob(stmt, idx, buf.baseAddress, Int32(d.count), SQLITE_TRANSIENT_PTR)
                }
            }
        }
        return stmt
    }

    // MARK: Document records (JSON collections)

    public func put<T: Encodable>(_ collection: String, id: String, _ value: T) throws {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        let json = String(data: try enc.encode(value), encoding: .utf8) ?? "{}"
        let now = Date().timeIntervalSince1970
        try run("""
            INSERT INTO records (collection, id, created, updated, json) VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(collection, id) DO UPDATE SET json = excluded.json, updated = excluded.updated;
            """, [.text(collection), .text(id), .double(now), .double(now), .text(json)])
    }

    public func get<T: Decodable>(_ collection: String, id: String, as type: T.Type) -> T? {
        guard let row = try? query("SELECT json FROM records WHERE collection = ? AND id = ?;", [.text(collection), .text(id)]).first,
              let s = row["json"]?.string else { return nil }
        return Self.decode(s, as: type)
    }

    public func all<T: Decodable>(_ collection: String, as type: T.Type) -> [T] {
        let rows = (try? query("SELECT json FROM records WHERE collection = ? ORDER BY updated DESC;", [.text(collection)])) ?? []
        return rows.compactMap { $0["json"]?.string }.compactMap { Self.decode($0, as: type) }
    }

    public func delete(_ collection: String, id: String) throws {
        try run("DELETE FROM records WHERE collection = ? AND id = ?;", [.text(collection), .text(id)])
    }

    public func deleteCollection(_ collection: String) throws {
        try run("DELETE FROM records WHERE collection = ?;", [.text(collection)])
    }

    public func count(_ collection: String) -> Int {
        let r = try? query("SELECT COUNT(*) AS n FROM records WHERE collection = ?;", [.text(collection)])
        return Int(r?.first?["n"]?.int ?? 0)
    }

    static func decode<T: Decodable>(_ s: String, as type: T.Type) -> T? {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .secondsSince1970
        return try? dec.decode(type, from: Data(s.utf8))
    }

    // MARK: Audit trail

    public func audit(_ category: String, _ action: String, _ detail: String) {
        _ = try? run("INSERT INTO audit (ts, category, action, detail) VALUES (?, ?, ?, ?);",
                     [.double(Date().timeIntervalSince1970), .text(category), .text(action), .text(detail)])
    }

    public struct AuditEntry: Identifiable, Sendable {
        public let id: Int64
        public let date: Date
        public let category: String
        public let action: String
        public let detail: String
    }

    public func auditEntries(limit: Int = 500, category: String? = nil) -> [AuditEntry] {
        let rows: [Row]
        if let category {
            rows = (try? query("SELECT * FROM audit WHERE category = ? ORDER BY id DESC LIMIT ?;", [.text(category), .int(Int64(limit))])) ?? []
        } else {
            rows = (try? query("SELECT * FROM audit ORDER BY id DESC LIMIT ?;", [.int(Int64(limit))])) ?? []
        }
        return rows.map {
            AuditEntry(id: $0["id"]?.int ?? 0, date: Date(timeIntervalSince1970: $0["ts"]?.double ?? 0),
                       category: $0["category"]?.string ?? "", action: $0["action"]?.string ?? "", detail: $0["detail"]?.string ?? "")
        }
    }

    /// Size on disk of the database files in bytes.
    public var fileSize: Int64 {
        let fm = FileManager.default
        return [path, path + "-wal", path + "-shm"].reduce(Int64(0)) { acc, p in
            acc + (((try? fm.attributesOfItem(atPath: p))?[.size] as? NSNumber)?.int64Value ?? 0)
        }
    }
}
