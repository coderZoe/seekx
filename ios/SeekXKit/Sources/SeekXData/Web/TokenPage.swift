@_spi(SiteAccess) import SeekXCore
import Foundation
import WebKit

/// 页面脚本给 app 发消息用的名字
private let bridge = "seekxCheck"

/// 验证框的脚本没加载出来时给用户看的说明
private let checkUnavailable = "人机验证没加载出来，请检查网络"

/// 让验证框重新验证，框里的令牌先清空
private let reset = "turnstile.reset(); window.webkit.messageHandlers.\(bridge).postMessage({ token: '' });"

/// 只放验证框的页面：照站点只传 sitekey，令牌变了报告给 app；验证出错时框里自己显示原因、自己重试
private let page = """
<!doctype html>
<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<style>html, body { margin: 0; background: transparent; } #check { display: flex; justify-content: center; }</style>
<script>
    function report(token) { window.webkit.messageHandlers.\(bridge).postMessage({ token: token }); }
    function render() {
        turnstile.render('#check', {
            sitekey: '\(NodeSeek.humanCheckSiteKey)',
            callback: function (token) { report(token); },
            'expired-callback': function () { report(''); },
            'timeout-callback': function () { report(''); },
            'error-callback': function () { report(''); },
        });
        report('');
    }
</script>
<script src="\(NodeSeek.humanCheckScript)" async defer onload="render()" onerror="window.webkit.messageHandlers.\(bridge).postMessage({ unavailable: true })"></script>
</head><body><div id="check"></div></body></html>
"""

/// 发验证令牌的验证页：app 自己的页面里只放站点的验证框，页面地址算作站点首页（站点的 sitekey 只认 nodeseek.com），并不打开站点，
/// 验证框从 Cloudflare 加载。令牌用一次就作废，取走后验证框重新验证，换一个新的；框里还是取走的那个时不算通过
final class TokenPage: NSObject, VerificationPage, WKScriptMessageHandler {
    let view: WKWebView
    let state = VerificationState()
    private let navigation = SiteNavigation()
    private var current: String?
    private var used: String?

    /// 网页建在 store 这套网页数据上：谁要令牌就用谁的那套
    init(webViews: WebViews, store: WKWebsiteDataStore) {
        view = webViews.site(store)
        super.init()
        view.isOpaque = false
        view.backgroundColor = .clear
        view.configuration.userContentController.add(WeakHandler(self), name: bridge)
        navigation.keepsPage = true
        navigation.onLoadFailed = { [state] reason in state.fail(reason) }
        navigation.onGone = { [state] in state.fail(pageGoneMessage) }
        view.navigationDelegate = navigation
        view.loadHTMLString(page, baseURL: URL(string: NodeSeek.baseUrl + "/"))
    }

    /// 取走框里还没用过的令牌，验证框随即重新验证；还没通过时抛出错误
    func take() throws -> String {
        guard let token = current, token != used else { throw DataError.site(notVerified) }
        used = token
        state.restart()
        view.evaluateJavaScript(reset)
        return token
    }

    func destroy() {
        view.configuration.userContentController.removeScriptMessageHandler(forName: bridge)
        view.stopLoading()
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        if body["unavailable"] != nil {
            state.fail(checkUnavailable)
            return
        }
        let token = (body["token"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        current = token
        state.report(token != nil && token != used ? .passed : .widget)
    }
}

/// 网页拿着消息处理者不放，经它转一手，验证页才能被释放
final class WeakHandler: NSObject, WKScriptMessageHandler {
    private weak var target: (any WKScriptMessageHandler)?

    init(_ target: any WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}
