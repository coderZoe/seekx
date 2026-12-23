import Combine
import PhotosUI
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI
import UIKit

/// 裁剪框离屏幕边、离下面那一栏多远
private let frameMargin: CGFloat = 24
/// 框里那个圆的线宽，圆里是头像显示出来的样子
private let ringWidth: CGFloat = 1.5
/// 下面取消、完成那一栏的高度
private let barHeight: CGFloat = 56

/// 换自己的头像：读出选的图、用 app 自己的裁剪层裁、上传，传好后各处的头像跟着换。页面加上 `avatarChange(_:picking:)`，
/// picking 变成 true 时打开相册选图；读图没成时的原因和传好后网页的原话交给 onToast
public final class AvatarChange: ObservableObject {
    /// 选好、正在裁的头像原图，没在裁时为 nil
    @Published fileprivate(set) var source: AvatarSource?
    /// source 裁好的头像传好了，裁剪那一层看到后自己收起
    @Published fileprivate(set) var uploaded = false
    /// 刚换好的头像，换好前为 nil
    @Published public private(set) var newAvatar: UIImage?
    /// 正在读选的图
    @Published public private(set) var reading = false
    /// 正在上传
    @Published fileprivate(set) var sending = false
    /// 裁剪那一层里的提示
    let toasts = ToastState()

    private let myProfile: MyProfile
    private let onToast: (Toast) -> Void

    public init(myProfile: MyProfile, onToast: @escaping (Toast) -> Void) {
        self.myProfile = myProfile
        self.onToast = onToast
    }

    /// 读出选的图，能当头像就打开裁剪；不能时提示网页的原话
    fileprivate func open(_ item: PhotosPickerItem) {
        reading = true
        Task { [weak self, myProfile] in
            do {
                let type = item.supportedContentTypes.first?.preferredMIMEType
                let picked = try await myProfile.openAvatar(type: type) { try await item.loadTransferable(type: Data.self) }
                self?.uploaded = false
                self?.source = picked
            } catch is CancellationError {
            } catch {
                self?.onToast(.failed(error.userMessage))
            }
            self?.reading = false
        }
    }

    /// 上传裁好的头像
    fileprivate func upload(_ crop: AvatarCrop) {
        guard let picked = source, !sending else { return }
        sending = true
        Task { [weak self, myProfile] in
            do {
                self?.newAvatar = try await myProfile.uploadAvatar(picked, crop: crop)
                self?.uploaded = true
                self?.onToast(.done(NodeSeek.avatarUploaded))
            } catch is CancellationError {
            } catch {
                self?.toasts.show(.failed(error.userMessage))
            }
            self?.sending = false
        }
    }

    /// 裁剪那一层收起了
    fileprivate func closed() {
        source = nil
        uploaded = false
    }
}

extension View {
    /// 换头像：picking 变成 true 时打开系统相册选一张图，选好后由 change 读出来、打开盖满屏幕的裁剪层
    public func avatarChange(_ change: AvatarChange, picking: Binding<Bool>) -> some View {
        modifier(AvatarChangeModifier(change: change, picking: picking))
    }
}

private struct AvatarChangeModifier: ViewModifier {
    @ObservedObject var change: AvatarChange
    @Binding var picking: Bool
    @State private var picked: PhotosPickerItem?

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $picking, selection: $picked, matching: .images)
            .onChange(of: picked) { item in
                guard let item else { return }
                change.open(item)
                picked = nil
            }
            .modal(isPresented: Binding(get: { change.source != nil }, set: { if !$0 { change.closed() } })) {
                if let source = change.source {
                    AvatarCropper(source: source, change: change)
                }
            }
    }
}

/// 裁头像：黑底上一个方框，框外压暗，单指拖动、双指缩放选范围（用系统的滚动视图，和系统通讯录"移动和缩放"一样），规则照网页；
/// 上传时"完成"在转圈，传好后自己收起
private struct AvatarCropper: View {
    let source: AvatarSource
    @ObservedObject var change: AvatarChange
    @State private var box = CropBox()
    @EnvironmentObject private var modal: ModalPresentation

    var body: some View {
        ZStack {
            if modal.isShown {
                cropper.transition(.opacity)
            }
        }
        .statusBarHidden()
        .onChange(of: change.uploaded) { now in
            if now { modal.dismiss() }
        }
    }

