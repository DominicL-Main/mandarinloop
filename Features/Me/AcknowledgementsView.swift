import SwiftUI

struct AcknowledgementsView: View {
    @Environment(AppEnvironment.self) private var environment

    private struct Item: Identifiable {
        var id: String { name }
        var name: String
        var license: String
        var url: String?
        var note: String
    }

    private let items: [Item] = [
        Item(name: "CC-CEDICT", license: "CC BY-SA 4.0", url: "https://www.mdbg.net/chinese/dictionary?page=cc-cedict", note: "The dictionary pack is built from CC-CEDICT when content packs are added. The derived dictionary keeps the same licence."),
        Item(name: "GRDB.swift", license: "MIT", url: "https://github.com/groue/GRDB.swift", note: "Local SQLite storage and full-text search."),
        Item(name: "Seed lesson content", license: "Self-produced", url: nil, note: "The bundled Chinese lines, pinyin, translations, lessons and role-plays were written for this app. No scraped video or audio is included."),
        Item(name: "OpenCC", license: "Apache 2.0", url: "https://github.com/BYVoid/OpenCC", note: "Used only in the content pipeline to cross-check traditional characters. It is not shipped in the app."),
        Item(name: "Apple system frameworks", license: "Apple SDK terms", url: nil, note: "SwiftUI, SwiftData, AVFoundation, Speech, NaturalLanguage and Charts."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.space4) {
                SectionCard("Content") {
                    Text("Every clip needs a licence and attribution. The bundled seed is marked as self-produced; future packs must carry their own licence metadata.")
                        .font(.footnote)
                        .foregroundStyle(Tokens.textSecondary)
                }

                ForEach(items) { item in
                    SectionCard(item.name) {
                        Text(item.license)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Tokens.accent)
                        Text(item.note)
                            .font(.footnote)
                            .foregroundStyle(Tokens.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let urlString = item.url, let url = URL(string: urlString) {
                            Link("Open source", destination: url)
                                .font(.caption)
                        }
                    }
                }

                SectionCard("Privacy") {
                    Text("Mandarin Loop collects nothing on a developer server. Progress, saved words and settings stay on this device. Microphone audio is processed on device. API keys are in the Keychain, device-only. Optional AI chat sends only typed or transcribed text to the provider you choose, after permission.")
                        .font(.footnote)
                        .foregroundStyle(Tokens.textSecondary)
                    Text("No analytics, ads, accounts or trackers are included.")
                        .font(.caption2)
                        .foregroundStyle(Tokens.textSecondary)
                }

                Text("Content version \(environment.content.contentVersion) · \(environment.versionText)")
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
            }
            .padding(Tokens.space4)
        }
        .screenBackground()
        .navigationTitle("Acknowledgements")
        .navigationBarTitleDisplayMode(.inline)
    }
}
