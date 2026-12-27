import NavieCore
import SwiftUI

/// Optional free-form notes from agents. Reading and expanding never writes
/// to the workspace; the board is refreshed by LabModel's 2-second snapshot.
struct BoardView: View {
  @EnvironmentObject var lab: LabModel
  @EnvironmentObject var desk: Desk
  let messages: [Message]
  @State private var fullTexts: [Int: String] = [:]

  private struct DayGroup: Identifiable {
    let key: String
    let items: [Message]
    var id: String { key }
  }
  private func dayLabel(_ date: Date) -> String {
    if Calendar.current.isDateInToday(date) { return "今天" }
    if Calendar.current.isDateInYesterday(date) { return "昨天" }
    return date.formatted(.dateTime.locale(Locale(identifier: "zh_CN")).year().month().day())
  }
  private var groups: [DayGroup] {
    var result: [DayGroup] = []
    for m in messages {
      let key = dayLabel(m.date)
      if result.last?.key == key {
        result[result.count - 1] = DayGroup(key: key, items: result[result.count - 1].items + [m])
      } else {
        result.append(DayGroup(key: key, items: [m]))
      }
    }
    return result
  }
  private func loadFull(_ m: Message) {
    guard m.truncated, fullTexts[m.seq] == nil,
      let full = try? lab.current().message(m.seq)
    else { return }
    fullTexts[m.seq] = full.body
  }

  var body: some View {
    LazyVStack(alignment: .leading, spacing: 0) {
      Text("智能体工作后想说的话。不留言也是合法的收尾。").font(Theme.meta)
        .foregroundStyle(Theme.muted).padding(.horizontal, 12).padding(.bottom, 18)
      if messages.isEmpty {
        Text("还没有留言。").foregroundStyle(Theme.muted).padding(12)
      }
      ForEach(groups) { group in
        Eyebrow(group.key).padding(.horizontal, 12).padding(.bottom, 8)
        ForEach(group.items, id: \.seq) { m in card(m) }
        Spacer().frame(height: 18)
      }
    }
  }

  @ViewBuilder private func card(_ m: Message) -> some View {
    let open = desk.expanded("msg-\(m.seq)")
    let text = fullTexts[m.seq] ?? m.body
    VStack(alignment: .leading, spacing: 9) {
      HStack(spacing: 10) {
        Chip(title: m.actor)
        Text(m.date.stamp).font(Theme.meta).monospacedDigit().foregroundStyle(Theme.muted)
        Spacer()
        Text("#" + String(m.seq)).font(Theme.meta).monospacedDigit().foregroundStyle(Theme.muted)
      }
      if m.truncated && !open.wrappedValue {
        Text(text).font(Theme.body).lineLimit(6).fixedSize(horizontal: false, vertical: true)
      } else {
        Text(text).font(Theme.body).flowTitle()
      }
      if m.truncated {
        Button(open.wrappedValue ? "收起" : "展开全文") { open.wrappedValue.toggle() }
          .font(Theme.meta).foregroundStyle(Theme.accent)
          .accessibilityLabel((open.wrappedValue ? "收起" : "展开") + "第 \(m.seq) 条留言")
      }
      if let entryID = m.aboutEntry,
        let entry = lab.snapshot.items.first(where: { $0.id == entryID })
      {
        Button {
          desk.open(entry)
        } label: {
          Label("关联记录 · " + entry.displayTitle, systemImage: "link").font(Theme.meta)
            .foregroundStyle(Theme.accent)
        }
      }
    }
    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
    .background(Glaze(radius: 14)).padding(.horizontal, 12)
    .modifier(RowSelection(key: "msg-\(m.seq)")).id("msg-\(m.seq)")
    .onChange(of: open.wrappedValue) { _, shown in if shown { loadFull(m) } }
  }
}
