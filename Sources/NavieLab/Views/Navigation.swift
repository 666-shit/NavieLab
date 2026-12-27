import NavieCore
import SwiftUI

private struct SelectionKey: EnvironmentKey { static let defaultValue: String? = nil }
extension EnvironmentValues {
  var rowSelection: String? {
    get { self[SelectionKey.self] }
    set { self[SelectionKey.self] = newValue }
  }
}
struct RowSelection: ViewModifier {
  let key: String
  @Environment(\.rowSelection) var selection
  func body(content: Content) -> some View {
    content.background(
      selection == key ? Theme.selection : .clear,
      in: RoundedRectangle(cornerRadius: 8, style: .continuous)
    )
    .accessibilityAddTraits(selection == key ? .isSelected : []).id(key)
  }
}

@MainActor extension Desk {
  func records(_ data: WorkspaceRead, kind: Kind) -> [Entry] {
    let filtered = data.snapshot.visible.filter {
      $0.kind == kind && (!onlyOpen || $0.phase != .done) && (phase == nil || $0.phase == phase)
    }
    if kind == .milestone { return filtered.sorted { $0.created > $1.created } }
    if kind == .task && sortDue { return filtered.sorted(by: DueWindow.earlier) }
    return filtered
  }
  func expanded(_ key: String) -> Binding<Bool> {
    Binding(
      get: { self.expansions.contains(key) },
      set: { value in
        if value { self.expansions.insert(key) } else { self.expansions.remove(key) }
      })
  }
  func keyboardRows(_ data: WorkspaceRead) -> [KeyboardRow] {
    let snapshot = data.snapshot
    switch page {
    case .home:
      return data.queue.map { KeyboardRow(key: $0.id, item: nil) }
        + (data.focus + data.completed).map(KeyboardRow.init)
    case .reminders: return data.reminders.map(KeyboardRow.init)
    case .archive: return snapshot.items.filter(\.archived).map(KeyboardRow.init)
    case .schedule:
      return snapshot.visible.filter { !$0.due.isEmpty }.sorted(by: DueWindow.earlier).map(
        KeyboardRow.init)
    case .kind(.project):
      let linked = Dictionary(grouping: snapshot.visible, by: \.projectID)
      return records(data, kind: .project).flatMap { p -> [KeyboardRow] in
        var result = [KeyboardRow(p)]
        if expansions.contains(p.id) {
          let all = linked[p.id] ?? []
          result += (all.filter { $0.kind == .task } + all.filter { $0.kind != .task }).map(
            KeyboardRow.init)
        }
        return result
      }
    case .kind(let k): return records(data, kind: k).map(KeyboardRow.init)
    case .log:
      let entries = Dictionary(uniqueKeysWithValues: snapshot.items.map { ($0.id, $0) })
      return snapshot.events.map { KeyboardRow(key: "log-\($0.id)", item: entries[$0.entry.id]) }
    case .board:
      return data.messages.map { KeyboardRow(key: "msg-\($0.seq)", item: nil) }
    case .agents:
      let agents = Dictionary(grouping: snapshot.visible, by: \.actor)
      return agents.keys.sorted().flatMap { name -> [KeyboardRow] in
        let key = "agent-" + name
        return [KeyboardRow(key: key, item: nil)]
          + (expansions.contains(key) ? (agents[name] ?? []).map(KeyboardRow.init) : [])
      }
    case .trend:
      let events = Dictionary(
        grouping: data.pulses, by: { Calendar.current.startOfDay(for: $0.date) })
      let entries = Dictionary(uniqueKeysWithValues: snapshot.items.map { ($0.id, $0) })
      return (0..<historyDays).flatMap { i -> [KeyboardRow] in
        guard let date = Calendar.current.date(byAdding: .day, value: -i, to: data.today) else {
          return []
        }
        let key = "day-\(date.timeIntervalSince1970)"
        var rows = [KeyboardRow(key: key, item: nil)]
        if expansions.contains(key) {
          if let events = events[date] {
            rows += events.map { KeyboardRow(key: "pulse-\($0.id)", item: entries[$0.entryID]) }
          } else {
            rows += data.completed.filter { e in
              e.completed.map { Calendar.current.isDate($0, inSameDayAs: date) } ?? false
            }.map(KeyboardRow.init)
          }
        }
        return rows
      }
    }
  }
}

