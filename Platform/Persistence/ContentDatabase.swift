import Foundation
import GRDB
import MandarinCore

/// Read-only content lives here: lemmas, clips, lessons, role-plays and tone
/// pairs. The seed JSON is the source of truth; this database is a local cache
/// that makes dictionary search fast and imports future packs idempotently.
final class ContentDatabase {
    private let queue: DatabaseQueue

    init(path: String) throws {
        self.queue = try DatabaseQueue(path: path)
    }

    func importContent(
        lemmas: [Lemma],
        clips: [Clip],
        units: [LessonUnit],
        lessons: [Lesson],
        rolePlays: [RolePlay],
        tonePairs: [TonePair],
        version: Int
    ) throws {
        try queue.write { db in
            try Self.createSchema(db)
            let current = (try? Int.fetchOne(db, sql: "SELECT value FROM meta WHERE key = 'content_version'")) ?? 0
            if current == version { return }

            for table in [
                "clip_tokens", "clip_lines", "clip_lemmas", "quiz_items", "clips",
                "lessons", "units", "roleplays", "tone_pairs", "lemmas",
            ] {
                try db.execute(sql: "DELETE FROM \(table)")
            }

            for lemma in lemmas {
                let defsJSON = Self.encode(lemma.defs)
                let defsText = lemma.defs.joined(separator: " ")
                try db.execute(
                    sql: """
                    INSERT OR REPLACE INTO lemmas
                    (id, hanzi, hanzi_trad, pinyin, pinyin_num, pinyin_plain, pos, hsk, freq, defs_json, defs_text, is_proper)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    arguments: [
                        lemma.id, lemma.hanzi, lemma.hanziTrad, lemma.pinyin, lemma.pinyinNum,
                        PinyinFormatter.plain(lemma.pinyin), lemma.pos, lemma.hsk, lemma.freq,
                        defsJSON, defsText, lemma.isProper,
                    ]
                )
            }

            for unit in units {
                try db.execute(
                    sql: "INSERT OR REPLACE INTO units (id, idx, title, level) VALUES (?, ?, ?, ?)",
                    arguments: [unit.id, unit.idx, unit.title, unit.level]
                )
            }

            for clip in clips {
                try db.execute(
                    sql: """
                    INSERT OR REPLACE INTO clips
                    (id, title, level, topic, duration_ms, media_kind, media_url, media_sha256, media_bytes,
                     creator, license_id, attribution, pack_id, version, is_seed)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    arguments: [
                        clip.id, clip.title, clip.level, clip.topic, clip.durationMs,
                        clip.media.kind.rawValue, clip.media.url, clip.media.sha256, clip.media.bytes,
                        clip.creator, clip.license.id, clip.license.attribution, "seed", clip.version, clip.isSeed,
                    ]
                )

                for line in clip.lines {
                    let refJSON: String? = line.refF0.flatMap { values in
                        (try? JSONEncoder().encode(values)).flatMap { String(data: $0, encoding: .utf8) }
                    }
                    try db.execute(
                        sql: """
                        INSERT OR REPLACE INTO clip_lines
                        (id, clip_id, idx, start_ms, end_ms, hanzi, hanzi_trad, pinyin, en, audio_url, ref_f0_json)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                        arguments: [
                            line.id, clip.id, line.idx, line.startMs, line.endMs, line.hanzi,
                            line.hanziTrad, line.pinyin, line.en, nil, refJSON,
                        ]
                    )
                    for (index, token) in line.tokens.enumerated() {
                        try db.execute(
                            sql: """
                            INSERT OR REPLACE INTO clip_tokens
                            (line_id, idx, surface, surface_trad, pinyin, lemma_id, start_ms, end_ms)
                            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                            """,
                            arguments: [
                                line.id, index, token.surface, token.surfaceTrad, token.pinyin,
                                token.lemmaID, token.startMs, token.endMs,
                            ]
                        )
                    }
                }

                for lemmaID in clip.lemmaIDs {
                    try db.execute(
                        sql: "INSERT OR IGNORE INTO clip_lemmas (clip_id, lemma_id) VALUES (?, ?)",
                        arguments: [clip.id, lemmaID]
                    )
                }

                for (index, quiz) in clip.quiz.enumerated() {
                    let payload = Self.encode(quiz)
                    try db.execute(
                        sql: "INSERT OR REPLACE INTO quiz_items (id, clip_id, type, payload_json) VALUES (?, ?, ?, ?)",
                        arguments: ["\(clip.id)_q\(index)", clip.id, quiz.type, payload]
                    )
                }
            }

            for lesson in lessons {
                let payload = Self.encode(lesson.steps)
                try db.execute(
                    sql: """
                    INSERT OR REPLACE INTO lessons (id, unit_id, idx, title, minutes, payload_json)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """,
                    arguments: [lesson.id, lesson.unitID, lesson.idx, lesson.title, lesson.minutes, payload]
                )
            }

            for rolePlay in rolePlays {
                try db.execute(
                    sql: "INSERT OR REPLACE INTO roleplays (id, title, level, payload_json) VALUES (?, ?, ?, ?)",
                    arguments: [rolePlay.id, rolePlay.title, rolePlay.level, Self.encode(rolePlay)]
                )
            }

            for pair in tonePairs {
                try db.execute(
                    sql: "INSERT OR REPLACE INTO tone_pairs (id, kind, payload_json) VALUES (?, ?, ?)",
                    arguments: [pair.id, pair.kind, Self.encode(pair)]
                )
            }

            try db.execute(
                sql: "INSERT OR REPLACE INTO meta (key, value) VALUES ('content_version', ?)",
                arguments: [String(version)]
            )

            // FTS5 is an optimisation for future packs. If the system SQLite
            // lacks the trigram tokenizer, LIKE search still works.
            do {
                try db.execute(sql: """
                    CREATE VIRTUAL TABLE IF NOT EXISTS lemmas_fts USING fts5(
                        hanzi, hanzi_trad, pinyin_plain, defs_text, tokenize='trigram'
                    )
                    """)
                try db.execute(sql: "DELETE FROM lemmas_fts")
                try db.execute(sql: """
                    INSERT INTO lemmas_fts (rowid, hanzi, hanzi_trad, pinyin_plain, defs_text)
                    SELECT id, hanzi, hanzi_trad, pinyin_plain, defs_text FROM lemmas
                    """)
            } catch {
                // Keep the normal table search. This is not a fatal condition.
            }
        }
    }

    func searchIDs(_ rawQuery: String, limit: Int = 60) -> [Int] {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        let plain = PinyinFormatter.plain(query)
        return (try? queue.read { db in
            let pattern = "%\(query)%"
            let plainPattern = "%\(plain)%"
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT id FROM lemmas
                WHERE hanzi LIKE ? OR hanzi_trad LIKE ? OR pinyin LIKE ?
                   OR pinyin_plain LIKE ? OR defs_text LIKE ?
                ORDER BY freq ASC
                LIMIT ?
                """,
                arguments: [pattern, pattern, pattern, plainPattern, pattern, limit]
            )
            return rows.map { row in
                let id: Int = row["id"]
                return id
            }
        }) ?? []
    }

    private static func createSchema(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE IF NOT EXISTS lemmas(
                id INTEGER PRIMARY KEY,
                hanzi TEXT NOT NULL,
                hanzi_trad TEXT NOT NULL,
                pinyin TEXT NOT NULL DEFAULT '',
                pinyin_num TEXT NOT NULL DEFAULT '',
                pinyin_plain TEXT NOT NULL DEFAULT '',
                pos TEXT NOT NULL DEFAULT '',
                hsk INTEGER NOT NULL DEFAULT 0,
                freq INTEGER NOT NULL DEFAULT 0,
                defs_json TEXT NOT NULL DEFAULT '[]',
                defs_text TEXT NOT NULL DEFAULT '',
                is_proper INTEGER NOT NULL DEFAULT 0
            )
        """)
        try db.execute(sql: """
            CREATE TABLE IF NOT EXISTS clips(
                id TEXT PRIMARY KEY, title TEXT NOT NULL, level INTEGER NOT NULL, topic TEXT NOT NULL,
                duration_ms INTEGER NOT NULL, media_kind TEXT NOT NULL, media_url TEXT, media_sha256 TEXT,
                media_bytes INTEGER NOT NULL DEFAULT 0, creator TEXT NOT NULL DEFAULT '',
                license_id TEXT NOT NULL DEFAULT '', attribution TEXT NOT NULL DEFAULT '',
                pack_id TEXT NOT NULL DEFAULT 'seed', version INTEGER NOT NULL DEFAULT 1,
                is_seed INTEGER NOT NULL DEFAULT 0
            )
        """)
        try db.execute(sql: """
            CREATE TABLE IF NOT EXISTS clip_lines(
                id TEXT PRIMARY KEY, clip_id TEXT NOT NULL, idx INTEGER NOT NULL,
                start_ms INTEGER NOT NULL, end_ms INTEGER NOT NULL, hanzi TEXT NOT NULL,
                hanzi_trad TEXT NOT NULL DEFAULT '', pinyin TEXT NOT NULL DEFAULT '',
                en TEXT NOT NULL DEFAULT '', audio_url TEXT, ref_f0_json TEXT
            )
        """)
        try db.execute(sql: """
            CREATE TABLE IF NOT EXISTS clip_tokens(
                line_id TEXT NOT NULL, idx INTEGER NOT NULL, surface TEXT NOT NULL,
                surface_trad TEXT NOT NULL DEFAULT '', pinyin TEXT NOT NULL DEFAULT '',
                lemma_id INTEGER, start_ms INTEGER NOT NULL DEFAULT 0, end_ms INTEGER NOT NULL DEFAULT 0,
                PRIMARY KEY(line_id, idx)
            )
        """)
        try db.execute(sql: """
            CREATE TABLE IF NOT EXISTS clip_lemmas(
                clip_id TEXT NOT NULL, lemma_id INTEGER NOT NULL,
                PRIMARY KEY(clip_id, lemma_id)
            )
        """)
        try db.execute(sql: """
            CREATE TABLE IF NOT EXISTS quiz_items(
                id TEXT PRIMARY KEY, clip_id TEXT NOT NULL, type TEXT NOT NULL,
                payload_json TEXT NOT NULL DEFAULT '{}'
            )
        """)
        try db.execute(sql: """
            CREATE TABLE IF NOT EXISTS lessons(
                id TEXT PRIMARY KEY, unit_id TEXT NOT NULL, idx INTEGER NOT NULL,
                title TEXT NOT NULL, minutes INTEGER NOT NULL DEFAULT 5,
                payload_json TEXT NOT NULL DEFAULT '[]'
            )
        """)
        try db.execute(sql: """
            CREATE TABLE IF NOT EXISTS units(
                id TEXT PRIMARY KEY, idx INTEGER NOT NULL, title TEXT NOT NULL, level INTEGER NOT NULL
            )
        """)
        try db.execute(sql: """
            CREATE TABLE IF NOT EXISTS roleplays(
                id TEXT PRIMARY KEY, title TEXT NOT NULL, level INTEGER NOT NULL,
                payload_json TEXT NOT NULL DEFAULT '{}'
            )
        """)
        try db.execute(sql: """
            CREATE TABLE IF NOT EXISTS tone_pairs(
                id TEXT PRIMARY KEY, kind TEXT NOT NULL, payload_json TEXT NOT NULL DEFAULT '{}'
            )
        """)
        try db.execute(sql: "CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT NOT NULL)")
    }

    private static func encode<T: Encodable>(_ value: T) -> String {
        guard let data = try? JSONEncoder().encode(value) else { return "null" }
        return String(data: data, encoding: .utf8) ?? "null"
    }
}
