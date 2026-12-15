import Foundation
import WebKit

/// 原装固件桥：页面上只放 id，真正的字节留在 App 包里。
/// 页面调 `webkit.messageHandlers.stock.postMessage(id)`，
/// 这里回 `window.MK_onStock(id, base64)` 或 `window.MK_onStockError(id, msg)`。
final class StockBridge: NSObject, WKScriptMessageHandler {

    static let shared = StockBridge()

    weak var webView: WKWebView?

    private var files: [String: String] = [:]      // id -> 包内文件名
    private var manifestText = "[]"

    // MARK: - 包内路径

    var rootURL: URL? {
        Bundle.main.url(forResource: "Simulator", withExtension: nil)
    }

    var indexURL: URL? {
        Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Simulator")
    }

    private func stockURL(_ file: String) -> URL? {
        Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "Simulator/Stocks")
    }

    // MARK: - 清单

    func loadManifest() {
        guard let url = Bundle.main.url(forResource: "stocks", withExtension: "json", subdirectory: "Simulator"),
              let data = try? Data(contentsOf: url),
              let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
            files = [:]
            manifestText = "[]"
            return
        }
        var map: [String: String] = [:]
        for item in list {
            guard let id = item["id"] as? String, let file = item["file"] as? String else { continue }
            map[id] = file
        }
        files = map
        // 原样转成 JSON 文本注入，字段名与页面约定一致（id/name/series/skin/file/...）
        if let out = try? JSONSerialization.data(withJSONObject: list, options: []),
           let text = String(data: out, encoding: .utf8) {
            manifestText = text
        } else {
            manifestText = "[]"
        }
    }

    var manifestScript: String? {
        "window.MK_MANIFEST = \(manifestText);"
    }

    // MARK: - 通道

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard message.name == "stock", let id = message.body as? String else { return }
        guard let file = files[id] else {
            reply(error: "清单里没有 \(id)", id: id)
            return
        }
        guard let url = stockURL(file) else {
            reply(error: "包内缺少 \(file)", id: id)
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            do {
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                let b64 = data.base64EncodedString()
                DispatchQueue.main.async { self.reply(base64: b64, id: id) }
            } catch {
                DispatchQueue.main.async { self.reply(error: "读取失败 \(error.localizedDescription)", id: id) }
            }
        }
    }

    private func jsString(_ s: String) -> String {
        if let d = try? JSONSerialization.data(withJSONObject: [s], options: []),
           var t = String(data: d, encoding: .utf8) {
            t.removeFirst()   // [
            t.removeLast()    // ]
            return t
        }
        return "\"\""
    }

    private func reply(base64: String, id: String) {
        webView?.evaluateJavaScript("window.MK_onStock(\(jsString(id)),\(jsString(base64)));")
    }

    private func reply(error: String, id: String) {
        webView?.evaluateJavaScript("window.MK_onStockError(\(jsString(id)),\(jsString(error)));")
    }
}
