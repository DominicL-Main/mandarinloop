import SwiftUI
import AVKit
import MandarinCore

struct WatchView: View {
    @Environment(AppEnvironment.self) private var environment

    @State private var clips: [Clip] = []
    @State private var visibleClipID: String?
    @State private var levelFilter: Int?
    @State private var topicFilter: String?
    @State private var savedOnly = false
    @State private var selectedWord: SelectedWord?
    @State private var showFilters = false
    @State private var showDictionary = false
    @State private var player = VideoPlayerController()
    @State private var toast: String?
    @State private var didLoad = false

    private var preferences: UserPreferences { environment.preferences.value }

    var body: some View {
        VStack(spacing: 0) {
            header
            if clips.isEmpty {
                ScrollView {
                    EmptyStateView(
                        title: savedOnly ? "No saved clips yet" : "No clips match these filters",
                        message: savedOnly
                            ? "Tap the heart on a clip and it will appear here, ready offline."
                            : "Clear a filter or pick another level. Saved clips always stay available.",
                        systemImage: "play.rectangle",
                        actionTitle: "Change filters",
                        action: { showFilters = true }
                    )
                    .padding(Tokens.space5)
                }
            } else {
                GeometryReader { proxy in
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 0) {
                            ForEach(clips) { clip in
                                WatchClipPage(
                                    clip: clip,
                                    preferences: preferences,
                                    player: player,
                                    saved: environment.savedClipIDs.contains(clip.id),
                                    percentKnown: environment.percentKnown(clip),
                                    onActive: { activeClip in
                                        player.load(
                                            clip: activeClip,
                                            localURL: environment.clipCache.localURL(for: activeClip)
                                        )
                                    },
                                    onWord: { lemma, line in
                                        selectedWord = SelectedWord(lemma: lemma, line: line, clip: clip)
                                    },
                                    onSave: {
                                        _ = environment.toggleSaved(clipID: clip.id)
                                        toast = environment.savedClipIDs.contains(clip.id) ? "Saved for later" : "Removed from saved"
                                    },
                                    onAddWords: {
                                        let newIDs = clip.lemmaIDs.filter { !environment.isKnown(lemmaID: $0) }.prefix(6)
                                        var cards = 0
                                        for id in newIDs {
                                            if let lemma = environment.content.lemma(id: id) {
                                                cards += environment.addWord(lemma, line: clip.lines.first, clip: clip)
                                            }
                                        }
                                        toast = cards > 0 ? "Added \(cards) review cards" : "You already know these words"
                                    },
                                    onWatched: {
                                        environment.userData.markWatched(clipID: clip.id)
                                        Haptics.light()
                                    },
                                    offersQuickCheck: (clips.firstIndex(where: { $0.id == clip.id }) ?? 0) % 4 == 3,
                                    onToast: { message in toast = message }
                                )
                                .frame(width: proxy.size.width, height: proxy.size.height)
                                .id(clip.id)
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.paging)
                    .scrollPosition(id: $visibleClipID)
                    .scrollIndicators(.hidden)
                }
            }
        }
        .screenBackground()
        .navigationTitle("Watch")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showDictionary = true
                } label: {
                    Image(systemName: "magnifyingglass")
                }
                .accessibilityLabel("Dictionary search")
            }
        }
        .sheet(isPresented: $showFilters) {
            FeedFiltersView(level: $levelFilter, topic: $topicFilter, savedOnly: $savedOnly)
        }
        .sheet(isPresented: $showDictionary) {
            DictionarySearchView()
        }
        .sheet(item: $selectedWord) { word in
            WordSheet(lemma: word.lemma, line: word.line, clip: word.clip)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .overlay(alignment: .bottom) {
            if let toast = toast {
                Text(toast)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, Tokens.space4)
                    .padding(.vertical, Tokens.space2)
                    .background(Color.black.opacity(0.8), in: Capsule())
                    .padding(.bottom, Tokens.space3)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: toast) {
                        try? await Task.sleep(nanoseconds: 1_900_000_000)
                        withAnimation { self.toast = nil }
                    }
            }
        }
        .task {
            guard !didLoad else { return }
            didLoad = true
            loadFeed()
        }
        .onChange(of: savedOnly) { _, _ in loadFeed() }
        .onChange(of: levelFilter) { _, _ in loadFeed() }
        .onChange(of: topicFilter) { _, _ in loadFeed() }
        .onChange(of: visibleClipID) { _, _ in
            environment.refreshKnownWords()
        }
        .onDisappear {
            environment.tts.stop()
            player.tearDown()
        }
    }

    private var header: some View {
        HStack(spacing: Tokens.space3) {
            Button {
                showFilters = true
            } label: {
                HStack(spacing: 4) {
                    Text(filterLabel)
                        .font(.caption.weight(.semibold))
                    Image(systemName: "chevron.down")
                        .font(.caption2)
                }
                .padding(.horizontal, Tokens.space3)
                .padding(.vertical, 7)
                .background(Tokens.surface, in: Capsule())
                .foregroundStyle(Tokens.textPrimary)
            }
            .accessibilityLabel("Filters: \(filterLabel)")

            Spacer()

            HStack(spacing: 4) {
                Image(systemName: "flame.fill")
                    .foregroundStyle(Tokens.warning)
                Text("\(environment.userData.currentStreak())")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Tokens.textPrimary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(environment.userData.currentStreak()) day streak")

            Menu {
                Button("All levels") { levelFilter = nil }
                ForEach(environment.content.levels, id: \.self) { level in
                    Button("HSK \(level)") { levelFilter = level }
                }
                Divider()
                Toggle("Saved only", isOn: $savedOnly)
            } label: {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .foregroundStyle(Tokens.textPrimary)
            }
            .accessibilityLabel("Feed options")
        }
        .padding(.horizontal, Tokens.space4)
        .padding(.vertical, Tokens.space2)
        .background(Tokens.background)
    }

    private var filterLabel: String {
        if savedOnly { return "Saved" }
        var parts: [String] = []
        if let level = levelFilter { parts.append("HSK \(level)") }
        if let topic = topicFilter { parts.append(topic.capitalized) }
        return parts.isEmpty ? "All clips" : parts.joined(separator: " · ")
    }

    private func loadFeed() {
        let newClips = environment.feedClips(level: levelFilter, topic: topicFilter, savedOnly: savedOnly)
        clips = newClips
        if let visibleClipID = visibleClipID, newClips.contains(where: { $0.id == visibleClipID }) {
            return
        }
        visibleClipID = newClips.first?.id
    }
}

