import SwiftUI

@main
struct KotobaApp: App {
    @State private var content: Content
    @State private var progress: ProgressStore
    @State private var player = PodcastPlayer()
    @State private var speaker = Speaker()
    @State private var router = Router()

    init() {
        let content = Content()
        let progress = ProgressStore()
        progress.adopt(knownIDs: Set(content.wordsByID.keys), renamed: content.renamed)
        _content = State(initialValue: content)
        _progress = State(initialValue: progress)
        Voices.preload()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(content)
                .environment(progress)
                .environment(player)
                .environment(speaker)
                .environment(router)
                .preferredColorScheme(.light)
                .tint(Theme.ube)
        }
    }
}

enum AppTab: Hashable {
    case today, lists, listen
}

enum Route: Hashable {
    case list(String)
    case todayReview
    case settings
}

@Observable
final class Router {
    var tab: AppTab = .today
    var todayPath: [Route] = []
    var listsPath: [Route] = []

    func open(_ route: Route) {
        switch tab {
        case .lists: listsPath.append(route)
        default:
            tab = .today
            todayPath.append(route)
        }
    }
}

struct RootView: View {
    @Environment(Router.self) private var router
    @Environment(PodcastPlayer.self) private var player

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
                NavigationStack {
                    ListenView()
                }
            }
        }
        .tabViewBottomAccessory(isEnabled: player.hasQueue && router.tab != .listen) {
            MiniPlayer()
        }
    }
}

extension View {
    func withRoutes() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .list(let id): WordListView(listID: id)
            case .todayReview: TodayReviewView()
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
            Onigiri(size: 30, headphones: true, sleepy: player.mode == .sleep)
            VStack(alignment: .leading, spacing: 0) {
                Text(player.current?.kana ?? "").font(.kana(15)).foregroundStyle(Theme.ink)
                Text(player.current?.en ?? "").font(.rounded(12)).foregroundStyle(Theme.ink2).lineLimit(1)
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
            .accessibilityLabel("Next word")
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 14)
        .contentShape(Rectangle())
        .onTapGesture { router.tab = .listen }
    }
}
