import Foundation
import Combine

@MainActor
final class AppStore: ObservableObject {
    @Published var favorites: [Work] = []
    @Published var history: [HistoryItem] = []
    @Published var sources: [CmsSource] = CmsSource.defaults
    @Published var speed: Double = 1.0

    private let defaults = UserDefaults.standard

    init() {
        let sp = defaults.double(forKey: "player_speed")
        if sp >= 0.5 && sp <= 3.0 { speed = sp }
        load()
    }

    private func load() {
        if let d = defaults.data(forKey: "favorites"), let v = try? JSONDecoder().decode([Work].self, from: d) { favorites = v }
        if let d = defaults.data(forKey: "history"), let v = try? JSONDecoder().decode([HistoryItem].self, from: d) { history = v }
        if let d = defaults.data(forKey: "sources"), let v = try? JSONDecoder().decode([CmsSource].self, from: d), !v.isEmpty {
            sources = v
        } else {
            saveSources()
        }
    }

    private func saveFavorites() { if let d = try? JSONEncoder().encode(favorites) { defaults.set(d, forKey: "favorites") } }
    private func saveHistory() { if let d = try? JSONEncoder().encode(history) { defaults.set(d, forKey: "history") } }
    private func saveSources() { if let d = try? JSONEncoder().encode(sources) { defaults.set(d, forKey: "sources") } }

    func isFavorite(_ work: Work) -> Bool { favorites.contains { $0.workKey == work.workKey } }

    func toggleFavorite(_ work: Work) {
        if let i = favorites.firstIndex(where: { $0.workKey == work.workKey }) {
            favorites.remove(at: i)
        } else {
            favorites.insert(work, at: 0)
        }
        saveFavorites()
    }

    func upsertHistory(work: Work, lineIdx: Int, epIdx: Int, lineLabel: String, epName: String, position: Double, duration: Double) {
        let id = "\(work.workKey)|\(lineIdx)|\(epIdx)"
        var item = HistoryItem(id: id, workKey: work.workKey, title: work.title, poster: work.poster,
                               lineLabel: lineLabel, epName: epName, work: work, lineIndex: lineIdx, epIndex: epIdx,
                               position: position, duration: duration, updatedAt: Date().timeIntervalSince1970)
        item.position = position
        history.removeAll { $0.id == id }
        history.insert(item, at: 0)
        if history.count > 100 { history = Array(history.prefix(100)) }
        saveHistory()
    }

    func historyEntry(workKey: String, lineIdx: Int, epIdx: Int) -> HistoryItem? {
        let id = "\(workKey)|\(lineIdx)|\(epIdx)"
        return history.first { $0.id == id }
    }

    func clearHistory() { history = []; saveHistory() }

    func deleteHistory(at offsets: IndexSet) {
        history.remove(atOffsets: offsets)
        saveHistory()
    }

    func updateSource(_ s: CmsSource) {
        guard let i = sources.firstIndex(where: { $0.key == s.key }) else { return }
        sources[i] = s
        saveSources()
    }

    func setSpeed(_ v: Double) {
        speed = v
        defaults.set(v, forKey: "player_speed")
    }

    func addSource(name: String, url: String) {
        let key = "custom\(sources.count + 1)"
        sources.append(CmsSource(key: key, name: name.isEmpty ? key : name, url: url, enabled: true, priority: sources.count))
        saveSources()
    }

    func removeSources(at offsets: IndexSet) {
        sources.remove(atOffsets: offsets)
        saveSources()
    }
}
