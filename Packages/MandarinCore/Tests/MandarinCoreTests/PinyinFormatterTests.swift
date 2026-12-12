import XCTest
@testable import MandarinCore

final class PinyinFormatterTests: XCTestCase {

    // MARK: - Numbered → marked

    func testNumberedToMarked() {
        let cases: [(String, String)] = [
            ("ni3 hao3", "nǐ hǎo"),
            ("ni3", "nǐ"),
            ("hao3", "hǎo"),
            ("ma1", "mā"),
            ("ma2", "má"),
            ("ma3", "mǎ"),
            ("ma4", "mà"),
            ("er2", "ér"),
            ("shi4", "shì"),
            ("zhong1", "zhōng"),
            ("guo2", "guó"),
            ("xie4", "xiè"),
            ("zai4 jian4", "zài jiàn"),
            ("xiong2", "xióng"),
            ("zhuang1", "zhuāng"),
            ("shui3", "shuǐ"),
            ("liu2", "liú"),
            ("gui4", "guì"),
            ("duo1", "duō"),
            ("you3", "yǒu"),
            ("shen2 me5", "shén me"),
            ("lu:e4", "lüè"),
            ("lve4", "lüè"),
            ("nv3", "nǚ"),
            ("nu:e3", "nüě"),
            ("nv3 hai2", "nǚ hái"),
            ("xi1 an1", "xī ān"),
            ("xi1'an1", "xī'ān"),
            ("NI3", "NǏ"),
            ("TA1", "TĀ"),
            ("ma", "ma"),
            ("ma5", "ma"),
            ("", ""),
            ("ni3hao3", "nǐhǎo"),
            ("wo3 shi4 xue2 sheng5", "wǒ shì xué sheng"),
        ]
        for (input, expected) in cases {
            XCTAssertEqual(PinyinFormatter.marked(input), expected, "marked(\(input))")
        }
    }

    // MARK: - Marked → numbered

    func testMarkedToNumbered() {
        let cases: [(String, String)] = [
            ("nǐ hǎo", "ni3 hao3"),
            ("nǚ", "nü3"),
            ("ma", "ma5"),
            ("xī'ān", "xi1'an1"),
            ("lüè", "lüe4"),
            ("shuǐ", "shui3"),
            ("liú", "liu2"),
            ("guì", "gui4"),
            ("", ""),
            ("Nǐ", "Ni3"),
            ("zài jiàn", "zai4 jian4"),
        ]
        for (input, expected) in cases {
            XCTAssertEqual(PinyinFormatter.numbered(input), expected, "numbered(\(input))")
        }
    }

    // MARK: - Toneless search key

    func testPlain() {
        let cases: [(String, String)] = [
            ("nǐ hǎo", "nihao"),
            ("nǚ", "nv"),
            ("ma5", "ma"),
            ("xī'ān", "xian"),
            ("Nǐ Hǎo", "nihao"),
            ("lüè", "lve"),
            ("", ""),
            ("ni3 hao3", "nihao"),
            ("shénme?", "shenme"),
            ("u:", "v"),
        ]
        for (input, expected) in cases {
            XCTAssertEqual(PinyinFormatter.plain(input), expected, "plain(\(input))")
        }
    }

    // MARK: - Tone numbers

    func testToneNumber() {
        XCTAssertEqual(PinyinFormatter.toneNumber(of: "mā"), 1)
        XCTAssertEqual(PinyinFormatter.toneNumber(of: "má"), 2)
        XCTAssertEqual(PinyinFormatter.toneNumber(of: "mǎ"), 3)
        XCTAssertEqual(PinyinFormatter.toneNumber(of: "mà"), 4)
        XCTAssertEqual(PinyinFormatter.toneNumber(of: "nǚ"), 3)
        XCTAssertNil(PinyinFormatter.toneNumber(of: "ma"))
    }

    // MARK: - Round trip

    func testRoundTrip() {
        let samples = ["nǐ hǎo", "xī'ān", "lüè", "nǚ hái", "shuǐ", "wǒ shì xué sheng", "ér"]
        for sample in samples {
            let marked = PinyinFormatter.marked(sample)
            XCTAssertEqual(PinyinFormatter.marked(PinyinFormatter.numbered(marked)), marked, "round trip \(sample)")
        }
    }

    func testSearchKeyFindsUnspacedInput() {
        XCTAssertEqual(PinyinFormatter.plain("nǐ hǎo"), PinyinFormatter.plain("ni3hao3"))
        XCTAssertEqual(PinyinFormatter.plain("nǐ hǎo"), "nihao")
    }
}

final class TextClassifierTests: XCTestCase {

    func testHanziDetection() {
        XCTAssertTrue(TextClassifier.isHanzi("你"))
        XCTAssertTrue(TextClassifier.isHanzi("你好"))
        XCTAssertFalse(TextClassifier.isHanzi("ni"))
        XCTAssertFalse(TextClassifier.isHanzi(""))
        XCTAssertTrue(TextClassifier.containsHanzi("你好!"))
        XCTAssertFalse(TextClassifier.containsHanzi("hello"))
    }

    func testPunctuation() {
        XCTAssertTrue(TextClassifier.isPunctuation("。"))
        XCTAssertTrue(TextClassifier.isPunctuation("？"))
        XCTAssertTrue(TextClassifier.isPunctuation("，"))
        XCTAssertTrue(TextClassifier.isPunctuation("!"))
        XCTAssertTrue(TextClassifier.isPunctuation(" "))
        XCTAssertFalse(TextClassifier.isPunctuation("你"))
    }

    func testLearnable() {
        XCTAssertTrue(TextClassifier.isLearnable("你"))
        XCTAssertTrue(TextClassifier.isLearnable("什么"))
        XCTAssertFalse(TextClassifier.isLearnable("，"))
        XCTAssertFalse(TextClassifier.isLearnable("3"))
        XCTAssertFalse(TextClassifier.isLearnable(""))
    }
}
