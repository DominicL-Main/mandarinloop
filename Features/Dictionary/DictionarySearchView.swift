import SwiftUI
import MandarinCore

struct DictionarySearchView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.studyScript) private var script

    @State private var query = ""
    @State private var selectedWord: SelectedWord?

    private var results: [Lemma] {
        environment.searchDictionary(query)
    }

    private var searchPrompt: String {
        script == .pinyin ? "Pinyin or English" : "Hanzi, pinyin or English"
    }

    var body: some View {
        NavigationStack {
            Group {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ContentUnavailableView(
                        "Search the dictionary",
                        systemImage: "character.book.closed",
                        description: Text(script == .pinyin
                            ? "Try nihao, shuǐ, or “thank you”. Tone marks are optional."
                            : "Try 你, nihao, or “thank you”. Tone marks are optional.")
                    )
                } else if results.isEmpty {
                    if script == .pinyin {
                        ContentUnavailableView(
                            "No matches",
                            systemImage: "magnifyingglass",
                            description: Text("Try different pinyin or English words.")
                        )
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                } else {
                    List(results) { lemma in
                        HStack(spacing: Tokens.space2) {
                            Button {
                                selectedWord = SelectedWord(lemma: lemma, line: nil, clip: nil)
                            } label: {
                                HStack(alignment: .firstTextBaseline, spacing: Tokens.space3) {
                                    if script == .pinyin {
                                        TonePinyinText(
                                            pinyin: StudyText.word(lemma, script: .pinyin),
                                            font: .title2,
                                            showColors: environment.preferences.value.toneColors
                                        )
                                        .frame(minWidth: 44, alignment: .leading)
                                    } else {
                                        Text(environment.preferences.value.charset == .traditional ? lemma.hanziTrad : lemma.hanzi)
                                            .font(.title2)
                                            .foregroundStyle(Tokens.textPrimary)
                                            .frame(minWidth: 44, alignment: .leading)
                                    }
                                    VStack(alignment: .leading, spacing: 3) {
                                        if script == .hanzi {
                                            Text(lemma.pinyin)
                                                .font(.subheadline)
                                                .foregroundStyle(ToneColors.color(forPinyin: lemma.pinyin))
                                        }
                                        Text(lemma.gloss)
                                            .font(.footnote)
                                            .foregroundStyle(Tokens.textSecondary)
                                            .lineLimit(2)
                                    }
                                    Spacer()
                                    if environment.isKnown(lemmaID: lemma.id) {
                                        Image(systemName: "checkmark.seal.fill")
                                            .foregroundStyle(Tokens.success)
                                    }
                                }
                                .padding(.vertical, 2)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if script == .pinyin {
                                Button {
                                    environment.tts.speak(lemma.hanzi, rate: 0.42)
                                } label: {
                                    Image(systemName: "speaker.wave.2")
                                        .font(.body)
                                        .frame(width: Tokens.minTouch, height: Tokens.minTouch)
                                        .foregroundStyle(Tokens.accent)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Hear \(StudyText.word(lemma, script: .pinyin))")
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Dictionary")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: searchPrompt
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .sheet(item: $selectedWord) { word in
            WordSheet(lemma: word.lemma, line: nil, clip: nil)
                .presentationDetents([.medium, .large])
        }
    }
}
