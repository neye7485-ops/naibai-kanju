import Foundation

struct CmsSource: Codable, Identifiable, Hashable {
    var key: String
    var name: String
    var url: String
    var enabled: Bool = true
    var priority: Int = 100

    var id: String { key }

    static let defaults: [CmsSource] = [
        .init(key: "guangsu", name: "光速资源", url: "https://api.guangsuapi.com/api.php/provide/vod", priority: 0),
        .init(key: "hongniu3", name: "红牛资源③", url: "https://www.hongniuzy3.com/api.php/provide/vod", priority: 1),
        .init(key: "itv09", name: "ITV09资源", url: "https://dd.jzcbed.xyz/api.php/provide/vod", priority: 2),
        .init(key: "ffzy", name: "非凡资源", url: "https://api.ffzyapi.com/api.php/provide/vod", priority: 3),
        .init(key: "juliang", name: "巨量资源", url: "https://api.juliang.live/api/provide/vod", priority: 4),
        .init(key: "zuida", name: "最大资源", url: "https://api.zuidapi.com/api.php/provide/vod", priority: 5),
        .init(key: "bdzy", name: "百度资源", url: "https://api.apibdzy.com/api.php/provide/vod", priority: 6),
        .init(key: "huya", name: "虎牙资源", url: "https://www.huyaapi.com/api.php/provide/vod", priority: 7)
    ]

    /// 排除成人/擦边源
    static let blockedKeys: Set<String> = ["dadi", "dadi2", "madou", "ckzy", "hsck", "slapibf", "souavzy", "heiliaoz", "maozy"]
}

struct Episode: Codable, Hashable, Identifiable {
    var index: Int
    var name: String
    var url: String
    var id: Int { index }
}

struct Line: Codable, Hashable, Identifiable {
    var sourceKey: String
    var sourceName: String
    var playFrom: String
    var season: String = ""
    var episodes: [Episode]
    var isM3u8: Bool
    var priority: Int

    var id: String { "\(sourceKey)|\(playFrom)|\(season)" }
    var label: String {
        let base = playFrom.isEmpty ? sourceName : "\(sourceName)·\(playFrom)"
        return season.isEmpty ? base : "\(season) · \(base)"
    }
}

struct Work: Codable, Hashable, Identifiable {
    var workKey: String
    var title: String
    var year: String = ""
    var area: String = ""
    var kind: String = ""
    var remarks: String = ""
    var score: String = ""
    var actors: String = ""
    var director: String = ""
    var overview: String = ""
    var poster: String = ""
    var lines: [Line] = []

    var id: String { workKey }
    var sourceCount: Int { Set(lines.map(\.sourceKey)).count }
    var seasons: [String] {
        var out: [String] = []
        for l in lines where !out.contains(l.season) { out.append(l.season) }
        return out.sorted { seasonSortKey($0) < seasonSortKey($1) }
    }
}

struct HistoryItem: Codable, Identifiable, Hashable {
    var id: String
    var workKey: String
    var title: String
    var poster: String
    var lineLabel: String
    var epName: String
    var work: Work
    var lineIndex: Int
    var epIndex: Int
    var position: Double
    var duration: Double
    var updatedAt: Double
}

struct SourceSpeedStore {
    static func load() -> [String: Int] {
        (UserDefaults.standard.dictionary(forKey: "source_speed") as? [String: Int]) ?? [:]
    }
    static func record(key: String, ms: Int) {
        guard ms > 0, ms < 600_000 else { return }
        var d = load()
        if let old = d[key] { d[key] = Int(Double(old) * 0.4 + Double(ms) * 0.6) } else { d[key] = ms }
        UserDefaults.standard.set(d, forKey: "source_speed")
    }
}

// MARK: - 聚合：片名解析 / 同剧系列合并 / 线路排序（与桌面版 v1.2 规则一致）

