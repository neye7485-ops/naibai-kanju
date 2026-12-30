import SwiftUI

struct RootView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var searcher: SearchViewModel

    var body: some View {
        TabView {
            SearchView()
                .tabItem { Label("搜索", systemImage: "magnifyingglass") }
            FavoritesView()
                .tabItem { Label("收藏", systemImage: "star.fill") }
            HistoryView()
                .tabItem { Label("历史", systemImage: "clock.arrow.circlepath") }
            SourcesView()
                .tabItem { Label("片源", systemImage: "antenna.radiowaves.left.and.right") }
        }
    }
}

struct SearchView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var searcher: SearchViewModel
    @State private var keyword = ""
    @State private var selected: Work?

    private let columns = [GridItem(.adaptive(minimum: 110), spacing: 12)]

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    TextField("输入片名，如：庆余年", text: $keyword)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.search)
                        .onSubmit { start() }
                    if searcher.isSearching {
                        Button("停止") { searcher.cancel() }
                            .buttonStyle(.bordered)
                    } else {
                        Button("搜索") { start() }
                            .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)

                if !searcher.status.isEmpty {
                    Text(searcher.status)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                }

                if searcher.works.isEmpty {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "film.stack")
                            .font(.system(size: 40))
                            .foregroundColor(.secondary)
                        Text(searcher.isSearching ? "正在搜索，结果会边到边显示…" : "输入片名搜剧\n同剧不同季/版本会自动聚合成一张卡")
                            .multilineTextAlignment(.center)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(searcher.works) { w in
                                PosterCardView(work: w)
                                    .onTapGesture { selected = w }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 16)
                    }
                }
            }
            .navigationTitle("念白看剧")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $selected) { w in
                DetailView(work: w)
                    .environmentObject(store)
                    .environmentObject(searcher)
            }
        }
    }

    private func start() {
        searcher.search(keyword, sources: store.sources)
    }
}

struct PosterCardView: View {
    let work: Work

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(red: 0.13, green: 0.18, blue: 0.26))
                if let u = URL(string: work.poster), !work.poster.isEmpty {
                    AsyncImage(url: u) { phase in
                        if let img = phase.image {
                            img.resizable().scaledToFill()
                        } else {
                            Text(String(work.title.prefix(2)))
                                .font(.title2.bold())
                                .foregroundColor(.secondary)
                        }
                    }
                } else {
                    Text(String(work.title.prefix(2)))
                        .font(.title2.bold())
                        .foregroundColor(.secondary)
                }
            }
            .frame(width: 110, height: 154)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Text(work.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .frame(height: 36, alignment: .topLeading)

            Text(cardMeta)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
        .frame(width: 110, alignment: .leading)
    }

    private var cardMeta: String {
        let year = work.year.isEmpty ? "—" : work.year
        let seasons = Set(work.lines.map(\.season).filter { !$0.isEmpty })
        if seasons.count > 1 {
            return "\(year) · \(seasons.count)季/版 · \(work.sourceCount)源"
        }
        let kind = work.kind.isEmpty ? "未知" : String(work.kind.prefix(5))
        return "\(year) · \(kind) · \(work.sourceCount)源"
    }
}
