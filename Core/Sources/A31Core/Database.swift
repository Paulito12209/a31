import Foundation
#if canImport(SQLite3)
import SQLite3
#else
import CSQLite
#endif

public struct DatabaseError: Error, CustomStringConvertible {
    public let description: String
}

public enum SQLValue: Equatable {
    case text(String), int(Int), real(Double), null

    static func opt(_ s: String?) -> SQLValue { s.map(SQLValue.text) ?? .null }
    static func opt(_ d: Date?) -> SQLValue { d.map { .text(Dates.iso($0)) } ?? .null }
    static func opt(_ d: Double?) -> SQLValue { d.map(SQLValue.real) ?? .null }
    static func date(_ d: Date) -> SQLValue { .text(Dates.iso(d)) }
    static func bool(_ b: Bool) -> SQLValue { .int(b ? 1 : 0) }

    var string: String? { if case .text(let s) = self { return s } else { return nil } }
}

/// Für die Umzugsdatei. Leere Felder stehen dort nicht.
extension SQLValue: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) { self = .text(s) } else if let i = try? c.decode(Int.self) { self = .int(i) } else { self = .real(try c.decode(Double.self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .text(let s): try c.encode(s)
        case .int(let i): try c.encode(i)
        case .real(let d): try c.encode(d)
        case .null: try c.encodeNil()
        }
    }
}

/// Eine Ergebniszeile, Zugriff über den Spaltennamen.
struct SQLRow {
    let values: [String: SQLValue]
    func string(_ k: String) -> String? { values[k]?.string }
    func int(_ k: String) -> Int? {
        switch values[k] {
        case .int(let i)?: return i
        case .real(let d)?: return Int(exactly: d.rounded(.towardZero)) // zu große Zahlen: nil statt Absturz
        default: return nil
        }
    }
    func double(_ k: String) -> Double? {
        switch values[k] {
        case .int(let i)?: return Double(i)
        case .real(let d)?: return d
        default: return nil
        }
    }
    func date(_ k: String) -> Date? { string(k).flatMap(Dates.parseISO) }
}

/// Dünner Aufsatz auf das in iOS eingebaute SQLite.
final class Database {
    private var handle: OpaquePointer?
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(path: String) throws {
        guard sqlite3_open_v2(path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            let text = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "Datenbank nicht lesbar"
            sqlite3_close(handle)
            handle = nil
            throw DatabaseError(description: text)
        }
        sqlite3_busy_timeout(handle, 3000)
    }

    deinit { sqlite3_close(handle) }

    private var message: String { String(cString: sqlite3_errmsg(handle)) }

    /// Mehrere Befehle ohne Werte.
    func execute(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw DatabaseError(description: message) }
    }

    @discardableResult
    func run(_ sql: String, _ values: [SQLValue] = []) throws -> Int {
        _ = try rows(sql, values)
        return Int(sqlite3_changes(handle))
    }

    func rows(_ sql: String, _ values: [SQLValue] = []) throws -> [SQLRow] {
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &st, nil) == SQLITE_OK else { throw DatabaseError(description: message) }
        defer { sqlite3_finalize(st) }
        for (i, v) in values.enumerated() {
            let n = Int32(i + 1)
            let rc: Int32
            switch v {
            case .text(let s): rc = sqlite3_bind_text(st, n, s, -1, Self.transient)
            case .int(let x): rc = sqlite3_bind_int64(st, n, Int64(x))
            case .real(let x): rc = sqlite3_bind_double(st, n, x)
            case .null: rc = sqlite3_bind_null(st, n)
            }
            guard rc == SQLITE_OK else { throw DatabaseError(description: message) }
        }
        let names = (0..<sqlite3_column_count(st)).map { String(cString: sqlite3_column_name(st, $0)) }
        var out: [SQLRow] = []
        while true {
            let rc = sqlite3_step(st)
            if rc == SQLITE_DONE { return out }
            guard rc == SQLITE_ROW else { throw DatabaseError(description: message) }
            var values: [String: SQLValue] = [:]
            for (i, name) in names.enumerated() {
                let c = Int32(i)
                switch sqlite3_column_type(st, c) {
                case SQLITE_INTEGER: values[name] = .int(Int(sqlite3_column_int64(st, c)))
                case SQLITE_FLOAT: values[name] = .real(sqlite3_column_double(st, c))
                case SQLITE_TEXT: values[name] = .text(String(cString: sqlite3_column_text(st, c)))
                default: values[name] = .null
                }
            }
            out.append(SQLRow(values: values))
        }
    }

    func transaction(_ body: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE")
        do {
            try body()
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }
}
