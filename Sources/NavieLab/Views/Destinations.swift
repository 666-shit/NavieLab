import NavieCore
import SwiftUI

struct Destinations: View {
  @EnvironmentObject var lab: LabModel
  @EnvironmentObject var desk: Desk
  var body: some View {
    let data = lab.snapshot
    LazyVStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .firstTextBaseline, spacing: 12) {
        if !desk.page.isPrimary {
          Button {
            desk.go(desk.page.backPage)
          } label: {
            Label("返回", systemImage: "chevron.left").font(Theme.meta.weight(.medium))
              .foregroundStyle(Theme.accent)
          }.help("返回上一层").accessibilityLabel("返回")
        }
        Text(desk.page.title).font(Theme.title)
        Spacer()
        if case .kind(let k) = desk.page, k.tracks {
          if k == .task {
            Button(desk.sortDue ? "按更新时间" : "按截止日期") { desk.sortDue.toggle() }.font(Theme.meta)
              .foregroundStyle(Theme.muted)
          }
          Menu {
            Button("全部状态") {
              desk.onlyOpen = false
              desk.phase = nil
            }
            if k == .task {
              Button("未完成") {
                desk.phase = nil
                desk.onlyOpen = true
              }
            }
            ForEach(Phase.allCases) { p in
              Button(p.label) {
                desk.onlyOpen = false
                desk.phase = p
              }
            }
          } label: {
            Text(desk.onlyOpen ? "未完成" : desk.phase?.label ?? "全部状态")
          }.fixedSize().menuStyle(.borderlessButton)
        }
      }.padding(.horizontal, 12).padding(.bottom, 24)
      switch desk.page {
      case .kind(let k):
        let records = desk.records(lab.data, kind: k)
        if k == .task && !lab.data.reminders.isEmpty && desk.phase != .done {
          Button {
            desk.go(.reminders)
          } label: {
            HStack {
              Text("已逾期 \(lab.data.overdue)").foregroundStyle(
                lab.data.overdue > 0 ? Theme.problem : Theme.muted)
              Text("7 天内到期 \(lab.data.reminders.count - lab.data.overdue)").foregroundStyle(
                Theme.muted)
              Image(systemName: "chevron.right")
            }.font(Theme.meta).monospacedDigit().padding(12)
          }.help("查看全部到期提醒")
        }
        if !k.tracks {
          HStack(spacing: 14) {
            ForEach([Kind.knowledge, .note, .prompt, .idea, .milestone]) { kind in
              Button(Page.kind(kind).title) { desk.go(.kind(kind)) }.accessibilityLabel(
                Page.kind(kind).title
              ).accessibilityAddTraits(k == kind ? .isSelected : [])
                .foregroundStyle(k == kind ? Theme.accent : Theme.muted)
                .fontWeight(k == kind ? .semibold : .regular)
            }
          }.padding(.horizontal, 12).padding(.bottom, 22)
        }
        if records.isEmpty {
          Text(k == .milestone ? "记录一次实践，以及改变你判断的证据。" : "这里还没有符合条件的记录。").foregroundStyle(
            Theme.muted
          ).padding(12)
          Button("新建" + k.label) { desk.open(Entry(k)) }.foregroundStyle(Theme.accent).padding(12)
        } else if k == .project {
          ProjectsView(projects: records)
        } else {
          ForEach(records) { RecordLine(item: $0) }
        }
      case .archive:
        let archived = data.items.filter(\.archived)
        Button {
          desk.chooseFiles(lab)
        } label: {
          Label("拖入文件或按 ⌘O 归档副本", systemImage: "arrow.down.doc").font(Theme.meta).foregroundStyle(
            Theme.muted)
        }.padding(12)
        if archived.isEmpty { Text("暂无归档").foregroundStyle(Theme.muted).padding(12) }
        ForEach(archived) { RecordLine(item: $0) }
      case .schedule, .reminders:
        let alert = desk.page == .reminders
        let items =
          alert
          ? lab.data.reminders
          : data.visible.filter { !$0.due.isEmpty }.sorted(by: DueWindow.earlier)
        let groups = Dictionary(grouping: items, by: \.due)
        if alert && !items.isEmpty {
          Text("已逾期和未来 7 天内到期的未完成任务（含今天）").font(Theme.meta).foregroundStyle(Theme.muted).padding(12)
        }
        if groups.isEmpty {
          Text(alert ? "没有逾期或近 7 天到期的任务。" : "给任务或项目设置截止日期后，日程会显示在这里。").foregroundStyle(Theme.muted)
            .padding(12)
        }
        ForEach(groups.keys.sorted(), id: \.self) { day in
          Eyebrow(day).padding(12)
          ForEach(groups[day] ?? []) { RecordLine(item: $0) }
        }
      case .agents: AgentsView()
      case .board: BoardView(messages: lab.data.messages)
      case .log:
        Text(data.events.isEmpty ? "还没有操作，保存后将在这里显示记录。" : "最近 80 次操作 · 点击记录查看完整历史").font(Theme.meta)
          .foregroundStyle(Theme.muted).padding(12)
        ForEach(data.events) { event in
          Button {
            if let current = data.items.first(where: { $0.id == event.entry.id }) {
              desk.open(current)
            }
          } label: {
            VStack(alignment: .leading, spacing: 5) {
              HStack {
                Text(event.entry.actor + " · " + event.action)
                Spacer()
                Text(event.entry.updated.stamp).monospacedDigit()
              }.font(Theme.meta).foregroundStyle(Theme.muted)
              Text(event.entry.title).flowTitle()
              if !event.note.isEmpty { Text(event.note).foregroundStyle(Theme.muted).lineLimit(3) }
            }.padding(.vertical, 10).multilineTextAlignment(.leading).modifier(HoverRowModifier())
          }.modifier(RowSelection(key: "log-\(event.id)"))
        }
      case .trend: ActivityHistory()
      case .home: EmptyView()
      }
    }
  }
}
