import SwiftUI
import WebKit

/// 仪表模拟器：整屏一个 WKWebView，页面来自包内 Resources/Simulator/index.html，
/// 原装固件字节由 StockBridge 从包内 Stocks/*.bin 读出来回填给页面。
struct SimulatorWebView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView {
        let bridge = StockBridge.shared
        bridge.loadManifest()

        let controller = WKUserContentController()
        controller.add(bridge, name: "stock")
        controller.add(bridge, name: "mklog")
        if let js = bridge.manifestScript {
            controller.addUserScript(WKUserScript(source: js,
                                                  injectionTime: .atDocumentStart,
                                                  forMainFrameOnly: true))
        }

        let cfg = WKWebViewConfiguration()
        cfg.userContentController = controller
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []

        let web = WKWebView(frame: .zero, configuration: cfg)
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.backgroundColor = .black
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.allowsBackForwardNavigationGestures = false
        bridge.webView = web

        if let url = bridge.indexURL {
            web.loadFileURL(url, allowingReadAccessTo: bridge.rootURL ?? url.deletingLastPathComponent())
        } else {
            let html = "<html><body style=\"background:#000;color:#fff;font:16px -apple-system;"
                + "padding:28px;line-height:1.7\">模拟器页面缺失<br>"
                + "<span style=\"color:#8b98a5\">Resources/Simulator/index.html 没有打进 App 包</span></body></html>"
            web.loadHTMLString(html, baseURL: nil)
        }
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
