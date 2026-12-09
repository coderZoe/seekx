import Observation
import SeekXAccount
import SeekXCore
import SeekXData
import SeekXProfile
import SeekXUI
import SwiftUI

/// 页面
enum Route: Hashable {
    /// 登录页：uid 是要重新登录的账号（填好它记住的账号密码），添加账号时为 nil；note 是打开时要告诉用户的话
    case login(uid: Int?, note: String?)
    /// 帖子页：title 和 commentCount 是打开前已经知道的标题和评论数，floor 是打开后要跳到的楼层
    case post(id: Int, title: String?, floor: Int?, commentCount: Int?)
    /// 用户主页：name 是打开前已经知道的名字，主页先显示着
    case profile(uid: Int, name: String?)
    /// 一个通知列表
    case notices(NoticeTab)
    /// 和 uid 的私信：name 是打开前已经知道的对方名字
    case chat(uid: Int, name: String?)
    /// 我的关注或粉丝
    case follows(FollowTab)
    /// 找人
    case memberSearch
    /// "我"页上的入口和设置搜索打开的页（登录和主页除外）
    case account(AccountEntry)
    /// 开奖页：正文里的开奖链接
    case lottery(LotteryDraw)
}

/// 底部栏的一格和它的名字
enum Tab: String, CaseIterable {
    case home, award, mail, messages, account

    var label: String {
        switch self {
        case .home: "首页"
        case .award: "推荐"
        case .mail: "邮箱"
        case .messages: "消息"
        case .account: "我"
        }
    }
}

/// 页面开在哪一栏：iPad 宽的时候分左右两栏，左栏是根页和底部栏，别的页面都开在右栏
enum Column {
    case list, detail
}

extension EnvironmentValues {
    /// 这一页在哪一栏
    @Entry var column = Column.list
}

/// 弹着的用户卡片是谁：uid 和名字至少知道一个；anchor 是被点的那一块，卡片挨着它放；从卡片打开的页面开在 column 那一栏
struct CardTarget {
    let uid: Int?
    let name: String?
    let anchor: CardAnchor?
    let column: Column
}

/// app 的页面跳转：主页面在看底部栏的哪一格，压在上面的页面，弹着的用户卡片
@Observable
final class Navigator {
    /// 主页面在看底部栏的哪一格
    var tab = Tab.home

    /// 压在主页面上的页面；iPad 分两栏时是右栏里的页面
    var path: [Route] = []

    /// 现在分没分两栏
    var split = false

    /// 弹着的用户卡片，没有时为 nil
    var card: CardTarget?

    /// 从 column 那一栏打开 route：分两栏时从左栏打开的换掉右栏里所有的页面，从右栏打开的压在右栏上面；不分栏时都压在最上面
    func open(_ route: Route, from column: Column) {
        if split, column == .list {
            path = [route]
        } else {
            path.append(route)
        }
    }

    /// 关掉最上面那一页
    func close() {
        if !path.isEmpty { path.removeLast() }
    }

    /// 关掉所有打开的页面和用户卡片，回到主页面
    func closeAll() {
        path = []
        card = nil
    }

    /// 弹出用户卡片，挨着 anchor 放；uid 为 nil 时只知道名字，name 为 nil 时只知道 uid
    func openUser(_ uid: Int?, _ name: String?, anchor: CardAnchor?, from column: Column) {
        card = CardTarget(uid: uid, name: name, anchor: anchor, column: column)
    }
}
