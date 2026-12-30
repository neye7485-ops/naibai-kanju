import SwiftUI

struct SourcesView: View {
    @EnvironmentObject var store: AppStore
    @State private var newName = ""
    @State private var newURL = ""
    @State private var testing = false
    @State private var testResult: [String: String] = [:]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("源名称", text: $newName).textFieldStyle(.roundedBorder)
                        TextField("采集接口 https://…/api.php/provide/vod", text: $newURL)
                            .textFieldStyle(.roundedBorder)
                            .keyboardType(.URL)
                            .autocapitalization(.none)
                    }
                    Button("添加源") {
                        let u = newURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard u.hasPrefix("http") else { return }
                        store.addSource(name: newName.trimmingCharacters(in: .whitespaces), url: u)
                        newName = ""; newURL = ""
                    }
                } header: {
                    Text("添加采集源")
                }

                Section {
                    ForEach($store.sources) { $s in
                        HStack(spacing: 10) {
                            Toggle("", isOn: $s.enabled).labelsHidden()
                                .onChange(of: s.enabled) { _ in store.updateSource(s) }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.name).font(.subheadline.weight(.semibold))
                                Text(s.url).font(.caption2).foregroundColor(.secondary).lineLimit(1)
                                if let r = testResult[s.key] {
                                    Text(r).font(.caption2).foregroundColor(.green)
                                }
                            }
                        }
                    }
                    .onDelete { store.removeSources(at: $0) }
                } header: {
                    Text("已配置 \(store.sources.count) 个源 · 已启用 \(store.sources.filter { $0.enabled }.count) 个")
                } footer: {
                    Text("勾选启用；同一影片会在多个源之间自动合并线路，源越多越不容易失效。")
                }

                Section {
                    Button(testing ? "测速中…" : "测速全部启用源") { testAll() }
                        .disabled(testing)
                }
            }
            .navigationTitle("片源管理")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func testAll() {
        testing = true
        testResult = [:]
        let list = store.sources.filter { $0.enabled }
        Task {
            await withTaskGroup(of: (String, String).self) { group in
                for s in list {
                    group.addTask { await Self.testOne(s) }
                }
                for await (k, msg) in group {
                    await MainActor.run { testResult[k] = msg }
                }
            }
            await MainActor.run { testing = false }
        }
    }

    nonisolated static func testOne(_ s: CmsSource) async -> (String, String) {
        let (_, list, ms) = await SearchViewModel.fetch(source: s, keyword: "庆余年")
        if ms > 0 && !list.isEmpty {
            SourceSpeedStore.record(key: s.key, ms: ms)
            return (s.key, "✓ \(ms)ms · \(list.count)条")
        }
        return (s.key, "✗ 超时/失败")
    }
}
