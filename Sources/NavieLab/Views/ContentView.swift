import NavieCore
import SwiftUI

enum MainTab: String, CaseIterable {
  case today = "Today"
  case projects = "Projects"
  case knowledge = "Knowledge"
  var page: Page {
    switch self {
    case .today: return .home
    case .projects: return .kind(.project)
    case .knowledge: return .kind(.knowledge)
    }
  }
}
extension Page {
  var tab: MainTab {
    switch self {
    case .kind(.project): return .projects
    case .kind(.knowledge), .kind(.idea), .kind(.note), .kind(.prompt), .kind(.milestone):
      return .knowledge
    default: return .today
    }
  }
}

@MainActor final class Desk: ObservableObject {
  @Published var page: Page = .home
  @Published var palette = false
  @Published var draft: Entry?
  @Published var original: Entry?
  @Published var note = ""
  @Published var message = "" { didSet { scheduleMessageDismiss() } }
  @Published var undoAccepted: Entry?
  private var messageDismiss: Task<Void, Never>?
  @Published var questionID: String?
  var undoDecision: Decision?
  @Published var undoItems: [Entry] = [] {
    didSet {
      undoDecision = nil
      undoTargetChanged()
    }
  }
  var canUndo: Bool { !undoItems.isEmpty || undoAccepted != nil }
  private func undoTargetChanged() {
    if !undoItems.isEmpty || undoDecision != nil { undoAccepted = nil }
  }
  private func scheduleMessageDismiss() {
    messageDismiss?.cancel()
    let shown = message
    guard !shown.isEmpty else { return }
    messageDismiss = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .seconds(5))
      guard !Task.isCancelled, let self, self.message == shown else { return }
      self.message = ""
    }
  }
  @Published var importing = false
  @Published var pending: [String: Int] = [:]
  @Published var expansions: Set<String> = []
  @Published var sortDue = false
  @Published var historyDays = 7
  var reduceMotion = false
  func undoChange(lab: LabModel) {
    guard canUndo || undoDecision != nil else { return }
    do {
      if let accepted = undoAccepted {
        _ = try lab.current().undoAdjudicate(accepted.id, rev: accepted.revision)
        undoItems = []
        undoAccepted = nil
        message = "已撤销验收"
        lab.refresh()
        return
      }
      if let d = undoDecision {
        try lab.current().undoAnswer(d, previous: undoItems[0])
      } else {
        try lab.current().undoUserChange(undoItems)
      }
      message = "已撤销"
      lab.refresh()
    } catch { message = error.localizedDescription }
    undoItems = []
    undoAccepted = nil
  }
  func archive(_ item: Entry, lab: LabModel) {
    var copy = item
    copy.archived.toggle()
    before { self.change(copy, previous: item, lab: lab, label: copy.archived ? "已归档" : "已恢复") }
  }
  @Published var protect = false
  @Published var onlyOpen = false
  @Published var phase: Phase?
  @Published var error = ""
  var next: (() -> Void)?
  var dirty: Bool { draft != original || !note.isEmpty }
  func before(_ action: @escaping () -> Void) {
    palette = false
    if dirty {
      protect = true
      next = action
      return
    }
    reset()
    action()
  }
  func reset() {
    questionID = nil
    draft = nil
    original = nil
    note = ""
    protect = false
    next = nil
    error = ""
  }
  func go(_ destination: Page, filter: Phase? = nil, onlyOpen: Bool = false) {
    before {
      self.expansions = []
      self.onlyOpen = onlyOpen
      self.phase = filter
      self.page = destination
    }
  }
  func open(_ e: Entry) {
    guard draft?.id != e.id else {
      palette = false
      return
    }
    before {
      self.original = e
      self.draft = e
    }
  }
  func toggle(_ e: Entry, lab: LabModel) {
    if draft?.id == e.id {
      if dirty {
        message = "请先保存当前修改"
        undoItems = []
        return
      }
      reset()
    }
    if e.phase == .review {
      open(e)
      return
    }
    guard pending[e.id] == nil else { return }
    let token = lab.token
    pending[e.id] = e.revision
    Task { @MainActor in
      if !reduceMotion { try? await Task.sleep(for: .milliseconds(150)) }
      guard lab.token == token else { return }

      var copy = e
      if e.phase == .done {
        copy.phase = .active
        do { copy.progress = try lab.current().reopeningProgress(e.id) } catch {
          pending[e.id] = nil
          message = error.localizedDescription
          return
        }
      } else {
        copy.phase = .review
      }
      if change(
        copy, previous: e, lab: lab,
        label: copy.phase == .review ? "已提交验收" : "已重新打开 · 进度 \(copy.progress)%")
      {
        try? await Task.sleep(for: .milliseconds(350))
      }
      if lab.token == token && pending[e.id] == e.revision { pending[e.id] = nil }
    }
  }
  @discardableResult func change(
    _ e: Entry, previous: Entry?, lab: LabModel, label: String, comment: String = ""
  ) -> Bool {
    do {
      try lab.save(e, note: comment)
      undoAccepted = nil
      undoItems =
        previous.map { old in
          var item = old
          item.revision += 1
          return [item]
        } ?? []
      message = label
      return true
    } catch {
      undoItems = []
      message = error.localizedDescription
      return false
    }
  }
}