private struct WatchClipPage: View {
    let clip: Clip
    let preferences: UserPreferences
    let player: VideoPlayerController
    let saved: Bool
    let percentKnown: Double
    let onActive: (Clip) -> Void
    let onWord: (Lemma, ClipLine) -> Void
    let onSave: () -> Void
    let onAddWords: () -> Void
    let onWatched: () -> Void
    let offersQuickCheck: Bool
    let onToast: (String) -> Void

    @Environment(AppEnvironment.self) private var environment
    @Environment(\.studyScript) private var script
    @State private var activeLineIndex = 0
    @State private var isPlaying = false
    @State private var showInfo = false
    @State private var isDownloading = false
    @State private var savedLocal = false
    @State private var quickCheck: ClozeQuestion?
    @State private var showQuickCheck = false
    @State private var quickCheckChoice: Int?

    private var activeLine: ClipLine? {
        guard clip.lines.indices.contains(activeLineIndex) else { return clip.lines.first }
        return clip.lines[activeLineIndex]
    }

    /// Pinyin mode hides the button when the quick-check line has no pinyin,
    /// so a character prompt cannot appear.
    private var offersQuickCheckNow: Bool {
        guard offersQuickCheck else { return false }
        guard script == .pinyin else { return true }
        guard let line = quickCheckLine,
              !StudyText.line(line, script: .pinyin).isEmpty else { return false }
        return line.tokens.contains { $0.lemmaID != nil }
            && line.tokens.allSatisfy { token in
                token.lemmaID == nil || !StudyText.token(token, script: .pinyin).isEmpty
            }
    }

    private var quickCheckLine: ClipLine? {
        clip.lines.first(where: { $0.tokens.count >= 4 }) ?? clip.lines.first
    }

