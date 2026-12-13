import Foundation
import Observation
import MandarinCore

@MainActor
struct DictionaryService {
    let content: ContentStore

    func search(_ query: String) -> [Lemma] {
        content.search(query)
    }

    func lemma(id: Int) -> Lemma? {
        content.lemma(id: id)
    }
}

@MainActor
@Observable
final class KnownWordsService {
    private(set) var knownIDs: Set<Int> = []
    private(set) var lastRevision: Int = -1

    func refresh(userData: UserDataStore, content: ContentStore, force: Bool = false) {
        guard force || lastRevision != userData.revision else { return }
        knownIDs = userData.knownLemmaIDs()
        lastRevision = userData.revision
    }

    func percentKnown(_ clip: Clip, content: ContentStore) -> Double {
        let proper = Set(content.lemmas.filter(\.isProper).map(\.id))
        return KnownWords.percentKnown(lemmaIDs: clip.lemmaIDs, known: knownIDs, properNounIDs: proper)
    }

    func newWordCount(_ clip: Clip, content: ContentStore) -> Int {
        let proper = Set(content.lemmas.filter(\.isProper).map(\.id))
        return KnownWords.newLemmaCount(lemmaIDs: clip.lemmaIDs, known: knownIDs, properNounIDs: proper)
    }

    func isKnown(_ lemmaID: Int) -> Bool {
        knownIDs.contains(lemmaID)
    }
}
