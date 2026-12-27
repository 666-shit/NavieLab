import ImageIO
import NavieCore
import SwiftUI

struct Evidence: View {
  @EnvironmentObject var lab: LabModel
  @EnvironmentObject var desk: Desk
  let item: Entry
  @State private var list: [Proof] = []
  func assess(_ accept: Bool) {
    do {
      let saved = try lab.current().adjudicate(item.id, rev: item.revision, accept: accept)
      desk.reset()
      desk.undoItems = []
      if accept { desk.undoAccepted = saved }
      desk.message = accept ? "已验收" : "已退回修改"
      lab.refresh()
    } catch { desk.error = error.localizedDescription }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if !list.isEmpty {
        Eyebrow("成果与证据  ·  \(list.count)")
        ForEach(list) { p in
          VStack(alignment: .leading, spacing: 5) {
            Button {
              if let home = lab.home, let file = p.file(in: home) {
                if FileManager.default.fileExists(atPath: file.path) {
                  NSWorkspace.shared.activateFileViewerSelecting([file])
                } else {
                  desk.error = "未找到证据附件，请核对工作区。"
                }
              } else {
                lab.copy(p.ref)
              }
            } label: {
              HStack {
                Image(
                  systemName: [
                    "commit": "point.3.connected.trianglepath.dotted", "test": "checklist",
                    "build": "hammer", "url": "link", "screenshot": "photo",
                  ][p.kind] ?? "doc")
                Text(p.ref + (p.exitCode.map { " · exit \($0)" } ?? "")).font(
                  .system(.callout, design: .monospaced)
                ).lineLimit(2).truncationMode(.middle)
                Spacer()
                Circle().fill(
                  [
                    "accepted": Theme.positive, "evidenced": Theme.accent,
                    "rejected": Theme.problem,
                  ][p.state] ?? Theme.muted
                ).frame(width: 7, height: 7).accessibilityLabel(p.state)
              }
            }.help(p.state + " · " + p.ref)
            if !p.command.isEmpty {
              Button("复制复验命令") { lab.copy(p.command) }.font(Theme.meta).foregroundStyle(
                Theme.accent
              ).help(p.command)
            }
            if !p.output.isEmpty {
              DisclosureGroup("输出") {
                Text(p.output).font(.caption.monospaced()).textSelection(.enabled)
              }.font(Theme.meta)
            }
          }
        }
        let shots = list.filter { $0.kind == "screenshot" }.sorted { a, b in
          func order(_ ref: String) -> Int {
            let s = ref.lowercased()
            let dark = s.contains("dark") || s.contains("night") || s.contains("深色")
            let before = s.contains("before") || s.contains("改前")
            let after = s.contains("after") || s.contains("改后")
            return (dark ? 2 : 0) + (before ? 0 : after ? 1 : 0)
          }
          return order(a.ref) < order(b.ref)
        }
        if !shots.isEmpty, let home = lab.home {
          LazyVGrid(
            columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8
          ) {
            ForEach(shots) { p in
              if let file = p.file(in: home) { ProofImage(url: file, caption: p.ref) }
            }
          }
        }
      }
      if item.phase == .review && !item.archived {
        let hasProof = list.contains { ["claimed", "evidenced"].contains($0.state) }
        let blocked = lab.data.queue.contains { $0.entryID == item.id && $0.blocking }
        if blocked || !hasProof {
          Text(blocked ? "请先处理阻塞问题" : "等待补充交付证据").foregroundStyle(Theme.muted).font(Theme.meta)
        }
        HStack(spacing: 16) {
          Button("验收") { assess(true) }.buttonStyle(PrimaryAction()).disabled(!hasProof || blocked)
          Button("退回修改") { assess(false) }.foregroundStyle(Theme.warm).disabled(blocked)
        }.disabled(desk.dirty)
      }
    }.task(id: item.revision) {
      do { list = try lab.current().proofs(item.id) } catch {
        desk.error = error.localizedDescription
      }
    }
  }
}
struct ProofImage: View {
  let url: URL
  let caption: String
  @State private var preview: CGImage?
  var body: some View {
    Button {
      NSWorkspace.shared.activateFileViewerSelecting([url])
    } label: {
      VStack(alignment: .leading) {
        if let preview {
          Image(decorative: preview, scale: 1).resizable().scaledToFit()
        } else {
          Image(systemName: "photo")
        }
        Text(caption).font(Theme.meta).lineLimit(1)
      }
    }.task(id: url) {
      let file = url
      preview = await Task.detached(priority: .utility) {
        guard let src = CGImageSourceCreateWithURL(file as CFURL, nil) else {
          return nil as CGImage?
        }
        return CGImageSourceCreateThumbnailAtIndex(
          src, 0,
          [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 640,
            kCGImageSourceCreateThumbnailWithTransform: true,
          ] as CFDictionary)
      }.value
    }
  }
}
