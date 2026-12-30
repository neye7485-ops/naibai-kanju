import SwiftUI
import AVFoundation
import Combine

@MainActor
final class PlayerModel: ObservableObject {
    let player = AVPlayer()
    @Published var current: Double = 0
    @Published var duration: Double = 0
    @Published var isPlaying: Bool = false
    @Published var buffering: Bool = false
    @Published var failed: Bool = false
    @Published var speed: Double = 1.0

    private var timeObs: Any?
    private var tcObs: NSKeyValueObservation?
    private var itemObs: NSKeyValueObservation?

    init() {
        player.automaticallyWaitsToMinimizeStalling = true
        timeObs = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] t in
            Task { @MainActor in
                guard let self else { return }
                if t.seconds.isFinite { self.current = max(0, t.seconds) }
                if let d = self.player.currentItem?.duration.seconds, d.isFinite, d > 0 { self.duration = d }
            }
        }
    }

    func load(url: String, start: Double) {
        failed = false
        buffering = true
        current = 0
        duration = 0
        guard let u = URL(string: url) else { failed = true; buffering = false; return }
        let item = AVPlayerItem(url: u)
        // 秒开优化：提前缓冲 45 秒；不限制码率让 AVPlayer 拉最高可用清晰度
        item.preferredForwardBufferDuration = 45
        item.preferredPeakBitRate = 0
        player.replaceCurrentItem(with: item)
        itemObs = item.observe(\.status, options: [.new]) { [weak self] it, _ in
            Task { @MainActor in
                guard let self else { return }
                if it.status == .failed { self.failed = true; self.buffering = false }
                if it.status == .readyToPlay {
                    self.buffering = false
                    let d = item.duration.seconds
                    if d.isFinite, d > 0 { self.duration = d }
                }
            }
        }
        tcObs = player.observe(\.timeControlStatus, options: [.new]) { [weak self] p, _ in
            Task { @MainActor in
                guard let self else { return }
                self.isPlaying = p.timeControlStatus == .playing
                self.buffering = p.timeControlStatus == .waitingToPlayAtSpecifiedRate
            }
        }
        if start > 0 {
            // 容差 2 秒内就近关键帧，断点续播起播更快
            player.seek(to: CMTime(seconds: start, preferredTimescale: 600),
                        toleranceBefore: CMTime(seconds: 2, preferredTimescale: 1),
                        toleranceAfter: CMTime(seconds: 2, preferredTimescale: 1))
        }
        player.play()
        player.rate = Float(speed)
    }

    func toggle() {
        if isPlaying {
            player.pause()
        } else {
            if player.currentItem != nil {
                player.play()
                player.rate = Float(speed)
            }
        }
    }

    /// 秒拖：容差给无限大 → AVPlayer 直接跳到最近关键帧，不等精确解码
    func seek(to sec: Double) {
        let upper = duration > 0 ? duration : sec
        let target = min(max(0, sec), upper)
        current = target
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600),
                    toleranceBefore: .positiveInfinity, toleranceAfter: .positiveInfinity)
    }

    func setSpeed(_ s: Double) {
        speed = s
        if isPlaying {
            player.play()
            player.rate = Float(s)
        }
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
    }
}

final class PlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct VideoSurface: UIViewRepresentable {
    let player: AVPlayer
    func makeUIView(context: Context) -> PlayerLayerView {
        let v = PlayerLayerView()
        v.playerLayer.player = player
        v.playerLayer.videoGravity = .resizeAspect
        v.backgroundColor = .black
        return v
    }
    func updateUIView(_ uiView: PlayerLayerView, context: Context) {
        if uiView.playerLayer.player !== player { uiView.playerLayer.player = player }
    }
}

