import XCTest
@testable import MandarinCore

final class StudyTextTests: XCTestCase {

    func testModeSelectsScript() {
        XCTAssertEqual(LearningMode.full.script, .hanzi)
        XCTAssertEqual(LearningMode.listenAndSpeak.script, .pinyin)
    }

    func testWordUsesPinyinAndNeverFallsBack() {
        let lemma = Lemma(id: 1, hanzi: "你好", pinyin: "nǐ hǎo", defs: ["hello"])
        XCTAssertEqual(StudyText.word(lemma, script: .pinyin), "nǐ hǎo")
        XCTAssertEqual(StudyText.word(lemma, script: .hanzi), "你好")

        let noPinyin = Lemma(id: 2, hanzi: "水")
        XCTAssertEqual(StudyText.word(noPinyin, script: .pinyin), "")

        let badPinyin = Lemma(id: 4, hanzi: "你", pinyin: "你好")
        XCTAssertEqual(StudyText.word(badPinyin, script: .pinyin), "")
    }

    func testTraditionalHanziOnlyForHanziScript() {
        let lemma = Lemma(id: 3, hanzi: "汉", hanziTrad: "漢", pinyin: "hàn")
        XCTAssertEqual(StudyText.word(lemma, script: .hanzi, traditional: true), "漢")
        XCTAssertEqual(StudyText.word(lemma, script: .pinyin, traditional: true), "hàn")
    }

    func testTokenKeepsPunctuationInPinyinMode() {
        let word = Token(surface: "你好", pinyin: "nǐ hǎo", lemmaID: 1)
        let punctuation = Token(surface: "！")
        let badWord = Token(surface: "你", pinyin: "你好", lemmaID: 4)
        XCTAssertEqual(StudyText.token(word, script: .pinyin), "nǐ hǎo")
        XCTAssertEqual(StudyText.token(badWord, script: .pinyin), "")
        XCTAssertEqual(StudyText.token(punctuation, script: .pinyin), "！")
        XCTAssertEqual(StudyText.token(punctuation, script: .hanzi), "！")
    }

    func testLineUsesPinyin() {
        let line = ClipLine(
            id: "l1",
            idx: 0,
            startMs: 0,
            endMs: 1000,
            hanzi: "你好",
            hanziTrad: "你好",
            pinyin: "nǐ hǎo",
            en: "hello"
        )
        XCTAssertEqual(StudyText.line(line, script: .pinyin), "nǐ hǎo")
        XCTAssertEqual(StudyText.line(line, script: .hanzi), "你好")

        let badLine = ClipLine(
            id: "l2",
            idx: 1,
            startMs: 1000,
            endMs: 2000,
            hanzi: "你",
            pinyin: "你好"
        )
        XCTAssertEqual(StudyText.line(badLine, script: .pinyin), "")
    }

    func testNoteWithHanziIsHiddenInPinyinMode() {
        XCTAssertEqual(
            StudyText.note("Two third tones: ní hǎo", script: .pinyin),
            "Two third tones: ní hǎo"
        )
        XCTAssertEqual(StudyText.note("你好 has two third tones", script: .pinyin), "")
        XCTAssertEqual(
            StudyText.note("你好 has two third tones", script: .hanzi),
            "你好 has two third tones"
        )
    }
}
