import ImageIO
import SwiftUI
import UIKit

/// 取到的一张站点的图：still 是静态的样子（动图是第一帧），animation 是动图的原始数据，显示时一帧帧播放；不是动图时为 nil
public struct LoadedImage: Sendable {
    public let still: UIImage
    public let animation: Data?

    public init(still: UIImage, animation: Data?) {
        self.still = still
        self.animation = animation
    }
}

/// 显示一张站点的图：先显示静态的样子；是动图时放进窗口就开始播，离开窗口就停。
/// iOS 17 起播放交给 ImageIO（支持 GIF 和 APNG）：它按每一帧自己的时长在主线程上交出下一帧，不把所有帧都留在内存里；
/// 更早的系统由 `FramePlayer` 播。解不了的只显示第一帧
public class AnimatedImageView: UIImageView {
    var picture: LoadedImage? {
        didSet {
            guard picture?.still !== oldValue?.still else { return }
            playback = nil
            image = picture?.still
            play()
        }
    }

    /// 正在进行的那次播放；换了图或离开窗口时换掉，旧的那次在下一帧到时停下
    private var playback: Playback?

    override public func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            playback = nil
        } else {
            play()
        }
    }

    private func play() {
        guard window != nil, playback == nil, let picture, let data = picture.animation else { return }
        let playback = Playback()
        self.playback = playback
        let scale = picture.still.scale
        // 换上一帧；这次播放已经被换掉时返回 false，播放停下
        let show: (CGImage) -> Bool = { [weak self] frame in
            guard let self, self.playback === playback else { return false }
            image = UIImage(cgImage: frame, scale: scale, orientation: .up)
            return true
        }
        if #available(iOS 17, *) {
            let status = CGAnimateImageDataWithBlock(data as CFData, nil) { _, frame, stop in
                if !show(frame) { stop.pointee = true }
            }
            if status != noErr { self.playback = nil }
        } else {
            playback.player = FramePlayer(data, show: show)
            if playback.player == nil { self.playback = nil }
        }
    }
}

/// 一次播放，用来认出是不是同一次；iOS 17 之前还拿着这次的 `FramePlayer`，这次播放放掉时它跟着停
private final class Playback {
    var player: FramePlayer?
}

/// SwiftUI 里显示一张站点的图，动图会动；大小由外面定，contentMode 是填满后裁掉（头像）还是完整放下（正文图片）
public struct LoadedImageView: UIViewRepresentable {
    private let picture: LoadedImage
    private let contentMode: UIView.ContentMode

    public init(_ picture: LoadedImage, contentMode: UIView.ContentMode) {
        self.picture = picture
        self.contentMode = contentMode
    }

    public func makeUIView(context: Context) -> AnimatedImageView {
        let view = AnimatedImageView()
        view.clipsToBounds = true
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return view
    }

    public func updateUIView(_ view: AnimatedImageView, context: Context) {
        view.contentMode = contentMode
        view.picture = picture
    }

    public func sizeThatFits(_ proposal: ProposedViewSize, uiView: AnimatedImageView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }
}
