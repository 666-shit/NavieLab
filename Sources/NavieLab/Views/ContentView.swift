import NavieCore
import SwiftUI

struct ContentView: View {
  @EnvironmentObject private var lab: LabModel
  @State private var page: Page? = .home
  @State private var query = ""
  @State private var editing: Entry?
  @State private var filter: Phase?
  @State private var find = false
  @FocusState private var focused: Bool
  var view: Page { page ?? .home }
  var body: some View {
    NavigationSplitView {
      Sidebar(page: $page)
        .navigationSplitViewColumnWidth(min: 182, ideal: 210, max: 265)
    } detail: {
      VStack(spacing: 0) {
        if let message = lab.problem {
          HStack {
            Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.problem)
            Spacer()
            SettingsLink { Text("设置") }
          }.padding()
        }
        if find {
          HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("搜索全部未归档记录", text: $query).textFieldStyle(.plain).focused($focused)
            Button("取消") { find = false }.keyboardShortcut(.cancelAction)
          }.padding(.horizontal, 24).padding(.vertical, 12)
          Divider()
        }
        Group {
          if find {
            EntryList(
              title: "搜索结果", items: lab.snapshot.visible.filter { $0.matches(query) }, open: open)
          } else {
            switch view {
            case .home:
              Dashboard(
                open: open,
                jump: {
                  page = $0
                  filter = $1
                })
            case .agents: AgentsView(open: open)
            case .log: LogView(open: open)
            case .archive:
              EntryList(title: "归档", items: lab.snapshot.items.filter(\.archived), open: open)
            case .kind(.project): ProjectsView(open: open)
            case .kind(.milestone): GrowthView(open: open)
            case .kind(let k):
              if k.tracks {
                Picker("状态", selection: $filter) {
                  Text("全部").tag(nil as Phase?)
                  ForEach(Phase.allCases) { Text($0.label).tag(Optional($0)) }
                }.labelsHidden().pickerStyle(.segmented).frame(maxWidth: 460).padding(.top, 14)
              }
              EntryList(
                title: view.title,
                items: lab.snapshot.visible.filter {
                  $0.kind == k && (!k.tracks || filter == nil || $0.phase == filter)
                }, open: open, kind: k)
            }
          }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .navigationTitle(view.title)
      .toolbarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItemGroup {
          Button {
            find.toggle()
          } label: {
            Label("搜索", systemImage: "magnifyingglass")
          }.keyboardShortcut("f").help("搜索全部记录 ⌘F")
          Button {
            lab.refresh()
          } label: {
            Label("刷新", systemImage: "arrow.clockwise")
          }.keyboardShortcut("r").help("刷新 ⌘R")
          Button {
            open(Entry(view.newKind))
          } label: {
            Label("新建", systemImage: "plus")
          }.keyboardShortcut("n").help("新建记录 ⌘N").disabled(lab.home == nil)
        }
      }
    }
    .tint(Theme.accent)
    .onChange(of: lab.request, initial: true) { _, request in
      guard let request else { return }
      lab.request = nil
      guard editing == nil else { return }
      find = false
      switch request {
      case .create: open(Entry(.task))
      case .review:
        filter = .review
        page = .kind(.task)
      }
    }
    .onChange(of: find) { _, v in
      query = ""
      focused = v
    }
    .onChange(of: lab.token) { _, _ in
      editing = nil
      find = false
      page = .home
      filter = nil
    }
    .sheet(item: $editing) { e in Editor(item: e).id(lab.token) }
  }
  func open(_ entry: Entry) { editing = entry }
  private func Sidebar(page: Binding<Page?>) -> some View {
    VStack(spacing: 0) {
      HStack(spacing: 8) {
        Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(
          width: 40, height: 40)
        Text("Navie Lab").font(.system(size: 18, weight: .semibold))
        Spacer()
      }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 12)
      List {
        Section("工作台") {
          row(.home)
          row(.kind(.task), count: lab.snapshot.tasks.filter { $0.phase != .done }.count)
          row(.kind(.project))
          row(.kind(.milestone))
        }
        Section("资料库") {
          row(.kind(.knowledge))
          row(.kind(.idea))
          row(.kind(.prompt))
          row(.kind(.note))
        }
        Section("协作") {
          row(.agents)
          row(.log)
          row(.archive)
        }
      }.listStyle(.sidebar)
      Divider().padding(.horizontal)
      HStack {
        SettingsLink { Label("设置", systemImage: "gearshape") }.buttonStyle(.plain)
        Spacer()
        Circle().fill(lab.problem == nil ? Theme.positive : Theme.problem).frame(
          width: 7, height: 7)
        Text(lab.problem == nil ? "本地" : "异常").font(.caption).foregroundStyle(.secondary)
      }.padding(.horizontal, 16).padding(.vertical, 16)
    }
  }
  func row(_ p: Page, count: Int? = nil) -> some View {
    Button {
      find = false
      filter = nil
      page = p
    } label: {
      HStack(spacing: 8) {
        Image(systemName: p.symbol).frame(width: 20).foregroundStyle(Theme.accent)
        Text(p.title).foregroundStyle(Theme.ink)
        Spacer(minLength: 4)
        if let count, count > 0 {
          Text(String(count)).font(.caption2).monospacedDigit().foregroundStyle(.secondary)
        }
      }
      .padding(.horizontal, 8).frame(height: 32)
      .background(Theme.accent.opacity(view == p ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 8))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(p.title))
    .accessibilityValue(Text(count.map { "未完成 \($0) 项" } ?? ""))
    .accessibilityAddTraits(view == p ? [.isButton, .isSelected] : .isButton)
  }
}