    var body: some View {
        ZStack {
            background
            VStack(alignment: .leading, spacing: Tokens.space3) {
                titleRow
                if clip.media.kind == .video {
                    VideoPlayer(player: player.player)
                        .frame(maxHeight: 230)
                        .clipShape(RoundedRectangle(cornerRadius: Tokens.radiusMedium))
                        .accessibilityLabel("Video for \(StudyText.note(clip.title, script: script))")
                }
                Spacer(minLength: Tokens.space2)
                lineCard
                Spacer(minLength: Tokens.space2)
                controls
            }
            .padding(.horizontal, Tokens.space4)
            .padding(.vertical, Tokens.space3)
        }
        .onAppear {
            onActive(clip)
            savedLocal = saved
            if clip.media.kind == .textCard {
                player.pause()
            }
        }
        .onChange(of: saved) { _, newValue in
            savedLocal = newValue
        }
        .onDisappear {
            environment.tts.stop()
        }
        .alert("Clip info", isPresented: $showInfo) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("\(StudyText.note(clip.title, script: script))\nCreator: \(clip.creator.isEmpty ? "Self-produced" : clip.creator)\nLicense: \(clip.license.id)\(clip.license.attribution.isEmpty ? "" : "\n\(clip.license.attribution)")")
        }
        .sheet(isPresented: $showQuickCheck) {
            quickCheckSheet
        }
    }

    private var background: some View {
        LinearGradient(
            colors: [
                ToneColors.tone3.opacity(0.20),
                ToneColors.tone4.opacity(0.13),
                Tokens.background,
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }

    private var titleRow: some View {
        HStack(alignment: .top, spacing: Tokens.space2) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text("HSK \(clip.level)")
                    Text("·")
                    Text(StudyText.note(clip.topic.capitalized, script: script))
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Tokens.textSecondary)
                Text(StudyText.note(clip.title, script: script))
                    .font(.headline)
                    .foregroundStyle(Tokens.textPrimary)
            }
            Spacer()
            if offersQuickCheckNow {
                Button {
                    openQuickCheck()
                } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.title3)
                        .foregroundStyle(Tokens.accent)
                }
                .accessibilityLabel("Quick check")
            }
            if isDownloading {
                ProgressView()
            }
            Menu {
                if clip.media.kind == .video {
                    if environment.clipCache.isDownloaded(clip) {
                        Button("Remove download", role: .destructive) {
                            environment.clipCache.delete(clip.id)
                            onToast("Download removed")
                        }
                    } else {
                        Button("Download for offline") { download() }
                    }
                    Divider()
                }
                if offersQuickCheckNow {
                    Button("Quick check") { openQuickCheck() }
                }
                Button("Clip info") { showInfo = true }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundStyle(Tokens.textPrimary)
            }
            .accessibilityLabel("Clip options")
        }
    }

    private var lineCard: some View {
        VStack(alignment: .leading, spacing: Tokens.space2) {
            if clip.lines.count > 1 {
                HStack {
                    Button {
                        moveLine(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .disabled(activeLineIndex == 0)
                    .accessibilityLabel("Previous line")
                    Text("Line \(activeLineIndex + 1) of \(clip.lines.count)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Tokens.textSecondary)
                    Button {
                        moveLine(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .disabled(activeLineIndex >= clip.lines.count - 1)
                    .accessibilityLabel("Next line")
                    Spacer()
                    Button {
                        speakActiveLine()
                    } label: {
                        Image(systemName: "speaker.wave.2")
                    }
                    .accessibilityLabel("Hear this line")
                }
            }

            if let line = activeLine {
                TokenFlowView(
                    line: line,
                    charset: preferences.charset,
                    toneColors: preferences.toneColors,
                    onTap: { token in
                        guard let lemmaID = token.lemmaID, let lemma = environment.content.lemma(id: lemmaID) else { return }
                        environment.recordExposure(lemmaID)
                        onWord(lemma, line)
                    }
                )
                .frame(maxWidth: .infinity, alignment: .leading)

                if preferences.showPinyin && script == .hanzi {
                    TonePinyinText(
                        pinyin: line.pinyin,
                        font: .title3,
                        showColors: preferences.toneColors
                    )
                }
                if preferences.showEnglish {
                    Text(StudyText.note(line.en, script: script))
                        .font(.body)
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("This clip has no subtitle lines.")
                    .font(.body)
                    .foregroundStyle(Tokens.textSecondary)
            }

            HStack {
                KnownBadge(percent: percentKnown)
                Spacer()
                if let count = clip.lines.first?.tokens.count, count > 0 {
                    Text("Tap a word to look it up")
                        .font(.caption2)
                        .foregroundStyle(Tokens.textSecondary)
                }
            }
        }
        .padding(Tokens.space4)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Tokens.radiusLarge))
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.radiusLarge)
                .stroke(Tokens.surface.opacity(0.6), lineWidth: 1)
        )
    }

    private var controls: some View {
        HStack(spacing: Tokens.space4) {
            Button {
                isPlaying ? pause() : play()
            } label: {
                Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Tokens.accent)
            }
            .accessibilityLabel(isPlaying ? "Pause" : "Play clip")

            Button {
                onSave()
                savedLocal.toggle()
                Haptics.light()
            } label: {
                Image(systemName: savedLocal ? "heart.fill" : "heart")
                    .font(.title3)
                    .frame(width: Tokens.minTouch, height: Tokens.minTouch)
                    .foregroundStyle(savedLocal ? Tokens.danger : Tokens.textPrimary)
            }
            .accessibilityLabel(savedLocal ? "Saved. Remove from saved clips" : "Save clip")

            Button {
                onAddWords()
                Haptics.success()
            } label: {
                Image(systemName: "plus.circle")
                    .font(.title3)
                    .frame(width: Tokens.minTouch, height: Tokens.minTouch)
                    .foregroundStyle(Tokens.textPrimary)
            }
            .accessibilityLabel("Add new words to the review deck")

            Button {
                speakActiveLine()
            } label: {
                Image(systemName: "arrow.counterclockwise.circle")
                    .font(.title3)
                    .frame(width: Tokens.minTouch, height: Tokens.minTouch)
                    .foregroundStyle(Tokens.textPrimary)
            }
            .accessibilityLabel("Replay current line")

            Spacer()

            Menu {
                ForEach([0.5, 0.75, 1.0], id: \.self) { speed in
                    Button(speed == 1.0 ? "Normal speed" : String(format: "%.2g×", speed)) {
                        player.setRate(speed)
                        environment.updatePreferences { $0.playbackSpeed = speed }
                    }
                }
            } label: {
                Text(String(format: "%.2g×", preferences.playbackSpeed))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Tokens.textSecondary)
                    .padding(.horizontal, Tokens.space2)
                    .frame(minHeight: Tokens.minTouch)
            }
            .accessibilityLabel("Playback speed")
        }
    }

    private func play() {
        isPlaying = true
        onWatched()
        if clip.media.kind == .video {
            player.load(clip: clip, localURL: environment.clipCache.localURL(for: clip))
            player.setRate(preferences.playbackSpeed)
            player.play()
        } else {
            playSequence()
        }
    }

    private func pause() {
        isPlaying = false
        if clip.media.kind == .video {
            player.pause()
        } else {
            environment.tts.stop()
        }
    }

    private func playSequence() {
        let texts = clip.lines.map(\.hanzi)
        guard !texts.isEmpty else { return }
        onWatched()
        environment.tts.speakSequence(texts, rate: 0.46) { index in
            activeLineIndex = min(max(index, 0), max(0, clip.lines.count - 1))
        } completion: {
            isPlaying = false
        }
    }

    private func moveLine(by offset: Int) {
        let next = min(max(activeLineIndex + offset, 0), max(0, clip.lines.count - 1))
        guard next != activeLineIndex else { return }
        activeLineIndex = next
        speakActiveLine()
    }

    private func speakActiveLine() {
        guard let line = activeLine else { return }
        onWatched()
        environment.tts.speak(line.hanzi, rate: 0.44)
    }

    @ViewBuilder
    private var quickCheckSheet: some View {
        if let question = quickCheck {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.space4) {
                        Text("Fill the blank")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Tokens.textSecondary)
                        if script == .pinyin {
                            Text(question.pinyinPrompt)
                                .font(.system(size: 30, weight: .medium))
                                .foregroundStyle(Tokens.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Text(question.prompt)
                                .font(.system(size: 30, weight: .medium))
                                .foregroundStyle(Tokens.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        ForEach(question.options, id: \.id) { option in
                            Button {
                                quickCheckChoice = option.id
                                Haptics.light()
                            } label: {
                                HStack {
                                    if script == .pinyin {
                                        TonePinyinText(
                                            pinyin: StudyText.word(option, script: .pinyin),
                                            font: .title3,
                                            showColors: preferences.toneColors
                                        )
                                    } else {
                                        Text(option.hanzi)
                                            .font(.title3.weight(.medium))
                                            .foregroundStyle(Tokens.textPrimary)
                                        Text(option.pinyin)
                                            .font(.caption)
                                            .foregroundStyle(Tokens.textSecondary)
                                    }
                                    Spacer()
                                    if let choice = quickCheckChoice {
                                        if choice == question.answer.id && option.id == question.answer.id {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(Tokens.success)
                                        }
                                    }
                                }
                                .padding(Tokens.space3)
                                .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusMedium))
                            }
                            .buttonStyle(.plain)
                        }
                        if quickCheckChoice != nil {
                            Text(quickCheckFeedback(question))
                                .font(.headline)
                                .foregroundStyle(quickCheckChoice == question.answer.id ? Tokens.success : Tokens.warning)
                            Button("Done") { showQuickCheck = false }
                                .buttonStyle(.borderedProminent)
                                .tint(Tokens.accent)
                        } else {
                            Button("Skip") { showQuickCheck = false }
                                .foregroundStyle(Tokens.textSecondary)
                        }
                    }
                    .padding(Tokens.space5)
                }
                .background(Tokens.background)
                .navigationTitle("Quick check")
                .navigationBarTitleDisplayMode(.inline)
            }
            .presentationDetents([.medium])
        } else {
            Text("No quick check for this clip.")
                .padding(Tokens.space5)
        }
    }

    private func quickCheckFeedback(_ question: ClozeQuestion) -> String {
        guard quickCheckChoice != question.answer.id else { return "Correct" }
        if script == .pinyin {
            return "The answer is \(StudyText.word(question.answer, script: .pinyin))."
        }
        return "The answer is \(question.answer.hanzi)."
    }

    private func openQuickCheck() {
        guard let line = quickCheckLine else { return }
        if quickCheck == nil {
            var map: [Int: Lemma] = [:]
            for lemma in environment.content.lemmas {
                map[lemma.id] = lemma
            }
            var rng = SeededRandom(seed: UInt64(clip.id.unicodeScalars.reduce(0) { $0 + UInt64($1.value) }))
            let built = ClozeBuilder.build(
                line: line,
                lemmas: map,
                known: environment.knownWords.knownIDs,
                rng: &rng
            )
            if script == .pinyin {
                guard let built,
                      !built.pinyinPrompt.isEmpty,
                      built.options.allSatisfy({ !StudyText.word($0, script: .pinyin).isEmpty }) else {
                    onToast("No pinyin quick check for this clip.")
                    return
                }
            }
            quickCheck = built
        }
        quickCheckChoice = nil
        showQuickCheck = true
    }

    private func download() {
        isDownloading = true
        Task {
            do {
                _ = try await environment.clipCache.download(clip)
                onToast("Downloaded for offline use")
            } catch {
                onToast((error as? ClipCacheError)?.errorDescription ?? "Download failed")
            }
            isDownloading = false
        }
    }
}

