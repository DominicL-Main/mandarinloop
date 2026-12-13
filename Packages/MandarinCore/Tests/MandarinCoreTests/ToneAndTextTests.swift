import XCTest
@testable import MandarinCore

final class ToneSandhiTests: XCTestCase {
    func testThirdTonePair() {
        let annotation = ToneSandhi.annotate("nǐ hǎo")
        XCTAssertEqual(annotation.effectiveTones, [2, 3])
        XCTAssertEqual(annotation.spokenPinyin, "ní hǎo")
        XCTAssertNotNil(annotation.explanation)
    }

    func testThirdToneRun() {
        let annotation = ToneSandhi.annotate("nǐ hǎo mǎ")
        XCTAssertEqual(annotation.effectiveTones, [2, 2, 3])
    }

    func testYiRules() {
        XCTAssertEqual(ToneSandhi.annotate("yī yàng").effectiveTones, [2, 4])
        XCTAssertEqual(ToneSandhi.annotate("yī tiān").effectiveTones, [4, 1])
        XCTAssertEqual(ToneSandhi.annotate("yī èr").effectiveTones, [2, 4])
    }

    func testBuRule() {
        XCTAssertEqual(ToneSandhi.annotate("bù shì").effectiveTones, [2, 4])
        XCTAssertEqual(ToneSandhi.annotate("bù shuō").effectiveTones, [4, 1])
    }

    func testNoChangeKeepsOriginal() {
        let annotation = ToneSandhi.annotate("wǒ shì")
        XCTAssertEqual(annotation.effectiveTones, [3, 4])
        XCTAssertEqual(annotation.spokenPinyin, "wǒ shì")
        XCTAssertNil(annotation.explanation)
    }
}

final class PinyinPassthroughTests: XCTestCase {
    func testNumberedInputIsNotDoubleNumbered() {
        XCTAssertEqual(PinyinFormatter.numbered("ni3 hao3"), "ni3 hao3")
        XCTAssertEqual(PinyinFormatter.numbered("shen2 me5"), "shen2 me5")
        XCTAssertEqual(PinyinFormatter.marked("ni3 hao3"), "nǐ hǎo")
    }

    func testMoreMarkPlacementCases() {
        XCTAssertEqual(PinyinFormatter.marked("xue2"), "xué")
        XCTAssertEqual(PinyinFormatter.marked("hui4"), "huì")
        XCTAssertEqual(PinyinFormatter.marked("jiu3"), "jiǔ")
        XCTAssertEqual(PinyinFormatter.marked("kuai4"), "kuài")
        XCTAssertEqual(PinyinFormatter.marked("tou2"), "tóu")
        XCTAssertEqual(PinyinFormatter.marked("er4"), "èr")
        XCTAssertEqual(PinyinFormatter.marked("lüe4"), "lüè")
        XCTAssertEqual(PinyinFormatter.marked("que4"), "què")
    }
}

final class SegmenterTests: XCTestCase {
    func testSimpleSegmenterSplitsPunctuation() {
        let segments = SimpleSegmenter().segments(of: "你好，世界！Hello world")
        XCTAssertEqual(segments, ["你好", "世界", "Hello", "world"])
    }

    func testLexiconSegmenterPrefersLongestWord() {
        let segmenter = LexiconSegmenter(lexicon: ["你好", "你", "好", "世界"])
        XCTAssertEqual(segmenter.segments(of: "你好世界"), ["你好", "世界"])
    }

    func testLexiconSegmenterFallsBackToCharacters() {
        let segmenter = LexiconSegmenter(lexicon: ["你好"])
        XCTAssertEqual(segmenter.segments(of: "你好吗"), ["你好", "吗"])
    }
}