struct KeyboardRow {
  let key: String
  let item: Entry?
  init(_ item: Entry) {
    self.key = item.id
    self.item = item
  }
  init(key: String, item: Entry?) {
    self.key = key
    self.item = item
  }
}

struct KeyboardFlow: ViewModifier {
  @EnvironmentObject var lab: LabModel
  @EnvironmentObject var desk: Desk
  @FocusState private var active: Bool
  @State private var selected: String?
  let proxy: ScrollViewProxy

  func body(content: Content) -> some View {
    content.environment(\.rowSelection, selected)
      .focusable().focusEffectDisabled().focused($active)
      .onKeyPress(
        keys: [.upArrow, .downArrow, .leftArrow, .rightArrow, .space, .return],
        phases: [.down, .repeat]
      ) { key in
        guard key.modifiers.intersection([.command, .option, .control, .shift]).isEmpty,
          !desk.palette, desk.draft == nil
        else { return .ignored }
        if key.phase == .repeat && ![KeyEquivalent.upArrow, .downArrow].contains(key.key) {
          return .handled
        }
        return handle(key.key)
      }
      .onDeleteCommand {
        if !desk.palette && desk.draft == nil { _ = handle(.delete) }
      }
      .onAppear { active = true }
      .onChange(of: desk.page) { _, _ in
        selected = nil
        active = true
      }
      .onChange(of: desk.palette) { _, shown in if !shown && desk.draft == nil { active = true } }
      .onChange(of: desk.draft?.id) { _, id in if id == nil && !desk.palette { active = true } }
      .onChange(of: desk.phase) { _, _ in
        selected = nil
        active = true
      }
      .onChange(of: desk.onlyOpen) { _, _ in
        selected = nil
        active = true
      }
      .onChange(of: lab.data.latestEventID) { _, _ in
        if let selected, !desk.keyboardRows(lab.data).contains(where: { $0.key == selected }) {
          self.selected = nil
        }
      }
  }
  func handle(_ key: KeyEquivalent) -> KeyPress.Result {
    let rows = desk.keyboardRows(lab.data)
    let index = rows.firstIndex { $0.key == selected }
    let current = index.map { rows[$0] }
    if key == .leftArrow || key == .rightArrow {
      let right = key == .rightArrow
      if let current,
        current.item == nil || (desk.page == .kind(.project) && current.item?.kind == .project)
      {
        desk.expanded(current.key).wrappedValue = right
      } else {
        let tabs = MainTab.allCases
        let i = tabs.firstIndex(of: desk.page.tab) ?? 0
        desk.go(tabs[(i + (right ? 1 : tabs.count - 1)) % tabs.count].page)
      }
      return .handled
    }
    guard !rows.isEmpty else { return .ignored }
    if key == .upArrow || key == .downArrow {
      let down = key == .downArrow
      let next =
        index.map { min(rows.count - 1, max(0, $0 + (down ? 1 : -1))) }
        ?? (down ? 0 : rows.count - 1)
      selected = rows[next].key
      proxy.scrollTo(rows[next].key, anchor: down ? nil : .center)
      return .handled
    }
    guard let current, let index else { return .ignored }
    if let d = lab.data.queue.first(where: { $0.id == current.key }) {
      if key == .return || key == .space { desk.inspect(d, lab: lab) }
      return .handled
    }
    if let e = current.item {
      if key == .return {
        desk.open(e)
      } else if key == .space && e.kind == .task && !e.archived {
        selected = rows.indices.contains(index + 1) ? rows[index + 1].key : rows.first?.key
        desk.toggle(e, lab: lab)
      } else if (key == .delete || key == .deleteForward) && desk.page != .log
        && desk.page != .trend
      {
        selected = rows.indices.contains(index + 1) ? rows[index + 1].key : nil
        desk.archive(e, lab: lab)
      } else if key == .space {
        desk.open(e)
      }
    } else if key == .return || key == .space {
      desk.expanded(current.key).wrappedValue.toggle()
    }
    return .handled
  }
}
