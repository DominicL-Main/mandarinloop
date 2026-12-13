import XCTest
@testable import MandarinCore

final class PinyinClozeTests: XCTestCase {

    private var line: ClipLine {
        ClipLine(
            id: "line1",
            idx: 0,
            startMs: 0,
            endMs: 2000,
            hanzi: "我想吃面条。",
            pinyin: "wǒ xiǎng chī miàntiáo.",
            tokens: [
                Token(surface: "我", pinyin: "wǒ", lemmaID: 1),
                Token(surface: "想", pinyin: "xiǎng", lemmaID: 4),
                Token(surface: "吃", pinyin: "chī", lemmaID: 2),
                Token(surface: "面条", pinyin: "miàntiáo", lemmaID: 3),
                Token(surface: "。", lemmaID: nil),
            ]
        )
    }

    func testIndexBlanksOneTokenAndKeepsToneMarks() {
        XCTAssertEqual(
            PinyinCloze.prompt(line: line, blankTokenIndex: 3),
            "wǒ xiǎng chī ___。"
        )
    }

    func testLemmaBlanksEveryMatchingToken() {
        let repeated = ClipLine(
            id: "line2",
            idx: 0,
            startMs: 0,
            endMs: 1000,
            hanzi: "我想我。",
            pinyin: "wǒ xiǎng wǒ.",
            tokens: [
                Token(surface: "我", pinyin: "wǒ", lemmaID: 1),
                Token(surface: "想", pinyin: "xiǎng", lemmaID: 4),
                Token(surface: "我", pinyin: "wǒ", lemmaID: 1),
                Token(surface: "。", lemmaID: nil),
            ]
        )
        XCTAssertEqual(
            PinyinCloze.prompt(line: repeated, lemmaID: 1),
            "___ xiǎng ___。"
        )
    }

    func testMissingPinyinIsOmittedWithoutHanzi() {
        let line = ClipLine(
            id: "line3",
            idx: 0,
            startMs: 0,
            endMs: 1000,
            hanzi: "你好。",
            pinyin: "nǐ hǎo.",
            tokens: [
                Token(surface: "你", pinyin: "", lemmaID: 1),
                Token(surface: "好", pinyin: "hǎo", lemmaID: 2),
                Token(surface: "。", lemmaID: nil),
            ]
        )
        let prompt = PinyinCloze.prompt(line: line, lemmaID: 99)
        XCTAssertEqual(prompt, "hǎo。")
        XCTAssertFalse(TextClassifier.containsHanzi(prompt))
    }

    func testQuestionCarriesAPinyinPrompt() throws {
        let lemmas: [Int: Lemma] = [
            1: Lemma(id: 1, hanzi: "我", pinyin: "wǒ", pos: "pron", hsk: 1, freq: 1),
            2: Lemma(id: 2, hanzi: "吃", pinyin: "chī", pos: "verb", hsk: 1, freq: 2),
            3: Lemma(id: 3, hanzi: "面条", pinyin: "miàntiáo", pos: "noun", hsk: 1, freq: 5),
            4: Lemma(id: 4, hanzi: "想", pinyin: "xiǎng", pos: "verb", hsk: 1, freq: 3),
            5: Lemma(id: 5, hanzi: "喝", pinyin: "hē", pos: "verb", hsk: 1, freq: 6),
            6: Lemma(id: 6, hanzi: "水", pinyin: "shuǐ", pos: "noun", hsk: 1, freq: 7),
            7: Lemma(id: 7, hanzi: "茶", pinyin: "chá", pos: "noun", hsk: 1, freq: 8),
        ]
        var rng = SeededRandom(seed: 42)
        let question = try XCTUnwrap(ClozeBuilder.build(line: line, lemmas: lemmas, rng: &rng))

        XCTAssertTrue(question.pinyinPrompt.contains("___"))
        XCTAssertFalse(TextClassifier.containsHanzi(question.pinyinPrompt))
        XCTAssertTrue(question.options.allSatisfy { !$0.pinyin.isEmpty })
    }
}