    private var cropper: some View {
        GeometryReader { proxy in
            let area = CGSize(width: proxy.size.width, height: max(proxy.size.height - barHeight, 0))
            let side = max(min(area.width, area.height) - frameMargin * 2, 1)
            let window = CGRect(x: (area.width - side) / 2, y: (area.height - side) / 2, width: side, height: side)
            VStack(spacing: 0) {
                CropArea(source: source, window: window, box: box)
                    .frame(width: area.width, height: area.height)
                    .overlay {
                        CropShade(window: window)
                            .allowsHitTesting(false)
                    }
                bar
            }
            .overlay(alignment: .bottom) {
                ToastHost(change.toasts).padding(.bottom, barHeight)
            }
        }
        .background(Color.black, ignoresSafeAreaEdges: .all)
    }

    private var bar: some View {
        HStack {
            PlainTextButton("取消", color: Theme.contentOnDark) { modal.dismiss() }
            Spacer(minLength: 8)
            Text("拖动、缩放选好范围").textStyle(.bodySmall).foregroundStyle(Theme.contentOnDark).lineLimit(1)
            Spacer(minLength: 8)
            PlainTextButton("完成", color: Theme.contentOnDark, busy: change.sending) {
                if let crop = box.crop() { change.upload(crop) }
            }
        }
        .padding(.horizontal, 8)
        .frame(height: barHeight)
    }
}

/// 方框外面压暗，方框里画一个圆，是头像显示出来的样子
private struct CropShade: View {
    let window: CGRect

    var body: some View {
        GeometryReader { proxy in
            Path { path in
                path.addRect(CGRect(origin: .zero, size: proxy.size))
                path.addRect(window)
            }
            .fill(Theme.cropShade.color, style: FillStyle(eoFill: true))
            Circle()
                .stroke(Theme.contentOnDark.color, lineWidth: ringWidth)
                .frame(width: window.width, height: window.height)
                .position(x: window.midX, y: window.midY)
        }
    }
}

/// 拿着裁剪区，点"完成"时问它框住的是哪一块
private final class CropBox {
    weak var view: CropScrollView?

    func crop() -> AvatarCrop? { view?.crop }
}

/// 放图的滚动视图：window 是方框在里面的位置
private struct CropArea: UIViewRepresentable {
    let source: AvatarSource
    let window: CGRect
    let box: CropBox

    func makeUIView(context: Context) -> CropScrollView {
        let view = CropScrollView(image: source.image)
        box.view = view
        return view
    }

    func updateUIView(_ view: CropScrollView, context: Context) {
        view.place(window: window, minSide: source.minSide)
    }
}

/// 图放在滚动视图里：缩放最小时图正好盖满方框，最大到方框里一个头像像素对原图一个像素；四边的留白让图的边最多停在方框的边上
private final class CropScrollView: UIScrollView, UIScrollViewDelegate {
    private let imageView: UIImageView
    private let imageSize: CGSize
    /// 要摆成的样子：方框在这个视图里的位置、裁的最小范围；排版时按真的大小摆
    private var wanted: (window: CGRect, minSide: CGFloat)?
    /// 已经按哪个方框摆过了
    private var placed = CGRect.zero

    init(image: CGImage) {
        imageSize = CGSize(width: image.width, height: image.height)
        imageView = UIImageView(image: UIImage(cgImage: image))
        imageView.frame = CGRect(origin: .zero, size: imageSize)
        super.init(frame: .zero)
        addSubview(imageView)
        delegate = self
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        decelerationRate = .fast
        bouncesZoom = true
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) {
        nil
    }

    /// 方框的位置：第一次排、转屏换了位置时重新摆
    func place(window: CGRect, minSide: CGFloat) {
        wanted = (window, minSide)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let (window, minSide) = wanted, window != placed, window.width > 0, bounds.width >= window.maxX, bounds.height >= window.maxY,
              imageSize.width > 0, imageSize.height > 0 else { return }
        placed = window
        // 一开始图正好盖满方框、居中
        let fit = window.width / min(imageSize.width, imageSize.height)
        minimumZoomScale = fit
        maximumZoomScale = max(fit, window.width / minSide)
        zoomScale = fit
        contentInset = UIEdgeInsets(top: window.minY, left: window.minX, bottom: bounds.height - window.maxY, right: bounds.width - window.maxX)
        contentOffset = CGPoint(
            x: (imageSize.width * fit - window.width) / 2 - window.minX,
            y: (imageSize.height * fit - window.height) / 2 - window.minY
        )
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        imageView
    }

    /// 框住的是图上哪一块：还在回弹时按停下的位置算，不超出图
    var crop: AvatarCrop {
        let side = min(placed.width / zoomScale, imageSize.width, imageSize.height)
        let left = (contentOffset.x + placed.minX) / zoomScale
        let top = (contentOffset.y + placed.minY) / zoomScale
        return AvatarCrop(
            left: min(max(left, 0), imageSize.width - side),
            top: min(max(top, 0), imageSize.height - side),
            side: side
        )
    }
}
