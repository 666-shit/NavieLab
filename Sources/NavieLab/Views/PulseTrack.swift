import NavieCore
import SwiftUI

struct PulseTrack: View {
  let events: [Pulse]
  let today: Date
  @State private var hovered: Int?
  @State private var pinned: Int?
  private var dates: [Date] {
    (-13...0).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
  }
  private var agents: [String] {
    let names = Dictionary(grouping: events.filter { $0.actor != "我" }, by: { $0.actor })
    let sorted = names.keys.sorted {
      let x = names[$0]?.count ?? 0
      let y = names[$1]?.count ?? 0
      return x == y ? $0 < $1 : x > y
    }
    if sorted.isEmpty { return ["AI 协作"] }
    return sorted.count > 3 ? Array(sorted.prefix(2)) + ["其他 AI"] : sorted
  }
  var body: some View {
    let rows = ["我"] + agents
    let days = dates
    let groups = Dictionary(grouping: events, by: { Calendar.current.startOfDay(for: $0.date) })
    let cells = days.map { d in
      rows.indices.map { i in
        (groups[d] ?? []).filter { (rows.firstIndex(of: $0.actor) ?? (rows.count - 1)) == i }
      }
    }
    let rings = cells.indices.reversed().flatMap { d in
      rows.indices.compactMap { i in cells[d][i].contains(where: { $0.live }) ? d * 10 + i : nil }
    }.prefix(2)
    GeometryReader { g in
      let label: CGFloat = min(72, g.size.width * 0.19)
      let dx = (g.size.width - label) / 14
      let dy = (g.size.height - 20) / CGFloat(rows.count)
      let selected = pinned ?? hovered
      let x: (Int) -> CGFloat = { label + dx * (CGFloat($0) + 0.5) }
      let y: (Int) -> CGFloat = { dy * (CGFloat($0) + 0.5) }
      ZStack(alignment: .topLeading) {
        Canvas { context, size in
          if let selected {
            let rect = CGRect(
              x: x(selected) - dx * 0.46, y: 0, width: dx * 0.92, height: size.height)
            context.fill(
              Path(roundedRect: rect, cornerRadius: 8), with: .color(Theme.accent.opacity(0.06)))
          }
          for i in rows.indices {
            var guide = Path()
            guide.move(to: .init(x: x(0), y: y(i)))
            guide.addLine(to: .init(x: x(13), y: y(i)))
            context.stroke(guide, with: .color(Theme.muted.opacity(0.12)), lineWidth: 1)
          }
          for d in cells.indices {
            let projects = Set(cells[d][0].map(\.project).filter { !$0.isEmpty })
            if let last = rows.indices.last(where: {
              $0 > 0 && cells[d][$0].contains { projects.contains($0.project) }
            }) {
              var link = Path()
              link.move(to: .init(x: x(d), y: y(0)))
              link.addLine(to: .init(x: x(d), y: y(last)))
              context.stroke(link, with: .color(Theme.accent.opacity(0.32)), lineWidth: 1)
            }
            for i in rows.indices {
              let count = cells[d][i].count
              let height =
                count == 0
                ? 3.0
                : min(
                  dy - 8, rings.contains(d * 10 + i) ? 10 : CGFloat(6 + Double(min(count, 4)) * 1.5)
                )
              let width =
                rings.contains(d * 10 + i)
                ? min(10, height) : min(dx - 3, height + CGFloat(max(0, min(6, count - 2))) * 1.5)
              let rect = CGRect(
                x: x(d) - width / 2, y: y(i) - height / 2, width: width, height: height)
              let tint = count == 0 ? Theme.muted : (i == 0 ? Theme.ink : Theme.accent)
              let opacity = count == 0 ? 0.20 : min(1.0, 0.42 + Double(count) * 0.14)
              context.fill(
                Path(roundedRect: rect, cornerRadius: height / 2),
                with: .color(tint.opacity(opacity)))
            }
          }
        }
        ForEach(rows.indices, id: \.self) { i in
          Text(rows[i]).font(Theme.meta.weight(.medium)).lineLimit(1)
            .foregroundStyle(i == 0 ? Theme.ink : Theme.muted)
            .frame(width: label - 4, alignment: .leading).position(x: (label - 4) / 2, y: y(i))
        }
        ForEach(Array(rings), id: \.self) { key in
          SignalRing().frame(width: min(dx - 1, dy - 1, 22), height: min(dx - 1, dy - 1, 22))
            .position(x: x(key / 10), y: y(key % 10)).allowsHitTesting(false)
        }
        ForEach(days.indices, id: \.self) { d in
          let day = days[d]
          let count = groups[day]?.count ?? 0
          Button {
            pinned = pinned == d ? nil : d
          } label: {
            VStack(spacing: 0) {
              Spacer(minLength: 0)
              Text(String(Calendar.current.component(.day, from: day))).font(
                Theme.meta.weight(d == 13 ? .bold : .regular)
              )
              .foregroundStyle(d == 13 ? Theme.accent : Theme.muted.opacity(0.84))
              .frame(minWidth: min(20, dx), minHeight: 16)
              .background(Theme.accent.opacity(d == 13 ? 0.10 : 0), in: Capsule())
            }.frame(width: dx, height: g.size.height).contentShape(Rectangle())
          }.buttonStyle(.plain).position(x: x(d), y: g.size.height / 2)
            .accessibilityLabel("\(day.formatted(.dateTime.month().day()))，\(count) 次活动")
        }
        if events.isEmpty {
          Text("暂无协作记录").font(Theme.meta).foregroundStyle(Theme.muted).padding(4)
            .background(Theme.surface, in: Capsule()).position(x: x(6), y: (g.size.height - 20) / 2)
            .allowsHitTesting(false)
        }
      }.frame(width: g.size.width, height: g.size.height)
        .contentShape(Rectangle())
        .onContinuousHover { state in
          switch state {
          case .active(let point):
            let d = Int(floor((point.x - label) / dx))
            hovered = days.indices.contains(d) ? d : nil
          case .ended: hovered = nil
          }
        }
        .onExitCommand { pinned = nil }
        .overlay(alignment: .topLeading) {
          if let d = selected, days.indices.contains(d) {
            let entries = groups[days[d]] ?? []
            let w = min(g.size.width, CGFloat(296))
            VStack(alignment: .leading, spacing: 8) {
              Text("\(days[d].formatted(.dateTime.month().day())) · \(entries.count) 次活动").font(
                Theme.body.bold())
              if entries.isEmpty { Text("当天没有记录").foregroundStyle(Theme.muted) }
              ForEach(entries.prefix(6)) { e in
                Text("\(e.actor) · \(e.action) · \(e.title)").lineLimit(1)
              }
              if entries.count > 6 {
                Text("另有 \(entries.count-6) 条记录").foregroundStyle(Theme.muted)
              }
            }.font(Theme.meta).padding(12).frame(width: w, alignment: .leading)
              .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10))
              .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.muted.opacity(0.2)))
              .shadow(color: Theme.ink.opacity(0.12), radius: 8, y: 4)
              .offset(x: min(g.size.width - w, max(0, x(d) - w / 2)), y: g.size.height + 4)
              .allowsHitTesting(false)
          }
        }
    }
  }
}
private struct SignalRing: View {
  @Environment(\.accessibilityReduceMotion) var reduce
  @State private var expand = false
  var body: some View {
    Circle().strokeBorder(Theme.signal, lineWidth: 1.5)
      .opacity(expand && !reduce ? 0.56 : 1)
      .scaleEffect(expand && !reduce ? 1.04 : 0.9)
      .animation(
        reduce ? nil : .easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: expand
      )
      .onAppear { expand = true }
  }
}