struct TokenFlowView: View {
    let line: ClipLine
    let charset: ChineseCharset
    let toneColors: Bool
    let onTap: (Token) -> Void

    @Environment(\.studyScript) private var script

    var body: some View {
        FlowLayout(spacing: script == .hanzi ? 2 : 5, lineSpacing: 2) {
            ForEach(Array(line.tokens.enumerated()), id: \.offset) { _, token in
                if script == .hanzi || !displayedText(token).isEmpty {
                    if let lemmaID = token.lemmaID {
                        Button {
                            onTap(token)
                        } label: {
                            tokenText(token)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(accessibilityText(token))
                        .accessibilityHint("Opens the dictionary")
                        .accessibilityAddTraits(.isButton)
                        .id(lemmaID)
                    } else {
                        tokenText(token)
                            .accessibilityHidden(TextClassifier.isPunctuation(token.surface))
                    }
                }
            }
        }
    }

    private func displayedText(_ token: Token) -> String {
        StudyText.token(token, script: script, traditional: charset == .traditional)
    }

    private func accessibilityText(_ token: Token) -> String {
        if script == .pinyin {
            return displayedText(token)
        }
        return "\(token.pinyin.isEmpty ? token.surface : token.pinyin), \(token.surface)"
    }

    private func tokenText(_ token: Token) -> some View {
        let text = displayedText(token)
        let colorPinyin = script == .pinyin ? text : token.pinyin
        let color = toneColors && !colorPinyin.isEmpty
            ? ToneColors.color(forPinyin: colorPinyin)
            : Tokens.textPrimary
        return Text(text)
            .font(.system(size: script == .pinyin ? 26 : 32, weight: .medium))
            .foregroundStyle(color)
            .padding(.horizontal, 1)
    }
}
