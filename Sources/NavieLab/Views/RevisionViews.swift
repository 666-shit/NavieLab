import NavieCore
import SwiftUI

struct RevisionLine: View {
  @EnvironmentObject var lab: LabModel
  let summary: RevisionSummary
  let entryID: String
  @State private var expanded = false
  @State private var version: Entry?
  @State private var problem: String?
  var body: some View {
    DisclosureGroup(isExpanded: $expanded) {
      VStack(alignment: .leading, spacing: 7) {
        if let version {
          Text(version.title).font(.headline).flowTitle()
          if !version.due.isEmpty { Text("截止 " + version.due).foregroundStyle(Theme.muted) }
          if !version.body.isEmpty { Text(version.body).lineSpacing(5) }
          if !version.detail.isEmpty { Text(version.detail).foregroundStyle(Theme.muted) }
        } else if let problem {
          Text(problem).foregroundStyle(Theme.problem)
        } else {
          ProgressView().controlSize(.small)
        }
      }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled).padding(
        .vertical, 6)
    } label: {
      VStack(alignment: .leading, spacing: 5) {
        Text("v\(summary.revision)  ·  \(summary.actor)  ·  \(summary.action)").fontWeight(.medium)
        Text(summary.updated.stamp + (summary.progress.map { "  ·  \($0)%" } ?? ""))
          .font(Theme.meta).foregroundStyle(Theme.muted).monospacedDigit()
        if !summary.note.isEmpty {
          Text(summary.note).foregroundStyle(Theme.accent).textSelection(.enabled)
        }
      }
    }.onChange(of: expanded) { _, show in
      guard show else {
        version = nil
        return
      }
      do {
        version = try lab.current().version(of: entryID, revision: summary.revision)
        if version == nil { problem = "找不到此版本" }
      } catch { problem = error.localizedDescription }
    }
  }
}

struct ConflictNotice: View {
  @EnvironmentObject private var desk: Desk
  let base: Entry
  let draft: Entry
  let latest: Entry
  var body: some View {
    let merge = DraftMerge(base: base, draft: draft, latest: latest)
    let labels = merge.external.map(\.label).joined(separator: "、")
    VStack(alignment: .leading, spacing: 8) {
      Text("\(latest.actor) 已写入 v\(latest.revision) · " + (labels.isEmpty ? "交接记录" : labels))
        .foregroundStyle(Theme.warm).lineLimit(3)
      if merge.overlap.isEmpty {
        Button("合并到草稿，稍后保存") { resolve(merge, keepLocal: true) }
      } else {
        let overlap = EditField.allCases.filter { merge.overlap.contains($0) }.map(\.label).joined(
          separator: "、")
        Text("同时修改了" + overlap + "。可在历史中核对最新版本。").foregroundStyle(Theme.muted)
        HStack(spacing: 18) {
          Button("冲突处用我的") { resolve(merge, keepLocal: true) }
          Button("用对方的") { resolve(merge, keepLocal: false) }
        }
      }
    }.font(Theme.meta).foregroundStyle(Theme.accent)
  }
  func resolve(_ merge: DraftMerge, keepLocal: Bool) {
    desk.original = latest
    desk.draft = merge.combined(keepLocal: keepLocal)
    desk.error = ""
    desk.next = nil
    desk.protect = false
  }
}
