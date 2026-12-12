import XCTest
@testable import MandarinCore

final class ContentDecodingTests: XCTestCase {

    private func fixtureData(_ name: String) throws -> Data {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures") else {
            XCTFail("Missing fixture \(name).json")
            return Data()
        }
        return try Data(contentsOf: url)
    }

    func testClipDecoding() throws {
        let clip = try JSONDecoder().decode(Clip.self, from: fixtureData("sample_clip"))

        XCTAssertEqual(clip.id, "clip_0001")
        XCTAssertEqual(clip.level, 1)
        XCTAssertEqual(clip.topic, "food")
        XCTAssertTrue(clip.isTextCard)
        XCTAssertEqual(clip.license.id, "own")
        XCTAssertEqual(clip.lines.count, 1)

        let line = try XCTUnwrap(clip.lines.first)
        XCTAssertEqual(line.id, "clip_0001_l1")
        XCTAssertEqual(line.tokens.count, 5)
        XCTAssertEqual(line.hanziTrad, "你想吃什麼？")
        XCTAssertEqual(line.tokens[3].surface, "什么")
        XCTAssertEqual(line.tokens[3].lemmaID, 1004)
        XCTAssertNil(line.tokens[4].lemmaID)
        XCTAssertNil(line.refF0)
        XCTAssertEqual(clip.lemmaIDs, [1001, 1002, 1003, 1004])
        XCTAssertEqual(clip.quiz.first?.type, "cloze")
        XCTAssertEqual(clip.quiz.first?.distractors, [1005, 1006])
    }

    func testClipDefaultsWithoutOptionalFields() throws {
        let json = """
        { "id": "clip_x", "title": "Minimal", "lines": [ { "id": "l1", "hanzi": "你好" } ] }
        """.data(using: .utf8) ?? Data()

        let clip = try JSONDecoder().decode(Clip.self, from: json)
        XCTAssertEqual(clip.id, "clip_x")
        XCTAssertEqual(clip.media.kind, .textCard)
        XCTAssertEqual(clip.lines.first?.hanziTrad, "你好")
        XCTAssertEqual(clip.lines.first?.tokens.count, 0)
        XCTAssertFalse(clip.isSeed)
    }

    func testUnknownMediaKindFallsBackToTextCard() throws {
        let json = """
        { "id": "clip_y", "title": "Future media", "media": { "kind": "hologram" }, "lines": [] }
        """.data(using: .utf8) ?? Data()

        let clip = try JSONDecoder().decode(Clip.self, from: json)
        XCTAssertEqual(clip.media.kind, .textCard)
    }

    func testLessonDecodingKeepsUnknownSteps() throws {
        let json = """
        {
          "unit": { "id": "u1", "idx": 0, "title": "Greetings", "level": 1 },
          "lessons": [ { "id": "u1_l1", "idx": 0, "title": "Hello & goodbye", "minutes": 6,
            "steps": [
              { "type": "watch", "clipId": "clip_0001" },
              { "type": "chunkCard", "lemmaIds": [1001], "chunk": { "hanzi": "你好", "pinyin": "nǐ hǎo" } },
              { "type": "somethingFromTheFuture", "payload": 42 }
            ] } ]
        }
        """.data(using: .utf8) ?? Data()

        let file = try JSONDecoder().decode(LessonUnitFile.self, from: json)
        XCTAssertEqual(file.unit.id, "u1")
        XCTAssertEqual(file.lessons.count, 1)

        let lesson = try XCTUnwrap(file.lessons.first)
        XCTAssertEqual(lesson.unitID, "")
        XCTAssertEqual(lesson.steps.count, 3)
        XCTAssertEqual(lesson.steps[0].clipID, "clip_0001")
        XCTAssertEqual(lesson.steps[1].lemmaIDs, [1001])
        XCTAssertEqual(lesson.steps[2].type, "somethingFromTheFuture")
        XCTAssertEqual(lesson.steps[2].payload["payload"]?.intValue, 42)
    }

    func testManifestDecoding() throws {
        let json = """
        { "schema": 1, "contentVersion": 12, "updated": "2026-12-12",
          "packs": [ { "id": "dict-cedict-1", "kind": "dictionary", "version": 1,
                       "url": "packs/dict-cedict-1.json.gz", "sha256": "abc", "bytes": 4200000, "requires": 0 } ],
          "aiDefaults": "ai_defaults.json" }
        """.data(using: .utf8) ?? Data()

        let manifest = try JSONDecoder().decode(ContentManifest.self, from: json)
        XCTAssertEqual(manifest.contentVersion, 12)
        XCTAssertEqual(manifest.packs.count, 1)
        XCTAssertEqual(manifest.packs[0].kind, "dictionary")
        XCTAssertEqual(manifest.packs[0].media.count, 0)
        XCTAssertEqual(manifest.aiDefaults, "ai_defaults.json")
    }

    func testRolePlayDecoding() throws {
        let json = """
        { "id": "rp_restaurant_1", "title": "Order noodles", "level": 1, "start": "n1",
          "nodes": { "n1": { "npc": { "hanzi": "你好！你想吃什么？", "pinyin": "Nǐ hǎo!", "en": "Hi!" },
            "expect": [ { "id": "e1", "accept": ["我想吃面条", "面条"], "next": "n2" } ],
            "hints": ["我想吃…"], "fallbackNext": "n1" } } }
        """.data(using: .utf8) ?? Data()

        let rolePlay = try JSONDecoder().decode(RolePlay.self, from: json)
        XCTAssertEqual(rolePlay.start, "n1")
        let node = try XCTUnwrap(rolePlay.nodes["n1"])
        XCTAssertEqual(node.expect.first?.accept.count, 2)
        XCTAssertEqual(node.fallbackNext, "n1")
    }
}
