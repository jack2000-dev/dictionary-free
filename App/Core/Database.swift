import Foundation
import SQLite3

enum DictionaryError: LocalizedError {
    case cannotOpen(String)
    case unsupportedSchema(String)
    case query(String)
    case badBlock(Int)
    case noEntry(Int)

    var errorDescription: String? {
        switch self {
        case .cannotOpen(let reason): "The dictionary could not be opened: \(reason)"
        case .unsupportedSchema(let version): "The dictionary has schema version \(version), not 1."
        case .query(let reason): "The dictionary could not be read: \(reason)"
        case .badBlock(let id): "Dictionary block \(id) is damaged."
        case .noEntry(let id): "The dictionary has no entry \(id)."
        }
    }
}

/// A read-only connection. Not thread-safe: each actor owns one.
final class Database {
    fileprivate let handle: OpaquePointer

    init(url: URL) throws {
        // The bundle never changes while the app runs, so SQLite can skip locking and journal checks.
        let uri = url.absoluteString + "?immutable=1"
        let options = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX
        var handle: OpaquePointer?
        let status = sqlite3_open_v2(uri, &handle, options, nil)
        guard status == SQLITE_OK, let handle else {
            sqlite3_close_v2(handle)
            throw DictionaryError.cannotOpen(String(cString: sqlite3_errstr(status)))
        }
        self.handle = handle

        let version = try meta("schema_version") ?? "unknown"
        guard version == "1" else { throw DictionaryError.unsupportedSchema(version) }
    }

    deinit { sqlite3_close_v2(handle) }

    func meta(_ key: String) throws -> String? {
        var value: String?
        try Statement(self, "SELECT value FROM meta WHERE key = ?").forEachRow([.text(key)]) { value = $0.text(0) }
        return value
    }

    fileprivate var failure: DictionaryError { .query(String(cString: sqlite3_errmsg(handle))) }
}

/// A prepared statement that can run many times.
final class Statement {
    enum Value {
        case int(Int)
        case text(String)
    }

    private let database: Database
    private let handle: OpaquePointer

    init(_ database: Database, _ sql: String) throws {
        var handle: OpaquePointer?
        guard sqlite3_prepare_v2(database.handle, sql, -1, &handle, nil) == SQLITE_OK, let handle else {
            throw database.failure
        }
        self.database = database
        self.handle = handle
    }

    deinit { sqlite3_finalize(handle) }

    /// Runs the statement. Inside `body`, read the current row with `int`, `text` and `bytes`.
    func forEachRow(_ values: [Value] = [], _ body: (Statement) throws -> Void) throws {
        defer { sqlite3_reset(handle) }
        for (index, value) in values.enumerated() {
            guard bind(value, at: Int32(index + 1)) == SQLITE_OK else { throw database.failure }
        }
        while true {
            switch sqlite3_step(handle) {
            case SQLITE_ROW: try body(self)
            case SQLITE_DONE: return
            default: throw database.failure
            }
        }
    }

    func int(_ column: Int32) -> Int { Int(sqlite3_column_int64(handle, column)) }

    func text(_ column: Int32) -> String { String(decoding: bytes(column), as: UTF8.self) }

    /// Valid only until the next row.
    func bytes(_ column: Int32) -> UnsafeRawBufferPointer {
        let start = sqlite3_column_blob(handle, column)
        return UnsafeRawBufferPointer(start: start, count: Int(sqlite3_column_bytes(handle, column)))
    }

    private func bind(_ value: Value, at index: Int32) -> Int32 {
        switch value {
        case .int(let number):
            return sqlite3_bind_int64(handle, index, Int64(number))
        case .text(var text):
            // An explicit length keeps NUL characters inside the text.
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            return text.withUTF8 { utf8 in
                utf8.withMemoryRebound(to: CChar.self) {
                    sqlite3_bind_text(handle, index, $0.baseAddress, Int32($0.count), transient)
                }
            }
        }
    }
}
