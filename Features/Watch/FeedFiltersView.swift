import SwiftUI

struct FeedFiltersView: View {
    @Binding var level: Int?
    @Binding var topic: String?
    @Binding var savedOnly: Bool

    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    @State private var selectedLevel: Int = 0
    @State private var selectedTopic: String = ""
    @State private var selectedSavedOnly = false

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Level") {
                    Picker("Level", selection: $selectedLevel) {
                        Text("All levels").tag(0)
                        ForEach(environment.content.levels, id: \.self) { level in
                            Text("HSK \(level)").tag(level)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section("Topic") {
                    Picker("Topic", selection: $selectedTopic) {
                        Text("Any topic").tag("")
                        ForEach(environment.content.topics, id: \.self) { topic in
                            Text(LearningDisplay.text(topic.capitalized, showsHanzi: showsHanzi)).tag(topic)
                        }
                    }
                }

                Section {
                    Toggle("Saved clips only", isOn: $selectedSavedOnly)
                        .tint(Tokens.accent)
                } footer: {
                    Text("Saved clips and text cards work without a network. Video downloads are managed in Me → Downloads.")
                }
            }
            .navigationTitle("Feed filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear") {
                        selectedLevel = 0
                        selectedTopic = ""
                        selectedSavedOnly = false
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Apply") {
                        level = selectedLevel == 0 ? nil : selectedLevel
                        topic = selectedTopic.isEmpty ? nil : selectedTopic
                        savedOnly = selectedSavedOnly
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .onAppear {
            selectedLevel = level ?? 0
            selectedTopic = topic ?? ""
            selectedSavedOnly = savedOnly
        }
    }
}
