import AppKit
import NavieCore
import SwiftUI

enum LabNode {
  case idle, active, attention
  @MainActor init(_ lab: LabModel) {
    let tasks = lab.snapshot.tasks
    if lab.problem != nil || tasks.contains(where: { $0.phase == .review }) {
      self = .attention
    } else if tasks.contains(where: { $0.phase == .active }) {
      self = .active
    } else {
      self = .idle
    }
  }
  var title: String {
    switch self {
    case .idle: return "空闲"
    case .active: return "进行中"
    case .attention: return "需要关注"
    }
  }
  var image: NSImage {
    let result = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
      NSColor.black.set()
      func stroke(_ path: NSBezierPath, _ width: CGFloat = 1.5) {
        path.lineWidth = width
        path.lineCapStyle = .round
        path.stroke()
      }
      func line(_ x: CGFloat, _ y: CGFloat, _ endX: CGFloat, _ endY: CGFloat, _ width: CGFloat) {
        let path = NSBezierPath()
        path.move(to: .init(x: x, y: y))
        path.line(to: .init(x: endX, y: endY))
        stroke(path, width)
      }
      func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> NSBezierPath {
        NSBezierPath(
          ovalIn: NSRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
      }
      stroke(
        NSBezierPath(
          roundedRect: NSRect(x: 2.5, y: 2.5, width: 13, height: 13), xRadius: 3.5, yRadius: 3.5))
      switch self {
      case .idle:
        dot(6.5, 6.5, 1.6).fill()
        stroke(dot(11.5, 11.5, 1.8), 1.3)
      case .active:
        line(6.5, 6.5, 11.5, 11.5, 1.5)
        dot(6.5, 6.5, 1.8).fill()
        dot(11.5, 11.5, 1.8).fill()
      case .attention:
        line(9, 12.8, 9, 8.2, 1.6)
        dot(9, 5.8, 1.1).fill()
      }
      return true
    }
    result.isTemplate = true
    result.accessibilityDescription = "Navie Lab · " + title
    return result
  }
}

struct MenuContent: View {
  @EnvironmentObject var lab: LabModel
  @Environment(\.openWindow) private var openWindow
  @Environment(\.accessibilityReduceTransparency) private var opaque
  var body: some View {
    let node = LabNode(lab)
    let active = lab.snapshot.tasks.filter { $0.phase == .active }.count
    let review = lab.snapshot.tasks.filter { $0.phase == .review }.count
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Image(nsImage: node.image)
        Text("Navie Lab").font(Theme.section)
        Spacer()
        Text(lab.problem == nil ? node.title : "工作区异常").foregroundStyle(Theme.muted)
      }
      Text("进行中 \(active)   ·   待确认 \(review)").monospacedDigit().foregroundStyle(Theme.muted)
      Divider()
      HStack {
        Button("新建任务") { reveal(.create) }.disabled(lab.home == nil)
        Button("查看待审") { reveal(.review) }
        Spacer()
        Button {
          lab.refresh()
        } label: {
          Image(systemName: "arrow.clockwise")
        }.help("刷新").accessibilityLabel("刷新")
      }
      Divider()
      HStack {
        Button("打开主窗口") { reveal(nil) }
        Spacer()
        SettingsLink { Text("设置…") }
        Button("退出") { NSApp.terminate(nil) }.keyboardShortcut("q")
      }.buttonStyle(.plain)
    }.padding(16).frame(width: 320)
      .background { if opaque { Theme.surface } else { Rectangle().fill(.regularMaterial) } }
      .font(Theme.body).foregroundStyle(Theme.ink)
  }
  private func reveal(_ action: LabRequest?) {
    NSApp.activate(ignoringOtherApps: true)
    if let window = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix("main") == true }
    ) {
      if window.isMiniaturized { window.deminiaturize(nil) }
      window.makeKeyAndOrderFront(nil)
    } else {
      openWindow(id: "main")
    }
    lab.request = action
  }
}
