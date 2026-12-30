import SwiftUI

struct DetailView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var searcher: SearchViewModel
    @Environment(\.dismiss) private var dismiss

    let work: Work
    @State private var season: String = ""
    @State private var lineIdx: Int = -1
    @State private var playing: PlayTarget?

    struct PlayTarget: Identifiable {
        let id = UUID()
        let lineIdx: Int
        let epIdx: Int
        let start: Double
    }

    private var speeds: [String: Int] { searcher.speeds }

    /// 当前季/版本下的线路，按 画质 → 源响应速度 → 集数 排序（保留其在 work.lines 中的原始下标）
    private var orderedLineIndices: [Int] {
        let all = sortedLineIndices(work.lines, speeds: speeds)
        let filtered = all.filter { work.lines[$0].season == season }
        return filtered.isEmpty ? all : filtered
    }

    private var currentLine: Line? {
        guard lineIdx >= 0, lineIdx < work.lines.count else { return nil }
        return work.lines[lineIdx]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    actionRow
                    if work.seasons.count > 1 { seasonTabs }
                    linePicker
                    if let line = currentLine {
                        episodeGrid(line: line)
                    }
                }
                .padding(14)
            }
            .background(Color(red: 0.07, green: 0.09, blue: 0.13).ignoresSafeArea())
            .navigationTitle(work.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
            }
            .onAppear { setup() }
            .fullScreenCover(item: $playing) { target in
                PlayerView(work: work, lineIdx: target.lineIdx, epIdx: target.epIdx, start: target.start)
                    .environmentObject(store)
                    .environmentObject(searcher)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func setup() {
        if season.isEmpty { season = defaultSeason() }
        if lineIdx < 0 || lineIdx >= work.lines.count || work.lines[lineIdx].season != season {
            lineIdx = orderedLineIndices.first ?? 0
        }
    }

    private func defaultSeason() -> String {
        let tags = work.seasons
        if tags.count <= 1 { return tags.first ?? "" }
        func eps(_ t: String) -> Int { work.lines.filter { $0.season == t }.map(\.episodes.count).max() ?? 0 }
        return tags.sorted {
            if eps($0) != eps($1) { return eps($0) > eps($1) }
            return seasonSortKey($0) < seasonSortKey($1)
        }.first ?? ""
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Color(red: 0.13, green: 0.18, blue: 0.26))
                if let u = URL(string: work.poster), !work.poster.isEmpty {
                    AsyncImage(url: u) { phase in
                        if let img = phase.image { img.resizable().scaledToFill() }
                        else { Text(String(work.title.prefix(2))).font(.title.bold()).foregroundColor(.secondary) }
                    }
                }
            }
            .frame(width: 100, height: 140)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 5) {
                Text(work.title).font(.headline).lineLimit(2)
                Text(metaLine).font(.caption).foregroundColor(.secondary)
                if !work.director.isEmpty { Text("导演：" + work.director).font(.caption).foregroundColor(.secondary).lineLimit(1) }
                if !work.actors.isEmpty { Text("主演：" + work.actors).font(.caption).foregroundColor(.secondary).lineLimit(2) }
                Text(work.overview.isEmpty ? "暂无简介" : work.overview)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(4)
            }
        }
    }

    private var metaLine: String {
        [work.year, work.area, work.kind, work.remarks,
         work.score.isEmpty || work.score == "0" ? "" : "评分 \(work.score)"]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button {
                guard lineIdx >= 0, lineIdx < work.lines.count else { return }
                let start = resumePosition(lineIdx: lineIdx, epIdx: 0)
                playing = PlayTarget(lineIdx: lineIdx, epIdx: 0, start: start)
            } label: {
                Label("播放", systemImage: "play.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16).padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)

            Button {
                store.toggleFavorite(work)
            } label: {
                Label(store.isFavorite(work) ? "已收藏" : "收藏", systemImage: store.isFavorite(work) ? "star.fill" : "star")
                    .padding(.horizontal, 12).padding(.vertical, 8)
            }
            .buttonStyle(.bordered)
        }
    }

    private var seasonTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Text("季/版本").font(.caption).foregroundColor(.secondary)
                ForEach(work.seasons, id: \.self) { tg in
                    let on = tg == season
                    Button(tg.isEmpty ? "正片" : tg) {
                        season = tg
                        lineIdx = orderedLineIndices.first ?? 0
                    }
                    .font(.footnote.weight(on ? .semibold : .regular))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(on ? Color.accentColor : Color.white.opacity(0.08))
                    .foregroundColor(on ? .white : .primary)
                    .clipShape(Capsule())
                }
            }
        }
    }

    private var linePicker: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("播放线路（按 画质 → 源速度 → 集数 排序）")
                .font(.caption)
                .foregroundColor(.secondary)
            Menu {
                ForEach(orderedLineIndices, id: \.self) { i in
                    Button {
                        lineIdx = i
                    } label: {
                        Text(lineText(work.lines[i], speeds: speeds))
                    }
                }
            } label: {
                HStack {
                    Image(systemName: "slider.horizontal.3")
                    Text(currentLine.map { lineText($0, speeds: speeds) } ?? "请选择线路")
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
                .font(.subheadline)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(Color.white.opacity(0.07))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private func episodeGrid(line: Line) -> some View {
        let cols = [GridItem(.adaptive(minimum: 76), spacing: 8)]
        return VStack(alignment: .leading, spacing: 6) {
            Text("选集 · 共 \(line.episodes.count) 集")
                .font(.subheadline.weight(.semibold))
            LazyVGrid(columns: cols, spacing: 8) {
                ForEach(line.episodes) { ep in
                    Button {
                        let start = resumePosition(lineIdx: lineIdx, epIdx: ep.index)
                        playing = PlayTarget(lineIdx: lineIdx, epIdx: ep.index, start: start)
                    } label: {
                        Text(ep.name.count > 7 ? String(ep.name.prefix(6)) + "…" : ep.name)
                            .font(.caption)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Color.white.opacity(0.07))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func resumePosition(lineIdx: Int, epIdx: Int) -> Double {
        if let h = store.historyEntry(workKey: work.workKey, lineIdx: lineIdx, epIdx: epIdx),
           h.position > 5, h.position < max(h.duration - 10, 6) {
            return h.position
        }
        return 0
    }
}
