import SwiftUI

@main
struct KotobaApp: App {
    @State private var content: Content
    @State private var progress: ProgressStore
    @State private var session = Session()
    @State private var player: PodcastPlayer
    @State private var speaker: Speaker
    @State private var router = Router()

    init() {
        let content = Content()
        let progress = ProgressStore()
        progress.adopt(knownIDs: Set(content.wordsByID.keys), renamed: content.renamed)
        _content = State(initialValue: content)
        _progress = State(initialValue: progress)
        let player = PodcastPlayer()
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
                .environment(player)
                .environment(speaker)
                .environment(router)
                .preferredColorScheme(.light)
                .tint(Theme.ube)
        }
    }
}

enum AppTab: Hashable {
    case today, lists, garden, listen
}

enum Route: Hashable {
    /// A list, optionally scrolled to one of its groups.
    case list(String, focus: String? = nil)
    /// Today's words in chunks of ten, each gone through both ways until a pass has no miss.
    case session
    /// Words that aren't due yet, reviewed early.
    case reviewAhead
    /// Every word on one page, to filter, sort and practise.
    case allWords
    /// The same page with only the words of one listening episode.
    case episodeWords(String)
    case settings
}

@Observable
final class Router {
    var tab: AppTab = .today
    var todayPath: [Route] = []
    var listsPath: [Route] = []
    var gardenPath: [Route] = []
    var listenPath: [Route] = []

    func open(_ route: Route) {
        switch tab {
        case .lists: listsPath.append(route)
        case .garden: gardenPath.append(route)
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
            Tab("Garden", systemImage: "leaf.fill", value: AppTab.garden) {
                NavigationStack(path: $router.gardenPath) {
                    GardenView().withRoutes()
                }
            }
            Tab("Listen", systemImage: "headphones", value: AppTab.listen) {
                NavigationStack(path: $router.listenPath) {
                    ListenView().withRoutes()
                }
            }
        }
        .tabViewBottomAccessory(isEnabled: player.hasQueue && router.tab != .listen) {
            MiniPlayer()
        }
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
            case .reviewAhead: ReviewAheadView()
            case .allWords: AllWordsView()
            case .episodeWords(let id): AllWordsView(episodeID: id)
            case .settings: SettingsView()
            }
        }
    }
}

/// The now-playing bar above the tab bar.
struct MiniPlayer: View {
    @Environment(PodcastPlayer.self) private var player
    @Environment(Router.self) private var router

    var body: some View {
        HStack(spacing: 12) {
            Onigiri(size: 30, headphones: true, sleepy: player.mode == .sleep && player.isDrill)
            VStack(alignment: .leading, spacing: 0) {
                Text(player.line?.ja ?? "").font(.kana(15)).foregroundStyle(Theme.ink).lineLimit(1)
                Text(player.line?.en ?? "").font(.rounded(12)).foregroundStyle(Theme.ink2).lineLimit(1)
            }
            Spacer()
            Button {
                player.toggle()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 18, weight: .bold))
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            Button {
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 32, height: 36)
            }
            .accessibilityLabel(player.episode != nil ? "Next line" : (player.sentencesOnly ? "Next sentence" : "Next word"))
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 14)
        .contentShape(Rectangle())
        .onTapGesture { router.tab = .listen }
    }
}
