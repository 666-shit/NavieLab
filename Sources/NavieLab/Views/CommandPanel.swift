import NavieCore
import SwiftUI

struct CommandPanel: View {
  @EnvironmentObject private var lab: LabModel
  @EnvironmentObject private var desk: Desk
  @Environment(\.openSettings) private var settings
  @FocusState var focus: Bool
  @State var query = ""
  @State var index = 0
  struct Choice {
    var title: String
    var icon: String
    var hint: String
    var subtitle: String?
    var perform: () -> Void
    init(
      _ title: String, _ icon: String, _ hint: String = "", subtitle: String? = nil,
      _ perform: @escaping () -> Void
    ) {
      self.subtitle = subtitle
      self.title = title
      self.icon = icon
      self.hint = hint
      self.perform = perform
    }
  }
  var choices: [Choice] {
    var result = [
      Choice("Today · 今日聚焦", "sun.max", "⌘1") { desk.go(.home) },
      Choice("Projects · 项目", "folder", "⌘2") { desk.go(.kind(.project)) },
      Choice("Knowledge · 知识", "books.vertical", "⌘3") { desk.go(.kind(.knowledge)) },
      Choice("全部任务", "checklist", "⌘4") { desk.go(.kind(.task)) },
      Choice("待我决定 · 决定队列", "questionmark.circle") { desk.reviewQueue(lab) },
      Choice("待确认任务", "tray") { desk.go(.kind(.task), filter: .review) },
      Choice("日程 · 按截止日期", "calendar", "⌘5") { desk.go(.schedule) },
      Choice("到期提醒 · 逾期与近 7 天", "alarm") { desk.go(.reminders) },
      Choice("文件归档", "arrow.down.doc", "⌘O") { desk.chooseFiles(lab) },
      Choice("完成趋势 · 协作历史", "waveform.path.ecg") { desk.go(.trend) },
      Choice("留言板 · Agent 留言", "bubble.left.and.bubble.right") { desk.go(.board) },
    ]
    let pages: [Page] = [
      .kind(.note), .kind(.idea), .kind(.prompt), .kind(.milestone), .agents, .log, .archive,
    ]
    let hints: [Page: String] = [
      .kind(.note): "⌘6", .kind(.milestone): "⌘7", .agents: "⌘8", .log: "审计日志  ⌘9",
    ]
    for p in pages {
      result.append(Choice(p.title, p.symbol, hints[p] ?? "") { desk.go(p) })
    }
    result.append(
      Choice("立即备份", "externaldrive") {
        desk.palette = false
        desk.undoItems = []
        do {
          let file = try lab.current().backup()
          desk.message = "备份已校验 · " + file.lastPathComponent
        } catch { desk.message = error.localizedDescription }
      })
    result.append(
      Choice("设置 · 工作区、导入与导出", "gearshape", "⌘,") {
        desk.palette = false
        settings()
      })
    result.append(
      Choice("刷新工作区", "arrow.clockwise", "⌘R") {
        lab.refresh()
        desk.palette = false
      })
    for k in Kind.allCases {
      result.append(
        Choice("新建" + k.label, "plus", k == desk.page.newKind ? "⌘N" : "") { desk.open(Entry(k)) })
    }
    if !desk.undoItems.isEmpty {
      result.append(
        Choice("撤销上一次操作", "arrow.uturn.backward", "⌘Z") {
          desk.palette = false
          desk.undoChange(lab: lab)
        })
    }
    if query.isEmpty { return result }
    let keywords: [String: String] = [
      "externaldrive": "backup beifen bf 备份 快照",
      "gearshape": "settings preferences config shezhi sz 导入 导出 语言 外观",
      "clock.arrow.circlepath": "audit log shenji sj rizhi rz 审计日志",
      "archivebox": "archive guidang gd 恢复", "arrow.down.doc": "files attachment 文件 拖入",
      "alarm": "due overdue daoqi dq 逾期", "calendar": "schedule calendar richeng rc",
      "tray": "review 待审", "checklist": "tasks renwu rw", "waveform.path.ecg": "history trend 完成率",
      "cpu": "agent agents zhinengti znt", "note.text": "notes biji bj",
      "lightbulb": "ideas linggan lg",
      "text.bubble": "prompt tishici tsc", "leaf": "growth milestone chengzhang cz",
      "arrow.clockwise": "reload refresh shuaxin", "plus": "create new", "folder": "xiangmu xm",
      "books.vertical": "zhishi zs", "sun.max": "jintian jt",
      "arrow.uturn.backward": "undo chexiao cx",
      "bubble.left.and.bubble.right": "board messages posts liuyan ly 留言 留言板",
    ]
    result = result.enumerated().compactMap { offset, choice -> (Int, Int, Choice)? in
      guard
        let rank = CommandMatch.rank(query, in: choice.title, aliases: keywords[choice.icon] ?? "")
      else { return nil }
      return (rank, offset, choice)
    }.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map { $0.2 }
    let labels = ["body": "正文", "detail": "附加信息", "author": "创建者", "actor": "更新者", "id": "ID"]
    for e in lab.snapshot.items {
      guard let hit = e.hit(for: query) else { continue }
      let excerpt = labels[hit.field].map { $0 + " · " + hit.snippet }
      result.append(
        Choice(
          e.displayTitle, Page.kind(e.kind).symbol, e.archived ? "已归档" : e.kind.label,
          subtitle: excerpt
        ) { desk.open(e) })
    }
    return result
  }
  var body: some View {
    let list = choices
    ZStack(alignment: .top) {
      Theme.scrim.contentShape(Rectangle()).onTapGesture { desk.palette = false }
      VStack(spacing: 12) {
        HStack {
          Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
          TextField("搜索记录或输入命令", text: $query).focused($focus).textFieldStyle(.plain)
            .font(.system(size: 17))
            .onSubmit { if list.indices.contains(index) { list[index].perform() } }
            .onKeyPress(.upArrow) {
              index = max(0, index - 1)
              return .handled
            }
            .onKeyPress(.downArrow) {
              index = max(0, min(index + 1, list.count - 1))
              return .handled
            }
          Button("Esc") { desk.palette = false }.foregroundStyle(Theme.muted)
        }.padding(.horizontal, 12).frame(height: 38)
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(spacing: 2) {
              if list.isEmpty { Text("没有匹配的记录或命令").padding() }
              ForEach(list.indices, id: \.self) { i in
                let c = list[i]
                Button(action: c.perform) {
                  HStack(spacing: 12) {
                    Image(systemName: c.icon).frame(width: 20).foregroundStyle(Theme.muted)
                    VStack(alignment: .leading, spacing: 3) {
                      Text(c.title).flowTitle()
                      if let subtitle = c.subtitle {
                        Text(subtitle).font(Theme.meta).foregroundStyle(Theme.muted).lineLimit(1)
                      }
                    }
                    Spacer()
                    Text(c.hint).font(Theme.meta).foregroundStyle(Theme.muted)
                  }.padding(.horizontal, 12).padding(.vertical, 6).frame(
                    minHeight: c.subtitle == nil ? 36 : 50
                  )
                  .contentShape(Rectangle())
                  .background(
                    index == i ? Theme.field : .clear,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }.id(i).accessibilityAddTraits(index == i ? .isSelected : []).onContinuousHover {
                  phase in if case .active = phase { index = i }
                }
              }
            }
          }.frame(maxHeight: 342)
            .onChange(of: index) { _, i in proxy.scrollTo(i) }
            .onChange(of: query) { _, _ in
              index = 0
              proxy.scrollTo(0)
            }
        }
      }.padding(14).frame(maxWidth: 510).background(Glaze()).padding(.horizontal, 24).padding(
        .top, 78)
    }.onAppear { focus = true }.onExitCommand { desk.palette = false }
  }
}
