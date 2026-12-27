import NavieCore
import SwiftUI

struct Dashboard: View {
  @EnvironmentObject var lab: LabModel
  @Environment(\.accessibilityReduceMotion) private var reduce
  let compact: Bool
  var open: (Entry) -> Void
  var go: (Page) -> Void
  var toggle: (Entry) -> Void
  private var focus: [Entry] { lab.data.focus }
  var body: some View {
    LazyVStack(alignment: .leading, spacing: 0) {
      let layout =
        compact
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        : AnyLayout(HStackLayout(spacing: 20))
      layout {
        VStack(alignment: .leading, spacing: 10) {
          Text(String(focus.count)).font(Theme.metric).lineLimit(1).minimumScaleFactor(0.65)
            .contentTransition(.numericText()).animation(
              reduce ? nil : .snappy(duration: 0.22), value: focus.count)
          Eyebrow("ACTIVE TASKS")
          Text("\(lab.data.actors) 位智能体参与 · \(lab.data.review) 项待确认")
            .font(.system(size: 13)).foregroundStyle(Theme.muted).lineLimit(1).minimumScaleFactor(
              0.8)
        }.frame(minWidth: 162, maxWidth: 240, alignment: .leading)
        if !compact { Spacer(minLength: 0) }
        PulseTrack(
          compact: compact,
          events: lab.pulses,
          open: { id in if let e = lab.snapshot.items.first(where: { $0.id == id }) { open(e) } },
          log: { go(.log) }
        )
        .frame(maxWidth: .infinity)
      }.padding(.horizontal, compact ? 20 : 32).frame(height: compact ? 264 : 210).frame(
        maxWidth: .infinity
      )
      .background(Glaze()).padding(.bottom, 32)
      NeedsYou()
      HStack(spacing: 12) {
        Button {
          go(.kind(.task))
        } label: {
          Eyebrow("IN FOCUS")
        }.help("查看未完成任务")
        Spacer()
        if !lab.data.reminders.isEmpty {
          Button {
            go(.reminders)
          } label: {
            HStack(spacing: 10) {
              if lab.data.overdue > 0 {
                Text("逾期 \(lab.data.overdue)").foregroundStyle(Theme.problem)
              }
              Text("7 天内到期 \(lab.data.reminders.count-lab.data.overdue)").foregroundStyle(
                Theme.muted)
            }.font(Theme.meta).monospacedDigit()
          }.help("查看到期提醒")
        }
      }.padding(.horizontal, 16).padding(.bottom, 8)
      if focus.isEmpty {
        Text(lab.data.completed.isEmpty ? "按 ⌘N 新建任务，或用 ⌘K 导入旧工作台。" : "待办已清空").foregroundStyle(
          Theme.muted
        )
        .padding(16)
      }
      ForEach(focus) { e in TaskLine(item: e, open: open, toggle: toggle) }
      let done = lab.data.completed
      if !done.isEmpty {
        Eyebrow("COMPLETED  ·  \(done.count)").padding(.horizontal, 16).padding(.top, 28).padding(
          .bottom, 8)
        ForEach(done) { e in TaskLine(item: e, open: open, toggle: toggle) }
      }
    }
  }
}

struct TaskLine: View {
  let item: Entry
  let open: (Entry) -> Void
  let toggle: (Entry) -> Void
  var showPhase = false
  @EnvironmentObject private var lab: LabModel
  @EnvironmentObject private var desk: Desk
  var pressed: Bool { desk.pending[item.id] == item.revision }
  @Environment(\.accessibilityReduceMotion) private var reduce
  var body: some View {
    let complete = item.phase == .done
    HStack(spacing: 10) {
      Button {
        toggle(item)
      } label: {
        Group {
          if item.phase == .review {
            Image(systemName: "clock").font(.system(size: 17)).foregroundStyle(Theme.warm)
          } else {
            Mark(checked: pressed != complete)
          }
        }.scaleEffect(pressed ? 1.12 : 1)
          .animation(reduce ? nil : .spring(duration: 0.22, bounce: 0.28), value: pressed)
          .frame(width: 28, height: 38).contentShape(Rectangle())
      }.disabled(pressed).accessibilityLabel(
        (complete ? "重新打开" : item.phase == .review ? "查看验收" : "提交验收") + item.title)
      Button {
        open(item)
      } label: {
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 12) {
            title.frame(minWidth: 156, idealWidth: 184, maxWidth: .infinity, alignment: .leading)
            metadata.fixedSize(horizontal: true, vertical: false)
          }
          VStack(alignment: .leading, spacing: 6) {
            title
            metadata
          }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.vertical, 7).frame(minHeight: 44).contentShape(Rectangle())
      }.help(
        item.title + " · " + item.actor + " · " + item.updated.stamp + " · " + item.phase.label
          + " · " + String(item.progress) + "%")
    }.buttonStyle(.plain).modifier(HoverRowModifier(item: item))
      .id(item.id)
      .contextMenu {
        Button("编辑任务") { open(item) }
        Button(complete ? "重新打开" : item.phase == .review ? "查看验收" : "提交验收") { toggle(item) }
      }
  }
  private var title: some View {
    HStack(alignment: .firstTextBaseline, spacing: 7) {
      let priority = item.effectivePriority
      if priority != .none {
        Text(priority.label).font(Theme.meta.weight(.medium)).fixedSize()
          .foregroundStyle(priority.rank >= 3 ? Theme.warm : Theme.muted)
          .accessibilityLabel("优先级" + priority.label)
      }
      Text(item.displayTitle).font(.body.weight(.medium)).flowTitle()
    }
  }
  @ViewBuilder private var metadata: some View {
    Group {
      if let status = lab.data.dates.bucket(for: item), status != .later || showPhase {
        DueLabel(due: item.due, status: status)
      } else if item.phase == .review {
        Chip(title: "待验收 · 证据 " + String(lab.data.proofCounts[item.id] ?? 0))
      } else if item.phase == .done {
        CaptionTime(date: item.completed ?? item.updated)
      } else if showPhase || item.phase == .active {
        Text("\(item.phase.label) · \(item.progress)%").font(Theme.meta).monospacedDigit()
          .foregroundStyle(Theme.muted)
      } else if let h = lab.data.handoffs[item.id], !h.claimedBy.isEmpty {
        Chip(title: h.claimedBy).frame(maxWidth: 96).help("已认领 · " + h.claimedBy)
      } else {
        CaptionTime(date: item.updated)
      }
    }
  }
}

struct DueLabel: View {
  let due: String
  let status: DueWindow.Bucket
  var body: some View {
    let date = String(due.suffix(5)).replacingOccurrences(of: "-", with: "/")
    Text(status == .overdue ? "逾期 " + date : status == .today ? "今天到期" : date + " 到期")
      .foregroundStyle(
        status == .overdue ? Theme.problem : status == .today ? Theme.warm : Theme.muted
      )
      .font(Theme.meta).monospacedDigit().fixedSize().help("截止 " + due)
  }
}
