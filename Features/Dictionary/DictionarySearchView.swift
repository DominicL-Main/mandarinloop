import SwiftUI
import MandarinCore

struct DictionarySearchView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var selectedWord: SelectedWord?

    private var results: [Lemma] {
        environment.searchDictionary(query)
    }

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    var body: some View {
        NavigationStack {
            Group {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ContentUnavailableView(
                        "Search the dictionary",
                        systemImage: "character.book.closed",
                        description: Text(showsHanzi
                                     ? "Try 你, nihao, or “thank you”. Tone marks are optional."
                                     : "Try nihao or “thank you”. Tone marks are optional.")
                    )
                } else if results.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    List(results) { lemma in
                        Button {
                            selectedWord = SelectedWord(lemma: lemma, line: nil, clip: nil)
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: Tokens.space3) {
                                if showsHanzi {
                                    Text(environment.preferences.value.charset == .traditional ? lemma.hanziTrad : lemma.hanzi)
                                        .font(.title2)
                                        .foregroundStyle(Tokens.textPrimary)
                                        .frame(minWidth: 44, alignment: .leading)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(lemma.pinyin)
                                        .font(showsHanzi ? .subheadline : .title3.weight(.medium))
                                        .foregroundStyle(ToneColors.color(forPinyin: lemma.pinyin))
                                    Text(LearningDisplay.text(lemma.gloss, showsHanzi: showsHanzi))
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
                        }
                        .buttonStyle(.plain)
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Dictionary")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: showsHanzi ? "Hanzi, pinyin or English" : "Pinyin or English"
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
