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
  @AppStorage("appearance") private var appearance = StudioAppearance.system
  var body: some Scene {
    WindowGroup("Navie Lab", id: "main") {
      ContentView().environmentObject(lab).preferredColorScheme(appearance.scheme).environment(
        \.locale, Locale(identifier: "zh_CN")
      )
      .frame(minWidth: 500, minHeight: 460)
    }
    .windowStyle(.hiddenTitleBar)
    .defaultSize(width: 1120, height: 755)
    .commands {
      CommandGroup(replacing: .newItem) {}
    }
    Settings {
      SettingsView().environmentObject(lab).preferredColorScheme(appearance.scheme).environment(
        \.locale, Locale(identifier: "zh_CN"))
    }
    MenuBarExtra(isInserted: $menu) {
      MenuContent().environmentObject(lab).preferredColorScheme(appearance.scheme)
    } label: {
      Image(nsImage: LabNode(lab).image).accessibilityLabel("Navie Lab")
    }.menuBarExtraStyle(.window)
  }
}
