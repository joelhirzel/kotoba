import SwiftUI

struct ListsView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header
                allWords
                // Kanji are their own way through N5, next to the rounds: first, so they are easy to reach.
                if !content.kanjiLists.isEmpty {
                    let ids = content.kanjiLists.flatMap(\.words)
                    section("Kanji", detail: "\(ids.filter { progress.isStarted($0) }.count) of \(ids.count) started", lists: content.kanjiLists)
                }
                RoundsCard()
                section("N5 topics", detail: "\(content.n5Path.filter { progress.isStarted($0) }.count) of \(content.n5Path.count) N5 words started", lists: content.n5Lists)
                if !content.moreLists.isEmpty {
                    section("More topics", detail: "words of your own", lists: content.moreLists)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .background(Theme.cream)
        // The title is in the header. This one names the back button of a list.
        .navigationTitle("Lists")
        .toolbar(.hidden, for: .navigationBar)
    }

    /// The title on the same sky as Today, kept quiet: no sun, a smaller mascot.
    private var header: some View {
        // Read again when the app comes back, so the sky follows the time of day.
        _ = progress.clock
        return HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Lists")
                    .font(.rounded(30, .heavy))
                    .foregroundStyle(Theme.ink)
                Text("リスト")
                    .font(.kana(15))
                    .foregroundStyle(Theme.ink2)
            }
            Spacer()
            Onigiri(size: 60)
                .rotationEffect(.degrees(-4))
                .padding(.bottom, 6)
        }
        .padding(.top, 12)
        .padding(.bottom, Sky.ground)
        .background {
            Sky(part: .now, quiet: true)
                .padding(.horizontal, -20)
                .padding(.top, -Sky.rise)
        }
        .padding(.bottom, -4)
    }

    /// The way to every word on one page, with how many are hard right now.
    private var allWords: some View {
        let hard = progress.records.values.filter(\.isHard).count
        return NavigationLink(value: Route.allWords) {
            HStack(spacing: 14) {
                Text("🗂️")
                    .font(.system(size: 26))
                    .frame(width: 48, height: 48)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.lavender.tint))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("All words").font(.rounded(17, .bold)).foregroundStyle(Theme.ink)
                    Text(hard == 0 ? "Sort, filter and practise" : "Sort, filter and practise · \(hard) hard")
                        .font(.rounded(14, .medium))
                        .foregroundStyle(Theme.ink2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink3)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func section(_ title: String, detail: String, lists: [WordList]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: title, detail: detail)
            ListGrid(lists: lists)
        }
    }
}

/// Two cards per row, each row as tall as its tallest card. A single list gets the whole width.
struct ListGrid: View {
    let lists: [WordList]

    var body: some View {
        if lists.count == 1 {
            cell(lists[0])
        } else {
            grid
        }
    }

    private var grid: some View {
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            ForEach(Array(stride(from: 0, to: lists.count, by: 2)), id: \.self) { i in
                GridRow {
                    cell(lists[i])
                    if i + 1 < lists.count {
                        cell(lists[i + 1])
                    } else {
                        Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    }
                }
            }
        }
    }

    private func cell(_ list: WordList) -> some View {
        NavigationLink(value: Route.list(list.id)) {
            ListCard(list: list)
        }
        .buttonStyle(.plain)
    }
}

/// The list's picture on a soft tile.
struct ListIcon: View {
    let list: WordList
    var size: CGFloat = 44

    var body: some View {
        ListPicture(list: list, size: size * 0.58)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous).fill(list.palette.tint))
            .accessibilityHidden(true)
    }
}

/// The colourful picture of a list. Falls back to its symbol.
struct ListPicture: View {
    let list: WordList
    var size: CGFloat = 40

    var body: some View {
        if let emoji = list.emoji {
            Text(emoji).font(.system(size: size))
        } else {
            Image(systemName: list.symbol)
                .font(.system(size: size * 0.8, weight: .semibold))
                .foregroundStyle(list.palette.deep)
        }
    }
}

extension Content {
    /// How far a list is, round by round, and then the words beyond N5.
    func stageParts(_ list: WordList, progress: ProgressStore) -> [StageBar.Part] {
        var order: [Int?] = []
        var ids: [Int?: [String]] = [:]
        for group in groups[list.id] ?? [] {
            if ids[group.stage] == nil { order.append(group.stage) }
            ids[group.stage, default: []] += group.ids
        }
        return order.map { stage in
            let all = ids[stage] ?? []
            return StageBar.Part(done: all.filter { progress.isStarted($0) }.count, total: all.count)
        }
    }
}

struct ListCard: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    let list: WordList

    var body: some View {
        let pal = list.palette
        let started = list.words.filter { progress.isStarted($0) }.count
        let due = list.words.filter { progress.isDue($0) }.count
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                if due > 0 {
                    HStack(spacing: 5) {
                        Circle().fill(pal.fill).frame(width: 7, height: 7)
                        Text("\(due) due")
                    }
                    .font(.rounded(12, .heavy))
                    .foregroundStyle(pal.deep)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(Capsule().fill(.white))
                } else if started == list.words.count, started > 0 {
                    Label("All started", systemImage: "checkmark")
                        .font(.rounded(12, .heavy))
                        .foregroundStyle(pal.deep)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Capsule().fill(.white))
                }
                Spacer(minLength: 0)
                ListPicture(list: list, size: 40)
                    .rotationEffect(.degrees(6))
                    .shadow(color: pal.deep.opacity(0.18), radius: 5, y: 3)
                    .accessibilityHidden(true)
            }
            .frame(height: 48, alignment: .top)
            Spacer(minLength: 6)
            Text(list.title)
                .font(.rounded(16, .heavy))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Text(list.kana)
                .font(.kana(13))
                .foregroundStyle(pal.deep)
                .lineLimit(1)
                .padding(.top, 2)
            HStack(spacing: 8) {
                StageBar(parts: content.stageParts(list, progress: progress), color: pal.fill, track: .white.opacity(0.9))
                Text("\(started)/\(list.words.count)")
                    .font(.rounded(12, .bold))
                    .monospacedDigit()
                    .foregroundStyle(pal.deep.opacity(0.75))
            }
            .padding(.top, 9)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 136, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(pal.tint))
        .accessibilityElement(children: .combine)
    }
}

/// The three rounds through N5 and how far each one is.
struct RoundsCard: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress

    static let pictures = [1: "🌱", 2: "🌿", 3: "🌸"]

    var body: some View {
        let current = content.path.first { $0.ids.contains { !progress.isStarted($0) } }?.stage
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Stage.all, id: \.self) { stage in
                let ids = content.path.filter { $0.stage == stage }.flatMap(\.ids)
                let started = ids.filter { progress.isStarted($0) }.count
                HStack(spacing: 10) {
                    Text(Self.pictures[stage] ?? "").font(.system(size: 20))
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(Stage.title(stage))
                                .font(.rounded(15, stage == current ? .heavy : .semibold))
                                .foregroundStyle(stage == current ? Theme.ink : Theme.ink2)
                            Spacer()
                            Text("\(started)/\(ids.count)")
                                .font(.rounded(13, .bold))
                                .monospacedDigit()
                                .foregroundStyle(Theme.ink2)
                        }
                        ThinBar(value: Double(started) / Double(max(ids.count, 1)), color: stage == current ? Theme.ube : Theme.ube.opacity(0.45))
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Text("Every list starts with its most useful words. Round 1 goes through all lists once, then round 2 starts again at the top.")
                .font(.rounded(13, .medium))
                .foregroundStyle(Theme.ink3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }
}
