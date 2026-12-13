import Foundation
import AVFoundation
import Observation
import MandarinCore

/// One player for the whole Watch feed. Views never create their own player.
@MainActor
@Observable
final class VideoPlayerController {
    let player = AVPlayer()
    private(set) var currentClipID: String?
    private(set) var currentMs: Int = 0
    private(set) var isPlaying: Bool = false
    var loopRange: ClosedRange<Int>?

    private var timeObserver: Any?

    init() {
        player.actionAtItemEnd = .pause
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(value: 3, timescale: 100),
            queue: .main
        ) { [weak self] time in
            guard let self = self else { return }
            let milliseconds = Int(CMTimeGetSeconds(time) * 1000)
            self.currentMs = max(0, milliseconds)
            if let range = self.loopRange, milliseconds >= range.upperBound {
                self.seek(toMs: range.lowerBound)
                self.play()
            }
        }
    }

    /// Call when the feed goes away. The observer is removed here so the
    /// player cannot outlive the view that owns it.
    func tearDown() {
        if let observer = timeObserver {
            player.removeTimeObserver(observer)
            timeObserver = nil
        }
        clear()
    }

    func load(clip: Clip, localURL: URL?) {
        guard currentClipID != clip.id else { return }
        currentClipID = clip.id
        currentMs = 0
        loopRange = nil
        guard clip.media.kind == .video else {
            player.pause()
            player.replaceCurrentItem(with: nil)
            isPlaying = false
            return
        }
        guard let url = localURL ?? clip.media.url.flatMap({ URL(string: $0) }) else {
            return
        }
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        isPlaying = false
    }

    func clear() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        currentClipID = nil
        currentMs = 0
        isPlaying = false
        loopRange = nil
    }

    func play() {
        guard player.currentItem != nil else { return }
        player.play()
        isPlaying = true
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    func togglePlay() {
        if isPlaying { pause() } else { play() }
    }

    func seek(toMs milliseconds: Int) {
        let time = CMTime(value: CMTimeValue(max(0, milliseconds)), timescale: 1000)
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        currentMs = max(0, milliseconds)
    }

    func setRate(_ rate: Double) {
        if isPlaying {
            player.rate = Float(rate)
        }
    }
}
