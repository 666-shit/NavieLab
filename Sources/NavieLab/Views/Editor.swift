import AppKit
import NavieCore
import SwiftUI

struct Editor: View {
  @EnvironmentObject private var lab: LabModel
  @EnvironmentObject private var desk: Desk
  @Binding var item: Entry
  @State private var events: [RevisionSummary] = []
  @State private var more = false
  var latest: Entry? { lab.snapshot.items.first { $0.id == item.id } }
  var conflict: Bool { (latest?.revision ?? 0) > item.revision }
  @State private var workspace: UUID?
  @State private var history = false
  @State private var showProperties = true
  var isNew: Bool { item.revision == 0 }
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack {
        if isNew {
          Picker("新建", selection: $item.kind) {
            ForEach(Kind.allCases) { Text($0.label).tag($0) }
          }.fixedSize()
        } else {
          Button("详情") { history = false }.foregroundStyle(history ? Theme.muted : Theme.ink)
          Button("历史 · \(latest?.revision ?? item.revision)") { history = true }.foregroundStyle(
            history ? Theme.ink : Theme.muted)
          Spacer()
          Menu {
            Button("复制 ID") { lab.copy(item.id) }
            Button(item.archived ? "移出归档" : "归档") { archive() }.disabled(desk.dirty)
          } label: {
            Image(systemName: "ellipsis")
          }.menuStyle(.borderlessButton).fixedSize()
        }
        if isNew { Spacer() }
        Button {
          desk.before {}
        } label: {
          Image(systemName: "xmark").frame(width: 24, height: 24)
        }.accessibilityLabel("关闭详情")
      }
      if conflict, let latest, let base = desk.original {
        ConflictNotice(base: base, draft: item, latest: latest)
      }
      if item.archived {
        Label("已归档 · 可从「⋯」菜单移出归档", systemImage: "archivebox")
          .font(Theme.meta.weight(.medium)).foregroundStyle(Theme.warm)
          .padding(.horizontal, 12).padding(.vertical, 8)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(
            Theme.warm.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous)
          )
          .accessibilityLabel("已归档记录，仍可编辑，可从更多菜单移出归档")
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          if history {
            ForEach(events) { event in RevisionLine(summary: event, entryID: item.id) }
            if more {
              Button("加载更早的版本") { loadHistory(reset: false) }.foregroundStyle(Theme.accent)
            }
          } else {
            // A vertical TextField can still clip after the inspector changes width on macOS.
            // Measure the wrapped title, then overlay a zero-inset editor so the caret matches 「标题」.
            Text((item.displayTitle.isEmpty ? "标题" : item.displayTitle) + "\u{200B}")
              .font(.title2.weight(.medium))
              .fixedSize(horizontal: false, vertical: true)
              .frame(maxWidth: .infinity, alignment: .leading)
              .hidden()
              .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                  if item.displayTitle.isEmpty {
                    Text("标题").font(.title2.weight(.medium)).foregroundStyle(Theme.muted)
                      .allowsHitTesting(false).accessibilityHidden(true)
                  }
                  TitleTextView(
                    text: Binding(get: { item.displayTitle }, set: { item.editTitle($0) }),
                    wantsFocus: isNew
                  ).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .accessibilityLabel("标题")
                }
              }
            if let h = lab.data.handoffs[item.id], !h.fromActor.isEmpty { HandoffSummary(h: h) }
            if let d = lab.data.queue.first(where: {
              $0.id == desk.questionID && $0.entryID == item.id
            }) ?? lab.data.queue.first(where: { $0.entryID == item.id }) {
              DecisionReview(d: d, item: item).id(d.id).disabled(desk.dirty || conflict)
            }
            if !isNew && item.kind == .task { Evidence(item: item) }

            DisclosureGroup(isExpanded: $showProperties) {
              VStack(alignment: .leading, spacing: 14) {
                if item.kind.tracks {
                  VStack(alignment: .leading, spacing: 16) {
                    Picker("状态", selection: $item.phase) {
                      ForEach(
                        Phase.allCases.filter {
                          item.kind != .task || $0 != .done || desk.original?.phase == .done
                        }
                      ) { Text($0.label).tag($0) }
                    }
                    if item.kind == .task {
                      Picker(
                        "优先级",
                        selection: Binding(
                          get: { item.effectivePriority }, set: { item.setPriority($0) }
                        )
                      ) {
                        ForEach(TaskPriority.allCases.reversed(), id: \.self) { p in
                          Text(p.label).tag(p)
                        }
                      }.pickerStyle(.segmented)
                    }
                    TextField("截止日期 yyyy-MM-dd", text: $item.due)
                    if !item.due.isEmpty {
                      if !DueWindow.valid(item.due) {
                        Text("请输入有效日期，例如 2026-12-31").font(Theme.meta).foregroundStyle(
                          Theme.problem)
                      } else if item.phase != .done && item.due < lab.data.dates.today {
                        Text("截止日期已过，保存后将标为逾期").font(Theme.meta).foregroundStyle(Theme.problem)
                      }
                    }
                  }
                  if item.phase == .active || item.phase == .review {
                    HStack {
                      Slider(
                        value: Binding(
                          get: { Double(item.progress) }, set: { item.progress = Int($0) }),
                        in: 0...99, step: 1
                      ) { Text("进度") }
                      Text("\(item.progress)%").monospacedDigit().frame(width: 46)
                    }
                  }
                }
                if item.kind != .project {
                  ProjectSelector(
                    id: $item.projectID,
                    projects: lab.snapshot.items.filter {
                      $0.kind == .project && (!$0.archived || $0.id == item.projectID)
                    })
                }
              }.padding(.top, 8)
            } label: {
              Text(item.kind.label + "属性" + (item.kind.tracks ? " · " + item.phase.label : ""))
                .foregroundStyle(Theme.muted).font(Theme.meta)
            }
            HStack {
              Text(item.kind == .milestone ? "我学到了什么" : "正文").foregroundStyle(Theme.muted)
              Spacer()
              if !isNew {
                Text("\(item.actor) · \(item.updated.stamp)").font(.caption).foregroundStyle(
                  Theme.muted)
              }
            }
            TextEditor(text: $item.body).font(.body).lineSpacing(5).frame(maxWidth: 720).padding(7)
              .scrollContentBackground(.hidden)
              .frame(minHeight: 130).background(
                Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous)
              )
              .frame(maxWidth: .infinity, alignment: .center)
            if let file = try? lab.current().attachment(for: item) {
              Button {
                if FileManager.default.fileExists(atPath: file.path) {
                  NSWorkspace.shared.activateFileViewerSelecting([file])
                } else {
                  desk.error = "找不到附件副本，请检查工作区 Attachments 目录。"
                }
              } label: {
                Label("在访达中显示文件副本", systemImage: "doc").foregroundStyle(Theme.accent)
              }
            } else {
              TextField(item.kind.field, text: $item.detail)
            }
            TextField("交接说明（可选，保存后追加到下方日志）", text: $desk.note)
            if !isNew { HandoffLog(entryID: item.id) }

          }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
      }.scrollIndicators(.hidden)
      if !desk.error.isEmpty {
        Text(desk.error).foregroundStyle(Theme.problem).textSelection(.enabled)
      }
      if desk.protect {
        Text("有尚未保存的修改").font(Theme.meta).foregroundStyle(Theme.warm)
        HStack {
          Button("继续编辑") {
            desk.protect = false
            desk.next = nil
          }
          Spacer()
          Button("放弃更改") { finish() }.foregroundStyle(Theme.problem)
        }
      }
      if !history || desk.protect {
        HStack {
          if !isNew {
            Text(item.kind.label + " · v" + String(item.revision)).font(Theme.meta).foregroundStyle(
              Theme.muted)
          }
          Spacer()
          Button(desk.protect ? "保存并继续" : "保存") { save() }.keyboardShortcut("s").buttonStyle(
            PrimaryAction()
          )
          .disabled(
            conflict || !desk.dirty
              || item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }
    }.padding(20).textFieldStyle(.plain).background(Theme.canvas.ignoresSafeArea())
      .onAppear {
        workspace = lab.token
        loadHistory(reset: true)
      }
      .onChange(of: latest?.revision) { _, _ in
        if !desk.dirty, let latest, latest.revision > item.revision {
          desk.original = latest
          desk.draft = latest
        }
        loadHistory(reset: true)
      }
      .onChange(of: item.kind) { _, k in
        if !k.tracks {
          item.phase = .todo
          item.progress = 0
          item.due = ""
        }
        if k != .task { item.priority = nil }
        if k == .project { item.projectID = nil }
      }
      .onChange(of: item.phase) { _, p in
        if p == .todo {
          item.progress = 0
        } else if p != .done
          && (item.progress == 100 || (desk.original?.phase == .done && item.progress == 0))
        {
          do { item.progress = try lab.current().reopeningProgress(item.id) } catch {
            desk.error = error.localizedDescription
            item.phase = .done
          }
        }
      }
  }

  func loadHistory(reset: Bool) {
    guard !isNew else { return }
    do {
      let next = try lab.current().revisions(
        for: item.id, limit: 21, before: reset ? nil : events.last?.id)
      more = next.count > 20
      events = (reset ? [] : events) + Array(next.prefix(20))
    } catch { desk.error = error.localizedDescription }
  }
  func finish() {
    let pending = desk.next
    desk.reset()
    pending?()
  }
  func save() {
    guard workspace == lab.token else {
      desk.error = "工作区已切换，请重新打开记录"
      return
    }
    do {
      try lab.save(item, note: desk.note)
      desk.message = ""
      desk.undoItems = []
      finish()
    } catch {
      desk.error = error.localizedDescription
      if error is RevisionConflict { lab.refresh() }
    }
  }
  func archive() {
    guard workspace == lab.token, !desk.dirty else { return }
    var copy = item
    copy.archived.toggle()
    if desk.change(copy, previous: item, lab: lab, label: copy.archived ? "已归档" : "已恢复") {
      desk.reset()
    } else {
      desk.error = desk.message
      desk.message = ""
    }
  }
}

