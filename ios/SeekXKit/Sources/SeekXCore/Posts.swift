import Foundation

/// 帖子的网页：首页和分区的列表、推荐阅读、搜索、帖子的一页，以及楼层在哪一页，和网页一致
enum Posts {
    /// 一页的楼层数，第 1 页另外多一层楼主（0 到 10 楼）
    private static let floorsPerPage = 10
    private static let pathPattern = UTF16Regex("^/post-(\\d+)-\\d+(?:\\?[^#]*)?(?:#(\\d+))?$")

    static func listUrl(category: String?, page: Int, sort: Sort) -> SiteAddress {
        let path = category.map { "/categories/\($0)/page-\(page)" } ?? "/page-\(page)"
        return sitePage("\(path)?sortBy=\(sort.param)")
    }

    /// 推荐阅读（站点的精品帖）的一页，和网页的 /award 一样能按新评论、新帖子排
    static func awardUrl(page: Int, sort: Sort) -> SiteAddress { sitePage("/award/page-\(page)?sortBy=\(sort.param)") }

    /// 搜索结果的一页，category 为 nil 时搜全部分区，和网页搜索框搜出来翻页的地址一样
    static func searchUrl(query: String, category: String?, page: Int) -> SiteAddress {
        let within = category.map { "&category=\($0.formURLEncoded)" } ?? ""
        return sitePage("/search?q=\(query.formURLEncoded)\(within)&page=\(page)")
    }

    /// 搜帖子能选的分区，和网页搜索框里的一样：页面配置里在首页"全部"里显示的那些
    static func searchCategories(_ all: [Category]) -> [Category] { all.filter(\.inHome) }

    static func pageUrl(postId: Int, page: Int) -> SiteAddress { sitePage("/post-\(postId)-\(page)") }

    static func pageOfFloor(_ floor: Int) -> Int { max(floor - 1, 0) / floorsPerPage + 1 }

    static func lastFloorOfPage(_ page: Int) -> Int { page * floorsPerPage }

    /// 帖子某一层的站内路径，和网页的楼层链接一样指向那一层所在的页
    static func floorPath(postId: Int, floor: Int) -> String { "/post-\(postId)-\(pageOfFloor(floor))#\(floor)" }

    /// 指向帖子的站内地址，别的地址为 nil
    static func link(_ url: String) -> (postId: Int, floor: Int?)? {
        guard let path = SiteLinks.path(url), let match = pathPattern.wholeMatch(in: path), let postId = match.group(1).flatMap({ Int($0) }) else {
            return nil
        }
        return (postId, match.group(2).flatMap { Int($0) })
    }
}
