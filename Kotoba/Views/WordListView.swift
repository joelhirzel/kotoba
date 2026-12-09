import SwiftUI

struct WordListView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(PodcastPlayer.self) private var player
    @Environment(Router.self) private var router

    let listID: String
    @State private var mode: RowMode = .browse
    @State private var expanded: String?
    @State private var session = ReviewSession()
    @State private var confirmKnown = false

    var body: some View {
        if let list = content.list(listID) {
            page(list)
        } else {
            ContentUnavailableView("List not found", systemImage: "questionmark.folder")
        }
    }

    private func page(_ list: WordList) -> some View {
        let words = content.words(in: list)
        let pal = list.palette
        let due = words.filter { progress.isDue($0.id) }.count
        let started = words.filter { progress.isStarted($0.id) }.count
        let fresh = words.filter { !progress.isStarted($0.id) }

        return ScrollView {
            VStack(spacing: 0) {
                header(list, total: words.count, due: due, started: started, fresh: fresh)
                VStack(spacing: 0) {
                    Picker("Mode", selection: $mode) {
                        Text("Browse").tag(RowMode.browse)
                        Text(due > 0 ? "Review · \(due)" : "Review").tag(RowMode.review)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 8)

                    if mode == .review && session.covered.isEmpty && session.results.isEmpty {
                        nothingDue(list, words: words)
                    }

                    LazyVStack(spacing: 0) {
                        ForEach(Array(words.enumerated()), id: \.element.id) { i, word in
                            WordRow(number: i + 1, word: word, palette: pal, mode: mode, session: session, expanded: $expanded)
                            if i < words.count - 1 { DashedDivider() }
                        }
                    }
                    if mode == .review { reviewFooter(words) }
                }
                .padding(.bottom, 40)
                .background(
                    UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                        .fill(.white)
                )
                .padding(.top, -26)
            }
        }
        .background {
            VStack(spacing: 0) {
                pal.tint
                Color.white
            }
            .ignoresSafeArea()
        }
        .navigationTitle(list.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The big title in the header is enough.
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1) }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if !fresh.isEmpty {
                        Button("Learn the next 5", systemImage: "plus") {
                            progress.start(fresh.prefix(5).map(\.id))
                        }
                    }
                    Button("Practise the whole list", systemImage: "rectangle.stack") {
                        mode = .review
                        session.practiseAll(words.filter { progress.isStarted($0.id) }.map(\.id))
                    }
                    .disabled(started == 0)
                    if !fresh.isEmpty {
                        Button("I already know these…", systemImage: "checkmark.seal") {
                            confirmKnown = true
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("More")
            }
        }
        .confirmationDialog("Mark the \(fresh.count) words you haven't started as known?", isPresented: $confirmKnown, titleVisibility: .visible) {
            Button("Mark as known") { progress.markKnown(fresh.map(\.id)) }
        } message: {
            Text("They start as buds and come back for a check in a week.")
        }
        .onChange(of: mode, initial: true) { _, newMode in
            expanded = nil
            if newMode == .review { beginSession(words) }
        }
    }

    private func beginSession(_ words: [Word]) {
        let ids = Set(words.map(\.id))
        let earlier = progress.todayLog.results.filter { ids.contains($0.key) }
        session.begin(due: ids.filter { progress.isDue($0) }.union(earlier.keys), earlier: earlier)
    }

    // MARK: Header

    private func header(_ list: WordList, total: Int, due: Int, started: Int, fresh: [Word]) -> some View {
        let pal = list.palette
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text(list.title)
                    .font(.rounded(32, .heavy))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(list.kana)
                    .font(.kana(18))
                    .foregroundStyle(pal.deep)
                Text(statLine(total: total, due: due, started: started))
                    .font(.rounded(14, .semibold))
                    .foregroundStyle(Theme.ink2)
                    .padding(.top, 2)
                HStack(spacing: 10) {
                    if started < total {
                        Button {
                            withAnimation { progress.start(fresh.prefix(5).map(\.id)) }
                        } label: {
                            Label(started == 0 ? "Start with 5" : "+ 5 new", systemImage: "leaf.fill")
                                .labelStyle(.titleOnly)
                        }
                        .buttonStyle(PillButtonStyle(fill: .white, text: pal.deep))
                    }
                    Button {
                        let words = content.words(in: list)
                        player.load(.init(title: list.title, kana: list.kana, color: list.color, wordIDs: list.words), words: words)
                        router.tab = .listen
                    } label: {
                        Label("Listen", systemImage: "headphones")
                    }
                    .buttonStyle(PillButtonStyle(fill: .white, text: pal.deep))
                }
                .padding(.top, 8)
            }
            Spacer(minLength: 12)
            Image(systemName: list.symbol)
                .font(.system(size: 46, weight: .medium))
                .foregroundStyle(pal.fill)
                .frame(width: 96, height: 96)
                .background(Circle().fill(.white.opacity(0.55)))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 48)
    }

    private func statLine(total: Int, due: Int, started: Int) -> String {
        var parts = ["\(total) words"]
        if due > 0 { parts.append("\(due) due") }
        if started > 0 && started < total { parts.append("\(started) started") }
        if started == total && total > 0 { parts.append("all started") }
        return parts.joined(separator: " · ")
    }

    // MARK: Review states

    private func nothingDue(_ list: WordList, words: [Word]) -> some View {
        let started = words.contains { progress.isStarted($0.id) }
        return VStack(spacing: 10) {
            Onigiri(size: 64)
            Text(started ? "Nothing due in this list" : "No words started yet")
                .font(.rounded(17, .bold))
                .foregroundStyle(Theme.ink)
            Text(started ? "You can still go over every word you've started." : "Start a few words, then come back to review them.")
                .font(.rounded(14, .medium))
                .foregroundStyle(Theme.ink2)
                .multilineTextAlignment(.center)
            if started {
                Button("Practise the whole list") {
                    session.practiseAll(words.filter { progress.isStarted($0.id) }.map(\.id))
                }
                .buttonStyle(PillButtonStyle(fill: list.palette.tint, text: list.palette.deep))
            }
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 30)
    }

    @ViewBuilder private func reviewFooter(_ words: [Word]) -> some View {
        if !session.covered.isEmpty && session.open == 0 {
            let missed = session.missed.count
            VStack(spacing: 10) {
                Text(missed == 0 ? "All done. よくできました!" : "Done. \(missed) to go over again.")
                    .font(.rounded(17, .bold))
                    .foregroundStyle(Theme.ink)
                if missed > 0 {
                    Button("Go over the \(missed) missed again") {
                        withAnimation { session.goOverMissed() }
                    }
                    .buttonStyle(PillButtonStyle(fill: Theme.ubeTint, text: Theme.ubeDeep))
                }
            }
            .padding(.top, 24)
        }
    }
}
