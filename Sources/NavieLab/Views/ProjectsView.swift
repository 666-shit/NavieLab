import NavieCore
import SwiftUI

struct ProjectsView: View {
  @EnvironmentObject var lab: LabModel
  var open: (Entry) -> Void
  @State private var filter: Phase?
  var body: some View {
    let projects = lab.snapshot.visible.filter {
      $0.kind == .project && (filter == nil || $0.phase == filter)
    }
    VStack {
      Picker("状态", selection: $filter) {
        Text("全部").tag(nil as Phase?)
        ForEach(Phase.allCases) { Text($0.label).tag(Optional($0)) }
      }.labelsHidden().pickerStyle(.segmented).frame(maxWidth: 460).padding(.top, 14)
      if projects.isEmpty {
        ContentUnavailableView {
          Label("暂无项目", systemImage: "folder")
        } actions: {
          Button("新建项目") { open(Entry(.project)) }
        }
      } else {
        List {
          ForEach(projects) { p in
            ProjectSection(project: p, open: open)
          }
        }.listStyle(.inset)
      }
    }
  }
}

struct ProjectSection: View {
  @EnvironmentObject var lab: LabModel
  let project: Entry
  let open: (Entry) -> Void
  @State private var expanded = true
  var body: some View {
    let linked = lab.snapshot.visible.filter { $0.projectID == project.id }
    let tasks = linked.filter { $0.kind == .task }
    Section {
      Button {
        open(project)
      } label: {
        EntryRow(item: project)
      }.buttonStyle(.plain)
      DisclosureGroup(isExpanded: $expanded) {
        ForEach(linked) { e in
          Button {
            open(e)
          } label: {
            EntryRow(item: e)
          }.buttonStyle(.plain)
        }
        Button {
          var e = Entry(.task)
          e.projectID = project.id
          open(e)
        } label: {
          Label("添加项目任务", systemImage: "plus.circle")
        }.buttonStyle(.link).padding(.vertical, 8)
      } label: {
        Text(
          "关联记录 \(linked.count)  ·  已完成 \(tasks.filter{$0.phase == .done}.count) / \(tasks.count) 项任务"
        ).font(.callout).foregroundStyle(.secondary)
      }.padding(.horizontal, 12).padding(.vertical, 5)
    }
  }
}

struct GrowthView: View {
  @EnvironmentObject var lab: LabModel
  var open: (Entry) -> Void
  var body: some View {
    let moments = lab.snapshot.visible.filter { $0.kind == .milestone }.sorted {
      $0.created > $1.created
    }
    if moments.isEmpty {
      ContentUnavailableView {
        Label("记录第一次突破", systemImage: "leaf")
      } description: {
        Text("你独立完成了什么？哪条证据改变了你的判断？\n这里只记录你的经历，智能体完成的任务单独统计。")
      } actions: {
        Button("添加成长记录") { open(Entry(.milestone)) }
      }
    } else {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          Text("成长历程").font(.largeTitle.bold()).padding(.bottom, 14)
          ForEach(moments) { e in
            Button {
              open(e)
            } label: {
              HStack(alignment: .top, spacing: 15) {
                Text(
                  e.created.formatted(
                    .dateTime.locale(Locale(identifier: "zh_CN")).year().month().day())
                ).font(.callout).foregroundStyle(.secondary).frame(width: 116, alignment: .trailing)
                VStack(spacing: 6) {
                  Image(systemName: "leaf.fill").foregroundStyle(.green)
                  Rectangle().fill(.green.opacity(0.22)).frame(width: 2)
                }
                VStack(alignment: .leading, spacing: 8) {
                  Text(e.title).font(.title3.bold())
                  if !e.body.isEmpty { Text(e.body).lineLimit(5) }
                  if !e.detail.isEmpty {
                    Text("实践证据 · " + e.detail).foregroundStyle(.secondary).lineLimit(2)
                  }
                }.padding(.bottom, 32)
                Spacer()
              }.multilineTextAlignment(.leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
          }
        }.padding(28)
      }
    }
  }
}
