import Combine
import SeekXCore
import SwiftUI

/// 正文内容能做的事：打开链接、楼层、图片和用户，复制后提示；openUser 为 nil 时 @名字和头像不能点，点了时交出被点的那一块，用户卡片挨着它弹出。
/// openImage 的第二个参数是图在第几层（`floor`）；uids 是看过的楼层里名字对应的 uid，引用卡片的头像用它；
/// imageSizes 记着图片和表情的原始尺寸，blockStates 记着块的展开和选中
public struct ContentContext {
    public var openFloor: (Int) -> Void
    public var openPost: (_ postId: Int, _ floor: Int?) -> Void
    public var openUser: OpenUser?
    public var openOutside: (String) -> Void
    public var openImage: (_ url: String, _ floor: Int?) -> Void
    /// 这段正文在第几层，不在楼层里时为 nil
    public var floor: Int?
    /// 正文里的投票画成什么，为 nil 时只写一行投票的链接：帖子页放能投票的卡片
    public var vote: ((Int) -> AnyView)?
    /// 正文里的收款码画成什么，为 nil 时是没有付款情况、不能付款的收款卡：帖子页放能付款的卡片
    public var receive: ((ReceiveCode) -> AnyView)?
    /// 打开和这个 uid 的私信，为 nil 时私信链接交给 openOutside
    public var openChat: ((Int) -> Void)?
    /// openUser 为 nil 时用户主页的链接怎么打开：打开这个 uid 的主页，也为 nil 时交给 openOutside
    public var openProfile: ((Int) -> Void)?
    /// 打开开奖链接的开奖页，为 nil 时交给 openOutside
    public var openLottery: ((LotteryDraw) -> Void)?
    public var toasts: ToastState
    public var uids: [String: Int]
    public var imageSizes: ImageSizes
    public var blockStates: BlockStates

    public init(
        openFloor: @escaping (Int) -> Void,
        openPost: @escaping (_ postId: Int, _ floor: Int?) -> Void,
        openUser: OpenUser?,
        openOutside: @escaping (String) -> Void,
        openImage: @escaping (_ url: String, _ floor: Int?) -> Void,
        toasts: ToastState,
        uids: [String: Int],
        imageSizes: ImageSizes,
        blockStates: BlockStates
    ) {
        self.openFloor = openFloor
        self.openPost = openPost
        self.openUser = openUser
        self.openOutside = openOutside
        self.openImage = openImage
        self.toasts = toasts
        self.uids = uids
        self.imageSizes = imageSizes
        self.blockStates = blockStates
    }

    /// 点了正文里的链接：站内的帖子、用户、私信在 app 里打开，别的交给 openOutside；anchor 是被点的那段字
    func openLink(_ url: String, anchor: CardAnchor?) {
        switch NodeSeek.siteLink(url) {
        case .post(let postId, let floor): openPost(postId, floor)
        case .member(let uid):
            if let openUser {
                openUser(uid, nil, anchor)
            } else if let openProfile {
                openProfile(uid)
            } else {
                openOutside(url)
            }
        case .chat(let uid):
            if let openChat { openChat(uid) } else { openOutside(url) }
        case .lottery(let draw):
            if let openLottery { openLottery(draw) } else { openOutside(url) }
        case .outside: openOutside(url)
        }
    }
}

/// 系统里没有能打开这个链接的 app 时的提示
private let noAppForLink = "没有应用能打开这个链接"

extension OpenURLAction {
    /// 把站外链接交给系统打开，没有 app 能打开时在 toasts 里提示
    public func outside(_ address: String, toasts: ToastState) {
        guard let url = URL(string: address) else {
            toasts.show(.failed(noAppForLink))
            return
        }
        self(url) { accepted in
            if !accepted { toasts.show(.failed(noAppForLink)) }
        }
    }
}

/// 一页里图片和表情的原始尺寸：加载过一次就记住，滑回来时先按它占好位置；页面建一份，由正文组件记，只放在内存里。
/// 带表情的文字盯着它，表情加载完记下尺寸后按原图大小重新排
@MainActor
public final class ImageSizes: ObservableObject {
    @Published private var sizes: [String: CGSize] = [:]

    public init() {}

    subscript(url: String) -> CGSize? { sizes[url] }

    func record(_ url: String, _ size: CGSize) {
        if sizes[url] != size { sizes[url] = size }
    }
}

/// 正文里提示块、折叠块展开没有，标签页选中第几个，按块在页面里的位置（`ContentBlock` 的 key）记：
/// 列表回收了这一行再显示出来时还是原来的样子；页面建一份，只放在内存里，没记过的照站点给的一开始的样子
@MainActor
public final class BlockStates: ObservableObject {
    @Published private var open: [String: Bool] = [:]
    @Published private var tabs: [String: Int] = [:]

    public init() {}

    func isOpen(_ key: String) -> Bool? { open[key] }

    func setOpen(_ key: String, _ value: Bool) { open[key] = value }

    func selectedTab(_ key: String) -> Int { tabs[key] ?? 0 }

    func selectTab(_ key: String, _ index: Int) { tabs[key] = index }
}

extension EnvironmentValues {
    /// 正文文字的颜色：平常是正文色，引用里淡一些
    @Entry public var contentTextColor = Theme.onSurface

    /// 里面的正文按字实际占的宽度排，不撑满给的宽度（`View.contentHugsWidth`）
    @Entry var contentHugsWidth = false

    /// 正文文字的粗细，为 nil 时照字体本来的：表格的表头加粗
    @Entry var contentTextWeight: Font.Weight?
}

extension View {
    /// 里面的正文按字实际占的宽度排，不撑满给的宽度：私信气泡跟着字收窄。引用、代码这类自带底色的块照样占满
    public func contentHugsWidth() -> some View {
        environment(\.contentHugsWidth, true)
    }
}
