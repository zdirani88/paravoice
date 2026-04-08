import Foundation
import SQLite3

struct HistoryEntry: Identifiable {
    let id: Int64
    let timestamp: Date
    let text: String
    let characterCount: Int
    let latencyMs: Int
    let sourceApp: String
    let mode: String
    let destination: String
    let sendStatus: String
    let retryCount: Int
}

final class HistoryStore: ObservableObject {
    @Published private(set) var entries: [HistoryEntry] = []
    private var db: OpaquePointer?

    init() {
        openDatabase()
        createTableIfNeeded()
        loadRecent()
    }
    func insert(
        text: String,
        latencyMs: Int,
        sourceApp: String,
        mode: RecordingMode,
        destination: String,
        sendStatus: String,
        retryCount: Int
    ) {
        guard let db else { return }
        let sql = """
        INSERT INTO history(timestamp, text, character_count, latency_ms, source_app, mode, destination, send_status, retry_count)
        VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?);
        """
        var statement: OpaquePointer?

        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(statement) }

        sqlite3_bind_double(statement, 1, Date().timeIntervalSince1970)
        sqlite3_bind_text(statement, 2, text, -1, SQLITE_TRANSIENT)
        sqlite3_bind_int(statement, 3, Int32(text.count))
        sqlite3_bind_int(statement, 4, Int32(latencyMs))
        sqlite3_bind_text(statement, 5, sourceApp, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(statement, 6, mode.rawValue, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(statement, 7, destination, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(statement, 8, sendStatus, -1, SQLITE_TRANSIENT)
        sqlite3_bind_int(statement, 9, Int32(retryCount))

        guard sqlite3_step(statement) == SQLITE_DONE else { return }

        pruneToLimit(500)
        loadRecent()
    }

    func search(query: String) -> [HistoryEntry] {
        if query.isEmpty {
            return entries
        }

        return entries.filter { $0.text.localizedCaseInsensitiveContains(query) }
    }

    private func openDatabase() {
        let fileManager = FileManager.default
        let supportDirectory = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/ParaVoice", isDirectory: true)
        try? fileManager.createDirectory(at: supportDirectory, withIntermediateDirectories: true)

        let dbURL = supportDirectory.appendingPathComponent("history.sqlite")
        sqlite3_open(dbURL.path, &db)
    }

    private func createTableIfNeeded() {
        let sql = """
        CREATE TABLE IF NOT EXISTS history(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            timestamp DOUBLE NOT NULL,
            text TEXT NOT NULL,
            character_count INTEGER NOT NULL,
            latency_ms INTEGER NOT NULL,
            source_app TEXT NOT NULL,
            mode TEXT NOT NULL DEFAULT 'dictation',
            destination TEXT NOT NULL DEFAULT 'cursor',
            send_status TEXT NOT NULL DEFAULT 'sent',
            retry_count INTEGER NOT NULL DEFAULT 0
        );
        """
        sqlite3_exec(db, sql, nil, nil, nil)
        sqlite3_exec(db, "ALTER TABLE history ADD COLUMN mode TEXT NOT NULL DEFAULT 'dictation';", nil, nil, nil)
        sqlite3_exec(db, "ALTER TABLE history ADD COLUMN destination TEXT NOT NULL DEFAULT 'cursor';", nil, nil, nil)
        sqlite3_exec(db, "ALTER TABLE history ADD COLUMN send_status TEXT NOT NULL DEFAULT 'sent';", nil, nil, nil)
        sqlite3_exec(db, "ALTER TABLE history ADD COLUMN retry_count INTEGER NOT NULL DEFAULT 0;", nil, nil, nil)
    }

    private func loadRecent() {
        guard let db else { return }
        let sql = """
        SELECT id, timestamp, text, character_count, latency_ms, source_app, mode, destination, send_status, retry_count
        FROM history
        ORDER BY id DESC
        LIMIT 20;
        """
        var statement: OpaquePointer?
        var loaded: [HistoryEntry] = []

        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(statement) }

        while sqlite3_step(statement) == SQLITE_ROW {
            let id = sqlite3_column_int64(statement, 0)
            let timestamp = Date(timeIntervalSince1970: sqlite3_column_double(statement, 1))
            let text = String(cString: sqlite3_column_text(statement, 2))
            let characterCount = Int(sqlite3_column_int(statement, 3))
            let latencyMs = Int(sqlite3_column_int(statement, 4))
            let sourceApp = String(cString: sqlite3_column_text(statement, 5))
            let mode = String(cString: sqlite3_column_text(statement, 6))
            let destination = String(cString: sqlite3_column_text(statement, 7))
            let sendStatus = String(cString: sqlite3_column_text(statement, 8))
            let retryCount = Int(sqlite3_column_int(statement, 9))

            loaded.append(
                HistoryEntry(
                    id: id,
                    timestamp: timestamp,
                    text: text,
                    characterCount: characterCount,
                    latencyMs: latencyMs,
                    sourceApp: sourceApp,
                    mode: mode,
                    destination: destination,
                    sendStatus: sendStatus,
                    retryCount: retryCount
                )
            )
        }

        entries = loaded
    }

    private func pruneToLimit(_ limit: Int) {
        let sql = """
        DELETE FROM history
        WHERE id NOT IN (
            SELECT id FROM history ORDER BY id DESC LIMIT ?
        );
        """
        var statement: OpaquePointer?

        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(statement) }

        sqlite3_bind_int(statement, 1, Int32(limit))
        sqlite3_step(statement)
    }
}

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
