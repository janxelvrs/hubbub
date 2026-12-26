import Foundation
import SQLite3

/// The latest dictations as text in a small SQLite file. Audio is never stored.
@MainActor
@Observable
final class HistoryStore {
    struct Entry: Identifiable, Equatable {
        let id: Int64
        let date: Date
        let duration: Double
        let text: String
    }

    static let limit = 500
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private(set) var entries: [Entry] = []
    @ObservationIgnored private nonisolated(unsafe) var db: OpaquePointer?

    init(file: URL = Settings.dataFolder.appending(path: "history.sqlite")) {
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard sqlite3_open(file.path, &db) == SQLITE_OK else {
            NSLog("History unavailable: %@", String(cString: sqlite3_errmsg(db)))
            sqlite3_close(db)
            db = nil
            return
        }
        // Another program may be reading the file, so wait instead of failing.
        sqlite3_busy_timeout(db, 2000)
        // secure_delete: deleted dictations do not remain readable in the file.
        run("PRAGMA secure_delete = ON")
        run("CREATE TABLE IF NOT EXISTS dictation (id INTEGER PRIMARY KEY, date REAL NOT NULL, duration REAL NOT NULL, text TEXT NOT NULL)")
        reload()
    }

    deinit { sqlite3_close(db) }

    func add(_ text: String, duration: Double, date: Date = .now) {
        run("INSERT INTO dictation (date, duration, text) VALUES (?, ?, ?)", bind: {
            sqlite3_bind_double($0, 1, date.timeIntervalSince1970)
            sqlite3_bind_double($0, 2, duration)
            sqlite3_bind_text($0, 3, text, -1, Self.transient)
        })
        run("DELETE FROM dictation WHERE id NOT IN (SELECT id FROM dictation ORDER BY id DESC LIMIT \(Self.limit))")
        reload()
    }

    func delete(_ id: Int64) {
        run("DELETE FROM dictation WHERE id = ?", bind: { sqlite3_bind_int64($0, 1, id) })
        reload()
    }

    func deleteAll() {
        run("DELETE FROM dictation")
        reload()
    }

    private func reload() {
        var loaded: [Entry] = []
        let complete = run("SELECT id, date, duration, text FROM dictation ORDER BY id DESC", row: {
            loaded.append(Entry(
                id: sqlite3_column_int64($0, 0),
                date: Date(timeIntervalSince1970: sqlite3_column_double($0, 1)),
                duration: sqlite3_column_double($0, 2),
                text: String(cString: sqlite3_column_text($0, 3))))
        })
        // After an error, keep showing what we know instead of an empty history.
        if complete { entries = loaded }
    }

    @discardableResult
    private func run(_ sql: String, bind: (OpaquePointer?) -> Void = { _ in }, row: (OpaquePointer?) -> Void = { _ in }) -> Bool {
        guard let db else { return false }
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            NSLog("History: %@", String(cString: sqlite3_errmsg(db)))
            return false
        }
        bind(statement)
        var status = sqlite3_step(statement)
        while status == SQLITE_ROW {
            row(statement)
            status = sqlite3_step(statement)
        }
        if status != SQLITE_DONE { NSLog("History: %@", String(cString: sqlite3_errmsg(db))) }
        return status == SQLITE_DONE
    }
}
