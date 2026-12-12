import Foundation

/// Minimal JSON value so lessons and role-plays stay forward compatible:
/// unknown step or node fields are preserved instead of failing to decode.
public enum JSONValue: Codable, Hashable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case null
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported JSON value"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .null: try container.encodeNil()
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    // MARK: Convenience accessors

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var intValue: Int? {
        if case .number(let value) = self, value.isFinite { return Int(value) }
        return nil
    }

    public var arrayValue: [JSONValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    public var objectValue: [String: JSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }

    public subscript(key: String) -> JSONValue? {
        objectValue?[key]
    }
}

// MARK: - Lessons

public struct LessonUnit: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var idx: Int
    public var title: String
    public var level: Int

    public init(id: String, idx: Int = 0, title: String, level: Int = 1) {
        self.id = id
        self.idx = idx
        self.title = title
        self.level = level
    }
}

public struct LessonStep: Codable, Hashable, Sendable {
    public var type: String
    public var payload: [String: JSONValue]

    public init(type: String, payload: [String: JSONValue] = [:]) {
        self.type = type
        self.payload = payload
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicKey.self)
        var fields: [String: JSONValue] = [:]
        var stepType: String?
        for key in container.allKeys {
            if key.stringValue == "type" {
                stepType = try container.decode(String.self, forKey: key)
            } else if let value = try? container.decode(JSONValue.self, forKey: key) {
                fields[key.stringValue] = value
            }
        }
        guard let resolvedType = stepType, !resolvedType.isEmpty else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Lesson step has no type")
            )
        }
        type = resolvedType
        payload = fields
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: DynamicKey.self)
        if let typeKey = DynamicKey(stringValue: "type") {
            try container.encode(type, forKey: typeKey)
        }
        for (key, value) in payload {
            if let dynamicKey = DynamicKey(stringValue: key) {
                try container.encode(value, forKey: dynamicKey)
            }
        }
    }

    public var clipID: String? { payload["clipId"]?.stringValue }

    public var lemmaIDs: [Int] {
        (payload["lemmaIds"]?.arrayValue ?? []).compactMap(\.intValue)
    }
}

public struct Lesson: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var unitID: String
    public var idx: Int
    public var title: String
    public var minutes: Int
    public var steps: [LessonStep]

    public init(id: String, unitID: String, idx: Int = 0, title: String, minutes: Int = 5, steps: [LessonStep] = []) {
        self.id = id
        self.unitID = unitID
        self.idx = idx
        self.title = title
        self.minutes = minutes
        self.steps = steps
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        unitID = try c.decodeIfPresent(String.self, forKey: .unitID) ?? ""
        idx = try c.decodeIfPresent(Int.self, forKey: .idx) ?? 0
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        minutes = try c.decodeIfPresent(Int.self, forKey: .minutes) ?? 5
        steps = try c.decodeIfPresent([LessonStep].self, forKey: .steps) ?? []
    }
}

/// The JSON file shape: `{ "unit": {...}, "lessons": [...] }`.
public struct LessonUnitFile: Codable, Sendable {
    public var unit: LessonUnit
    public var lessons: [Lesson]

    public init(unit: LessonUnit, lessons: [Lesson]) {
        self.unit = unit
        self.lessons = lessons
    }
}

// MARK: - Role-plays

public struct RolePlayNPC: Codable, Hashable, Sendable {
    public var hanzi: String
    public var pinyin: String
    public var en: String

    public init(hanzi: String, pinyin: String = "", en: String = "") {
        self.hanzi = hanzi
        self.pinyin = pinyin
        self.en = en
    }
}

public struct RolePlayExpectation: Codable, Hashable, Sendable {
    public var id: String
    public var accept: [String]
    public var next: String

    public init(id: String, accept: [String], next: String) {
        self.id = id
        self.accept = accept
        self.next = next
    }
}

public struct RolePlayNode: Codable, Hashable, Sendable {
    public var npc: RolePlayNPC
    public var expect: [RolePlayExpectation]
    public var hints: [String]
    public var fallbackNext: String

    public init(npc: RolePlayNPC, expect: [RolePlayExpectation] = [], hints: [String] = [], fallbackNext: String = "") {
        self.npc = npc
        self.expect = expect
        self.hints = hints
        self.fallbackNext = fallbackNext
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        npc = try c.decode(RolePlayNPC.self, forKey: .npc)
        expect = try c.decodeIfPresent([RolePlayExpectation].self, forKey: .expect) ?? []
        hints = try c.decodeIfPresent([String].self, forKey: .hints) ?? []
        fallbackNext = try c.decodeIfPresent(String.self, forKey: .fallbackNext) ?? ""
    }
}

public struct RolePlay: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var level: Int
    public var start: String
    public var nodes: [String: RolePlayNode]

    public init(id: String, title: String, level: Int = 1, start: String, nodes: [String: RolePlayNode]) {
        self.id = id
        self.title = title
        self.level = level
        self.start = start
        self.nodes = nodes
    }
}

// MARK: - Content manifest

public struct ManifestMedia: Codable, Hashable, Sendable {
    public var url: String
    public var sha256: String
    public var bytes: Int
}

public struct ManifestPack: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var kind: String
    public var version: Int
    public var url: String
    public var sha256: String
    public var bytes: Int
    public var requires: Int
    public var media: [ManifestMedia]

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? ""
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        url = try c.decode(String.self, forKey: .url)
        sha256 = try c.decodeIfPresent(String.self, forKey: .sha256) ?? ""
        bytes = try c.decodeIfPresent(Int.self, forKey: .bytes) ?? 0
        requires = try c.decodeIfPresent(Int.self, forKey: .requires) ?? 0
        media = try c.decodeIfPresent([ManifestMedia].self, forKey: .media) ?? []
    }
}

public struct ContentManifest: Codable, Hashable, Sendable {
    public var schema: Int
    public var contentVersion: Int
    public var updated: String
    public var packs: [ManifestPack]
    public var aiDefaults: String?

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schema = try c.decodeIfPresent(Int.self, forKey: .schema) ?? 1
        contentVersion = try c.decodeIfPresent(Int.self, forKey: .contentVersion) ?? 0
        updated = try c.decodeIfPresent(String.self, forKey: .updated) ?? ""
        packs = try c.decodeIfPresent([ManifestPack].self, forKey: .packs) ?? []
        aiDefaults = try c.decodeIfPresent(String.self, forKey: .aiDefaults)
    }
}

// MARK: - Dynamic coding key

/// A coding key for any string, used by forward-compatible content decoding.
public struct DynamicKey: CodingKey {
    public var stringValue: String
    public var intValue: Int?

    public init?(stringValue: String) {
        self.stringValue = stringValue
        self.intValue = nil
    }

    public init?(intValue: Int) {
        self.stringValue = String(intValue)
        self.intValue = intValue
    }
}
