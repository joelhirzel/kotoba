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
    @AppStorage(Session.dayKey) private var dayWords = Session.usualDay
    @AppStorage(Appearance.key) private var appearance = Appearance.automatic
    @AppStorage(Voices.jaKey) private var jaVoice = ""
    @AppStorage(Voices.enKey) private var enVoice = ""
    /// What "Save a backup…" hands over. Written again whenever this page changes the progress.
    @State private var backupURL: URL?
    @State private var importing = false
    @State private var confirmReset = false
    @State private var message: String?
    /// A backup that was picked and read, waiting for the go-ahead.
    @State private var picked: (data: Data, words: Int)?

    var body: some View {
        Form {
            Group {
                Section {
                    Picker("Words a day", selection: $dayWords) {
                        ForEach(Session.daySizes, id: \.self) { Text("\($0)").tag($0) }
                    }
                    Toggle("Finish by a date", isOn: $goalOn)
                    if goalOn {
                        DatePicker("Date", selection: goalDate, in: progress.today..., displayedComponents: .date)
                        Picker("Words", selection: $goalScope) {
                            Text("N5 words (\(content.n5Path.count.formatted()))").tag(Goal.Scope.n5.rawValue)
                            Text("All word lists (\(content.wordIDs.count.formatted()))").tag(Goal.Scope.all.rawValue)
                        }
                    }
                } header: {
                    Text("Pace")
                } footer: {
                    if let goalNote { Text(goalNote) }
                }
                .onChange(of: goalOn) { _, on in
                    // Three months is a first suggestion: about ten new words a day for N5 from zero.
                    if on, goalDay == 0 { goalDay = Goal.noon(of: progress.today.addingTimeInterval(111 * 86400)) }
                }

                Section {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(Appearance.allCases) { Text($0.rawValue).tag($0) }
                    }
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
                        // On the button, so the question points at it. As wide as the row, so it opens above and leaves the name readable.
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .confirmationDialog("Reset all progress?", isPresented: $confirmReset, titleVisibility: .visible) {
                            Button("Reset everything", role: .destructive) {
                                progress.resetAll()
                                session.discard()
                                backupURL = progress.writeBackup()
                            }
                        } message: {
                            Text("Every word goes back to not started, and the streak starts over. A copy of what you have now is first saved to Backups as \u{201C}before reset\u{201D}.")
                        }
                } header: {
                    Text("Progress")
                }

                Section {
                    Text("N5 word lists follow the JLPT N5 vocabulary as collected by [Jonathan Waller](https://web.archive.org/web/20200728231522/http://www.tanos.co.uk/jlpt/jlpt5/vocab/) (CC BY). Example sentences written for this app.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("About")
                }
            }
            .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .background(PageBackground())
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
                    backupURL = progress.writeBackup()
                    message = "Backup restored."
                } catch {
                    message = "That backup couldn't be restored. Nothing was changed."
                }
            }
        } message: {
            Text("The backup has \(picked?.words ?? 0) words started. You have \(progress.startedCount) now. What you have now is first saved to Backups as \u{201C}before restore\u{201D}.")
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

    /// What the chosen date asks for, next to what a day has room for.
    private var goalNote: String? {
        guard let goal = Goal(on: goalOn, noon: goalDay, scope: goalScope) else { return nil }
        let plan = goal.plan(for: goal.scope == .n5 ? content.n5Path : content.wordIDs, in: progress)
        if plan.left == 0 { return "Every word is started." }
        if plan.daysForNew == 0 { return "Too close for the \(plan.left) words that are still new." }
        let room = Session.freshLimit(dayWords)
        return "\(Goal.label(plan.day)) needs \(plan.perDay) new \(plan.perDay == 1 ? "word" : "words") a day. \(dayWords) words a day have room for up to \(room)."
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
