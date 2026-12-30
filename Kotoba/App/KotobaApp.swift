import SwiftUI

@main
struct KotobaApp: App {
    @State private var content: Content
    @State private var progress: ProgressStore
    @State private var session: Session
    @State private var study: StudyTime
    @State private var player: PodcastPlayer
    @State private var speaker: Speaker
    @State private var router = Router()
    @AppStorage(Appearance.key) private var appearance = Appearance.automatic

    init() {
        #if DEBUG
        // The UI tests start the app in a folder of their own, with progress made for the test.
        if let home = ProcessInfo.processInfo.environment["KOTOBA_HOME"] { setenv("CFFIXED_USER_HOME", home, 1) }
        #endif
        let content = Content()
        let progress = ProgressStore()
        progress.adopt(knownIDs: Set(content.wordsByID.keys), renamed: content.renamed)
        _content = State(initialValue: content)
        _progress = State(initialValue: progress)
        _session = State(initialValue: Session())
        let study = StudyTime()
        _study = State(initialValue: study)
        let player = PodcastPlayer()
        player.onListening = { study.listening($0) }
        let speaker = Speaker()
        // A word said from a list never talks over the podcast.
        speaker.willSpeak = { [weak player] in
            if player?.isPlaying == true { player?.pause() }
        }
        _player = State(initialValue: player)
        _speaker = State(initialValue: speaker)
        Voices.preload()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(content)
                .environment(progress)
                .environment(session)
                .environment(study)
                .environment(player)
                .environment(speaker)
                .environment(router)
                .preferredColorScheme(appearance.scheme)
                .tint(Theme.ube)
        }
    }
}

enum AppTab: Hashable {
    case today, lists, listen
}

enum Route: Hashable {
    /// A list, optionally scrolled to one of its groups.
    case list(String, focus: String? = nil)
    /// Today's words, a page of about ten after the other.
    case session
    /// Every word on one page, to filter, sort and practise.
    case allWords
    /// The topics to choose from for the word loop.
    case listenTopics
    /// Finds a word or a list.
    case search
    /// The same page with only the words of one listening episode.
    case episodeWords(String)
    /// How the words have grown, and how much he has studied.
    case progress
    case settings
}

@Observable
final class Router {
    var tab: AppTab = .today
    var todayPath: [Route] = []
    var listsPath: [Route] = []
    var listenPath: [Route] = []
    /// The player, over whatever page is open.
    var playerOpen = false

    /// A page to learn words on is in front: the session, a list or All words.
    var showsWords: Bool {
        guard !playerOpen else { return false }
        let path = switch tab {
        case .today: todayPath
        case .lists: listsPath
        case .listen: listenPath
        }
        switch path.last {
        case .session, .list, .allWords, .episodeWords: return true
        default: return false
        }
    }

    func open(_ route: Route) {
        switch tab {
        case .lists: listsPath.append(route)
        case .listen: listenPath.append(route)
        default:
            tab = .today
            todayPath.append(route)
        }
    }
}

struct RootView: View {
    @Environment(Router.self) private var router
    @Environment(PodcastPlayer.self) private var player
    @Environment(ProgressStore.self) private var progress
    @Environment(\.scenePhase) private var scenePhase
    @State private var warned = false

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab("Today", systemImage: "sun.max.fill", value: AppTab.today) {
                NavigationStack(path: $router.todayPath) {
                    TodayView().withRoutes()
                }
            }
            Tab("Lists", systemImage: "square.grid.2x2.fill", value: AppTab.lists) {
                NavigationStack(path: $router.listsPath) {
                    ListsView().withRoutes()
                }
            }
            Tab("Listen", systemImage: "headphones", value: AppTab.listen) {
                NavigationStack(path: $router.listenPath) {
                    ListenView().withRoutes()
                }
            }
        }
        // Not over the session: it would cover its button.
        .tabViewBottomAccessory(isEnabled: player.hasQueue && router.todayPath.last != .session) {
            MiniPlayer()
        }
        .sheet(isPresented: $router.playerOpen) { PlayerView() }
        .background(StudyClock())
        // Back in the app, or past midnight: "today" may be a new day, and a new voice may be installed.
        .onChange(of: scenePhase) { _, phase in
            // Leaving the screen: everything answered so far is on disk before the app can be closed.
            guard phase == .active else { return progress.flush() }
            progress.wake()
            Voices.preload()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            progress.wake()
        }
        .onAppear { warned = progress.loadProblem }
        .alert("Your saved progress couldn't be read", isPresented: $warned) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The app started empty and left the old file alone. A copy is in Files › On My iPhone › Kotoba › Backups, named \u{201C}unreadable\u{201D}. Restore a daily backup from that folder in Settings.")
        }
    }
}

extension View {
    func withRoutes() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .list(let id, let focus): WordListView(listID: id, focus: focus)
            case .session: SessionView()
            case .allWords: AllWordsView()
            case .listenTopics: ListenTopicsView()
            case .search: SearchView()
            case .episodeWords(let id): AllWordsView(episodeID: id)
            case .progress: ProgressPage()
            case .settings: SettingsView()
            }
        }
    }
}

/// Counts the time while a page with words is in front of him. A view of its own, so an answer doesn't draw the tabs again.
private struct StudyClock: View {
    @Environment(Router.self) private var router
    @Environment(ProgressStore.self) private var progress
    @Environment(StudyTime.self) private var study
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Color.clear
            .onChange(of: scenePhase == .active && router.showsWords, initial: true) { _, on in study.words(on) }
            .onChange(of: scenePhase) { _, phase in if phase != .active { study.flush() } }
            .onChange(of: StudyTime.Trace(progress)) { old, new in if new.isAnswer(after: old) { study.stillHere() } }
    }
}

/// The now-playing bar above the tab bar, on every tab. A tap opens the player.
struct MiniPlayer: View {
    @Environment(PodcastPlayer.self) private var player
    @Environment(Router.self) private var router

    var body: some View {
        HStack(spacing: 4) {
            Button {
                router.playerOpen = true
            } label: {
                HStack(spacing: 10) {
                    if let source = player.source {
                        SourcePicture(source: source, size: 32)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(player.source?.title ?? "").font(.rounded(14, .bold)).foregroundStyle(Theme.ink)
                        Text(player.line ?? "").font(.kana(12)).foregroundStyle(Theme.ink2)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the player")
            Button {
                player.toggle()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 19, weight: .bold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            Button {
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 16, weight: .bold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Next \(player.unit)")
        }
        .foregroundStyle(Theme.ink)
        .padding(.leading, 12)
        .padding(.trailing, 6)
    }
}
