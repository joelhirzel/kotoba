import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(Session.self) private var session
    @Environment(Speaker.self) private var speaker
    @AppStorage(Goal.onKey) private var goalOn = false
    @AppStorage(Goal.dayKey) private var goalDay = 0.0
    @AppStorage(Goal.scopeKey) private var goalScope = Goal.Scope.n5.rawValue
    @AppStorage(Voices.jaKey) private var jaVoice = ""
    @AppStorage(Voices.enKey) private var enVoice = ""
    @State private var backupURL: URL?
    @State private var importing = false
    @State private var confirmReset = false
    @State private var message: String?
    /// A backup that was picked and read, waiting for the go-ahead.
    @State private var picked: (data: Data, words: Int)?

    var body: some View {
        Form {
            Section {
                Toggle("Finish by a date", isOn: $goalOn)
                if goalOn {
                    DatePicker("Date", selection: goalDate, in: progress.today..., displayedComponents: .date)
                    Picker("Words", selection: $goalScope) {
                        Text("N5 words (\(content.n5Path.count.formatted()))").tag(Goal.Scope.n5.rawValue)
                        Text("All word lists (\(content.wordIDs.count.formatted()))").tag(Goal.Scope.all.rawValue)
                    }
                }
            } header: {
                Text("Goal")
            } footer: {
                Text(goalNote)
            }
            .onChange(of: goalOn) { _, on in
                // Three months is a first suggestion: about ten new words a day for N5 from zero.
                if on, goalDay == 0 { goalDay = Goal.noon(of: progress.today.addingTimeInterval(111 * 86400)) }
            }

            Section {
                voicePicker("Japanese voice", lang: .ja, selection: $jaVoice, sample: "おはよう ございます")
                voicePicker("English voice", lang: .en, selection: $enVoice, sample: "Good morning")
            } header: {
                Text("Voices")
            } footer: {
                Text("Nicer voices are free: Settings › Accessibility › Read & Speak › Voices › Japanese, then download Kyoko or O-ren (Enhanced or Premium). They show up here afterwards.")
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
                Text("N5 word lists follow the JLPT N5 vocabulary as collected by Jonathan Waller (tanos.co.uk, CC BY). Example sentences written for this app. Extra words, if there are any, come from your own exports.")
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
                    session.discard()
                    message = "Backup restored."
                } catch {
                    message = "That backup couldn't be restored. Nothing was changed."
                }
            }
        } message: {
            Text("The backup has \(picked?.words ?? 0) words started. You have \(progress.startedCount) now. What you have now is first saved to Backups as \u{201C}before restore\u{201D}.")
        }
        .confirmationDialog("Reset all progress?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset everything", role: .destructive) {
                progress.resetAll()
                session.discard()
            }
        } message: {
            Text("Every word goes back to not started, and the streak starts over. A copy of what you have now is first saved to Backups as \u{201C}before reset\u{201D}.")
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    private var goalDate: Binding<Date> {
        Binding(
            get: { goalDay > 0 ? Date(timeIntervalSinceReferenceDate: goalDay) : progress.today },
            set: { goalDay = Goal.noon(of: $0) }
        )
    }

    /// What the chosen date asks for, so the cost of a date shows while it is picked.
    private var goalNote: String {
        guard let goal = Goal(on: goalOn, noon: goalDay, scope: goalScope) else {
            return "Pick a date, and Today shows how many new words a day get you there."
        }
        let plan = goal.plan(for: goal.scope == .n5 ? content.n5Path : content.wordIDs, in: progress)
        let day = Goal.label(plan.day)
        let why = "The three weeks before \(day) are for review only: a word needs at least 12 days of reviews to flower, and a missed one starts again."
        if plan.left == 0 {
            return "Every one of these words is planted already. \(why)"
        }
        if plan.daysForNew == 0 {
            return "\(plan.left) words are still new, and \(day) is less than three weeks away, so they may not flower in time. A later date fixes that. \(why)"
        }
        return "\(plan.perDay) new \(plan.perDay == 1 ? "word" : "words") a day until \(Goal.label(plan.lastNewDay)) (\(plan.left + plan.newToday) words in \(plan.daysForNew) days). \(why) The number is worked out again every day, and it never limits you."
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