private let cnNum: [Character: Int] = ["零": 0, "一": 1, "二": 2, "两": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9, "十": 10]
private let variantWords = ["导演剪辑版", "特别版", "特别篇", "番外篇", "番外", "花絮", "彩蛋", "电影版", "剧场版", "精编版", "合集", "特辑", "纯享版", "速看版", "幕后"]
private let variantOrder: [String: Int] = ["番外": 1, "番外篇": 1, "特别篇": 2, "特别版": 3, "花絮": 4, "彩蛋": 5, "幕后": 6, "特辑": 7, "纯享版": 8, "速看版": 9, "精编版": 10, "合集": 11, "导演剪辑版": 12, "电影版": 13, "剧场版": 14]
private let punctChars = CharacterSet(charactersIn: " \u{3000}·・.。,，!！?？:：;；'\"“”‘’()（）[]【】《》<>-_—/\\|~`\n\r\t")

func cnToInt(_ s: String) -> Int? {
    if let n = Int(s) { return n }
    if s == "十" { return 10 }
    if s.hasPrefix("十") { let r = String(s.dropFirst()); return 10 + (r.first.flatMap { cnNum[$0] } ?? 0) }
    if s.contains("十") {
        let parts = s.split(separator: "十", maxSplits: 1).map(String.init)
        let a = parts.first?.first.flatMap { cnNum[$0] } ?? 0
        let b = parts.count > 1 ? (parts[1].first.flatMap { cnNum[$0] } ?? 0) : 0
        return a * 10 + b
    }
    if s.count == 1, let c = s.first { return cnNum[c] }
    return nil
}

func parseTitle(_ raw: String) -> (base: String, season: Int, variant: String) {
    var t = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    var season = 0
    if let r = t.range(of: #"第\s*([0-9]+|[一二三四五六七八九十两]+)\s*季"#, options: .regularExpression) {
        let m = String(t[r])
        let cs = m.replacingOccurrences(of: "第", with: "").replacingOccurrences(of: "季", with: "")
            .trimmingCharacters(in: .whitespaces)
        season = cnToInt(cs) ?? 0
        t.removeSubrange(r)
    } else if let r = t.range(of: #"\bseason\s*(\d+)\b|\bs(\d{1,2})\b"#, options: [.regularExpression, .caseInsensitive]) {
        let digits = String(t[r]).filter { $0.isNumber }
        season = Int(digits) ?? 0
        t.removeSubrange(r)
    }
    var variant = ""
    for w in variantWords where t.contains(w) {
        variant = w
        t = t.replacingOccurrences(of: w, with: " ")
        break
    }
    for d in ["粤语", "国语", "普通话", "英语", "日语", "韩语", "台语", "闽南语", "四川话", "东北话"] {
        t = t.replacingOccurrences(of: d, with: "")
    }
    for q in ["1080p", "超清", "高清", "蓝光", "4k", "hd", "bd", "修复版", "完整版", "未删减版"] {
        t = t.replacingOccurrences(of: q, with: "", options: .caseInsensitive)
    }
    t = String(t.unicodeScalars.filter { !punctChars.contains($0) })
    return (t, season, variant)
}

func seasonSortKey(_ tag: String) -> Int {
    if tag.isEmpty { return 0 }
    if tag.hasPrefix("第"), tag.hasSuffix("季") {
        let n = tag.dropFirst().dropLast()
        return 100 + (Int(n) ?? 99)
    }
    return 1000 + (variantOrder[tag] ?? 50)
}

func lineQuality(_ l: Line) -> String { l.isM3u8 ? "高清" : "网页源" }

func lineSpeed(_ l: Line, speeds: [String: Int]) -> Int? {
    guard let v = speeds[l.sourceKey], v > 0 else { return nil }
    return v
}

func sortedLineIndices(_ lines: [Line], speeds: [String: Int]) -> [Int] {
    lines.enumerated().sorted { a, b in
        let la = a.element, lb = b.element
        if la.isM3u8 != lb.isM3u8 { return la.isM3u8 }
        let sa = lineSpeed(la, speeds: speeds) ?? 999_999
        let sb = lineSpeed(lb, speeds: speeds) ?? 999_999
        if sa != sb { return sa < sb }
        if la.episodes.count != lb.episodes.count { return la.episodes.count > lb.episodes.count }
        return la.priority < lb.priority
    }.map(\.offset)
}