struct PlayerView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var searcher: SearchViewModel
    @Environment(\.dismiss) private var dismiss

    let work: Work
    @State private var lineIdx: Int
    @State private var epIdx: Int
    @State private var startAt: Double
    @StateObject private var model = PlayerModel()
    @State private var dragging = false
    @State private var dragValue: Double = 0

    init(work: Work, lineIdx: Int, epIdx: Int, start: Double) {
        self.work = work
        _lineIdx = State(initialValue: lineIdx)
        _epIdx = State(initialValue: epIdx)
        _startAt = State(initialValue: start)
    }

    private var line: Line? {
        guard lineIdx >= 0, lineIdx < work.lines.count else { return nil }
        return work.lines[lineIdx]
    }

    private var episode: Episode? {
        guard let line, epIdx >= 0, epIdx < line.episodes.count else { return nil }
        return line.episodes[epIdx]
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VideoSurface(player: model.player)
                .ignoresSafeArea()

            if model.buffering {
                VStack(spacing: 8) {
                    ProgressView()
                    Text("缓冲中…").font(.caption).foregroundColor(.white.opacity(0.85))
                }
                .padding(14)
                .background(Color.black.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            if model.failed {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle").font(.largeTitle)
                    Text("这条线路播放失败，试试右上角切换其他源")
                        .font(.subheadline).multilineTextAlignment(.center)
                }
                .padding(20)
                .foregroundColor(.white)
            }

            VStack {
                topBar
                Spacer()
                bottomBar
            }
        }
        .statusBarHidden(true)
        .onAppear { loadCurrent(start: startAt) }
        .onDisappear {
            saveProgress()
            model.stop()
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { note in
            guard let item = note.object as? AVPlayerItem, item === model.player.currentItem else { return }
            saveProgress(finished: true)
            playNext()
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.headline).padding(10)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("\(work.title) · \(episode?.name ?? "")").font(.subheadline.weight(.semibold)).lineLimit(1)
                if let line { Text(line.label).font(.caption2).foregroundColor(.white.opacity(0.7)).lineLimit(1) }
            }
            Spacer()
            lineMenu
        }
        .foregroundColor(.white)
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .background(LinearGradient(colors: [.black.opacity(0.65), .clear], startPoint: .top, endPoint: .bottom))
    }

    private var lineMenu: some View {
        Menu {
            ForEach(sortedLineIndices(work.lines, speeds: searcher.speeds), id: \.self) { i in
                Button("\(lineText(work.lines[i], speeds: searcher.speeds, withSeason: true))") {
                    switchLine(to: i)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.triangle.2.circlepath")
                Text("换源").font(.caption)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Color.black.opacity(0.45))
            .clipShape(Capsule())
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            HStack {
                Text(fmt(model.current)).font(.caption2.monospacedDigit())
                Slider(value: Binding(get: { dragging ? dragValue : model.current },
                                      set: { v in
                                          dragValue = v
                                          if !dragging { model.seek(to: v) }
                                      }),
                       in: 0...max(model.duration, 1),
                       onEditingChanged: { editing in
                           if editing {
                               dragging = true
                               dragValue = model.current
                           } else {
                               dragging = false
                               model.seek(to: dragValue)
                           }
                       })
                Text(fmt(model.duration)).font(.caption2.monospacedDigit())
            }
            .foregroundColor(.white)

            HStack(spacing: 22) {
                Button { playEp(epIdx - 1) } label: { Image(systemName: "backward.end.fill") }
                    .disabled(epIdx <= 0)
                Button { model.toggle() } label: {
                    Image(systemName: model.isPlaying ? "pause.fill" : "play.fill").font(.title2)
                }
                Button { playEp(epIdx + 1) } label: { Image(systemName: "forward.end.fill") }
                    .disabled(epIdx >= ((line?.episodes.count ?? 1) - 1))
                speedMenu
                episodeMenu
            }
            .foregroundColor(.white)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
        .padding(.top, 10)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom))
    }

    private var speedMenu: some View {
        Menu {
            ForEach([0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { s in
                Button(String(format: "%.2gx", s)) {
                    model.setSpeed(s)
                    store.setSpeed(s)
                }
            }
        } label: {
            Text(String(format: "%.2gx", model.speed)).font(.caption).padding(.horizontal, 8).padding(.vertical, 4)
                .background(Color.white.opacity(0.15)).clipShape(Capsule())
        }
    }

    private var episodeMenu: some View {
        Menu {
            if let l = line {
                ForEach(l.episodes) { ep in
                    Button(ep.name) {
                        epIdx = ep.index
                        loadCurrent(start: 0)
                    }
                }
            }
        } label: {
            Text("选集").font(.caption).padding(.horizontal, 10).padding(.vertical, 4)
                .background(Color.white.opacity(0.15)).clipShape(Capsule())
        }
    }

    private func loadCurrent(start: Double) {
        guard let ep = episode else { return }
        model.speed = store.speed
        model.load(url: ep.url, start: start)
    }

    private func playEp(_ idx: Int) {
        guard let l = line, idx >= 0, idx < l.episodes.count else { return }
        saveProgress(finished: true)
        epIdx = idx
        loadCurrent(start: 0)
    }

    private func playNext() {
        guard let l = line else { return }
        if epIdx < l.episodes.count - 1 {
            epIdx += 1
            loadCurrent(start: 0)
        }
    }

    private func switchLine(to idx: Int) {
        guard idx >= 0, idx < work.lines.count else { return }
        saveProgress()
        lineIdx = idx
        let count = work.lines[idx].episodes.count
        if epIdx >= count { epIdx = 0 }
        loadCurrent(start: 0)
    }

    private func saveProgress(finished: Bool = false) {
        guard let l = line, let ep = episode else { return }
        let pos: Double = finished ? 0 : model.current
        let dur: Double = model.duration > 0 ? model.duration : (finished ? (model.current + 1) : 0)
        store.upsertHistory(work: work, lineIdx: lineIdx, epIdx: epIdx, lineLabel: l.label, epName: ep.name,
                            position: pos, duration: dur)
    }

    private func fmt(_ sec: Double) -> String {
        let s = Int(max(0, sec.isFinite ? sec : 0))
        let h = s / 3600, m = (s % 3600) / 60, r = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, r) : String(format: "%02d:%02d", m, r)
    }
}