private struct ProjectSelector: View {
  @EnvironmentObject private var lab: LabModel
  @Binding var id: String?
  let projects: [Entry]
  @State private var expanded = false
  @State private var name = ""
  @State private var error = ""
  private func label(_ e: Entry) -> String { e.title + (e.archived ? "（已归档）" : "") }
  private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

  var body: some View {
    let current = projects.first { $0.id == id }.map(label) ?? "无"
    VStack(alignment: .leading, spacing: 3) {
      Text("所属项目").font(Theme.meta).foregroundStyle(Theme.muted)
      Button {
        expanded.toggle()
      } label: {
        HStack(spacing: 6) {
          Text(current).flowTitle().frame(maxWidth: .infinity, alignment: .leading)
          Image(systemName: "chevron.up.chevron.down").foregroundStyle(Theme.accent)
        }.frame(minHeight: 32).contentShape(Rectangle())
      }.buttonStyle(.plain).accessibilityLabel("选择所属项目").accessibilityValue(current)
        .popover(isPresented: $expanded) {
          VStack(alignment: .leading, spacing: 12) {
            ScrollView {
              LazyVStack(spacing: 2) {
                row("无", nil)
                ForEach(projects) { e in row(label(e), e.id) }
              }
            }.frame(maxHeight: 220)
            Text("新建项目").font(Theme.meta).foregroundStyle(Theme.muted)
            HStack {
              TextField("项目名称", text: $name).onSubmit { create() }
              Button("创建并选择") { create() }.disabled(trimmed.isEmpty)
                .foregroundStyle(Theme.accent)
            }
            if !error.isEmpty { Text(error).foregroundStyle(Theme.problem).flowTitle() }
          }.padding(16).frame(width: 300).onDisappear {
            name = ""
            error = ""
          }
        }
    }
  }
  private func row(_ title: String, _ value: String?) -> some View {
    Button {
      id = value
      expanded = false
    } label: {
      HStack {
        Text(title).flowTitle().frame(maxWidth: .infinity, alignment: .leading)
        if value == id { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
      }.padding(7).contentShape(Rectangle())
    }.buttonStyle(.plain)
  }
  private func create() {
    guard !trimmed.isEmpty else { return }
    if projects.contains(where: { !$0.archived && $0.title == trimmed }) {
      error = "同名项目已存在，请从上方选择。"
      return
    }
    do {
      let project = Entry(.project, trimmed)
      try lab.save(project, note: "从所属项目选择器新建")
      id = project.id
      expanded = false
    } catch { self.error = error.localizedDescription }
  }
}

private struct TitleTextView: NSViewRepresentable {
  @Binding var text: String
  var wantsFocus: Bool

