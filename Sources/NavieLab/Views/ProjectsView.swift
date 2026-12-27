import NavieCore
import SwiftUI

struct ProjectsView: View {
  @EnvironmentObject private var lab: LabModel
  @EnvironmentObject private var desk: Desk
  let projects: [Entry]
  var body: some View {
    let groups = Dictionary(grouping: lab.snapshot.visible, by: \.projectID)
    ForEach(projects) { project in
      let linked = groups[project.id] ?? []
      let tasks = linked.filter { $0.kind == .task }
      let other = linked.filter { $0.kind != .task }
      RecordLine(item: project)
      DisclosureGroup(isExpanded: desk.expanded(project.id)) {
        ForEach(tasks) { RecordLine(item: $0) }
        if !other.isEmpty {
          Eyebrow("关联资料").padding(12)
          ForEach(other) { RecordLine(item: $0) }
        }
        Button {
          var entry = Entry(.task)
          entry.projectID = project.id
          desk.open(entry)
        } label: {
          Label("添加项目任务", systemImage: "plus").foregroundStyle(Theme.accent).padding(12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      } label: {
        Text(
          "任务完成 \(tasks.filter{$0.phase == .done}.count) / \(tasks.count)   ·   关联资料 \(other.count) 条"
        )
        .font(Theme.meta).monospacedDigit().foregroundStyle(Theme.muted).padding(.vertical, 6)
      }.padding(.leading, 18).padding(.bottom, 18)
    }
  }
}