func lineText(_ l: Line, speeds: [String: Int], withSeason: Bool = false) -> String {
    var parts: [String] = []
    if let ms = lineSpeed(l, speeds: speeds) { parts.append(ms >= 100 ? String(format: "%.1f", Double(ms) / 1000) + "s" : "\(ms)ms") }
    parts.append(lineQuality(l))
    parts.append("\(l.episodes.count)集")
    if withSeason && !l.season.isEmpty { parts.append(l.season) }
    parts.append(l.label.components(separatedBy: " · ").last ?? l.sourceName)
    return parts.joined(separator: " · ")
}

func md5Key(_ s: String) -> String {
    // 用 FNV-1a 稳定生成标识，不依赖 CommonCrypto
    var h: UInt64 = 1469598103934665603
    for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
    return "nb_" + String(h, radix: 16)
}

struct RawItem {
    let source: CmsSource
    let dict: [String: Any]
}

func cleanStr(_ v: Any?) -> String {
    guard let v else { return "" }
    if let s = v as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
    if let n = v as? NSNumber { return n.stringValue }
    return ""
}

func makeLines(source: CmsSource, dict: [String: Any]) -> [Line] {
    let froms = cleanStr(dict["vod_play_from"]).components(separatedBy: "$$$")
    let groups = cleanStr(dict["vod_play_url"]).components(separatedBy: "$$$")
    var out: [Line] = []
    for (gi, group) in groups.enumerated() where !group.isEmpty {
        let pf = gi < froms.count ? froms[gi].trimmingCharacters(in: .whitespaces) : ""
        var eps: [Episode] = []
        for seg in group.components(separatedBy: "#") {
            let s = seg.trimmingCharacters(in: .whitespacesAndNewlines)
            if s.isEmpty { continue }
            let parts = s.split(separator: "$", maxSplits: 1).map(String.init)
            let name = parts.count > 1 ? parts[0].trimmingCharacters(in: .whitespaces) : "第\(eps.count + 1)集"
            var url = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : parts[0]
            if url.hasPrefix("//") { url = "https:" + url }
            if !url.lowercased().contains(".m3u8") {
                if let r = url.range(of: "/play/"), !url.hasSuffix(".html") { url = url + "/index.m3u8" }
            }
            guard url.hasPrefix("http") else { continue }
            eps.append(Episode(index: eps.count, name: name.isEmpty ? "第\(eps.count + 1)集" : name, url: url))
        }
        guard !eps.isEmpty else { continue }
        let isM = eps.contains { $0.url.lowercased().contains(".m3u8") }
        out.append(Line(sourceKey: source.key, sourceName: source.name, playFrom: pf, season: "",
                        episodes: eps, isM3u8: isM, priority: source.priority * 10 + gi))
    }
    return out
}

