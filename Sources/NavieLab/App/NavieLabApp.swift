import NavieCore
import SwiftUI

final class Delegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    !(UserDefaults.standard.object(forKey: "menuBar") as? Bool ?? true)
  }
}
@main
struct NavieLabApp: App {
  @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
  @StateObject private var lab = LabModel()
  @AppStorage("menuBar") private var menu = true
  var body: some Scene {
    WindowGroup("Navie Lab", id: "main") {
      ContentView().environmentObject(lab).environment(\.locale, Locale(identifier: "zh_CN"))
        .frame(minWidth: 880, minHeight: 600)
    }
    .defaultSize(width: 1120, height: 755)
    .commands {
      CommandGroup(replacing: .newItem) {}
      SidebarCommands()
    }
    Settings {
      SettingsView().environmentObject(lab).environment(\.locale, Locale(identifier: "zh_CN"))
    }
    MenuBarExtra("Navie Lab", systemImage: "circle.hexagongrid", isInserted: $menu) {
      MenuContent().environmentObject(lab)
    }
  }
}

struct MenuContent: View {
  @EnvironmentObject var lab: LabModel
  @Environment(\.openWindow) private var openWindow
  var body: some View {
    Text(
      "进行中 \(lab.snapshot.tasks.filter{$0.phase == .active}.count)   ·   待确认 \(lab.snapshot.tasks.filter{$0.phase == .review}.count)"
    )
    Button("打开 Navie Lab") {
      NSApp.activate(ignoringOtherApps: true)
      if let win = NSApp.windows.first(where: {
        $0.canBecomeMain && $0.identifier?.rawValue.hasPrefix("main") == true
      }) {
        win.makeKeyAndOrderFront(nil)
      } else {
        openWindow(id: "main")
      }
    }
    SettingsLink { Text("设置…") }
    Divider()
    Button("退出 Navie Lab") { NSApp.terminate(nil) }.keyboardShortcut("q")
  }
}
