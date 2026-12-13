import SwiftUI
import MandarinCore

struct ToneLabView: View {
    @Environment(AppEnvironment.self) private var environment

    private var pairs: [TonePair] { environment.content.tonePairs }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.space4) {
                Text("Tones carry meaning. Listen for the shape, not the pitch of the voice.")
                    .font(.subheadline)
                    .foregroundStyle(Tokens.textSecondary)

                ForEach(pairs) { pair in
                    SectionCard(pair.title) {
                        if !pair.note.isEmpty {
                            Text(pair.note)
                                .font(.footnote)
                                .foregroundStyle(Tokens.textSecondary)
                        }
                        HStack(spacing: Tokens.space2) {
                            ForEach(Array(pair.items.enumerated()), id: \.offset) { _, item in
                                Button {
                                    environment.tts.speak(item.hanzi, rate: 0.38)
                                } label: {
                                    VStack(spacing: 2) {
                                        Text(item.hanzi)
                                            .font(.title3)
                                            .foregroundStyle(Tokens.textPrimary)
                                        Text(item.pinyin)
                                            .font(.caption)
                                            .foregroundStyle(ToneColors.color(forPinyin: item.pinyin))
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 56)
                                    .background(Tokens.background, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Play \(item.pinyin), \(item.hanzi)")
                            }
                        }
                        Button {
                            environment.tts.speakSequence(pair.items.map(\.hanzi), rate: 0.38) { _ in } completion: {}
                        } label: {
                            Label("Hear the set", systemImage: "speaker.wave.2")
                        }
                        .buttonStyle(.bordered)
                        .tint(Tokens.accent)
                    }
                }

                SectionCard("A note on third tones") {
                    Text("Two third tones in a row: the first is spoken as a second tone. 你好 is written nǐ hǎo but sounds more like ní hǎo. The app always shows the stored tone marks, so you can see both.")
                        .font(.footnote)
                        .foregroundStyle(Tokens.textSecondary)
                    Text("System voices may not apply every sandhi rule. Treat this audio as a guide, not a native recording.")
                        .font(.caption2)
                        .foregroundStyle(Tokens.textSecondary)
                }
            }
            .padding(Tokens.space4)
        }
        .screenBackground()
        .navigationTitle("Tone Lab")
        .navigationBarTitleDisplayMode(.inline)
    }
}
