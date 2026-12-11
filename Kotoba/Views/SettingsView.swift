import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(Speaker.self) private var speaker
    @AppStorage(Voices.jaKey) private var jaVoice = ""
    @AppStorage(Voices.enKey) private var enVoice = ""
    @AppStorage(PaperStyle.key) private var paper = PaperStyle.standard.rawValue
    @State private var backupURL: URL?
    @State private var importing = false
    @State private var confirmReset = false
    @State private var message: String?
    /// A backup that was picked and read, waiting for the go-ahead.
    @State private var picked: (data: Data, words: Int)?

    var body: some View {
        Form {
            Section {
                voicePicker("Japanese voice", lang: .ja, selection: $jaVoice, sample: "おはよう ございます")
                voicePicker("English voice", lang: .en, selection: $enVoice, sample: "Good morning")
            } header: {
                Text("Voices")
            } footer: {
                Text("Nicer voices are free: Settings › Accessibility › Read & Speak › Voices › Japanese, then download Kyoko or O-ren (Enhanced or Premium). They show up here afterwards.")
            }

            Section {
                Picker("Background", selection: $paper) {
                    ForEach(PaperStyle.allCases) { style in
                        Text(style.label).tag(style.rawValue)
                    }
                }
            } header: {
                Text("Look")
            } footer: {
                Text("The paper behind Today and Lists.")
            }

            Section {
                if let backupURL {
                    ShareLink(item: backupURL) {
                        Label("Save a backup…", systemImage: "square.and.arrow.up")
                    }
                }
                Button {
                    importing = true
                } label: {
                    Label("Restore from a backup…", systemImage: "square.and.arrow.down")
                }
            } header: {
                Text("Backup")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if progress.loadProblem {
                        Text("Your saved progress couldn't be read. A copy is in Files › On My iPhone › Kotoba › Backups, named \u{201C}unreadable\u{201D}.")
                            .foregroundStyle(.red)
                    }
                    Text("The app keeps a copy of each day's progress in Files › On My iPhone › Kotoba › Backups. Those disappear if the app is deleted, so save a backup to iCloud Drive now and then.")
                }
            }

            Section {
                LabeledContent("Words started", value: "\(progress.startedCount)")
                LabeledContent("Days in a row", value: "\(progress.streak)")
                Button("Reset all progress", role: .destructive) { confirmReset = true }
            } header: {
                Text("Progress")
            }

            Section {
                Text("N5 word lists follow the JLPT N5 vocabulary as collected by Jonathan Waller (tanos.co.uk, CC BY). Example sentences written for this app. Extra lists come from your own exports.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("About")
            }
        }
        .navigationTitle("Settings")
        .onAppear { backupURL = progress.writeBackup() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                picked = (data, try ProgressStore.wordCount(inBackup: data))
            } catch {
                message = "That file isn't a Kotoba backup, or it has no words in it. Nothing was changed."
            }
        }
        .confirmationDialog(
            "Replace your progress with this backup?",
            isPresented: Binding(get: { picked != nil }, set: { if !$0 { picked = nil } }),
            titleVisibility: .visible
        ) {
            Button("Restore \(picked?.words ?? 0) words") {
                guard let data = picked?.data else { return }
                do {
                    try progress.importData(data)
                    message = "Backup restored."
                } catch {
                    message = "That backup couldn't be restored. Nothing was changed."
                }
            }
        } message: {
            Text("The backup has \(picked?.words ?? 0) words started. You have \(progress.words.count) now. What you have now is first saved to Backups as \u{201C}before restore\u{201D}.")
        }
        .confirmationDialog("Reset all progress?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset everything", role: .destructive) { progress.resetAll() }
        } message: {
            Text("Every word goes back to not started, and the streak starts over. A copy of what you have now is first saved to Backups as \u{201C}before reset\u{201D}.")
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    private func voicePicker(_ title: String, lang: SpeechLang, selection: Binding<String>, sample: String) -> some View {
        let voices = Voices.available(lang)
        return HStack {
            Picker(title, selection: selection) {
                Text(voices.isEmpty ? "Loading voices…" : "Best available").tag("")
                ForEach(voices, id: \.identifier) { v in
                    Text(Voices.label(v)).tag(v.identifier)
                }
            }
            Button {
                speaker.say(sample, lang: lang)
            } label: {
                Image(systemName: "play.circle.fill").font(.title3)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Play a sample")
        }
    }
}
