import ImageIO
import QuartzCore

/// 一帧没写时长或者短得不合理时按多久放：浏览器的规矩，ImageIO 给 GIF 整理时长时也这样
nonisolated private let fallbackFrameDelay: Double = 0.1

/// 自己一帧帧播放动图，iOS 17 之前用：那时系统的动图播放器（`CGAnimateImageDataWithBlock`）放完一轮、要回到第一帧时会卡住主线程
/// （2026-12-14 在 iOS 16.4 模拟器上实测，现场生成的 3 帧 GIF 也一样）。跟着屏幕刷新，到了这一帧的时长就解出下一帧交给 show，
/// 不把所有帧都留在内存里；时长和循环次数照图里写的。show 返回 false、或者播放器被放掉时停下
final class FramePlayer {
    private let source: CGImageSource
    private let delays: [Double]
    /// 放几轮，0 是一直放
    private let loops: Int
    private let show: (CGImage) -> Bool
    private var index = 0
    private var played = 0
    /// 下一帧该在什么时候换上，还没开始时为 nil
    private var due: CFTimeInterval?

    /// 不是动图、读不出来时为 nil
    init?(_ data: Data, show: @escaping (CGImage) -> Bool) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 1 else { return nil }
        self.source = source
        delays = (0..<count).map { frameDelay(source, $0) }
        loops = loopCount(source)
        self.show = show
        let link = CADisplayLink(target: Tick(self), selector: #selector(Tick.fire(_:)))
        link.add(to: .main, forMode: .common)
    }

    /// 屏幕刷新了一次：到点了就换下一帧；放够了轮数或者 show 说不要了，返回 false 停下
    fileprivate func advance(at time: CFTimeInterval) -> Bool {
        guard let due else {
            self.due = time + delays[index]
            return true
        }
        guard time >= due else { return true }
        index = (index + 1) % delays.count
        if index == 0 {
            played += 1
            if loops > 0, played >= loops { return false }
        }
        guard let frame = CGImageSourceCreateImageAtIndex(source, index, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
              show(frame)
        else { return false }
        // 落后太多（比如滑动时主线程忙）就从现在重新算，不一口气追帧
        let next = due + delays[index]
        self.due = next > time ? next : time + delays[index]
        return true
    }
}

/// 屏幕刷新的回调：只弱引用播放器，播放器放掉或者说停时撤掉刷新
private final class Tick: NSObject {
    private weak var player: FramePlayer?

    init(_ player: FramePlayer) {
        self.player = player
    }

    @objc func fire(_ link: CADisplayLink) {
        guard let player, player.advance(at: link.timestamp) else {
            link.invalidate()
            return
        }
    }
}

/// 第 index 帧放多久：GIF、APNG、WebP 各自写在自己的属性里
nonisolated private func frameDelay(_ source: CGImageSource, _ index: Int) -> Double {
    let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
    let entries: [(CFString, CFString)] = [
        (kCGImagePropertyGIFDictionary, kCGImagePropertyGIFDelayTime),
        (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGDelayTime),
        (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPDelayTime),
    ]
    for (dictionary, key) in entries {
        if let delay = (properties?[dictionary] as? [CFString: Any])?[key] as? Double {
            return delay > 0.01 ? delay : fallbackFrameDelay
        }
    }
    return fallbackFrameDelay
}

/// 放几轮，0 是一直放
nonisolated private func loopCount(_ source: CGImageSource) -> Int {
    let properties = CGImageSourceCopyProperties(source, nil) as? [CFString: Any]
    let entries: [(CFString, CFString)] = [
        (kCGImagePropertyGIFDictionary, kCGImagePropertyGIFLoopCount),
        (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGLoopCount),
        (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPLoopCount),
    ]
    for (dictionary, key) in entries {
        if let count = (properties?[dictionary] as? [CFString: Any])?[key] as? Int { return count }
    }
    return 0
}