  func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

  func makeNSView(context: Context) -> NSTextView {
    let view = TitleNSTextView()
    view.delegate = context.coordinator
    view.isRichText = false
    view.drawsBackground = false
    view.allowsUndo = true
    view.isAutomaticQuoteSubstitutionEnabled = false
    view.font = .systemFont(ofSize: 17, weight: .medium)
    view.textColor = NSColor.labelColor
    view.insertionPointColor = NSColor.labelColor
    view.textContainerInset = .zero
    view.textContainer?.lineFragmentPadding = 0
    view.textContainer?.widthTracksTextView = true
    view.isHorizontallyResizable = false
    view.isVerticallyResizable = true
    view.string = text
    return view
  }

  func updateNSView(_ view: NSTextView, context: Context) {
    context.coordinator.text = $text
    if view.string != text { view.string = text }
    view.font = .systemFont(ofSize: 17, weight: .medium)
    view.textContainerInset = .zero
    view.textContainer?.lineFragmentPadding = 0
    // Focus the title once when a new record opens. Never take focus back from
    // another field: every body keystroke re-renders this view, and re-focusing
    // here used to move the caret from the body into the title mid-typing.
    if wantsFocus, !context.coordinator.autoFocusHandled, let window = view.window {
      context.coordinator.autoFocusHandled = true
      if !(window.firstResponder is NSText) {
        DispatchQueue.main.async { [weak view] in
          guard let view, let window = view.window, !(window.firstResponder is NSText) else {
            return
          }
          window.makeFirstResponder(view)
        }
      }
    }
  }

  final class Coordinator: NSObject, NSTextViewDelegate {
    var text: Binding<String>
    var autoFocusHandled = false
    init(text: Binding<String>) { self.text = text }
    func textDidChange(_ notification: Notification) {
      guard let view = notification.object as? NSTextView else { return }
      text.wrappedValue = view.string
    }
  }
}

private final class TitleNSTextView: NSTextView {
  override var intrinsicContentSize: NSSize {
    guard let container = textContainer, let layout = layoutManager else {
      return super.intrinsicContentSize
    }
    layout.ensureLayout(for: container)
    let used = layout.usedRect(for: container)
    return NSSize(width: NSView.noIntrinsicMetric, height: max(22, ceil(used.height)))
  }
  override func didChangeText() {
    super.didChangeText()
    invalidateIntrinsicContentSize()
  }
}
