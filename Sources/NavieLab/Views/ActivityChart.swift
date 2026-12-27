import Charts
import NavieCore
import SwiftUI

struct ActivityHistory: View {
  @EnvironmentObject private var lab: LabModel
  @EnvironmentObject private var desk: Desk
  var days: Int { desk.historyDays }
  var body: some View {
    let cal = Calendar.current
    let tasks = lab.snapshot.tasks
    let done = tasks.compactMap(\.completed)
    let counts = Dictionary(grouping: done, by: { cal.startOfDay(for: $0) })
    let dates = (1 - days...0).compactMap { cal.date(byAdding: .day, value: $0, to: lab.today) }
    let total = dates.reduce(0) { $0 + (counts[$1]?.count ?? 0) }
    let groups = Dictionary(grouping: lab.pulses, by: { cal.startOfDay(for: $0.date) })
    let fraction = Double(done.count) / Double(max(1, tasks.count))
    HStack {
      Text("近 \(days) 天完成 \(total) 项").monospacedDigit()
      Spacer()
      ForEach([7, 14, 30], id: \.self) { d in
        Button("\(d) 天") { desk.historyDays = d }.foregroundStyle(
          d == days ? Theme.accent : Theme.muted)
      }
    }.padding(12)
    HStack(spacing: 24) {
      if !dates.isEmpty {
        ActivityChart(dates: dates, counts: dates.map { counts[$0]?.count ?? 0 }).id(days).frame(
          height: 150)
      }
      VStack(spacing: 10) {
        ZStack {
          Circle().stroke(Theme.completionTrack, lineWidth: 6)
          Circle().trim(from: 0, to: fraction).stroke(
            Theme.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round)
          ).rotationEffect(.degrees(-90))
          Text(fraction.formatted(.percent.precision(.fractionLength(0)))).font(
            .callout.weight(.medium)
          ).monospacedDigit()
        }.frame(width: 60, height: 60)
        Text("总完成率").font(Theme.meta).foregroundStyle(Theme.muted)
      }.fixedSize()
    }.padding(.horizontal, 14).padding(.vertical, 12)
    Text(
      "今日智能体操作 \(lab.pulses.filter{$0.date>=lab.today && $0.actor != "我"}.count) 次 · 按日期展开近 \(days) 天明细"
    ).font(Theme.meta).foregroundStyle(Theme.muted).padding(12)
    ForEach(dates.reversed(), id: \.self) { date in
      let activity = groups[date] ?? []
      let key = "day-\(date.timeIntervalSince1970)"
      DisclosureGroup(isExpanded: desk.expanded(key)) {
        if activity.isEmpty {
          ForEach(
            tasks.filter { t in t.completed.map { cal.isDate($0, inSameDayAs: date) } ?? false }
          ) { RecordLine(item: $0) }
        }
        ForEach(activity) { p in
          Button {
            if let current = lab.snapshot.items.first(where: { $0.id == p.entryID }) {
              desk.open(current)
            }
          } label: {
            HStack {
              PorcelainNode(human: p.actor == "我")
              Text(p.actor + " · " + p.action).foregroundStyle(Theme.muted)
              Text(p.title).flowTitle().padding(.vertical, 6)
              Spacer()
              Text(p.date.formatted(date: .omitted, time: .shortened)).font(Theme.meta)
                .monospacedDigit()
            }.modifier(HoverRowModifier())
          }.modifier(RowSelection(key: "pulse-\(p.id)"))
        }
      } label: {
        HStack {
          Text(date.formatted(.dateTime.month().day().weekday()))
          Spacer()
          if !activity.isEmpty { Text("\(activity.count) 次操作").foregroundStyle(Theme.muted) }
          Text("完成 \(counts[date]?.count ?? 0) 项").monospacedDigit()
        }.padding(.vertical, 12).modifier(RowSelection(key: key))
      }.padding(.horizontal, 12)
    }
  }
}

struct ActivityChart: View {
  let dates: [Date]
  let counts: [Int]
  var days: Int { dates.count }
  // X scale is Double (bar edges sit at i±0.31). Asking ChartProxy for Int returns nil,
  // so hover never moved the readout. Round the Double position back to a bar index.
  @State private var selected: Double?
  var body: some View {
    let highlight = min(days - 1, max(0, Int((selected ?? Double(days - 1)).rounded())))
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text("每日完成")
        Spacer()
        Text("\(dates[highlight].formatted(.dateTime.month().day())) · \(counts[highlight]) 项")
      }.font(Theme.meta).monospacedDigit().foregroundStyle(Theme.muted)
      Chart(Array(dates.indices), id: \.self) { i in
        RectangleMark(
          xStart: .value("日期", Double(i) - 0.31),
          xEnd: .value("日期", Double(i) + 0.31),
          yStart: .value("完成", 0), yEnd: .value("完成", counts[i])
        )
          .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
          .foregroundStyle(i == highlight || i == days - 1 ? Theme.accent : Theme.pastActivity)
          .annotation(
            position: .top, spacing: 2, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)
          ) {
            if selected != nil && i == highlight {
              Text(String(counts[i])).font(Theme.meta).monospacedDigit().foregroundStyle(
                Theme.accent)
            }
          }
          .accessibilityLabel(dates[i].formatted(.dateTime.month().day()))
      }
      .chartXScale(domain: -0.5...(Double(days) - 0.5))
      .chartYScale(domain: 0...max(1, (counts.max() ?? 0) + 1))
      .chartXAxis {
        AxisMarks(
          values: Array(stride(from: 0, to: days - 1, by: days == 7 ? 1 : days == 14 ? 3 : 6)) + [
            days - 1
          ]
        ) { v in
          if let i = v.as(Int.self), dates.indices.contains(i) {
            AxisValueLabel(centered: false) {
              Text(i == days - 1 ? "今天" : dates[i].formatted(.dateTime.day())).font(Theme.meta)
            }
          }
        }
      }
      .chartYAxis {
        AxisMarks(values: .automatic(desiredCount: 3)) { _ in
          AxisGridLine().foregroundStyle(Theme.grid)
        }
      }
      .chartXSelection(value: $selected)
      .chartOverlay { proxy in
        GeometryReader { geo in
          Rectangle().fill(.clear).contentShape(Rectangle()).onContinuousHover { phase in
            if case .active(let p) = phase, let plot = proxy.plotFrame {
              selected = proxy.value(atX: p.x - geo[plot].minX, as: Double.self)
            } else {
              selected = nil
            }
          }
        }
      }
    }
  }
}
