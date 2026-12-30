import Foundation
import Combine

@MainActor
final class SearchViewModel: ObservableObject {
    @Published var works: [Work] = []
    @Published var status: String = ""
    @Published var isSearching: Bool = false
    @Published var speeds: [String: Int] = SourceSpeedStore.load()

    private var task: Task<Void, Never>?

    func cancel() {
        task?.cancel()
        task = nil
        isSearching = false
        status = works.isEmpty ? "已停止搜索" : "已停止搜索 · 已保留先到的 \(works.count) 部"
    }

    func search(_ keyword: String, sources: [CmsSource]) {
        let kw = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !kw.isEmpty else { return }
        task?.cancel()
        works = []
        isSearching = true
        status = "正在并发搜索「\(kw)」…"
        let active = sources.filter { $0.enabled && !CmsSource.blockedKeys.contains($0.key) }
        let started = Date()

        task = Task { [weak self] in
            var collected: [RawItem] = []
            var ok = 0
            var fail = 0

            await withTaskGroup(of: (CmsSource, [[String: Any]], Int).self) { group in
                for s in active {
                    group.addTask { await Self.fetch(source: s, keyword: kw) }
                }
                for await (src, list, ms) in group {
                    if Task.isCancelled { break }
                    if ms > 0 {
                        SourceSpeedStore.record(key: src.key, ms: ms)
                    }
                    if list.isEmpty {
                        fail += 1
                    } else {
                        ok += 1
                        collected.append(contentsOf: list.map { RawItem(source: src, dict: $0) })
                        // 边搜边加载：每到一个源就重算合并结果并立刻刷新界面
                        let built = buildWorks(collected, keyword: kw)
                        self?.works = built
                        self?.speeds = SourceSpeedStore.load()
                        self?.status = "已找到 \(built.count) 部 · \(ok) 个源已响应，仍在等待较慢的源…"
                    }
                }
            }
            guard let self, !Task.isCancelled else { return }
            let final = buildWorks(collected, keyword: kw)
            self.works = final
            self.speeds = SourceSpeedStore.load()
            self.isSearching = false
            let sec = String(format: "%.1f", Date().timeIntervalSince(started))
            if final.isEmpty {
                self.status = fail > 0 ? "没有搜到结果（部分源超时），换个关键词试试" : "没有搜到结果，换个关键词试试"
            } else {
                self.status = "找到 \(final.count) 部 · \(ok)/\(active.count) 个源响应 · 耗时 \(sec)s" + (fail > 0 ? " · \(fail) 个源失败" : "")
            }
        }
    }

    nonisolated static func fetch(source: CmsSource, keyword: String) async -> (CmsSource, [[String: Any]], Int) {
        let t0 = Date()
        guard var comps = URLComponents(string: source.url) else { return (source, [], 0) }
        var q = comps.queryItems ?? []
        q.append(contentsOf: [
            URLQueryItem(name: "ac", value: "detail"),
            URLQueryItem(name: "wd", value: keyword),
            URLQueryItem(name: "pg", value: "1")
        ])
        comps.queryItems = q
        guard let url = comps.url else { return (source, [], 0) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            let ms = Int(Date().timeIntervalSince(t0) * 1000)
            var clean = data
            if let text = String(data: data, encoding: .utf8) {
                let trimmed = text.trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF} \r\n\t"))
                clean = Data(trimmed.utf8)
            }
            guard let obj = try JSONSerialization.jsonObject(with: clean) as? [String: Any],
                  let list = obj["list"] as? [[String: Any]] else { return (source, [], ms) }
            return (source, list, ms)
        } catch {
            return (source, [], 0)
        }
    }
}
