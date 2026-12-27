import NavieCore
import SwiftUI

struct HandoffSummary: View {
  @EnvironmentObject var lab: LabModel
  let h: Handoff
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Eyebrow("交接  ·  " + h.fromActor)
      line("接棒人", h.toActor.isEmpty ? "未指定" : h.toActor)
      line("已完成", h.done)
      line("未完成", h.remaining)
      line("阻塞", h.blockers)
      line("下一步", h.nextStep)
      if !h.failedPaths.isEmpty { line("失败路径", h.failedPaths) }
      Button {
        if let text = try? Codec.encode(h.refs) { lab.copy(text) }
      } label: {
        Label(
          [h.refs.branch, h.refs.commit, "复制引用"].filter { !$0.isEmpty }.joined(separator: " · "),
          systemImage: "doc.on.doc"
        ).font(.caption.monospaced()).foregroundStyle(Theme.accent)
      }
    }
  }
  func line(_ key: String, _ value: String) -> some View {
    HStack(alignment: .firstTextBaseline) {
      Text(key).foregroundStyle(Theme.muted).frame(width: 60, alignment: .leading)
      Text(value.isEmpty ? "无" : value).textSelection(.enabled)
    }.font(.callout)
  }
}

struct HandoffLog: View {
  @EnvironmentObject var lab: LabModel
  let entryID: String
  @State private var lines: [HandoffLogLine] = []
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Eyebrow("交接日志")
      if lines.isEmpty {
        Text("还没有交接说明。每完成一步，写一句短说明并保存，日志会按时间留在这里。")
          .font(.callout).foregroundStyle(Theme.muted)
      } else {
        VStack(alignment: .leading, spacing: 0) {
          ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
            HStack(alignment: .top, spacing: 10) {
              VStack(spacing: 0) {
                Circle().fill(index == lines.count - 1 ? Theme.accent : Theme.muted.opacity(0.45))
                  .frame(width: 7, height: 7).padding(.top, 5)
                if index < lines.count - 1 {
                  Rectangle().fill(Theme.wire).frame(width: 1).frame(maxHeight: .infinity)
                }
              }.frame(width: 10)
              VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                  Text(line.time).font(Theme.meta).foregroundStyle(Theme.muted).monospacedDigit()
                  Text(line.actor).font(Theme.meta.weight(.medium))
                  Text(line.action).font(Theme.meta).foregroundStyle(Theme.muted)
                }
                Text(line.detail).font(.callout).textSelection(.enabled)
                  .frame(maxWidth: .infinity, alignment: .leading)
              }.padding(.bottom, index < lines.count - 1 ? 12 : 0)
            }
          }
        }
      }
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    .task { reload() }
    .onChange(of: lab.data.latestEventID) { _, _ in reload() }
  }
  private func reload() {
    do {
      let notes = try lab.current().revisions(for: entryID, limit: 80)
        .filter { !$0.note.isEmpty }
        .reversed()
      lines = notes.map {
        HandoffLogLine(
          id: "n-\($0.id)", time: $0.updated.stamp, actor: $0.actor, action: $0.action,
          detail: $0.note)
      }
    } catch {
      lines = []
    }
  }
}
private struct HandoffLogLine: Identifiable {
  let id, time, actor, action, detail: String
}
