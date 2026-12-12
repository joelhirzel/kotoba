import SwiftUI

/// The garden: every started word as a plant on one hillside, a bed for each list (N5 lists in front,
/// the extra topic lists behind them) and a cherry tree for the kanji. A picture to look at, not a list.
/// Tapping a bed says which list it is.
struct GardenView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The list of the bed that was tapped.
    @State private var selected: String?
    @State private var opened = Date.now

    /// Nothing moves while the garden is out of sight, or when the phone is set to reduce motion.
    private var still: Bool {
        reduceMotion || scenePhase != .active || router.tab != .garden || !router.gardenPath.isEmpty
    }

    var body: some View {
        let garden = Garden(n5: content.n5Lists, more: content.moreLists, kanji: content.kanjiLists.first) { progress.topLevel($0) }
        ZStack(alignment: .topLeading) {
            GeometryReader { geo in
                let fit = GardenFit(geo.size)
                ZStack {
                    GardenSky()
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { frame in
                        GardenClouds(time: frame.date.timeIntervalSince(opened))
                    }
                    GardenGround(garden: garden)
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { frame in
                        GardenPlants(garden: garden, time: frame.date.timeIntervalSince(opened))
                    }
                    GardenMarkers(garden: garden, selected: selected)
                    Onigiri(size: 44 * fit.scale)
                        .position(fit.onScreen(Hillside.mascot))
                }
                .contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { tap in
                    let hit = pick(at: fit.onHill(tap.location), in: garden)
                    withAnimation(.snappy(duration: 0.25)) { selected = hit == selected ? nil : hit }
                })
            }
            .ignoresSafeArea()

            header(garden)
                .padding(.leading, 22)
                .padding(.top, 12)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Header

    @ViewBuilder
    private func header(_ garden: Garden) -> some View {
        if let pick = picked(garden) {
            Button {
                router.gardenPath.append(.list(pick.list.id))
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text([pick.list.emoji, pick.list.title].compactMap { $0 }.joined(separator: " "))
                            .font(.rounded(19, .heavy))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text("\(pick.planted) of \(pick.list.words.count) planted · \(pick.flowering) in flower")
                            .font(.rounded(13, .semibold))
                            .foregroundStyle(Theme.ink2)
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.ink3)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.92)))
                .shadow(color: Theme.ink.opacity(0.1), radius: 8, y: 2)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: 260, alignment: .leading)
            .padding(.top, 4)
            .accessibilityHint("Opens the list")
            .transition(.opacity)
        } else {
            VStack(alignment: .leading, spacing: 1) {
                Text("Garden")
                    .font(.rounded(32, .heavy))
                    .foregroundStyle(Theme.ink)
                Text(summary(garden))
                    .font(.rounded(14, .semibold))
                    .foregroundStyle(Theme.ink2)
            }
            .frame(maxWidth: 250, alignment: .leading)
            .accessibilityElement(children: .combine)
            .transition(.opacity)
        }
    }

    private func summary(_ garden: Garden) -> LocalizedStringKey {
        if garden.planted == 0 { return "Nothing planted yet. Your first swipe in a list plants a seed." }
        return "\(garden.planted) \(garden.planted == 1 ? "word" : "words") planted · \(garden.flowering) in flower"
    }

    // MARK: Tapping

    /// The list whose bed, or the kanji list whose tree, is at this place on the hillside.
    private func pick(at p: CGPoint, in garden: Garden) -> String? {
        let beds = garden.beds
        if let bed = beds.first(where: { $0.plot.outline().contains(p) }) { return bed.id }
        // A finger is wider than the grass between two beds.
        let near = StrokeStyle(lineWidth: 12, lineJoin: .round)
        if let bed = beds.first(where: { $0.plot.outline().strokedPath(near).contains(p) }) { return bed.id }
        if let kanji = garden.kanji, Hillside.treeArea.contains(p) { return kanji.id }
        return nil
    }

    private func picked(_ garden: Garden) -> (list: WordList, planted: Int, flowering: Int)? {
        guard let selected else { return nil }
        if let bed = garden.beds.first(where: { $0.id == selected }) { return (bed.list, bed.planted, bed.flowering) }
        if let kanji = garden.kanji, kanji.id == selected { return (kanji, garden.blossoms.count, garden.kanjiFlowering) }
        return nil
    }
}
