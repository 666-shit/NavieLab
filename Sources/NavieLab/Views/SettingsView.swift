import NavieCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
  @EnvironmentObject private var lab: LabModel
  @AppStorage("menuBar") private var menu = true
  @AppStorage("language") private var language = "zh-Hans"
  @State private var message = ""
  @State private var failed = false
  @State private var preview = ""
  @State private var source: URL?
  @State private var confirm = false
  var body: some View {
    Form {
      Section("通用") {
        Picker("界面语言", selection: $language) {
          Text("简体中文").tag("zh-Hans")
          Text("English（后续版本）").tag("en").disabled(true)
        }
        Toggle("关闭主窗口后保留菜单栏图标", isOn: $menu)
        Text("使用 ⌘Q 可完全退出。其他智能体仍可通过命令行读写。").foregroundStyle(.secondary).font(.callout)
      }
      Section("本地工作区") {
        Text(lab.home?.path ?? "尚未选择目录").textSelection(.enabled).font(.callout)
        HStack {
          Button("在访达中显示") { if let folder = lab.home { NSWorkspace.shared.open(folder) } }
            .disabled(lab.home == nil)
          Button("切换目录…") { chooseFolder() }
          Button("使用默认目录") {
            perform {
              try lab.open(Workspace.standard)
              return "已切换到默认目录"
            }
          }
        }
        Text("切换会打开或创建独立工作区，原有文件不会自动搬迁。").font(.callout).foregroundStyle(.secondary)
      }
      Section("数据管理") {
        HStack {
          Button("立即备份") {
            perform {
              let file = try lab.current().backup()
              NSWorkspace.shared.activateFileViewerSelecting([file])
              return "备份已校验：" + file.lastPathComponent
            }
          }
          Button("从旧工作台导入…") { chooseSource() }
          Button("导出 Markdown…") { export() }
        }.disabled(lab.home == nil)
        Text("备份包含所有修订和归档记录。导入前可预览数量，重复记录会跳过。").font(.callout).foregroundStyle(.secondary)
      }
      if !message.isEmpty {
        Text(message).foregroundStyle(failed ? Color.red : Color.secondary).textSelection(.enabled)
      }
    }.formStyle(.grouped).frame(width: 535, height: 510)
      .alert("从旧工作台导入？", isPresented: $confirm) {
        Button("取消", role: .cancel) {}
        Button("备份并导入") {
          guard let source else { return }
          perform {
            let report = try lab.current().legacy(source, apply: true)
            lab.refresh()
            return "导入 \(report.total) 条，跳过 \(report.skipped) 条。"
          }
        }
      } message: {
        Text(preview)
      }
  }
  func perform(_ block: () throws -> String) {
    do {
      message = try block()
      failed = false
    } catch {
      message = error.localizedDescription
      failed = true
    }
  }
  func chooseFolder() {
    let p = NSOpenPanel()
    p.canChooseDirectories = true
    p.canChooseFiles = false
    p.canCreateDirectories = true
    p.prompt = "切换到此工作区"
    if p.runModal() == .OK, let url = p.url {
      perform {
        try lab.open(url)
        return "已切换工作区"
      }
    }
  }
  func chooseSource() {
    let p = NSOpenPanel()
    p.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Documents/Codex/个人AI工作台/data")
    p.prompt = "预览"
    if p.runModal() == .OK, let url = p.url {
      perform {
        let r = try lab.current().legacy(url)
        if r.total == 0 { return "没有新增记录，已跳过 \(r.skipped) 条。" }
        let counts = Kind.allCases.compactMap { k in
          r.counts[k.rawValue].map { k.label + " " + String($0) + " 条" }
        }.joined(separator: "，")
        preview = counts + "。\n跳过 \(r.skipped) 条。原库保持只读，导入后两个工作区独立。"
        source = url
        confirm = true
        return ""
      }
    }
  }
  func export() {
    let p = NSSavePanel()
    p.nameFieldStringValue = "NavieLab.md"
    p.allowedContentTypes = [.init(filenameExtension: "md") ?? .plainText]
    if p.runModal() == .OK, let url = p.url {
      perform {
        let data = try lab.current().snapshot().items
        let text = data.map { e in
          "# \(e.title)\n\n\(e.kind.label) · \(e.archived ? "已归档":e.actor) · \(e.updated.ISO8601Format())\n\n"
            + (e.kind.tracks ? "\(e.phase.label) · \(e.progress)%  \(e.due)\n\n" : "") + e.body
            + "\n\n" + e.kind.field + "：" + e.detail
        }.joined(separator: "\n\n---\n\n")
        try text.write(to: url, atomically: true, encoding: .utf8)
        return "已导出 \(data.count) 条记录（含归档）"
      }
    }
  }
}
