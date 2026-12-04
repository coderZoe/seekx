internal import SwiftSoup

/// 读站点网页用的几个写法。选择器都是写死的，SwiftSoup 只在选择器写错时抛出，这里当成找不到
typealias HtmlElement = SwiftSoup.Element
typealias HtmlNode = SwiftSoup.Node
typealias HtmlTextNode = SwiftSoup.TextNode

enum Html {
    /// 解析整页网页，相对地址按站点地址补全
    static func parse(_ html: String) -> SwiftSoup.Document? {
        try? SwiftSoup.parse(html, NodeSeek.baseUrl)
    }

    /// 解析一段网页片段，放在 body 里
    static func parseFragment(_ html: String) -> HtmlElement? {
        (try? SwiftSoup.parseBodyFragment(html, NodeSeek.baseUrl))?.body()
    }
}

extension HtmlElement {
    func first(_ css: String) -> HtmlElement? {
        (try? select(css))?.first()
    }

    func all(_ css: String) -> [HtmlElement] {
        (try? select(css))?.array() ?? []
    }

    /// 属性的值，没有时是空字符串
    func attribute(_ name: String) -> String {
        (try? attr(name)) ?? ""
    }

    /// 属性对应的完整地址，没有或补不全时是空字符串
    func absoluteUrl(_ name: String) -> String {
        (try? absUrl(name)) ?? ""
    }

    /// 全部文字，连着的空白合成一个空格，两头的空白去掉，和网页上显示出来的一样
    var plainText: String {
        (try? text()) ?? ""
    }

    /// 原样的全部文字，空白和换行都留着
    var wholeText: String {
        (try? text(trimAndNormaliseWhitespace: false)) ?? ""
    }

    var classes: [String] {
        (try? classNames()).map { Array($0) } ?? []
    }

    var childElements: [HtmlElement] {
        children().array()
    }

    var nextSibling: HtmlElement? {
        try? nextElementSibling()
    }

    /// 自己或者往上最近的一个对得上选择器的元素
    func closest(_ css: String) -> HtmlElement? {
        var element: HtmlElement? = self
        while let current = element {
            if (try? current.iS(css)) == true { return current }
            element = current.parent()
        }
        return nil
    }
}
