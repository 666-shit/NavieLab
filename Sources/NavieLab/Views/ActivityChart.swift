import NavieCore
import SwiftUI
import WebKit

// No user-provided strings, disk access, network, or JavaScript bridge.
struct ActivityChart: NSViewRepresentable {
  var tasks: [Entry]
  var days: Int
  final class Coordinator { var last = "" }
  func makeCoordinator() -> Coordinator { Coordinator() }
  func makeNSView(context: Context) -> WKWebView {
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.defaultWebpagePreferences.allowsContentJavaScript = false
    let view = WKWebView(frame: .zero, configuration: config)
    view.setValue(false, forKey: "drawsBackground")
    return view
  }
  func updateNSView(_ view: WKWebView, context: Context) {
    let cal = Calendar.current
    let today = cal.startOfDay(for: Date())
    let counts = Dictionary(
      grouping: tasks.compactMap(\.completed), by: { cal.startOfDay(for: $0) }
    ).mapValues(\.count)
    let values = (1 - days...0).map { i -> (String, Int) in
      let d = cal.date(byAdding: .day, value: i, to: today)!
      return ("\(cal.component(.month,from:d))/\(cal.component(.day,from:d))", counts[d] ?? 0)
    }
    let peak = max(1, values.map { $0.1 }.max() ?? 0)
    let bars = values.enumerated().map { i, v in
      let label = i == days - 1 ? "今天" : (days == 7 || i % 7 == 0 && i < 25 ? v.0 : "")
      let tip = "\(v.0) 完成 \(v.1) 项"
      return """
        <div tabindex="0" aria-label="\(tip)" title="\(tip)" class="col">
        <i style="height:\(v.1*77/peak)%;opacity:\(v.1==0 ? "0.22":"1")"></i>
        <b>\(label)</b><span>\(v.1)</span></div>
        """
    }.joined()
    let html = """
      <!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none';style-src 'unsafe-inline'">
      <style>
      :root{color-scheme:light dark}body{margin:0;overflow:hidden;font:12px -apple-system;color:#687281}
      @media(prefers-color-scheme:dark){body{color:#b3bccc}}
      main{display:flex;height:calc(100vh - 50px);margin:5px 0 20px;background:repeating-linear-gradient(to top,#8791b42b 0px 1px,transparent 1px 33.33%)}
      .col{flex:1;display:flex;flex-direction:column-reverse;align-items:center;position:relative}
      .col:hover,.col:focus{background:#768cff13;border-radius:5px}
      i{width:54%;min-height:3px;max-width:29px;background:linear-gradient(#579bff,#4863df);border-radius:5px 5px 2px 2px}
      b{font-size:10px;font-weight:400;position:absolute;bottom:-18px;white-space:nowrap}
      span{font-size:11px;padding-bottom:3px;visibility:hidden}
      i:not([style*="opacity:0.22"])~span,.col:hover span,.col:focus span{visibility:visible}
      </style><body>近 \(days) 天共完成 \(values.map{$0.1}.reduce(0,+)) 项任务<main>\(bars)</main></body></html>
      """
    if html != context.coordinator.last {
      view.loadHTMLString(html, baseURL: nil)
      context.coordinator.last = html
    }
  }
}
