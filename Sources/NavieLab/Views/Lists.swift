import NavieCore
import SwiftUI

struct RecordLine: View {
  @EnvironmentObject var lab: LabModel
  @EnvironmentObject var desk: Desk
  let item: Entry
  var body: some View {
    if item.kind == .task && !item.archived {
      TaskLine(item: item, open: desk.open, toggle: { desk.toggle($0, lab: lab) }, showPhase: true)
    } else {
      let growth = item.kind == .milestone
      Button {
        desk.open(item)
      } label: {
        HStack(spacing: 14) {
          Image(systemName: Page.kind(item.kind).symbol).foregroundStyle(
            growth ? Theme.positive : Theme.muted
          ).frame(width: 24)
          Text(item.title).font(.body.weight(.medium)).flowTitle()
          Spacer(minLength: 0)

          if growth {
            Text(item.created.formatted(.dateTime.year().month().day())).foregroundStyle(
              Theme.muted
            ).font(Theme.meta).monospacedDigit()
          } else {
            if item.kind.tracks {
              Chip(title: "\(item.phase.label) · \(item.progress)%")
            } else {
              CaptionTime(date: item.updated)
            }
          }
        }.padding(.vertical, 7).frame(minHeight: 44).contentShape(Rectangle())
      }.help(
        [item.title, item.body, item.detail, item.due].filter { !$0.isEmpty }.joined(
          separator: "\n"
        ).prefix(300).description
      ).modifier(HoverRowModifier(item: item)).id(item.id).contextMenu {
        Button("复制 ID") { lab.copy(item.id) }
      }
    }
  }
}

struct AgentsView: View {
  @EnvironmentObject var desk: Desk
  @EnvironmentObject var lab: LabModel
  @State var copied = false
  @AppStorage("agentGroupByCreator") private var byCreator = false
  var body: some View {
    let agents = Dictionary(grouping: lab.snapshot.visible, by: { byCreator ? $0.author : $0.actor })
    VStack(alignment: .leading, spacing: 10) {
      Text("接入本地智能体").font(.title2.bold())
      Text("将接入说明交给能访问这台 Mac 的 Agent。它可通过 navie 读取任务、更新进度并留下交接说明。").foregroundStyle(Theme.muted)
      Text(lab.cliPath + " --help").font(.system(.callout, design: .monospaced)).textSelection(
        .enabled)
      HStack {
        Button(copied ? "已复制接入说明" : "复制接入说明") {
          let doc = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/AGENTS.md")
          lab.copy(
            "请先阅读 \(doc.path)，再执行 \(lab.cliPath) status 检查工作区，用 ready、brief 检查任务并 claim 认领。每完成一个步骤，用简短的话写入交接说明。ask 提问，prove 留证，handoff 交接后 release。提交 review 等待用户验收。工作结束后可用 board 只读观察多次，想说才用 post 留言；不留言也是合法收尾。所有写入标明真实 --agent 名称。仅在我的授权范围内工作。"
          )
          copied = true
        }.buttonStyle(PrimaryAction())
        Button("查看规范") {
          NSWorkspace.shared.open(
            Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/AGENTS.md"))
        }
      }
    }.padding(12)
    HStack {
      Picker("智能体分组方式", selection: $byCreator) {
        Text("按最后更新者").tag(false)
        Text("按创建者").tag(true)
      }.pickerStyle(.segmented).fixedSize().accessibilityLabel("智能体分组方式")
      Spacer()
    }.padding(.horizontal, 12).padding(.top, 4)
    Text(
      byCreator
        ? "按创建者分组 · 归属不随保存操作漂移 · 名称由操作者声明"
        : "按最后更新者分组 · 名称由操作者声明"
    ).font(Theme.meta).foregroundStyle(Theme.muted).padding(.horizontal, 12).padding(.vertical, 8)
    ForEach(agents.keys.sorted(), id: \.self) { name in
      let entries = agents[name] ?? []
      let key = (byCreator ? "author-" : "agent-") + name
      DisclosureGroup(isExpanded: desk.expanded(key)) {
        ForEach(entries) { item in
          VStack(alignment: .leading, spacing: 0) {
            RecordLine(item: item)
            Text(
              "创建者 \(item.author.isEmpty ? "未知" : item.author) · 最后更新者 \(item.actor.isEmpty ? "未知" : item.actor)"
            ).font(Theme.meta).foregroundStyle(Theme.muted).padding(.leading, 38).padding(.bottom, 4)
          }
        }
      } label: {
        HStack {
          Text(name).font(Theme.section)
          Spacer()
          Text(
            "\(entries.count) 条记录 · \(entries.filter{$0.kind == .task && $0.phase == .done}.count) 项已完成任务"
          ).foregroundStyle(Theme.muted)
        }.padding(.vertical, 12).modifier(RowSelection(key: key))
      }.padding(.horizontal, 12)
    }
  }
}
