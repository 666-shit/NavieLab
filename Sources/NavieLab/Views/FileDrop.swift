import NavieCore
import SwiftUI

extension Desk {
  func chooseFiles(_ lab: LabModel) {
    palette = false
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = true
    panel.canChooseDirectories = false
    panel.prompt = "复制并归档"
    panel.message = "将文件副本存入当前工作区，原件保留在原处。"
    guard let window = NSApp.keyWindow else { return }
    panel.beginSheetModal(for: window) { response in
      if response == .OK { self.receive(panel.urls, lab: lab) }
    }
  }

  func receive(_ urls: [URL], lab: LabModel) {
    guard !importing, let home = lab.home, !urls.isEmpty else { return }
    let token = lab.token
    importing = true
    Task { @MainActor in
      defer { importing = false }
      let copy = Task.detached(priority: .userInitiated) {
        guard
          FileManager.default.fileExists(atPath: home.appendingPathComponent("navie.sqlite3").path)
        else { throw LabError("工作区离线，未归档") }
        return try Store(home).archiveFiles(urls, by: "我")
      }
      let result = await copy.result
      guard lab.token == token else { return }
      do {
        let files = try result.get()
        undoItems = files.map { record in
          var item = record
          item.archived = false
          return item
        }
        message = "已归档 \(files.count) 个文件 · 撤销可移至笔记"
        lab.refresh()
        if !dirty { go(.archive) }
      } catch {
        message = error.localizedDescription
        undoItems = []
      }
    }
  }
}

struct FileDrop: ViewModifier {
  @EnvironmentObject var desk: Desk
  @EnvironmentObject var lab: LabModel
  @State private var targeted = false
  func body(content: Content) -> some View {
    content.overlay {
      if targeted || desk.importing {
        HStack(spacing: 10) {
          if desk.importing {
            ProgressView().controlSize(.small)
          } else {
            Image(systemName: "arrow.down.doc")
          }
          Text(desk.importing ? "正在归档文件…" : "松开以归档副本 · 保留原件")
        }.padding(20).background(Glaze()).allowsHitTesting(false)
      }
    }
    .dropDestination(for: URL.self) { urls, _ in
      guard !desk.importing, lab.home != nil, !urls.isEmpty else { return false }
      desk.receive(urls, lab: lab)
      return true
    } isTargeted: {
      targeted = $0
    }
  }
}
