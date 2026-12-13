import SwiftUI
import MandarinCore

private struct StudyScriptKey: EnvironmentKey {
    static let defaultValue: StudyScript = .hanzi
}

extension EnvironmentValues {
    /// The writing system the learning screens show. The app root sets it from
    /// the saved learning mode; the default keeps the full experience.
    var studyScript: StudyScript {
        get { self[StudyScriptKey.self] }
        set { self[StudyScriptKey.self] = newValue }
    }
}
