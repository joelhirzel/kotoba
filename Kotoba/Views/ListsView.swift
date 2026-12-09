import SwiftUI

struct ListsView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                section("N5 words", detail: "\(content.n5Path.filter { progress.isStarted($0) }.count) of \(content.n5Path.count) started", lists: content.n5Lists)
                if !content.extraLists.isEmpty {
                    section("Extra words", detail: "your exports, in order", lists: content.extraLists)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .background(Theme.cream.ignoresSafeArea())
        .navigationTitle("Lists")
    }

    private func section(_ title: String, detail: String, lists: [WordList]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: title, detail: detail)
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(lists) { list in
                    NavigationLink(value: Route.list(list.id)) {
                        ListCard(list: list)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct ListIcon: View {
    let list: WordList
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: list.symbol)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(list.palette.deep)
            .frame(width: size, height: size)
            .background(Circle().fill(list.palette.tint))
            .accessibilityHidden(true)
    }
}

struct ListCard: View {
    @Environment(ProgressStore.self) private var progress
    let list: WordList

    var body: some View {
        let started = list.words.filter { progress.isStarted($0) }.count
        let due = list.words.filter { progress.isDue($0) }.count
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                ListIcon(list: list)
                Spacer()
                if due > 0 {
                    Text("\(due) due")
                        .font(.rounded(12, .bold))
                        .foregroundStyle(list.palette.deep)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(list.palette.tint))
                } else if started == list.words.count, started > 0 {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Theme.knew.opacity(0.8))
                        .accessibilityLabel("All started")
                }
            }
            Spacer(minLength: 2)
            Text(list.title)
                .font(.rounded(16, .bold))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Text(list.kana)
                .font(.kana(13))
                .foregroundStyle(list.palette.deep)
                .lineLimit(1)
            HStack(spacing: 8) {
                ThinBar(value: Double(started) / Double(max(list.words.count, 1)), color: list.palette.fill)
                Text("\(started)/\(list.words.count)")
                    .font(.rounded(12, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink3)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.line, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}