struct ContentView: View {
  @EnvironmentObject var lab: LabModel
  @StateObject private var desk = Desk()
  @Environment(\.accessibilityReduceMotion) private var reduce
  @Environment(\.openSettings) private var settings
  @State private var narrow = false
  @ViewBuilder private var detail: some View {
    if let item = desk.draft {
      Editor(
        item: Binding(
          get: { desk.draft ?? item }, set: { if desk.draft?.id == item.id { desk.draft = $0 } })
      ).id(item.id)
        .environmentObject(desk).environmentObject(lab)
    }
  }
  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .top) {
        Theme.canvas.ignoresSafeArea()
        ScrollViewReader { proxy in
          ScrollView {
            VStack(alignment: .leading, spacing: 18) {
              if let problem = lab.problem {
                VStack(alignment: .leading, spacing: 8) {
                  Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(
                    Theme.problem)
                  HStack {
                    Button("重新读取") { lab.refresh() }
                    Button("工作区设置") { settings() }
                  }.foregroundStyle(Theme.accent)
                }.padding(12)
              }
              if lab.home != nil {
                if desk.page == .home {
                  Dashboard(
                    compact: geo.size.width < 650, open: desk.open,
                    go: { desk.go($0, onlyOpen: $0 == .kind(.task)) },
                    toggle: { desk.toggle($0, lab: lab) })
                } else {
                  Destinations()
                }
              } else if lab.loading {
                ProgressView("正在打开工作区")
              }
            }.frame(
              width: min(
                1150,
                max(geo.size.width * 0.76, geo.size.width - 300, min(660, geo.size.width - 44))),
              alignment: .leading
            )
            .padding(.top, 100).padding(.bottom, 80).frame(maxWidth: .infinity)
          }.id(desk.page).scrollIndicators(.hidden)
            .modifier(KeyboardFlow(proxy: proxy))
            .mask {
              VStack(spacing: 0) {
                Theme.scrollFade.frame(height: 92)
                Rectangle()
              }
            }
            .accessibilityHidden(desk.palette)
        }
        TopControls(compact: geo.size.width < 700).padding(.top, 24)
        if !desk.message.isEmpty {
          VStack {
            Spacer()
            HStack(spacing: 16) {
              Text(desk.message).lineLimit(3)
              if desk.canUndo {
                Button("撤销") {
                  desk.undoChange(lab: lab)
                }.foregroundStyle(Theme.accent)
              }
              Button {
                desk.message = ""
                desk.undoItems = []
                desk.undoAccepted = nil
              } label: {
                Image(systemName: "xmark")
              }.accessibilityLabel("关闭提示")
            }.padding(.horizontal, 20).padding(.vertical, 12).background(ControlGlass()).padding(20)
          }
        }
        if narrow && desk.draft != nil {
          // Opaque cover: a 40pt gap used to leave list titles clipped under a 14% scrim.
          HStack(spacing: 0) {
            Color.clear.contentShape(Rectangle()).onTapGesture { desk.before {} }
            detail.frame(width: min(440, max(280, geo.size.width - 32))).frame(maxHeight: .infinity)
              .background(Theme.canvas.ignoresSafeArea())
            Color.clear.contentShape(Rectangle()).onTapGesture { desk.before {} }
          }.background(Theme.canvas.ignoresSafeArea())
        }
        if desk.palette { CommandPanel().transition(.opacity).zIndex(2) }
      }
    }
    .inspector(
      isPresented: Binding(
        get: { !narrow && desk.draft != nil },
        set: { if !$0 && !narrow && desk.draft != nil { desk.before {} } })
    ) {
      detail.inspectorColumnWidth(min: 280, ideal: 340, max: 440)
    }
    .background {
      GeometryReader { window in
        Color.clear.onChange(of: window.size.width, initial: true) { _, width in
          narrow = width < 850
        }
      }
    }
    .modifier(FileDrop())
    .environmentObject(desk)
    .onChange(of: reduce, initial: true) { _, value in desk.reduceMotion = value }
    .font(Theme.body).foregroundStyle(Theme.ink).buttonStyle(.plain).tint(Theme.accent)
    .background { shortcuts }
    .onChange(of: desk.dirty) { _, dirty in lab.hasDraftChanges = dirty }
    .onDisappear { lab.hasDraftChanges = false }
    .onChange(of: lab.token) { _, _ in
      desk.reset()
      desk.go(.home)
      desk.pending = [:]
      desk.message = ""
      desk.undoItems = []
      desk.undoAccepted = nil
    }
    .onChange(of: lab.request, initial: true) { _, value in
      guard let value else { return }
      lab.request = nil
      switch value {
      case .create: desk.open(Entry(.task))
      case .reminders: desk.go(.reminders)
      case .review: desk.reviewQueue(lab)
      }
    }
  }
  var shortcuts: some View {
    Group {
      if desk.draft != nil || desk.palette {
        Button("关闭浮层") {
          if desk.palette {
            desk.palette = false
          } else if desk.protect {
            desk.protect = false
            desk.next = nil
          } else {
            desk.before {}
          }
        }.keyboardShortcut(.cancelAction)
      }
      Button("归档文件") { desk.chooseFiles(lab) }.keyboardShortcut("o").disabled(
        desk.importing || lab.home == nil)
      if desk.canUndo && desk.draft == nil && !desk.palette {
        Button("撤销上一次操作") { desk.undoChange(lab: lab) }.keyboardShortcut("z")
      }
      Button("任务") { desk.go(.kind(.task)) }.keyboardShortcut("4")
      Button("日程") { desk.go(.schedule) }.keyboardShortcut("5")
      Button("笔记") { desk.go(.kind(.note)) }.keyboardShortcut("6")
      Button("成长历程") { desk.go(.kind(.milestone)) }.keyboardShortcut("7")
      Button("智能体") { desk.go(.agents) }.keyboardShortcut("8")
      Button("活动日志") { desk.go(.log) }.keyboardShortcut("9")
      Button("命令") { desk.palette.toggle() }.keyboardShortcut("k")
      Button("搜索") { desk.palette = true }.keyboardShortcut("f")
      Button("刷新") { lab.refresh() }.keyboardShortcut("r")
      Button("新建") { desk.open(Entry(desk.page.newKind)) }.keyboardShortcut("n").disabled(
        lab.home == nil)
      Button("今天") { desk.go(.home) }.keyboardShortcut("1")
      Button("项目") { desk.go(.kind(.project)) }.keyboardShortcut("2")
      Button("知识") { desk.go(.kind(.knowledge)) }.keyboardShortcut("3")
      if desk.draft == nil && !desk.palette && !desk.page.isPrimary {
        Button("返回上一层") { desk.go(desk.page.backPage) }.keyboardShortcut(.cancelAction)
      }
    }.opacity(0).accessibilityHidden(true).allowsHitTesting(false)
  }
}

