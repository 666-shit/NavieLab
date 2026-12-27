import NavieCore
import SwiftUI

extension Desk {
  func inspect(_ question: Decision, lab: LabModel) {
    guard let item = lab.snapshot.items.first(where: { $0.id == question.entryID }) else { return }
    before {
      self.original = item
      self.draft = item
      self.questionID = question.id
    }
  }
  func reviewQueue(_ lab: LabModel) {
    if let first = lab.data.queue.first {
      inspect(first, lab: lab)
    } else {
      go(.kind(.task), filter: .review)
    }
  }
}

struct NeedsYou: View {
  @EnvironmentObject var lab: LabModel
  @EnvironmentObject var desk: Desk
  var body: some View {
    if !lab.data.queue.isEmpty {
      Eyebrow("NEEDS YOU  ·  \(lab.data.queue.count)").padding(.horizontal, 16).padding(.bottom, 8)
      ForEach(lab.data.queue) { d in
        Button {
          desk.inspect(d, lab: lab)
        } label: {
          HStack(spacing: 12) {
            Circle().fill(Theme.warm).frame(width: 7, height: 7)
            Text(d.question).font(.system(size: 15, weight: .medium)).flowTitle().padding(
              .vertical, 6)
            Spacer()
            Text(d.askedBy).foregroundStyle(Theme.muted).font(Theme.meta)
            Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
          }.padding(.horizontal, 16).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).modifier(RowSelection(key: d.id))
      }
      Spacer().frame(height: 22)
    }
  }
}

struct DecisionReview: View {
  @EnvironmentObject var lab: LabModel
  @EnvironmentObject var desk: Desk
  @State private var mode = ""
  @State private var response = ""
  @FocusState private var writing: Bool
  @FocusState private var selecting: Bool
  let d: Decision
  let item: Entry
  func submit(_ key: String, _ note: String = "") {
    do {
      let value = try lab.current().answer(
        d.id, choose: key, note: note, expected: d.eventID, revision: item.revision)
      desk.reset()
      desk.undoItems = [item]
      desk.undoDecision = value
      desk.message = "已记录决定 · " + key
      lab.refresh()
    } catch { desk.error = error.localizedDescription }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Eyebrow("NEEDS YOU  ·  " + d.askedBy)
      Text(d.question).font(.title3.weight(.medium)).fixedSize(horizontal: false, vertical: true)
      Text(
        (d.blocking ? "等待决定" : "可继续进行") + " · "
          + (["low": "低风险", "medium": "中风险", "high": "高风险"][d.risk] ?? d.risk)
      ).font(Theme.meta).foregroundStyle(Theme.muted)
      if !d.defaultAction.isEmpty { Text("默认方案 · " + d.defaultAction).font(.callout) }
      ForEach(Array(d.options.enumerated()), id: \.element.key) { i, o in
        VStack(alignment: .leading, spacing: 5) {
          HStack {
            if o.key == d.recommended { Circle().fill(Theme.warm).frame(width: 7, height: 7) }
            Text(o.key + "  " + o.label).font(.body.weight(.medium))
            if o.key == d.recommended { Text("推荐").font(.caption).foregroundStyle(Theme.warm) }
          }
          if !o.pros.isEmpty { Text("利 · " + o.pros).font(.callout).foregroundStyle(Theme.muted) }
          if !o.cons.isEmpty { Text("弊 · " + o.cons).font(.callout).foregroundStyle(Theme.muted) }
        }.fixedSize(horizontal: false, vertical: true)
      }
      if mode.isEmpty {
        ViewThatFits(in: .horizontal) {
          HStack { actions }
          VStack(alignment: .leading, spacing: 10) { actions }
        }
        HStack(spacing: 20) {
          Button("退回修改") { submit("return") }
          Button("稍后") { desk.before {} }
        }.foregroundStyle(Theme.muted)
        HStack(spacing: 20) {
          Menu("改写选项") {
            ForEach(d.options, id: \.key) { o in
              Button(o.key + " · " + o.label) {
                mode = o.key
                response = o.label
                writing = true
              }
            }
          }.menuStyle(.borderlessButton).fixedSize()
          Button("自行答复") {
            mode = "respond"
            response = ""
            writing = true
          }
        }.font(.callout).foregroundStyle(Theme.accent)
      } else {
        Text(mode == "respond" ? "自行答复" : "改写选项 " + mode).font(Theme.meta)
        TextField("写下决定", text: $response, axis: .vertical).lineLimit(1...5).focused($writing)
          .padding(9).background(
            Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        HStack {
          Button("提交答复") {
            submit(
              mode == "respond" ? "respond" : "edit",
              mode == "respond" ? response : mode + " · " + response)
          }
          .buttonStyle(PrimaryAction()).disabled(
            response.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
          Button("取消") {
            mode = ""
            selecting = true
          }
        }
      }
    }.padding(.vertical, 6)
      .focusable().focusEffectDisabled().focused($selecting)
      .onAppear { selecting = true }
      .onKeyPress(keys: ["1", "2", "3"], phases: .down) { press in
        guard mode.isEmpty, press.modifiers.isEmpty, let n = Int(press.characters), n > 0,
          n <= d.options.count
        else { return .ignored }
        submit(d.options[n - 1].key)
        return .handled
      }
  }
  @ViewBuilder var actions: some View {
    Button("采纳推荐") { submit(d.recommended) }.buttonStyle(PrimaryAction()).keyboardShortcut(
      .return, modifiers: .command)
    ForEach(d.options.filter { $0.key != d.recommended }, id: \.key) { o in
      Button("选 " + o.key) { submit(o.key) }.padding(.horizontal, 10).padding(.vertical, 6)
        .background(Theme.field, in: Capsule())
    }
  }
}