func buildWorks(_ items: [RawItem], keyword: String = "") -> [Work] {
    struct Entry {
        let source: CmsSource; let dict: [String: Any]; let title: String
        var base: String; var season: Int; var variant: String
    }
    var entries: [Entry] = []
    var strictBases = Set<String>()
    for it in items {
        let title = cleanStr(it.dict["vod_name"])
        if title.isEmpty { continue }
        let p = parseTitle(title)
        if p.base.isEmpty { continue }
        entries.append(Entry(source: it.source, dict: it.dict, title: title, base: p.base, season: p.season, variant: p.variant))
        strictBases.insert(p.base)
    }
    let seasonedBases = Set(entries.filter { $0.season > 0 }.map(\.base))
    // 数字季：庆余年1 仅当同批存在“庆余年 第N季”才并入
    for i in entries.indices where entries[i].season == 0 && entries[i].variant.isEmpty {
        let b = entries[i].base
        if let cand = b.range(of: #"(\d{1,2})$"#, options: .regularExpression) {
            let numStr = String(b[cand])
            let st = String(b[..<cand.lowerBound])
            if let num = Int(numStr), (1...20).contains(num), strictBases.contains(st), seasonedBases.contains(st) {
                entries[i].base = st; entries[i].season = num
            }
        }
    }
    var groups: [String: [Entry]] = [:]
    for e in entries { groups[e.base, default: []].append(e) }

    var works: [Work] = []
    for (base, es) in groups {
        let hasSeason = es.contains { $0.season > 0 }
        func tag(_ e: Entry) -> String {
            if !e.variant.isEmpty { return e.variant }
            if e.season > 0 { return "第\(e.season)季" }
            return hasSeason ? "第1季" : ""
        }
        var map: [String: Line] = [:]
        for e in es {
            let tg = tag(e)
            for var ln in makeLines(source: e.source, dict: e.dict) where !ln.episodes.isEmpty {
                ln.season = tg
                let k = "\(ln.sourceKey)|\(ln.playFrom)|\(tg)"
                if let old = map[k], old.episodes.count >= ln.episodes.count { continue }
                map[k] = ln
            }
        }
        var lines = Array(map.values)
        // 没有可播线路的条目（0源）不出卡片
        if lines.isEmpty { continue }
        lines.sort {
            let ka = seasonSortKey($0.season), kb = seasonSortKey($1.season)
            if ka != kb { return ka < kb }
            if $0.isM3u8 != $1.isM3u8 { return $0.isM3u8 }
            if $0.episodes.count != $1.episodes.count { return $0.episodes.count > $1.episodes.count }
            return $0.priority < $1.priority
        }
        var tags: [String] = []
        for l in lines where !tags.contains(l.season) { tags.append(l.season) }
        tags.sort { seasonSortKey($0) < seasonSortKey($1) }
        func tagEps(_ t: String) -> Int { lines.filter { $0.season == t }.map(\.episodes.count).max() ?? 0 }
        let mainTag = tags.sorted {
            let a = tagEps($0), b = tagEps($1)
            if a != b { return a > b }
            return seasonSortKey($0) < seasonSortKey($1)
        }.first ?? ""
        var main = es.filter { tag($0) == mainTag }
        if main.isEmpty { main = es }
        let sortedMain = main.sorted {
            cleanStr($0.dict["vod_play_url"]).count > cleanStr($1.dict["vod_play_url"]).count
        }
        let rep = sortedMain.first?.dict ?? [:]
        let years = main.map { cleanStr($0.dict["vod_year"]) }.filter { Int($0) != nil }
        let year = years.max { a, b in years.filter { $0 == a }.count < years.filter { $0 == b }.count } ?? ""
        let title = main.map(\.title).sorted { $0.count < $1.count }.first ?? base
        let poster = sortedMain.map { cleanStr($0.dict["vod_pic"]) }.first { !$0.isEmpty } ?? ""
        var overview = sortedMain.map { cleanStr($0.dict["vod_content"]).isEmpty ? cleanStr($0.dict["vod_blurb"]) : cleanStr($0.dict["vod_content"]) }.first { !$0.isEmpty } ?? ""
        if overview.count > 220 { overview = String(overview.prefix(220)) + "…" }
        works.append(Work(workKey: md5Key(base), title: title, year: year,
                          area: cleanStr(rep["vod_area"]), kind: cleanStr(rep["type_name"]).isEmpty ? cleanStr(rep["vod_class"]) : cleanStr(rep["type_name"]),
                          remarks: cleanStr(rep["vod_remarks"]), score: cleanStr(rep["vod_score"]),
                          actors: cleanStr(rep["vod_actor"]), director: cleanStr(rep["vod_director"]),
                          overview: overview, poster: poster, lines: lines))
    }
    let kwBase = parseTitle(keyword).base
    func rel(_ w: Work) -> Int {
        let t = parseTitle(w.title).base
        if kwBase.isEmpty { return 3 }
        if t == kwBase { return 0 }
        if t.hasPrefix(kwBase) || kwBase.contains(t) || t.contains(kwBase) { return 1 }
        return 2
    }
    // 有搜索词时只保留片名与关键词相关的作品，丢弃源站返回的无关推荐
    var relevant = works
    if !kwBase.isEmpty {
        relevant = works.filter { w in
            let t = parseTitle(w.title).base
            return !t.isEmpty && (t == kwBase || t.contains(kwBase) || kwBase.contains(t))
        }
    }
    relevant.sort {
        let ra = rel($0), rb = rel($1)
        if ra != rb { return ra < rb }
        if $0.sourceCount != $1.sourceCount { return $0.sourceCount > $1.sourceCount }
        let ea = $0.lines.map(\.episodes.count).max() ?? 0, eb = $1.lines.map(\.episodes.count).max() ?? 0
        if ea != eb { return ea > eb }
        return (Int($0.year) ?? 0) > (Int($1.year) ?? 0)
    }
    return relevant
}
