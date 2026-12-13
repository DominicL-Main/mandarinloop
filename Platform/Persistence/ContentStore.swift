import Foundation
import Observation
import MandarinCore

struct SeedContent {
    var lemmas: [Lemma] = []
    var clips: [Clip] = []
    var units: [LessonUnit] = []
    var lessons: [Lesson] = []
    var rolePlays: [RolePlay] = []
    var tonePairs: [TonePair] = []
    var aiDefaults: AIDefaults = .empty
}

struct DictionaryExample: Identifiable {
    var id: String { line.id }
    var clip: Clip
    var line: ClipLine
}

/// All content the app can show, loaded from the bundled seed and imported into
/// SQLite for fast search. Unreachable downloads never break this path.
@MainActor
@Observable
final class ContentStore {
    private(set) var lemmas: [Lemma] = []
    private(set) var clips: [Clip] = []
    private(set) var units: [LessonUnit] = []
    private(set) var lessons: [Lesson] = []
    private(set) var rolePlays: [RolePlay] = []
    private(set) var tonePairs: [TonePair] = []
    private(set) var aiDefaults: AIDefaults = .empty
    private(set) var isLoaded: Bool = false
    private(set) var contentVersion: Int = 0
    private(set) var loadError: String?
    private(set) var databaseError: String?

    private var lemmaByID: [Int: Lemma] = [:]
    private var clipByID: [String: Clip] = [:]
    private var database: ContentDatabase?

    init(bundle: Bundle = .main, importDatabase: Bool = true, storageDirectory: URL? = nil) {
        self.bundle = bundle
        let seed = Self.loadSeed(from: bundle)
        self.lemmas = seed.lemmas
        self.clips = seed.clips
        self.units = seed.units
        self.lessons = seed.lessons
        self.rolePlays = seed.rolePlays
        self.tonePairs = seed.tonePairs
        self.aiDefaults = seed.aiDefaults
        self.contentVersion = AppConfig.seedContentVersion
        rebuildIndexes()
        self.isLoaded = !lemmas.isEmpty || !clips.isEmpty

        if seed.lemmas.isEmpty || seed.clips.isEmpty {
            loadError = "The bundled lesson content is missing. Reinstall the app."
        }

        if importDatabase {
            let directory = storageDirectory ?? Self.defaultStorageDirectory()
            if let directory = directory {
                do {
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    let path = directory.appendingPathComponent("content.sqlite").path
                    let db = try ContentDatabase(path: path)
                    try db.importContent(
                        lemmas: lemmas,
                        clips: clips,
                        units: units,
                        lessons: lessons,
                        rolePlays: rolePlays,
                        tonePairs: tonePairs,
                        version: AppConfig.seedContentVersion
                    )
                    self.database = db
                } catch {
                    databaseError = "Dictionary cache unavailable. Search still works."
                }
            }
        }
    }

    private let bundle: Bundle

    // MARK: - Lookups

    func lemma(id: Int?) -> Lemma? {
        guard let id = id else { return nil }
        return lemmaByID[id]
    }

    func clip(id: String?) -> Clip? {
        guard let id = id else { return nil }
        return clipByID[id]
    }

    func lesson(id: String) -> Lesson? {
        lessons.first { $0.id == id }
    }

    func unit(id: String) -> LessonUnit? {
        units.first { $0.id == id }
    }

    func rolePlay(id: String) -> RolePlay? {
        rolePlays.first { $0.id == id }
    }

    func tonePair(id: String?) -> TonePair? {
        guard let id = id else { return nil }
        return tonePairs.first { $0.id == id }
    }

    var topics: [String] {
        Array(Set(clips.map(\.topic))).sorted()
    }

    var levels: [Int] {
        Array(Set(clips.map(\.level))).sorted()
    }

    func lessons(inUnit unitID: String) -> [Lesson] {
        lessons.filter { $0.unitID == unitID }.sorted { $0.idx < $1.idx }
    }

    func examples(containing lemmaID: Int, limit: Int = 3) -> [DictionaryExample] {
        var result: [DictionaryExample] = []
        for clip in clips {
            for line in clip.lines where line.tokens.contains(where: { $0.lemmaID == lemmaID }) {
                result.append(DictionaryExample(clip: clip, line: line))
                if result.count >= limit { return result }
            }
        }
        return result
    }

    // MARK: - Dictionary

    func search(_ rawQuery: String, limit: Int = 40) -> [Lemma] {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        if let ids = database?.searchIDs(query, limit: limit), !ids.isEmpty {
            return ids.compactMap { lemmaByID[$0] }
        }
        let plain = PinyinFormatter.plain(query)
        let lowered = query.lowercased()
        let results = lemmas.filter { lemma in
            if lemma.hanzi.contains(query) || lemma.hanziTrad.contains(query) { return true }
            if !plain.isEmpty && PinyinFormatter.plain(lemma.pinyin).contains(plain) { return true }
            if lemma.pinyin.lowercased().contains(lowered) { return true }
            if lemma.gloss.lowercased().contains(lowered) { return true }
            return false
        }
        return Array(results.sorted { $0.freq < $1.freq }.prefix(limit))
    }

    // MARK: - Loading

    private static func loadSeed(from bundle: Bundle) -> SeedContent {
        var seed = SeedContent()
        seed.lemmas = decode("lemmas_seed", from: bundle, as: [Lemma].self) ?? []
        seed.clips = decode("clips_seed", from: bundle, as: [Clip].self) ?? []
        if let file = decode("lessons_unit1", from: bundle, as: LessonUnitFile.self) {
            seed.units = [file.unit]
            seed.lessons = file.lessons.map { lesson in
                var copy = lesson
                if copy.unitID.isEmpty { copy.unitID = file.unit.id }
                return copy
            }
        }
        seed.rolePlays = decode("roleplays", from: bundle, as: [RolePlay].self) ?? []
        seed.tonePairs = decode("tone_pairs", from: bundle, as: [TonePair].self) ?? []
        seed.aiDefaults = decode("ai_defaults", from: bundle, as: AIDefaults.self) ?? .empty
        return seed
    }

    private static func decode<T: Decodable>(_ name: String, from bundle: Bundle, as type: T.Type) -> T? {
        guard let url = bundle.url(forResource: name, withExtension: "json") else { return nil }
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func defaultStorageDirectory() -> URL? {
        let fileManager = FileManager.default
        guard let base = try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ) else { return nil }
        return base.appendingPathComponent("MandarinLoop", isDirectory: true)
    }

    private func rebuildIndexes() {
        lemmaByID = Dictionary(lemmas.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        clipByID = Dictionary(clips.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func apply(pack clips: [Clip], lemmas: [Lemma]) {
        for clip in clips {
            if let index = self.clips.firstIndex(where: { $0.id == clip.id }) {
                self.clips[index] = clip
            } else {
                self.clips.append(clip)
            }
        }
        for lemma in lemmas {
            if let index = self.lemmas.firstIndex(where: { $0.id == lemma.id }) {
                self.lemmas[index] = lemma
            } else {
                self.lemmas.append(lemma)
            }
        }
        rebuildIndexes()
    }
}
