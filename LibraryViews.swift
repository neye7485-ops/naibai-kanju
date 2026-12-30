import SwiftUI

struct FavoritesView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var searcher: SearchViewModel
    @State private var selected: Work?
    private let columns = [GridItem(.adaptive(minimum: 110), spacing: 12)]

    var body: some View {
        NavigationStack {
            Group {
                if store.favorites.isEmpty {
                    empty("还没有收藏\n在影片详情里点「收藏」就会出现在这里")
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(store.favorites) { w in
                                PosterCardView(work: w)
                                    .onTapGesture { selected = w }
                            }
                        }
                        .padding(12)
                    }
                }
            }
            .navigationTitle("我的收藏")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $selected) { w in
                DetailView(work: w).environmentObject(store).environmentObject(searcher)
            }
        }
    }

    private func empty(_ text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "star").font(.system(size: 38)).foregroundColor(.secondary)
            Text(text).multilineTextAlignment(.center).foregroundColor(.secondary)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct HistoryView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var searcher: SearchViewModel
    @State private var selected: HistoryItem?
    @State private var playing: PlayTarget?

    struct PlayTarget: Identifiable {
        let id = UUID()
        let item: HistoryItem
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.history.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "clock").font(.system(size: 38)).foregroundColor(.secondary)
                        Text("暂无观看记录").foregroundColor(.secondary)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(store.history) { h in
                            HStack(spacing: 10) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 6).fill(Color(red: 0.13, green: 0.18, blue: 0.26))
                                    Text(String(h.title.prefix(2))).font(.footnote.bold()).foregroundColor(.secondary)
                                }.frame(width: 42, height: 60)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(h.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    Text("\(h.epName) · \(h.lineLabel)").font(.caption).foregroundColor(.secondary).lineLimit(1)
                                    ProgressView(value: min(max(h.position, 0), max(h.duration, 1)), total: max(h.duration, 1))
                                        .tint(.accentColor)
                                    Text("看到 \(timeText(h.position)) / \(timeText(h.duration))").font(.caption2).foregroundColor(.secondary)
                                }
                                Spacer()
                                Button("继续") { playing = PlayTarget(item: h) }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { selected = h.work }
                        }
                        .onDelete { idx in
                            store.deleteHistory(at: idx)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("观看历史")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !store.history.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("清空", role: .destructive) { store.clearHistory() }
                    }
                }
            }
            .sheet(item: $selected) { w in
                DetailView(work: w).environmentObject(store).environmentObject(searcher)
            }
            .fullScreenCover(item: $playing) { t in
                let h = t.item
                PlayerView(work: h.work, lineIdx: h.lineIndex, epIdx: h.epIndex, start: h.position)
                    .environmentObject(store).environmentObject(searcher)
            }
        }
    }

    private func timeText(_ sec: Double) -> String {
        let s = Int(max(0, sec.isFinite ? sec : 0))
        let h = s / 3600, m = (s % 3600) / 60, r = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, r) : String(format: "%02d:%02d", m, r)
    }
}