struct TopControls: View {
  @EnvironmentObject var lab: LabModel
  let compact: Bool
  @EnvironmentObject var desk: Desk
  @Environment(\.accessibilityReduceMotion) private var reduce
  var tabWidth: CGFloat { compact ? 82 : 112 }
  var selectedIndex: Int { MainTab.allCases.firstIndex(of: desk.page.tab) ?? 0 }
  var slide: Animation? { reduce ? nil : .snappy(duration: 0.28) }
  var body: some View {
    HStack(spacing: 12) {
      ZStack(alignment: .leading) {
        Glaze(radius: 22, selected: true)
          .frame(width: tabWidth, height: 36)
          .offset(x: CGFloat(selectedIndex) * tabWidth)
          .allowsHitTesting(false)
        HStack(spacing: 0) {
          ForEach(MainTab.allCases, id: \.self) { tab in
            let active = desk.page.tab == tab
            Button {
              desk.go(tab.page)
            } label: {
              Text(tab.rawValue).font(
                .system(size: compact ? 12 : 15, weight: active ? .medium : .regular)
              )
              .foregroundStyle(active ? Theme.ink : Theme.muted)
              .frame(width: tabWidth, height: 36)
              .contentShape(Rectangle())
            }.accessibilityLabel(tab.rawValue).accessibilityAddTraits(active ? .isSelected : [])
          }
        }
      }
      .padding(4).background(ControlGlass())
      .animation(slide, value: selectedIndex)
      HStack(spacing: 2) {
        Button {
          desk.palette.toggle()
        } label: {
          Text("⌘ K").font(.system(size: 14, weight: .medium)).frame(width: 54, height: 36)
            .contentShape(Rectangle())
        }
        .help("命令与搜索  ⌘K").accessibilityLabel("命令面板")
        Button {
          desk.open(Entry(desk.page.newKind))
        } label: {
          Image(systemName: "plus").font(.system(size: 17, weight: .medium)).frame(
            width: 36, height: 36
          )
          .background(Glaze(radius: 20, selected: true)).contentShape(Circle())
        }.help("新建  ⌘N").accessibilityLabel("快速新建").disabled(lab.home == nil)
      }.padding(4).background(ControlGlass())
    }.fixedSize()
  }
}
