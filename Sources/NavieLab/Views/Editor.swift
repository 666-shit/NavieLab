import NavieCore
import SwiftUI

struct Editor: View {
  @EnvironmentObject var lab: LabModel
  @Environment(\.dismiss) var dismiss
  @State var item: Entry
  @State private var error = ""
  @State private var note = ""
  @State private var events: [Event] = []
  @State private var history = false
  @State private var confirm = false
  @State private var original: Entry?
  @State private var workspace: UUID?
  var isNew: Bool { item.revision == 0 }
  var modified: Bool { original != item || !note.isEmpty }
  var body: some View {
    VStack(spacing: 14) {
      HStack {
        if isNew {
          Picker("新建", selection: $item.kind) {
            ForEach(Kind.allCases) { Text($0.label).tag($0) }
          }.frame(width: 180)
        } else {
          Label(item.kind.label, systemImage: Page.kind(item.kind).symbol).font(.title3.bold())
          Spacer()
          Picker("内容", selection: $history) {
            Text("详情").tag(false)
            Text("历史 · \(item.revision)").tag(true)
          }.pickerStyle(.segmented).labelsHidden().frame(width: 184)
        }
        Spacer()
        if !isNew { Button("复制 ID") { lab.copy(item.id) }.buttonStyle(.link) }
      }
      if history {
        List(events) { event in
          VStack(alignment: .leading, spacing: 6) {
            Text(
              "v\(event.entry.revision)   \(event.entry.actor) · \(event.action)    \(event.entry.updated.stamp)"
            ).foregroundStyle(.secondary)
            Text(event.entry.title).font(.headline)
            if event.entry.kind.tracks {
              Text("\(event.entry.phase.label) · \(event.entry.progress)%  \(event.entry.due)")
            }
            if !event.note.isEmpty { Text(event.note).foregroundStyle(.tint) }
            Text(event.entry.body)
            if !event.entry.detail.isEmpty { Text(event.entry.detail).foregroundStyle(.secondary) }
          }.textSelection(.enabled).padding(.vertical, 6)
        }
      } else {
        TextField("标题", text: $item.title).font(.title2.bold()).textFieldStyle(.plain)
        Divider()
        if item.kind.tracks {
          HStack {
            Picker("状态", selection: $item.phase) {
              ForEach(Phase.allCases) { Text($0.label).tag($0) }
            }
            TextField("截止日期 yyyy-MM-dd", text: $item.due).frame(width: 180)
          }
          if item.phase == .active || item.phase == .review {
            HStack {
              Slider(
                value: Binding(get: { Double(item.progress) }, set: { item.progress = Int($0) }),
                in: 0...99, step: 1
              ) { Text("进度") }
              Text("\(item.progress)%").monospacedDigit().frame(width: 46)
            }
          }
        }
        if item.kind != .project {
          Picker("所属项目", selection: $item.projectID) {
            Text("无").tag(nil as String?)
            ForEach(
              lab.snapshot.items.filter {
                $0.kind == .project && (!$0.archived || $0.id == item.projectID)
              }
            ) { e in Text(e.title).tag(Optional(e.id)) }
          }
        }
        HStack {
          Text(item.kind == .milestone ? "我学到了什么" : "正文").foregroundStyle(.secondary)
          Spacer()
          if !isNew {
            Text("\(item.actor) · \(item.updated.stamp)").font(.caption).foregroundStyle(.secondary)
          }
        }
        TextEditor(text: $item.body).font(.body).padding(7).scrollContentBackground(.hidden)
          .background(.background, in: RoundedRectangle(cornerRadius: 9))
        TextField(item.kind.field, text: $item.detail)
        TextField("交接说明（可选，保存在历史中）", text: $note)
        if let latest = events.first, !latest.note.isEmpty {
          Text("上次交接 · " + latest.note).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
        }
      }
      if !error.isEmpty { Text(error).foregroundStyle(.red).textSelection(.enabled) }
      HStack {
        if !isNew && !history {
          Button(item.archived ? "移出归档" : "归档") { confirm = true }
            .confirmationDialog("确认修改归档状态？", isPresented: $confirm) {
              Button(item.archived ? "恢复记录" : "归档记录") { save(toggle: true) }
            }
        }
        Spacer()
        Button(modified ? "取消" : "关闭") { dismiss() }.keyboardShortcut(.cancelAction)
        if !history {
          Button("保存") { save(toggle: false) }.keyboardShortcut("s").buttonStyle(.borderedProminent)
            .disabled(
              !modified || item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }
    }.padding(24).frame(width: 580, height: 568)
      .interactiveDismissDisabled(modified)
      .onAppear {
        original = item
        workspace = lab.token
        if !isNew {
          do { events = try lab.current().events(for: item.id) } catch {
            self.error = error.localizedDescription
          }
        }
      }
      .onChange(of: item.kind) { _, k in
        if !k.tracks {
          item.phase = .todo
          item.progress = 0
          item.due = ""
        }
        if k == .project { item.projectID = nil }
      }
      .onChange(of: item.phase) { _, p in
        if p == .todo || item.progress == 100 { item.progress = 0 }
      }
  }
  func save(toggle: Bool) {
    guard workspace == lab.token else {
      error = "工作区已切换，请重新打开记录"
      return
    }
    var e = item
    if toggle { e.archived.toggle() }
    do {
      try lab.save(e, note: note)
      dismiss()
    } catch { self.error = error.localizedDescription }
  }
}
