import SwiftUI
import MandarinCore

struct SelectedWord: Identifiable {
    let lemma: Lemma
    let line: ClipLine?
    let clip: Clip?

    var id: String {
        "\(lemma.id)-\(line?.id ?? "none")-\(clip?.id ?? "none")"
    }
}

struct WordSheet: View {
    let lemma: Lemma
    let line: ClipLine?
    let clip: Clip?

    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    @State private var addedCount: Int? = nil
    @State private var justKnown = false

    private var charset: ChineseCharset { environment.preferences.value.charset }
    private var showsHanzi: Bool { environment.preferences.value.learningMode == .full }
    private var shownHanzi: String { charset == .traditional ? lemma.hanziTrad : lemma.hanzi }
    private var examples: [DictionaryExample] { environment.examples(for: lemma.id) }
    private var isKnown: Bool { environment.isKnown(lemmaID: lemma.id) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.space4) {
                    header
                    if let line = line {
                        contextLine(line)
                    }
                    actions
                    if let addedCount = addedCount {
                        ErrorBanner(message: addedCount > 0
                            ? "Added \(addedCount) word cards to your deck. Find them under Review → Word deck."
                            : "These words are already in your word deck.")
                    }
                    examplesSection
                }
                .padding(Tokens.space4)
            }
            .background(Tokens.background)
            .navigationTitle("Word")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear {
            environment.recordExposure(lemma.id)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.space2) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.space3) {
                if showsHanzi {
                    Text(shownHanzi)
                        .font(.system(size: 64, weight: .medium))
                        .foregroundStyle(Tokens.textPrimary)
                }
                if isKnown || justKnown {
                    Label("Known", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Tokens.success)
                }
            }
            TonePinyinText(
                pinyin: lemma.pinyin,
                font: showsHanzi ? .title2 : .system(size: 40, weight: .medium),
                showColors: environment.preferences.value.toneColors
            )
            Text(lemma.gloss.isEmpty ? "No definition yet." : LearningDisplay.text(lemma.gloss, showsHanzi: showsHanzi))
                .font(.body)
                .foregroundStyle(Tokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Tokens.space2) {
                if lemma.hsk > 0 {
                    Text("HSK \(lemma.hsk)")
                }
                if !lemma.pos.isEmpty {
                    Text(lemma.pos)
                }
                if lemma.isProper {
                    Text("Proper noun")
                }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(Tokens.textSecondary)

            Button {
                environment.tts.speak(shownHanzi, rate: 0.42)
            } label: {
                Label("Hear it", systemImage: "speaker.wave.2")
            }
            .buttonStyle(.bordered)
            .tint(Tokens.accent)
            .accessibilityHint("Plays the word with the system Mandarin voice.")
        }
        .padding(Tokens.space4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusMedium))
    }

    private func contextLine(_ line: ClipLine) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space2) {
            Text("From this clip")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Tokens.textSecondary)
            if showsHanzi {
                Text(charset == .traditional ? line.hanziTrad : line.hanzi)
                    .font(.title3)
                    .foregroundStyle(Tokens.textPrimary)
                Text(line.pinyin)
                    .font(.subheadline)
                    .foregroundStyle(Tokens.textSecondary)
            } else {
                TonePinyinText(
                    pinyin: line.pinyin,
                    font: .title3,
                    showColors: environment.preferences.value.toneColors
                )
            }
            Text(LearningDisplay.text(line.en, showsHanzi: showsHanzi))
                .font(.subheadline)
                .foregroundStyle(Tokens.textSecondary)
            HStack {
                Button {
                    environment.tts.speak(line.hanzi, rate: 0.44)
                } label: {
                    Label("Play line", systemImage: "play.circle")
                }
                if let clip = clip {
                    Spacer()
                    Button {
                        dismiss()
                        _ = environment.toggleSaved(clipID: clip.id)
                    } label: {
                        Label(environment.savedClipIDs.contains(clip.id) ? "Saved" : "Save clip", systemImage: "heart")
                    }
                }
            }
            .buttonStyle(.bordered)
            .tint(Tokens.accent)
        }
        .padding(Tokens.space3)
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
    }

    private var actions: some View {
        VStack(spacing: Tokens.space2) {
            Button {
                addedCount = environment.addWord(lemma, line: line, clip: clip)
                Haptics.success()
            } label: {
                Label("Add to deck", systemImage: "plus.rectangle.on.rectangle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(Tokens.accent)

            Button {
                environment.markKnown(lemma.id)
                justKnown = true
                Haptics.light()
            } label: {
                Label(isKnown || justKnown ? "Marked as known" : "I know this", systemImage: "checkmark")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .tint(Tokens.success)
            .disabled(isKnown || justKnown)
        }
    }

    @ViewBuilder
    private var examplesSection: some View {
        if !examples.isEmpty {
            VStack(alignment: .leading, spacing: Tokens.space2) {
                Text("In your clips")
                    .font(.headline)
                    .foregroundStyle(Tokens.textPrimary)
                ForEach(examples) { example in
                    Button {
                        environment.tts.speak(example.line.hanzi, rate: 0.44)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            if showsHanzi {
                                Text(example.line.hanzi)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(Tokens.textPrimary)
                            } else {
                                TonePinyinText(
                                    pinyin: example.line.pinyin,
                                    font: .body.weight(.medium),
                                    showColors: environment.preferences.value.toneColors
                                )
                            }
                            Text(LearningDisplay.text(example.line.en, showsHanzi: showsHanzi))
                                .font(.caption)
                                .foregroundStyle(Tokens.textSecondary)
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Tokens.space2)
                        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
