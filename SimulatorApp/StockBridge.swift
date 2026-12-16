import Foundation
import WebKit
import UIKit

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
        if message.name == "mklog" { handleLog(message); return }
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

// MARK: - 刷写日志（存到「文件」App 的 mk-logs 目录）

extension StockBridge {

    private func logDir() -> URL? {
        guard let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("mk-logs", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private func fwDir() -> URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("mk-fw", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    /// 把生成的固件交给系统分享面板：可「存储到文件」或发给别人
    private func share(_ url: URL) {
        DispatchQueue.main.async { [weak self] in
            guard let host = self?.webView?.window?.rootViewController else { return }
            var top = host
            while let presented = top.presentedViewController { top = presented }
            let ac = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            if let pop = ac.popoverPresentationController {
                pop.sourceView = top.view
                pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
                pop.permittedArrowDirections = []
            }
            top.present(ac, animated: true)
        }
    }

    private func safeName(_ raw: String) -> String {
        let ok = raw.map { ch -> Character in
            if ch.isLetter || ch.isNumber || ch == "." || ch == "-" || ch == "_" { return ch }
            return "_"
        }
        let name = String(ok)
        return name.isEmpty ? "log.log" : name
    }

    private func runJS(_ code: String) {
        DispatchQueue.main.async { [weak self] in self?.webView?.evaluateJavaScript(code) }
    }

    func handleLog(_ message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let op = body["op"] as? String else { return }
        guard let dir = logDir() else { return }
        switch op {
        case "saveBrick", "saveLast":
            let name = safeName((body["name"] as? String) ?? "log.log")
            let text = (body["text"] as? String) ?? ""
            let url = dir.appendingPathComponent(name)
            try? text.data(using: .utf8)?.write(to: url, options: .atomic)
            sendList(dir)
        case "list":
            sendList(dir)
        case "clear":
            let fm = FileManager.default
            let items = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            for url in items where url.lastPathComponent.hasSuffix(".log") { try? fm.removeItem(at: url) }
            sendList(dir)
        case "clearBrick":
            let fm = FileManager.default
            let items = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            for url in items where url.lastPathComponent.hasPrefix("brick-") && url.pathExtension == "log" {
                try? fm.removeItem(at: url)
            }
            sendList(dir)
        case "remove":
            let name = safeName((body["name"] as? String) ?? "")
            if !name.isEmpty { try? FileManager.default.removeItem(at: dir.appendingPathComponent(name)) }
            sendList(dir)
        case "saveFw":
            let name = safeName((body["name"] as? String) ?? "light.fw")
            let b64 = (body["data"] as? String) ?? ""
            guard let data = Data(base64Encoded: b64), data.count > 1024 else {
                runJS("window.MK_onFwSavedError && MK_onFwSavedError(\"固件字节不完整\");")
                return
            }
            let dir2 = fwDir()
            let url = dir2.appendingPathComponent(name)
            do {
                try data.write(to: url, options: .atomic)
                runJS("window.MK_onFwSaved && MK_onFwSaved(\(jsString(url.lastPathComponent)),\(jsString(url.path)),\(data.count));")
                share(url)
            } catch {
                runJS("window.MK_onFwSavedError && MK_onFwSavedError(\(jsString(error.localizedDescription)));")
            }
        case "read":
            let name = safeName((body["name"] as? String) ?? "")
            let url = dir.appendingPathComponent(name)
            let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            runJS("window.MK_onLogText && MK_onLogText(\(jsString(name)),\(jsString(text)));")
        default:
            break
        }
    }

    private func sendList(_ dir: URL) {
        let fm = FileManager.default
        let items = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])) ?? []
        var rows: [[String: Any]] = []
        for url in items where url.lastPathComponent.hasSuffix(".log") {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            rows.append(["name": url.lastPathComponent, "size": size])
        }
        rows.sort { ($0["name"] as? String ?? "") > ($1["name"] as? String ?? "") }
        let data = (try? JSONSerialization.data(withJSONObject: rows, options: [])) ?? Data("[]".utf8)
        let json = String(data: data, encoding: .utf8) ?? "[]"
        runJS("window.MK_onLogs && MK_onLogs(\(json));")
    }
}
