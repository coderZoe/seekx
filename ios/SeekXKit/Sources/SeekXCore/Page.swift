/// 一页页取的内容里的一页：这一页的条目，和取下一页要带的 next，没有下一页时为 nil
public protocol Paged {
    associatedtype Item
    associatedtype Key
    var items: [Item] { get }
    var next: Key? { get }
}

/// 只有条目和下一页的一页
public struct ItemsPage<Item, Key>: Paged {
    public let items: [Item]
    public let next: Key?
}

extension ItemsPage: Equatable where Item: Equatable, Key: Equatable {}
extension ItemsPage: Sendable where Item: Sendable, Key: Sendable {}

/// 按页码取的第 page 页，一共 pages 页
func numberedPage<T>(_ items: [T], page: Int, pages: Int) -> ItemsPage<T, Int> {
    ItemsPage(items: items, next: !items.isEmpty && page + 1 <= pages ? page + 1 : nil)
}

/// 按页码取、站点不说一共几页的第 page 页：取到空的一页就是没有了
func openEndedPage<T>(_ items: [T], page: Int) -> ItemsPage<T, Int> {
    ItemsPage(items: items, next: items.isEmpty ? nil : page + 1)
}
