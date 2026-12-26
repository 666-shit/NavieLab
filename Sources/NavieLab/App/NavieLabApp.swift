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
    MenuBarExtra(isInserted: $menu) {
      MenuContent().environmentObject(lab)
    } label: {
      Image(nsImage: LabNode(lab).image).accessibilityLabel("Navie Lab")
    }.menuBarExtraStyle(.window)
  }
}
