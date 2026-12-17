import Foundation
import Observation
import SwiftData
import MandarinCore

/// Dependency container. Every screen reads services from here; previews and
/// tests can build an in-memory container instead.
@MainActor
@Observable
final class AppEnvironment {
    let userData: UserDataStore
    let content: ContentStore
    let preferences: PreferencesStore
    let knownWords: KnownWordsService
    let dictionary: DictionaryService
    let tts: TTSService
    let recorder: RecordingService
    let speech: SpeechRecognizerService
    let clipCache: ClipCache
    let aiSettings: AISettingsStore
    let providerClient: ProviderClient
    let reminders: ReminderScheduler
    let scheduler: SimpleScheduler
    let contentBaseURL: URL?
    let manifestClient: ManifestClient?
    let packDownloader: PackDownloader
    var selectedTab: AppTab = .watch

    init(
        container: ModelContainer,
        bundle: Bundle = .main,
        preferences: PreferencesStore? = nil,
        contentBaseURL: URL? = AppConfig.contentBaseURL
    ) {
        let contentStore = ContentStore(bundle: bundle)
        self.contentBaseURL = contentBaseURL
        self.userData = UserDataStore(container: container)
        self.content = contentStore
        self.preferences = preferences ?? PreferencesStore()
        self.knownWords = KnownWordsService()
        self.dictionary = DictionaryService(content: contentStore)
        self.tts = TTSService()
        self.recorder = RecordingService()
        self.speech = SpeechRecognizerService()
        self.clipCache = ClipCache(contentBaseURL: contentBaseURL)
        self.aiSettings = AISettingsStore()
        self.providerClient = ProviderClient()
        self.reminders = ReminderScheduler()
        self.scheduler = SimpleScheduler()
        self.manifestClient = ManifestClient(baseURLString: AppConfig.contentBaseURLString)
        self.packDownloader = PackDownloader()
        self.aiSettings.apply(defaults: contentStore.aiDefaults)
        self.knownWords.refresh(userData: userData, content: contentStore, force: true)
    }

