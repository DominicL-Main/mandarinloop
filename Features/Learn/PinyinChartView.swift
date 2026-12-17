import SwiftUI
import MandarinCore

struct PinyinChartView: View {
    @Environment(AppEnvironment.self) private var environment

    private struct Entry: Identifiable {
        var id: String { pinyin }
        var pinyin: String
        var hanzi: String
        var hint: String
    }

    private let entries: [Entry] = [
        Entry(pinyin: "ba", hanzi: "八", hint: "b: lips together, then release"),
        Entry(pinyin: "pa", hanzi: "怕", hint: "p: a puff of air"),
        Entry(pinyin: "ma", hanzi: "妈", hint: "m: lips closed, voice on"),
        Entry(pinyin: "fa", hanzi: "发", hint: "f: top teeth on lower lip"),
        Entry(pinyin: "da", hanzi: "大", hint: "d: tongue tip behind top teeth"),
        Entry(pinyin: "ta", hanzi: "他", hint: "t: like d with a puff"),
        Entry(pinyin: "na", hanzi: "那", hint: "n: tongue tip, voice through nose"),
        Entry(pinyin: "la", hanzi: "拉", hint: "l: tongue tip up, sides open"),
        Entry(pinyin: "ga", hanzi: "嘎", hint: "g: back of tongue up"),
        Entry(pinyin: "ka", hanzi: "卡", hint: "k: like g with a puff"),
        Entry(pinyin: "ha", hanzi: "哈", hint: "h: soft breath from the throat"),
        Entry(pinyin: "ji", hanzi: "机", hint: "j: tongue front, no puff"),
        Entry(pinyin: "qi", hanzi: "七", hint: "q: tongue front with a puff"),
        Entry(pinyin: "xi", hanzi: "西", hint: "x: tongue front, soft hiss"),
        Entry(pinyin: "zhi", hanzi: "知", hint: "zh: curled tongue, no puff"),
        Entry(pinyin: "chi", hanzi: "吃", hint: "ch: curled tongue with a puff"),
        Entry(pinyin: "shi", hanzi: "诗", hint: "sh: curled tongue, soft air"),
        Entry(pinyin: "ri", hanzi: "日", hint: "r: curled tongue, voiced"),
        Entry(pinyin: "zi", hanzi: "资", hint: "z: flat tongue, no puff"),
        Entry(pinyin: "ci", hanzi: "次", hint: "c: flat tongue with a puff"),
        Entry(pinyin: "si", hanzi: "思", hint: "s: flat tongue, hiss"),
        Entry(pinyin: "yi", hanzi: "一", hint: "y: glide, like English y"),
        Entry(pinyin: "wu", hanzi: "五", hint: "w: rounded lips"),
        Entry(pinyin: "yu", hanzi: "鱼", hint: "ü: round the lips, say ee"),
        Entry(pinyin: "er", hanzi: "儿", hint: "er: American r with a schwa"),
    ]

    private var groups: [(String, [Entry])] {
        [
            ("b p m f · d t n l", Array(entries[0...7])),
            ("g k h", Array(entries[8...10])),
            ("j q x", Array(entries[11...13])),
            ("zh ch sh r", Array(entries[14...17])),
            ("z c s", Array(entries[18...20])),
            ("y w ü er", Array(entries[21...24])),
        ]
    }

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.space4) {
                Text("Tap a syllable to hear it. Start with the mouth position, then add the tone.")
                    .font(.subheadline)
                    .foregroundStyle(Tokens.textSecondary)

                ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                    SectionCard(group.0) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92))], spacing: Tokens.space2) {
                            ForEach(group.1) { entry in
                                Button {
                                    environment.tts.speak(entry.hanzi, rate: 0.4)
                                } label: {
                                    VStack(spacing: 1) {
                                        Text(entry.pinyin)
                                            .font(showsHanzi ? .headline : .title3.weight(.semibold))
                                            .foregroundStyle(Tokens.accent)
                                        if showsHanzi {
                                            Text(entry.hanzi)
                                                .font(.caption)
                                                .foregroundStyle(Tokens.textSecondary)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .background(Tokens.background, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(showsHanzi
                                                   ? "\(entry.pinyin), \(entry.hanzi). \(entry.hint)"
                                                   : "\(entry.pinyin). \(entry.hint)")
                            }
                        }
                    }
                }

                SectionCard("Tricky initials") {
                    ForEach(entries.filter { ["j", "q", "x", "zh", "ch", "r"].contains(String($0.pinyin.prefix(1))) }) { entry in
                        HStack(alignment: .top, spacing: Tokens.space2) {
                            Text(entry.pinyin)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Tokens.accent)
                                .frame(width: 38, alignment: .leading)
                            Text(entry.hint)
                                .font(.caption)
                                .foregroundStyle(Tokens.textSecondary)
                        }
                    }
                }

                Text("TTS audio is generated on your device. Some voices do not apply tone sandhi exactly.")
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
            }
            .padding(Tokens.space4)
        }
        .screenBackground()
        .navigationTitle("Pinyin chart")
        .navigationBarTitleDisplayMode(.inline)
    }
}
