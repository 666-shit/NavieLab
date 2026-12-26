import NavieCore
import SwiftUI

struct EntryList: View {
  let title: String
  let items: [Entry]
  let open: (Entry) -> Void
  var kind: Kind?
  var body: some View {
    if items.isEmpty {
      ContentUnavailableView {
        Label("暂无\(title)", systemImage: kind.map { Page.kind($0).symbol } ?? "tray")
      } description: {
        if kind == .milestone { Text("记录自己做到了什么、依据是什么。任务完成不会自动计入成长。") }
      } actions: {
        if let kind { Button("新建" + kind.label) { open(Entry(kind)) } }
      }
    } else {
      List(items) { item in
        Button {
          open(item)
        } label: {
          EntryRow(item: item)
        }.buttonStyle(.plain)
      }.listStyle(.inset)
    }
  }
}

struct EntryRow: View {
  var item: Entry
  var body: some View {
    HStack(spacing: 14) {
      Image(systemName: item.kind.tracks ? item.phase.symbol : Page.kind(item.kind).symbol)
        .font(.title2).foregroundStyle(item.kind.tracks ? item.phase.color : .accentColor).frame(
          width: 26)
      VStack(alignment: .leading, spacing: 6) {
        Text(item.title).font(.headline).lineLimit(2)
        if !item.body.isEmpty { Text(item.body).foregroundStyle(.secondary).lineLimit(1) }
        Text("\(item.updated.stamp)   ·   \(item.actor)   ·   \(item.kind.label)").font(.caption)
          .foregroundStyle(.secondary)
      }
      Spacer()
      if item.kind.tracks {
        VStack(alignment: .trailing, spacing: 6) {
          Text(item.phase.label + "   \(item.progress)%").foregroundStyle(item.phase.color)
          if !item.due.isEmpty { Text(item.due + " 截止").foregroundStyle(.secondary) }
        }.font(.callout)
      }
      Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
    }.padding(.horizontal, 10).padding(.vertical, 9).contentShape(Rectangle())
  }
}

struct EventRow: View {
  let event: Event
  var extended = false
  var action: () -> Void
  var body: some View {
    Button(action: action) {
      HStack(alignment: .top, spacing: 11) {
        Image(systemName: Page.kind(event.entry.kind).symbol)
          .foregroundStyle(event.entry.kind == .milestone ? Color.green : Color.indigo)
          .frame(width: 30, height: 30).background(.indigo.opacity(0.09), in: Circle())
        VStack(alignment: .leading, spacing: 4) {
          HStack {
            Text(event.entry.actor + " · " + event.action).lineLimit(1)
            Spacer()
            Text(event.entry.updated.stamp).lineLimit(1)
          }.font(.caption).foregroundStyle(.secondary)
          Text(event.entry.title).lineLimit(2)
          if extended && !event.note.isEmpty {
            Text(event.note).lineLimit(3).foregroundStyle(.secondary)
          }
        }
      }.multilineTextAlignment(.leading).contentShape(Rectangle()).padding(.vertical, 3)
    }.buttonStyle(.plain)
  }
}

struct LogView: View {
  @EnvironmentObject var lab: LabModel
  var open: (Entry) -> Void
  var body: some View {
    List {
      Section("最近 80 次操作 · 打开记录可查看完整版本") {
        ForEach(lab.snapshot.events) { event in
          EventRow(event: event, extended: true) {
            if let e = lab.snapshot.items.first(where: { $0.id == event.entry.id }) { open(e) }
          }.padding(6)
        }
      }
    }.overlay {
      if lab.snapshot.events.isEmpty { ContentUnavailableView("暂无操作", systemImage: "clock") }
    }
  }
}

struct AgentsView: View {
  @EnvironmentObject var lab: LabModel
  var open: (Entry) -> Void
  @State var copied = false
  var agents: [String: [Entry]] { Dictionary(grouping: lab.snapshot.visible, by: { $0.actor }) }
  var body: some View {
    List {
      Section {
        VStack(alignment: .leading, spacing: 10) {
          Text("接入本地智能体").font(.title2.bold())
          Text("将接入说明交给能访问这台 Mac 的 Agent。它可通过 navie 读取任务、更新进度并留下交接说明。").foregroundStyle(.secondary)
          Text(lab.cliPath + " --help").font(.system(.callout, design: .monospaced)).textSelection(
            .enabled)
          HStack {
            Button(copied ? "已复制接入说明" : "复制接入说明") {
              let doc = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/AGENTS.md")
              lab.copy(
                "请先阅读 \(doc.path)，再执行 \(lab.cliPath) status 检查工作区，按需使用 list、show 和 history 了解上下文。所有写入标明真实 --agent 名称。仅在我的授权范围内工作。"
              )
              copied = true
            }.buttonStyle(.borderedProminent)
            Button("查看规范") {
              NSWorkspace.shared.open(
                Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/AGENTS.md"))
            }
          }
        }.padding(10)
      }
      Section("按最后更新者分组 · 名称由操作者声明，含本人和旧工作台") {
        ForEach(agents.keys.sorted(), id: \.self) { name in
          let entries = agents[name] ?? []
          DisclosureGroup {
            ForEach(entries) { e in
              Button {
                open(e)
              } label: {
                EntryRow(item: e)
              }.buttonStyle(.plain)
            }
          } label: {
            HStack {
              Label(name, systemImage: "person.crop.circle")
              Spacer()
              Text(
                "\(entries.count) 条记录 · \(entries.filter{$0.kind == .task && $0.phase == .done}.count) 项已完成任务"
              ).foregroundStyle(.secondary)
            }.padding(.vertical, 9)
          }
        }
      }
    }
  }
}