    // MARK: - Bootstrap

    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([
            UserProfile.self,
            LemmaState.self,
            ReviewCard.self,
            PhraseMasteryRecord.self,
            ReviewLogEntry.self,
            SavedClip.self,
            ClipHistory.self,
            LessonProgress.self,
            DailyStat.self,
            ConversationSession.self,
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    static func live() throws -> AppEnvironment {
        let container = try makeContainer(inMemory: false)
        return AppEnvironment(container: container)
    }

    static func preview() -> AppEnvironment? {
        guard let container = try? makeContainer(inMemory: true) else { return nil }
        return AppEnvironment(container: container)
    }

    func start() {
        refreshKnownWords()
        if preferences.value.reminderEnabled {
            Task {
                await reminders.scheduleDaily(hour: preferences.value.reminderHour)
            }
        }
    }

    // MARK: - Learner knowledge

    func refreshKnownWords(force: Bool = false) {
        knownWords.refresh(userData: userData, content: content, force: force)
    }

    func percentKnown(_ clip: Clip) -> Double {
        knownWords.percentKnown(clip, content: content)
    }

    func isKnown(lemmaID: Int) -> Bool {
        knownWords.isKnown(lemmaID)
    }

    @discardableResult
    func addWord(_ lemma: Lemma, line: ClipLine? = nil, clip: Clip? = nil) -> Int {
        let created = userData.addCards(for: lemma, line: line, clip: clip)
        refreshKnownWords(force: true)
        return created
    }

    func markKnown(_ lemmaID: Int) {
        userData.markKnown(lemmaID)
        refreshKnownWords(force: true)
    }

    func recordExposure(_ lemmaID: Int) {
        userData.recordExposure(lemmaID)
        refreshKnownWords()
    }

    func rate(card: ReviewCard, rating: Rating) {
        userData.review(card: card, rating: rating, scheduler: scheduler)
        refreshKnownWords(force: true)
    }

    // MARK: - Feed

    func feedClips(level: Int? = nil, topic: String? = nil, savedOnly: Bool = false) -> [Clip] {
        refreshKnownWords()
        var filtered = content.clips
        if savedOnly {
            let saved = userData.savedClipIDs()
            filtered = filtered.filter { saved.contains($0.id) }
        }
        if let level = level {
            filtered = filtered.filter { $0.level == level }
        }
        if let topic = topic, !topic.isEmpty {
            filtered = filtered.filter { $0.topic == topic }
        }
        let candidates = filtered.map { clip in
            FeedCandidate(
                clipID: clip.id,
                level: clip.level,
                topic: clip.topic,
                percentKnown: percentKnown(clip),
                newWords: knownWords.newWordCount(clip, content: content),
                seenCount: userData.watchedCount(clipID: clip.id),
                topicAffinity: topicAffinity(for: clip.topic)
            )
        }
        return FeedRanker.rank(candidates, limit: 100, seed: 0).compactMap { content.clip(id: $0.clipID) }
    }

    private func topicAffinity(for topic: String) -> Double {
        let travelTopics: Set<String> = ["travel", "food", "shopping", "directions"]
        let workTopics: Set<String> = ["study", "daily", "work"]
        let familyTopics: Set<String> = ["family", "greetings", "health"]
        let cultureTopics: Set<String> = ["culture", "food", "leisure"]
        let preferred: Set<String>
        switch preferences.value.goal {
        case .travel: preferred = travelTopics
        case .work: preferred = workTopics
        case .family: preferred = familyTopics
        case .culture: preferred = cultureTopics
        case .general: return 0.6
        }
        return preferred.contains(topic) ? 1 : 0.35
    }

    var savedClipIDs: Set<String> {
        userData.savedClipIDs()
    }

    @discardableResult
    func toggleSaved(clipID: String) -> Bool {
        userData.toggleSaved(clipID: clipID)
    }

    // MARK: - Onboarding

    func completeOnboarding(
        goal: LearningGoal,
        level: Int,
        charset: ChineseCharset,
        dailyMinutes: Int,
        placementKnownIDs: Set<Int>
    ) {
        var next = preferences.value
        next.goal = goal
        next.level = min(max(level, 1), 6)
        next.charset = charset
        next.dailyMinutes = dailyMinutes
        next.hasCompletedOnboarding = true
        next.onboardingStepRaw = "done"
        preferences.value = next

        userData.updateProfile(
            goal: goal,
            level: next.level,
            charset: charset,
            dailyMinutes: dailyMinutes,
            onboardingDone: true
        )
        if !placementKnownIDs.isEmpty {
            userData.primeKnown(placementKnownIDs)
        }
        refreshKnownWords(force: true)
    }

    func updatePreferences(_ update: (inout UserPreferences) -> Void) {
        var next = preferences.value
        update(&next)
        preferences.value = next
    }

    func applyPlacement(level: Int) {
        let clamped = min(max(level, 1), 4)
        var next = preferences.value
        next.level = clamped
        preferences.value = next
        userData.updateProfile(
            goal: next.goal,
            level: clamped,
            charset: next.charset,
            dailyMinutes: next.dailyMinutes,
            onboardingDone: true
        )
        userData.primeKnown(
            PlacementSeeder.initialKnownIDs(estimatedLevel: clamped, lemmas: content.lemmas)
        )
        refreshKnownWords(force: true)
    }

    // MARK: - Search and examples

    func searchDictionary(_ query: String) -> [Lemma] {
        dictionary.search(query)
    }

    func examples(for lemmaID: Int) -> [DictionaryExample] {
        content.examples(containing: lemmaID)
    }

    // MARK: - AI helpers

    var aiConfigured: Bool {
        aiSettings.configured
    }

    func aiErrorText(_ error: Error) -> String {
        if let providerError = error as? ProviderError {
            return providerError.userMessage
        }
        return Redactor.redact(error.localizedDescription)
    }

    /// Optional AI check for a spoken answer. Only the recognized text and
    /// the target phrase are sent. Returns nil on any failure so the offline
    /// result stays in charge.
    func gradePhraseSpeech(
        phrase: StudyPhrase,
        transcript: String,
        direction: PhraseAnswerDirection = .speakMandarin,
        showsHanzi: Bool = true
    ) async -> PhraseAIGrade? {
        guard aiConfigured else { return nil }
        let decision = aiSettings.canSend()
        guard decision.allowed else { return nil }
        guard let key = aiSettings.apiKey, !key.isEmpty else { return nil }
        let model = aiSettings.modelID
        guard !model.isEmpty else { return nil }
        if let remaining = aiSettings.remainingDailyTokens(), remaining <= 0 { return nil }

        let chat = PhraseAIGrader.request(
            phrase: phrase,
            transcript: transcript,
            direction: direction,
            showsHanzi: showsHanzi
        )
        var raw = ""
        do {
            let stream = providerClient.stream(
                chat: chat,
                provider: aiSettings.provider,
                model: model,
                baseURL: aiSettings.effectiveBaseURL,
                apiKey: key,
                consent: aiSettings.consentRecord,
                consentTextVersion: aiSettings.consentTextVersion
            )
            for try await event in stream {
                switch event {
                case .text(let chunk):
                    raw += chunk
                case .usage(let usage):
                    aiSettings.recordUsage(usage)
                case .done:
                    break
                }
            }
        } catch {
            return nil
        }
        return PhraseAIGrader.parse(raw)
    }

    // MARK: - Settings

    var versionText: String {
        "Version \(AppConfig.marketingVersion) (\(AppConfig.buildNumber))"
    }

    var contentVersionText: String {
        "Content \(content.contentVersion)"
    }
}

/// Text helpers for Listen and speak mode. Any string that may contain Hanzi
/// can be passed through `text(_:showsHanzi:)` before it is shown on screen.
enum LearningDisplay {
    /// Tone-marked pinyin for Hanzi text. Latin text and punctuation pass through.
    static func pinyin(_ text: String) -> String {
        guard TextClassifier.containsHanzi(text) else { return text }
        let converted = text.applyingTransform(.mandarinToLatin, reverse: false) ?? ""
        return TextClassifier.containsHanzi(converted) ? "" : converted
    }

    static func text(_ text: String, showsHanzi: Bool) -> String {
        showsHanzi ? text : pinyin(text)
    }
}
