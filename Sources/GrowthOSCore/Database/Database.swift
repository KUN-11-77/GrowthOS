import Foundation
import SQLite3

public let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public enum SQLValue: Equatable {
    case null
    case int(Int64)
    case double(Double)
    case text(String)
    case blob(Data)

    public static func bool(_ value: Bool) -> SQLValue { .int(value ? 1 : 0) }

    var isNull: Bool { if case .null = self { return true }; return false }
}

public struct Row {
    private let values: [String: SQLValue]
    private let ordered: [(String, SQLValue)]

    init(names: [String], values: [SQLValue]) {
        var map: [String: SQLValue] = [:]
        var list: [(String, SQLValue)] = []
        for (i, name) in names.enumerated() where i < values.count {
            map[name] = values[i]
            list.append((name, values[i]))
        }
        self.values = map
        self.ordered = list
    }

    public var jsonObject: [String: Any] {
        var object: [String: Any] = [:]
        for (key, value) in ordered {
            switch value {
            case .null: object[key] = NSNull()
            case .int(let v): object[key] = v
            case .double(let v): object[key] = v
            case .text(let v): object[key] = v
            case .blob(let v): object[key] = v.base64EncodedString()
            }
        }
        return object
    }

    public var allValues: [(String, SQLValue)] { ordered }

    public subscript(_ key: String) -> SQLValue? { values[key] }

    public func text(_ key: String) -> String? {
        guard case .text(let s)? = values[key] else { return nil }
        return s
    }

    public func requiredText(_ key: String) throws -> String {
        guard let s = text(key) else { throw DomainError.storage("缺少字段 \(key)") }
        return s
    }

    public func int(_ key: String) -> Int64? {
        switch values[key] {
        case .int(let i): return i
        case .double(let d): return Int64(d)
        default: return nil
        }
    }

    public func intOr(_ key: String, _ fallback: Int64 = 0) -> Int64 { int(key) ?? fallback }

    public func double(_ key: String) -> Double? {
        switch values[key] {
        case .double(let d): return d
        case .int(let i): return Double(i)
        default: return nil
        }
    }

    public func bool(_ key: String) -> Bool { intOr(key) != 0 }

    public func data(_ key: String) -> Data? {
        if case .blob(let d)? = values[key] { return d }
        return nil
    }
}

public final class Database {
    private var handle: OpaquePointer?
    private var transactionDepth = 0
    public let path: String

    public init(path: String) throws {
        self.path = path
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let rc = sqlite3_open_v2(path, &db, flags, nil)
        guard rc == SQLITE_OK, let db else {
            let message = db.map { String(cString: sqlite3_errmsg($0)) } ?? "无法打开数据库"
            if let db { sqlite3_close(db) }
            throw DomainError.storage("打开资料库失败：\(message)")
        }
        self.handle = db
        sqlite3_busy_timeout(db, 5000)
        try execute("PRAGMA foreign_keys = ON;")
        try execute("PRAGMA journal_mode = WAL;")
        try execute("PRAGMA synchronous = NORMAL;")
    }

    deinit { close() }

    public func close() {
        guard let handle else { return }
        sqlite3_close(handle)
        self.handle = nil
    }

    /// 恢复备份后重新打开同一路径。
    public func reopen() throws {
        close()
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let rc = sqlite3_open_v2(path, &db, flags, nil)
        guard rc == SQLITE_OK, let db else {
            let message = db.map { String(cString: sqlite3_errmsg($0)) } ?? "无法重新打开数据库"
            if let db { sqlite3_close(db) }
            throw DomainError.storage("重新打开资料库失败：\(message)")
        }
        self.handle = db
        sqlite3_busy_timeout(db, 5000)
        try execute("PRAGMA foreign_keys = ON;")
        try execute("PRAGMA journal_mode = WAL;")
        try execute("PRAGMA synchronous = NORMAL;")
    }

    private func currentHandle() throws -> OpaquePointer {
        guard let handle else { throw DomainError.storage("资料库已关闭") }
        return handle
    }

    public func execute(_ sql: String) throws {
        let db = try currentHandle()
        var errorMessage: UnsafeMutablePointer<CChar>?
        let rc = sqlite3_exec(db, sql, nil, nil, &errorMessage)
        if rc != SQLITE_OK {
            let message = errorMessage.map { String(cString: $0) } ?? String(cString: sqlite3_errmsg(db))
            sqlite3_free(errorMessage)
            throw DomainError.storage(message)
        }
    }

    public func run(_ sql: String, _ params: [SQLValue] = []) throws {
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        try bind(stmt, params)
        let rc = sqlite3_step(stmt)
        guard rc == SQLITE_DONE || rc == SQLITE_ROW else {
            throw DomainError.storage(String(cString: sqlite3_errmsg(try currentHandle())))
        }
    }

    public func query(_ sql: String, _ params: [SQLValue] = []) throws -> [Row] {
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        try bind(stmt, params)
        var rows: [Row] = []
        let columnCount = sqlite3_column_count(stmt)
        let count = Int(columnCount)
        var names: [String] = []
        for i in 0..<columnCount {
            names.append(String(cString: sqlite3_column_name(stmt, i)))
        }
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_DONE { break }
            guard rc == SQLITE_ROW else {
                throw DomainError.storage(String(cString: sqlite3_errmsg(try currentHandle())))
            }
            var values: [SQLValue] = []
            values.reserveCapacity(count)
            for i in 0..<columnCount {
                switch sqlite3_column_type(stmt, i) {
                case SQLITE_INTEGER:
                    values.append(.int(sqlite3_column_int64(stmt, i)))
                case SQLITE_FLOAT:
                    values.append(.double(sqlite3_column_double(stmt, i)))
                case SQLITE_TEXT:
                    if let c = sqlite3_column_text(stmt, i) {
                        values.append(.text(String(cString: c)))
                    } else {
                        values.append(.null)
                    }
                case SQLITE_BLOB:
                    let bytes = sqlite3_column_bytes(stmt, i)
                    if let raw = sqlite3_column_blob(stmt, i), bytes > 0 {
                        values.append(.blob(Data(bytes: raw, count: Int(bytes))))
                    } else {
                        values.append(.blob(Data()))
                    }
                default:
                    values.append(.null)
                }
            }
            rows.append(Row(names: names, values: values))
        }
        return rows
    }

    public func scalarInt(_ sql: String, _ params: [SQLValue] = []) throws -> Int64 {
        try query(sql, params).first?.int("v") ?? 0
    }

    public func scalarText(_ sql: String, _ params: [SQLValue] = []) throws -> String? {
        try query(sql, params).first?.text("v")
    }

    public var lastInsertRowID: Int64 {
        guard let handle else { return 0 }
        return sqlite3_last_insert_rowid(handle)
    }

    public var changes: Int {
        guard let handle else { return 0 }
        return Int(sqlite3_changes(handle))
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        let db = try currentHandle()
        var stmt: OpaquePointer?
        let rc = sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
        guard rc == SQLITE_OK, let stmt else {
            throw DomainError.storage(String(cString: sqlite3_errmsg(db)))
        }
        return stmt
    }

    private func bind(_ stmt: OpaquePointer, _ params: [SQLValue]) throws {
        for (index, value) in params.enumerated() {
            let i = Int32(index + 1)
            let rc: Int32
            switch value {
            case .null: rc = sqlite3_bind_null(stmt, i)
            case .int(let v): rc = sqlite3_bind_int64(stmt, i, v)
            case .double(let v): rc = sqlite3_bind_double(stmt, i, v)
            case .text(let v): rc = sqlite3_bind_text(stmt, i, v, -1, SQLITE_TRANSIENT)
            case .blob(let v):
                rc = v.withUnsafeBytes { buf in
                    sqlite3_bind_blob(stmt, i, buf.baseAddress, Int32(v.count), SQLITE_TRANSIENT)
                }
            }
            if rc != SQLITE_OK {
                throw DomainError.storage("参数绑定失败（第 \(index + 1) 个）")
            }
        }
    }

    /// 支持嵌套的事务（内层使用 SAVEPOINT）。
    @discardableResult
    public func transaction<T>(_ body: () throws -> T) throws -> T {
        let db = try currentHandle()
        let depth = transactionDepth
        if depth == 0 {
            try execute("BEGIN IMMEDIATE;")
        } else {
            try execute("SAVEPOINT sp_\(depth);")
        }
        transactionDepth += 1
        do {
            let result = try body()
            transactionDepth -= 1
            if depth == 0 {
                try execute("COMMIT;")
            } else {
                try execute("RELEASE sp_\(depth);")
            }
            return result
        } catch {
            transactionDepth -= 1
            if depth == 0 {
                try? execute("ROLLBACK;")
            } else {
                try? execute("ROLLBACK TO sp_\(depth);")
                try? execute("RELEASE sp_\(depth);")
            }
            _ = db
            throw error
        }
    }

    public func integrityCheck() throws -> String {
        try query("PRAGMA integrity_check;").first?.text("integrity_check") ?? "unknown"
    }

    public func foreignKeyViolations() throws -> Int64 {
        try scalarInt("SELECT COUNT(*) AS v FROM pragma_foreign_key_check;")
    }

    /// SQLite 在线备份 API：生成一致性快照。
    public func backup(to destination: String) throws {
        let src = try currentHandle()
        var dest: OpaquePointer?
        let rc = sqlite3_open_v2(destination, &dest, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil)
        guard rc == SQLITE_OK, let dest else {
            throw DomainError.storage("无法创建备份文件")
        }
        defer { sqlite3_close(dest) }
        guard let backup = sqlite3_backup_init(dest, "main", src, "main") else {
            throw DomainError.storage("无法初始化备份：\(String(cString: sqlite3_errmsg(dest)))")
        }
        let step = sqlite3_backup_step(backup, -1)
        sqlite3_backup_finish(backup)
        guard step == SQLITE_DONE else {
            throw DomainError.storage("备份失败：\(String(cString: sqlite3_errmsg(dest)))")
        }
        sqlite3_busy_timeout(dest, 1000)
        _ = sqlite3_exec(dest, "PRAGMA wal_checkpoint(TRUNCATE);", nil, nil, nil)
    }

    public func schemaVersion() throws -> Int {
        try Int(scalarInt("SELECT COALESCE(MAX(version), 0) AS v FROM schema_migrations;"))
    }
}

/// 统一读写入口：串行化访问，业务层不接触 SQL。
public final class DatabasePool {
    public let database: Database
    private let lock = NSRecursiveLock()

    public init(path: String) throws {
        self.database = try Database(path: path)
    }

    public func read<T>(_ body: (Database) throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body(database)
    }

    public func write<T>(_ body: (Database) throws -> T) throws -> T {
        lock.lock()
        defer { lock.unlock() }
        return try database.transaction { try body(database) }
    }

    public func close() { database.close() }

    public func closeDatabase() { database.close() }

    public func reopenDatabase() throws { try database.reopen() }
}
